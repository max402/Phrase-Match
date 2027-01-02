package com.phrasematch.lookup

import java.text.Normalizer
import java.util.Locale

object PhraseNormalizer {
    private val whitespace = Regex("[\\s\\p{Z}]+")
    private val finalPunctuation = setOf('.', '!', '?', '…', ',', ';', ':')

    fun normalize(phrase: String): String {
        var result =
            Normalizer
                .normalize(phrase, Normalizer.Form.NFC)
                .trim { it.isWhitespace() }
                .replace(whitespace, " ")
                .lowercase(Locale.ROOT)
        while (result.isNotEmpty() && result.last() in finalPunctuation) {
            result = result.dropLast(1).trimEnd { it.isWhitespace() }
        }
        return Normalizer.normalize(result, Normalizer.Form.NFC)
    }
}
