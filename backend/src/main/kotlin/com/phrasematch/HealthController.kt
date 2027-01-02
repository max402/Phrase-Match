package com.phrasematch

import org.springframework.http.HttpStatus
import org.springframework.http.ResponseEntity
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController
import java.sql.SQLException
import javax.sql.DataSource

@RestController
class HealthController(
    private val dataSource: DataSource,
) {
    @GetMapping("/api/health")
    fun health(): ResponseEntity<Map<String, String>> =
        try {
            dataSource.connection.use { connection ->
                connection.createStatement().use { statement -> statement.execute("SELECT 1") }
            }
            ResponseEntity.ok(mapOf("status" to "ok", "database" to "up"))
        } catch (_: SQLException) {
            ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE).body(
                mapOf(
                    "code" to "database_unavailable",
                    "message" to "The database is not running.",
                ),
            )
        }
}
