package com.phrasematch.lookup

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class PhraseNormalizerTest {
    @Test
    fun `test_normalization_matches_phrase_identity`() {
        assertEquals("писать против ветра", PhraseNormalizer.normalize("  Писать  против ветра. "))
        assertEquals("carpe diem", PhraseNormalizer.normalize("  CARPE   DIEM… "))
        assertEquals("phrase", PhraseNormalizer.normalize("phrase.,;:!…"))
        assertEquals("one two", PhraseNormalizer.normalize(" One\t \n two!! "))
        assertEquals("", PhraseNormalizer.normalize(" ?! "))
    }

    @Test
    fun `test_normalization_uses_nfc_and_is_idempotent`() {
        val normalized = PhraseNormalizer.normalize("Е\u0308")
        assertEquals("ё", normalized)
        assertEquals(normalized, PhraseNormalizer.normalize(normalized))
    }
}
