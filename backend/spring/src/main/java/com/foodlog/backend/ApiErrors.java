package com.foodlog.backend;

import java.util.Map;
import org.springframework.dao.DataAccessException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;

@RestControllerAdvice
public class ApiErrors {
    @ExceptionHandler(ApiException.class)
    ResponseEntity<?> api(ApiException e) { return error(e.status(), e.getMessage()); }
    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentNotValidException.class,
            MethodArgumentTypeMismatchException.class, MissingServletRequestParameterException.class})
    ResponseEntity<?> input(Exception e) { return error(400, "입력 형식을 확인해 주세요."); }
    @ExceptionHandler(DataIntegrityViolationException.class)
    ResponseEntity<?> conflict(Exception e) { return error(409, "기록이 변경되었어요. 다시 조회해 주세요."); }
    @ExceptionHandler(DataAccessException.class)
    ResponseEntity<?> database(Exception e) { return error(503, "저장소를 사용할 수 없어요. 잠시 후 다시 시도해 주세요."); }
    @ExceptionHandler(Exception.class)
    ResponseEntity<?> unexpected(Exception e) { return error(500, "요청을 처리하지 못했어요."); }
    private ResponseEntity<?> error(int status, String message) {
        return ResponseEntity.status(status).body(Map.of("error", message));
    }
}
