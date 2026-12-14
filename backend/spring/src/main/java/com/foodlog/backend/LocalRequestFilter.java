package com.foodlog.backend;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletInputStream;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
public class LocalRequestFilter extends OncePerRequestFilter {
    private static final int MAX_BODY = 65536;
    private final boolean allowLan;
    /** {@code --foodlog.allow-lan=true} lets a phone on the same LAN reach the server for device QA
     *  (also pass {@code --server.address=0.0.0.0}; the default bind is 127.0.0.1). */
    public LocalRequestFilter(@Value("${foodlog.allow-lan:false}") boolean allowLan) { this.allowLan = allowLan; }

    boolean allowedHost(String host) {
        if (host == null) return false;
        if (Set.of("localhost", "127.0.0.1", "[::1]", "::1").contains(host)) return true;
        if (!allowLan) return false;
        var h = host.toLowerCase(java.util.Locale.ROOT);
        return h.endsWith(".local") || h.matches("192\\.168(\\.\\d{1,3}){2}|10(\\.\\d{1,3}){3}");
    }
    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        String host;
        try { host = URI.create("http://" + request.getHeader("Host")).getHost(); }
        catch (IllegalArgumentException e) { host = null; }
        if (!allowedHost(host)
                || request.getHeader("Origin") != null || request.getHeader("Sec-Fetch-Site") != null) {
            reject(response, 403, "로컬 앱 요청만 허용합니다.");
            return;
        }
        if (request.getRequestURI().length() + (request.getQueryString() == null ? 0 : request.getQueryString().length()) > 2000) {
            reject(response, 400, "요청이 너무 길어요.");
            return;
        }
        if (Set.of("POST", "PUT", "PATCH").contains(request.getMethod())) {
            if (request.getContentLengthLong() > MAX_BODY) { reject(response, 413, "입력이 너무 커요."); return; }
            if (request.getContentType() == null || !request.getContentType().split(";", 2)[0].strip().equalsIgnoreCase("application/json")) {
                reject(response, 415, "JSON 입력이 필요합니다."); return;
            }
            byte[] body = request.getInputStream().readNBytes(MAX_BODY + 1);
            if (body.length > MAX_BODY) { reject(response, 413, "입력이 너무 커요."); return; }
            request = new HttpServletRequestWrapper(request) {
                @Override public ServletInputStream getInputStream() {
                    var input = new ByteArrayInputStream(body);
                    return new ServletInputStream() {
                        @Override public int read() { return input.read(); }
                        @Override public boolean isFinished() { return input.available() == 0; }
                        @Override public boolean isReady() { return true; }
                        @Override public void setReadListener(ReadListener listener) { throw new UnsupportedOperationException(); }
                    };
                }
            };
        }
        chain.doFilter(request, response);
    }
    private void reject(HttpServletResponse response, int status, String message) throws IOException {
        response.setStatus(status);
        response.setContentType("application/json;charset=UTF-8");
        response.getOutputStream().write(("{\"error\":\"" + message + "\"}").getBytes(StandardCharsets.UTF_8));
    }
}
