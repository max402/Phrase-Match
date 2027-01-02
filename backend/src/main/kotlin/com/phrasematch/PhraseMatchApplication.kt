package com.phrasematch

import org.springframework.boot.SpringApplication
import org.springframework.boot.autoconfigure.SpringBootApplication

@SpringBootApplication
class PhraseMatchApplication

fun main(args: Array<String>) {
    SpringApplication.run(arrayOf(PhraseMatchApplication::class.java), args)
}
