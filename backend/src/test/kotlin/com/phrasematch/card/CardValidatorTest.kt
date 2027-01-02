package com.phrasematch.card

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test

class CardValidatorTest {
    @Test
    fun `test_card_has_the_right_language_blocks`() {
        val latin = makeCard(CardLanguage.LA)
        assertTrue(CardValidator.validate(latin))

        val latinBlock = latin.blocks.toMutableList()
        latinBlock[0] = latinBlock[0].copy(language = CardLanguage.LA)
        assertFalse(CardValidator.validate(latin.copy(blocks = latinBlock)))

        val latinCounterpart =
            latin.blocks.mapIndexed { index, block ->
                if (index == 0) {
                    block.copy(counterparts = listOf(block.counterparts.single().copy(language = CardLanguage.LA)))
                } else {
                    block
                }
            }
        assertFalse(CardValidator.validate(latin.copy(blocks = latinCounterpart)))
        assertFalse(CardValidator.validate(latin.copy(blocks = latin.blocks.take(2))))

        val english = makeCard(CardLanguage.EN)
        assertTrue(CardValidator.validate(english))
        assertEquals(listOf(CardLanguage.DE, CardLanguage.RU), english.blocks.map { it.language })
        val withEnglishBlock = english.blocks + block(CardLanguage.EN, listOf(counterpart(CardLanguage.EN)))
        assertFalse(CardValidator.validate(english.copy(blocks = withEnglishBlock)))
    }

    @Test
    fun `test_card_limits_are_checked`() {
        checkBlockLength()
        checkCounterpartLimits()
        checkLanguageTextAndRudeRules()
    }

    private fun checkBlockLength() {
        val original = makeCard()
        val atLimitBlock =
            original.blocks.first().copy(
                literalTranslation = "",
                counterparts = emptyList(),
                culturalNote = "x".repeat(1_000),
            )
        val atLimit = original.copy(blocks = listOf(atLimitBlock) + original.blocks.drop(1))
        assertTrue(CardValidator.validate(atLimit))

        val tooLongBlock = atLimitBlock.copy(culturalNote = "x".repeat(1_001))
        val tooLong = original.copy(blocks = listOf(tooLongBlock) + original.blocks.drop(1))
        assertFalse(CardValidator.validate(tooLong))
        assertEquals(1_001, tooLongBlock.culturalNote.length)
    }

    private fun checkCounterpartLimits() {
        val english = makeCard(CardLanguage.EN)
        val fourCounterparts = List(4) { index -> counterpart(CardLanguage.DE, "counterpart $index") }
        val fourCard =
            english.copy(
                blocks = listOf(english.blocks[0].copy(counterparts = fourCounterparts), english.blocks[1]),
            )
        assertFalse(CardValidator.validate(fourCard))

        val twoMeanings =
            english.copy(
                original = english.original.copy(meanings = listOf("first meaning", "second meaning")),
            )
        assertTrue(CardValidator.validate(twoMeanings.copy(blocks = fourCard.blocks)))
        val sixCounterparts = List(6) { index -> counterpart(CardLanguage.DE, "counterpart $index") }
        val sixCard =
            twoMeanings.copy(
                blocks = listOf(twoMeanings.blocks[0].copy(counterparts = sixCounterparts), twoMeanings.blocks[1]),
            )
        assertFalse(CardValidator.validate(sixCard))

        val paraphrase = counterpart(CardLanguage.DE, paraphrase = true)
        val mixedParaphrase =
            english.copy(
                blocks =
                    listOf(
                        english.blocks[0].copy(counterparts = listOf(paraphrase, counterpart(CardLanguage.DE))),
                        english.blocks[1],
                    ),
            )
        assertFalse(CardValidator.validate(mixedParaphrase))
        val onlyParaphrase =
            english.copy(
                blocks = listOf(english.blocks[0].copy(counterparts = listOf(paraphrase)), english.blocks[1]),
            )
        assertTrue(CardValidator.validate(onlyParaphrase))
    }

    private fun checkLanguageTextAndRudeRules() {
        val english = makeCard(CardLanguage.EN)
        val russianWithoutCyrillic =
            english.copy(
                blocks =
                    listOf(
                        english.blocks[0],
                        english.blocks[1].copy(counterparts = listOf(counterpart(CardLanguage.RU, "not russian"))),
                    ),
            )
        assertFalse(CardValidator.validate(russianWithoutCyrillic))
        val russianWithCyrillic =
            english.copy(
                blocks =
                    listOf(
                        english.blocks[0],
                        english.blocks[1].copy(counterparts = listOf(counterpart(CardLanguage.RU, "фраза"))),
                    ),
            )
        assertTrue(CardValidator.validate(russianWithCyrillic))

        val russianBase = english.copy(original = english.original.copy(meanings = listOf("meaning")))
        assertFalse(CardValidator.validate(russianBase, CardLanguage.RU))
        val russianMeaning = english.copy(original = english.original.copy(meanings = listOf("смысл")))
        assertTrue(CardValidator.validate(russianMeaning, CardLanguage.RU))

        val rudeCounterpart = counterpart(CardLanguage.DE, rude = true)
        val rudeCard =
            english.copy(
                blocks =
                    listOf(
                        english.blocks[0].copy(counterparts = listOf(rudeCounterpart)),
                        english.blocks[1],
                    ),
            )
        assertTrue(CardValidator.validate(rudeCard))
        assertTrue(
            rudeCard.blocks[0]
                .counterparts
                .single()
                .rude,
        )
    }

    private fun makeCard(
        language: CardLanguage = CardLanguage.RU,
        meanings: List<String>? = null,
        blocks: List<Block>? = null,
    ): Card {
        val actualMeanings =
            meanings ?: if (language == CardLanguage.RU) {
                listOf("смысл")
            } else {
                listOf("meaning")
            }
        val blockLanguages = listOf(CardLanguage.EN, CardLanguage.DE, CardLanguage.RU).filter { it != language }
        val actualBlocks = blocks ?: blockLanguages.map { block(it, listOf(counterpart(it))) }
        val phrase =
            when (language) {
                CardLanguage.RU -> "писать против ветра"
                CardLanguage.LA -> "carpe diem"
                else -> "phrase"
            }
        return Card(
            original =
                Original(
                    phrase = phrase,
                    language = language,
                    type = PhraseType.IDIOM,
                    tone = "neutral",
                    rude = false,
                    variants = emptyList(),
                    meanings = actualMeanings,
                    origin = "unknown",
                    culturalCode = "unknown",
                    latinOriginal = null,
                ),
            blocks = actualBlocks,
            meaningNodes = listOf("node"),
            tags = listOf("tag"),
            comparison = (listOf(language) + blockLanguages).map { ComparisonRow(it, defaultPhrase(it), "image") },
        )
    }

    private fun block(
        language: CardLanguage,
        counterparts: List<Counterpart>,
    ): Block = Block(language, "literal", counterparts, "note")

    private fun counterpart(
        language: CardLanguage,
        phrase: String = defaultPhrase(language),
        paraphrase: Boolean = false,
        rude: Boolean = false,
    ): Counterpart =
        Counterpart(
            phrase = phrase,
            literalMeaning = "literal meaning",
            nuance = "nuance",
            rude = rude,
            paraphrase = paraphrase,
            language = language,
        )

    private fun defaultPhrase(language: CardLanguage): String = if (language == CardLanguage.RU) "фраза" else "phrase"
}
