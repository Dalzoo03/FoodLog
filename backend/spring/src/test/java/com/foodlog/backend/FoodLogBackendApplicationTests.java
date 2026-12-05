package com.foodlog.backend;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

@SpringBootTest(properties = {"spring.datasource.url=jdbc:postgresql://127.0.0.1:5432/foodlog_test", "foodlog.catalog-file="})
class FoodLogBackendApplicationTests {

	@Test
	void contextLoads() {
	}

}
