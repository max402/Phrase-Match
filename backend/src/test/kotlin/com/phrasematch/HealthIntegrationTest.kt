package com.phrasematch

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.beans.factory.annotation.Value
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.test.context.DynamicPropertyRegistry
import org.springframework.test.context.DynamicPropertySource
import org.testcontainers.containers.PostgreSQLContainer
import org.testcontainers.junit.jupiter.Container
import org.testcontainers.junit.jupiter.Testcontainers
import org.yaml.snakeyaml.Yaml
import tools.jackson.core.type.TypeReference
import tools.jackson.databind.ObjectMapper
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.nio.file.Files
import java.nio.file.Path
import java.util.UUID

@Testcontainers
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class HealthIntegrationTest
    @Autowired
    constructor(
        private val jdbcTemplate: JdbcTemplate,
        @Value("\${local.server.port}") private val port: Int,
    ) {
        private val objectMapper = ObjectMapper()
        private val httpClient = HttpClient.newHttpClient()

        @Test
        fun `test_health_responses_match_contract`() {
            val contract = loadContract()
            val responses = child(child(child(child(contract, "paths"), "/api/health"), "get"), "responses")
            val okSchema = responseSchema(responses, "200")
            val errorSchema = responseSchema(responses, "503")
            val schemas = child(child(contract, "components"), "schemas")
            val healthDefinition = child(schemas, "Health")
            val errorDefinition = child(schemas, "Error")

            assertEquals("#/components/schemas/Health", okSchema["\$ref"])
            assertEquals("#/components/schemas/Error", errorSchema["\$ref"])
            assertEquals(listOf("status", "database"), healthDefinition["required"])
            assertEquals(listOf("code", "message"), errorDefinition["required"])
            assertEquals(listOf("en", "de", "ru"), child(schemas, "LanguageCode")["enum"])

            val expectedOk = stringMap(responseExample(responses, "200"))
            val expectedError = stringMap(responseExample(responses, "503"))
            val okResponse = getHealth()
            assertEquals(200, okResponse.statusCode())
            assertEquals(expectedOk, readBody(okResponse))

            val versions =
                jdbcTemplate.queryForList(
                    "SELECT version FROM flyway_schema_history WHERE version = '1'",
                    String::class.java,
                )
            assertEquals(listOf("1"), versions)
            val codes = jdbcTemplate.queryForList("SELECT code FROM language_code ORDER BY code", String::class.java)
            assertEquals(listOf("de", "en", "ru"), codes)
            val lookupVersions =
                jdbcTemplate.queryForList(
                    "SELECT version FROM flyway_schema_history WHERE version IN ('2', '3') ORDER BY version",
                    String::class.java,
                )
            assertEquals(listOf("2", "3"), lookupVersions)
            val lookupTables =
                jdbcTemplate.queryForList(
                    "SELECT table_name FROM information_schema.tables " +
                        "WHERE table_schema = 'public' AND table_name IN ('phrase', 'lookup', 'run') " +
                        "ORDER BY table_name",
                    String::class.java,
                )
            assertEquals(listOf("lookup", "phrase", "run"), lookupTables)
            assertQueuedLookupCanBeStoredWithoutLanguage()

            postgres.stop()
            val unavailableResponse = getHealth()
            assertEquals(503, unavailableResponse.statusCode())
            assertEquals(expectedError, readBody(unavailableResponse))
        }

        companion object {
            @Container
            @JvmStatic
            val postgres =
                PostgreSQLContainer<Nothing>("postgres:18.7").apply {
                    withDatabaseName("phrase_match")
                    withUsername("phrase_match")
                }

            @DynamicPropertySource
            @JvmStatic
            fun dataSourceProperties(registry: DynamicPropertyRegistry) {
                registry.add("spring.datasource.url", postgres::getJdbcUrl)
                registry.add("spring.datasource.username", postgres::getUsername)
                registry.add("spring.datasource.password", postgres::getPassword)
            }
        }

        private fun assertQueuedLookupCanBeStoredWithoutLanguage() {
            val phraseId =
                jdbcTemplate.queryForObject(
                    "INSERT INTO phrase (normalized_text, phrase_text, original_language) " +
                        "VALUES ('queued without language', 'queued without language', NULL) " +
                        "RETURNING id",
                    UUID::class.java,
                ) ?: error("Missing phrase id.")
            jdbcTemplate.update(
                "INSERT INTO lookup (phrase_id, base_language, state) VALUES (?, 'en', 'queued')",
                phraseId,
            )
            val phrase =
                jdbcTemplate.queryForMap("SELECT original_language FROM phrase WHERE id = ?", phraseId)
            assertNull(phrase["original_language"])
            val lookup =
                jdbcTemplate.queryForMap("SELECT state FROM lookup WHERE phrase_id = ?", phraseId)
            assertEquals("queued", lookup["state"])
        }

        private fun responseSchema(
            responses: Map<*, *>,
            code: String,
        ): Map<*, *> {
            val response = child(responses, code)
            return child(child(child(response, "content"), "application/json"), "schema")
        }

        private fun responseExample(
            responses: Map<*, *>,
            code: String,
        ): Any? {
            val response = child(responses, code)
            return child(child(response, "content"), "application/json")["example"]
        }

        private fun stringMap(value: Any?): Map<String, String> {
            val map = value as? Map<*, *> ?: error("Missing contract example.")
            return map.entries.associate { (key, item) ->
                val name = key as? String ?: error("Invalid contract example key.")
                val text = item as? String ?: error("Invalid contract example value.")
                name to text
            }
        }

        private fun getHealth(): HttpResponse<String> {
            val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:$port/api/health")).GET().build()
            return httpClient.send(request, HttpResponse.BodyHandlers.ofString())
        }

        private fun readBody(response: HttpResponse<String>): Map<String, String> =
            objectMapper.readValue(response.body(), object : TypeReference<Map<String, String>>() {})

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
