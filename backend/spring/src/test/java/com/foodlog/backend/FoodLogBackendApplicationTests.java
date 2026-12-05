package com.foodlog.backend;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

@SpringBootTest(properties = {"spring.datasource.url=jdbc:h2:mem:context-tests;DB_CLOSE_DELAY=-1", "foodlog.catalog-file="})
class FoodLogBackendApplicationTests {

	@Test
	void contextLoads() {
	}

}
