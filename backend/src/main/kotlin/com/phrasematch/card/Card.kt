package com.phrasematch.card

enum class CardLanguage(
    val code: String,
) {
    EN("en"),
    DE("de"),
    RU("ru"),
    LA("la"),
}

enum class PhraseType(
    val code: String,
) {
    IDIOM("idiom"),
    PROVERB("proverb"),
    SAYING("saying"),
    SLANG("slang"),
    MEME("meme"),
    QUOTATION("quotation"),
}

data class Original(
    val phrase: String,
    val language: CardLanguage,
    val type: PhraseType,
    val tone: String,
    val rude: Boolean,
    val variants: List<String>,
    val meanings: List<String>,
    val origin: String,
    val culturalCode: String,
    val latinOriginal: String?,
)

data class Counterpart(
    val phrase: String,
    val literalMeaning: String,
    val nuance: String,
    val rude: Boolean,
    val paraphrase: Boolean,
    val language: CardLanguage? = null,
)

data class Block(
    val language: CardLanguage,
    val literalTranslation: String,
    val counterparts: List<Counterpart>,
    val culturalNote: String,
)

data class ComparisonRow(
    val language: CardLanguage,
    val phrase: String,
    val image: String,
)

data class Card(
    val formatVersion: Int = 1,
    val original: Original,
    val blocks: List<Block>,
    val meaningNodes: List<String>,
    val tags: List<String>,
    val comparison: List<ComparisonRow>,
)
