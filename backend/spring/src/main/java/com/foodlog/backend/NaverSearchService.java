package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.SearchPlace;
import java.net.URI;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import org.springframework.beans.factory.annotation.Value;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.ObjectMapper;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;
import org.springframework.web.util.HtmlUtils;

@Service
public class NaverSearchService {
    private final String clientId;
    private final String clientSecret;
    private final RestClient client;
    private final ObjectMapper json;
    private long lastRequest;

    public NaverSearchService(@Value("${foodlog.naver.client-id}") String clientId,
                              @Value("${foodlog.naver.client-secret}") String clientSecret, ObjectMapper json) {
        this.json = json;
        this.clientId = clientId;
        this.clientSecret = clientSecret;
        var factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(8)).build());
        factory.setReadTimeout(Duration.ofSeconds(8));
        this.client = RestClient.builder().baseUrl("https://naverapihub.apigw.ntruss.com")
                .requestFactory(factory).build();
    }

    public synchronized List<SearchPlace> search(String query) {
        if (query == null || query.isBlank() || query.strip().codePointCount(0, query.strip().length()) > 100)
            throw new ApiException(400, "검색어를 1~100자로 입력해 주세요.");
        if (clientId.isBlank() || clientSecret.isBlank()) throw new ApiException(503, "지금은 검색을 사용할 수 없어요.");
        long now = System.nanoTime();
        if (lastRequest != 0 && now - lastRequest < TimeUnit.MILLISECONDS.toNanos(400))
            throw new ApiException(429, "잠시 후 다시 검색해 주세요.");
        lastRequest = now;
        try {
            return client.get().uri(builder -> builder.path("/search/v1/local")
                    .queryParam("query", query.strip()).queryParam("display", 5).queryParam("start", 1)
                    .queryParam("sort", "random").queryParam("format", "json").build())
                    .header("X-NCP-APIGW-API-KEY-ID", clientId).header("X-NCP-APIGW-API-KEY", clientSecret)
                    .exchange((request, response) -> {
                        int status = response.getStatusCode().value();
                        if (status == 429) throw new ApiException(429, "검색 요청 한도를 확인해 주세요.");
                        if (status != 200) throw new ApiException(502, "검색 서비스를 사용할 수 없어요.");
                        byte[] bytes = response.getBody().readNBytes(1_000_001);
                        if (bytes.length > 1_000_000) throw new ApiException(502, "검색 응답을 확인하지 못했어요.");
                        Map<String, Object> payload = json.readValue(bytes, new TypeReference<>() {});
                        return normalize(payload);
                    });
        } catch (RestClientResponseException e) {
            if (e.getStatusCode().value() == 429) throw new ApiException(429, "검색 요청 한도를 확인해 주세요.");
            throw new ApiException(502, "검색 서비스를 사용할 수 없어요. 잠시 후 다시 시도해 주세요.");
        } catch (ApiException e) {
            throw e;
        } catch (RuntimeException e) {
            // Never return or log upstream exceptions: they can contain credentials or result data.
            throw new ApiException(502, "검색 서비스에 연결하지 못했어요. 잠시 후 다시 시도해 주세요.");
        }
    }

    static List<SearchPlace> normalize(Map<String, Object> payload) {
        if (payload == null || !(payload.get("items") instanceof List<?> items))
            throw new ApiException(502, "검색 응답을 확인하지 못했어요.");
        var places = new ArrayList<SearchPlace>();
        for (Object item : items.stream().limit(5).toList()) {
            if (!(item instanceof Map<?, ?> row)) continue;
            String name = HtmlUtils.htmlUnescape(text(row.get("title")).replaceAll("<[^>]*>", "")).strip();
            double latitude, longitude;
            try {
                latitude = Double.parseDouble(text(row.get("mapy"))) / 10_000_000;
                longitude = Double.parseDouble(text(row.get("mapx"))) / 10_000_000;
                PlaceStore.validateCoordinates(latitude, longitude);
            } catch (IllegalArgumentException | ApiException e) { continue; }
            if (name.isEmpty()) continue;
            String address = text(row.get("roadAddress")).strip();
            if (address.isEmpty()) address = text(row.get("address")).strip();
            String identity = name + '\0' + address + '\0' + latitude + '\0' + longitude;
            String id;
            try {
                id = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(identity.getBytes(StandardCharsets.UTF_8)));
            } catch (NoSuchAlgorithmException e) { throw new IllegalStateException("SHA-256 unavailable"); }
            places.add(new SearchPlace(id, name, address, text(row.get("category")), latitude, longitude, safeLink(row.get("link"))));
        }
        return places;
    }
    private static String text(Object value) { return value instanceof String text ? text : ""; }
    private static String safeLink(Object value) {
        try {
            var uri = URI.create(text(value));
            return ("https".equalsIgnoreCase(uri.getScheme()) || "http".equalsIgnoreCase(uri.getScheme()))
                    && uri.getHost() != null && uri.getUserInfo() == null ? uri.toString() : "";
        } catch (IllegalArgumentException e) { return ""; }
    }
}
