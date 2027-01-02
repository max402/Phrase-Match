package com.phrasematch

import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Test
import org.springframework.boot.test.context.SpringBootTest

@SpringBootTest(properties = ["spring.flyway.enabled=false"])
class PhraseMatchApplicationTest {
    @Test
    fun contextLoads() {
        assertNotNull(PhraseMatchApplication::class.java)
    }
}
