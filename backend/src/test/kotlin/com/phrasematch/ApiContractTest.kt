package com.phrasematch

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.yaml.snakeyaml.Yaml
import java.nio.file.Files
import java.nio.file.Path

class ApiContractTest {
    @Test
    fun `test_lookup_routes_and_typed_errors_match_contract`() {
        val contract = loadContract()
        val paths = child(contract, "paths")
        assertEquals(
            setOf("/api/health", "/api/lookups", "/api/lookups/{id}", "/api/usage"),
            paths.keys,
        )
        val post = child(child(paths, "/api/lookups"), "post")
        assertEquals(setOf("200", "202", "400"), child(post, "responses").keys)
        val content = child(child(post, "requestBody"), "content")
        assertEquals(setOf("application/json"), content.keys)

        val schemas = child(child(contract, "components"), "schemas")
        assertEquals(
            listOf("queued", "writing", "checking", "done", "refused", "failed"),
            child(schemas, "LookupState")["enum"],
        )
        assertEquals(
            listOf("phrase_empty", "phrase_too_long", "base_language_invalid"),
            child(schemas, "LookupError").let { child(child(it, "properties"), "code") }["enum"],
        )
        val card = child(schemas, "Card")
        assertEquals(
            listOf("formatVersion", "original", "blocks", "meaningNodes", "tags", "comparison"),
            card["required"],
        )
        assertEquals(
            listOf(1),
            child(child(card, "properties"), "formatVersion")["enum"],
        )
        val requestProperties = child(child(schemas, "LookupRequest"), "properties")
        assertEquals(300, child(requestProperties, "phrase")["maxLength"])
    }

    private fun loadContract(): Map<*, *> {
        val path = Path.of("..", "contract", "openapi.yaml").toAbsolutePath().normalize()
        return Files.newInputStream(path).use { input ->
            Yaml().load<Map<*, *>>(input) ?: error("Missing API contract.")
        }
    }

    private fun child(
        map: Map<*, *>,
        key: String,
    ): Map<*, *> = map[key] as? Map<*, *> ?: error("Missing contract section: $key")
}
