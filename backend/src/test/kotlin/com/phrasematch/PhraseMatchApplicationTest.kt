package com.phrasematch

import org.junit.jupiter.api.Assertions.assertNotNull
import org.junit.jupiter.api.Test
import org.springframework.boot.test.context.SpringBootTest

@SpringBootTest
class PhraseMatchApplicationTest {
    @Test
    fun contextLoads() {
        assertNotNull(PhraseMatchApplication::class.java)
    }
}
