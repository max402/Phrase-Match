package com.phrasematch.card

data class ValidationIssue(
    val path: String,
    val code: String,
)

object CardValidator {
    private const val FORMAT_VERSION = 1
    private const val MAX_BLOCK_CHARACTERS = 1_000
    private const val MAX_COUNTERPARTS = 3
    private const val MAX_COUNTERPARTS_WITH_MULTIPLE_MEANINGS = 5
    private val languageOrder = listOf(CardLanguage.EN, CardLanguage.DE, CardLanguage.RU)

    fun validate(
        card: Card,
        baseLanguage: CardLanguage? = null,
    ): Boolean = issues(card, baseLanguage).isEmpty()

    fun issues(
        card: Card,
        baseLanguage: CardLanguage? = null,
    ): List<ValidationIssue> {
        val result = mutableListOf<ValidationIssue>()
        validateCard(card, result)
        validateBlocks(card, result)
        validateMeanings(card, baseLanguage ?: card.original.language, result)
        return result
    }

    private fun validateCard(
        card: Card,
        result: MutableList<ValidationIssue>,
    ) {
        if (card.formatVersion != FORMAT_VERSION) {
            result += ValidationIssue("formatVersion", "format_version")
        }
        if (card.original.meanings.isEmpty()) {
            result += ValidationIssue("original.meanings", "meanings_required")
        }
    }

    private fun validateBlocks(
        card: Card,
        result: MutableList<ValidationIssue>,
    ) {
        val expectedBlocks = languageOrder.filter { it != card.original.language }
        if (card.blocks.map { it.language } != expectedBlocks) {
            result += ValidationIssue("blocks", "language_blocks")
        }
        val maximumCounterparts =
            if (card.original.meanings.size > 1) {
                MAX_COUNTERPARTS_WITH_MULTIPLE_MEANINGS
            } else {
                MAX_COUNTERPARTS
            }
        card.blocks.forEachIndexed { blockIndex, block ->
            validateBlock(block, "blocks[$blockIndex]", maximumCounterparts, result)
        }
    }

    private fun validateBlock(
        block: Block,
        blockPath: String,
        maximumCounterparts: Int,
        result: MutableList<ValidationIssue>,
    ) {
        if (block.language == CardLanguage.LA) {
            result += ValidationIssue("$blockPath.language", "block_language")
        }
        if (blockTextLength(block) > MAX_BLOCK_CHARACTERS) {
            result += ValidationIssue(blockPath, "block_too_long")
        }
        if (block.counterparts.size > maximumCounterparts) {
            result += ValidationIssue("$blockPath.counterparts", "too_many_counterparts")
        }
        val paraphraseCount = block.counterparts.count { it.paraphrase }
        if (paraphraseCount > 0 && (block.counterparts.size != 1 || paraphraseCount != 1)) {
            result += ValidationIssue("$blockPath.counterparts", "paraphrase_alone")
        }
        block.counterparts.forEachIndexed { counterpartIndex, counterpart ->
            validateCounterpart(counterpart, block.language, "$blockPath.counterparts[$counterpartIndex]", result)
        }
    }

    private fun validateCounterpart(
        counterpart: Counterpart,
        blockLanguage: CardLanguage,
        counterpartPath: String,
        result: MutableList<ValidationIssue>,
    ) {
        val counterpartLanguage = counterpart.language ?: blockLanguage
        if (counterpartLanguage == CardLanguage.LA) {
            result += ValidationIssue("$counterpartPath.language", "counterpart_language")
        }
        if (counterpart.language != null && counterpart.language != blockLanguage) {
            result += ValidationIssue("$counterpartPath.language", "counterpart_language")
        }
        if (counterpartLanguage == CardLanguage.RU && !containsCyrillic(counterpart.phrase)) {
            result += ValidationIssue("$counterpartPath.phrase", "cyrillic_required")
        }
    }

    private fun validateMeanings(
        card: Card,
        baseLanguage: CardLanguage,
        result: MutableList<ValidationIssue>,
    ) {
        if (baseLanguage != CardLanguage.RU) {
            return
        }
        card.original.meanings.forEachIndexed { meaningIndex, meaning ->
            if (!containsCyrillic(meaning)) {
                result += ValidationIssue("original.meanings[$meaningIndex]", "cyrillic_required")
            }
        }
    }

    private fun blockTextLength(block: Block): Int =
        block.literalTranslation.length +
            block.culturalNote.length +
            block.counterparts.sumOf { counterpart ->
                counterpart.phrase.length + counterpart.literalMeaning.length + counterpart.nuance.length
            }

    private fun containsCyrillic(text: String): Boolean =
        text.any { character ->
            Character.UnicodeScript.of(character.code) == Character.UnicodeScript.CYRILLIC
        }
}
