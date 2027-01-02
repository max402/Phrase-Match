import org.gradle.api.tasks.AbstractCopyTask

plugins {
    id("org.springframework.boot") version "4.1.4"
    id("io.spring.dependency-management") version "1.1.7"
    kotlin("jvm") version "2.4.21"
    kotlin("plugin.spring") version "2.4.21"
    id("dev.detekt") version "2.0.0-alpha.7"
}

group = "com.phrasematch"
version = "0.0.1-SNAPSHOT"

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(25)
    }
}

repositories {
    mavenCentral()
}

// Detekt 2.0.0-alpha.7 requires its own Kotlin 2.4.10 runtime.
configurations.named("detekt") {
    resolutionStrategy.eachDependency {
        if (requested.group == "org.jetbrains.kotlin") {
            useVersion("2.4.10")
        }
    }
}

dependencies {
    implementation("org.springframework.boot:spring-boot-starter-web")
    implementation("org.springframework.boot:spring-boot-starter-jdbc")
    implementation("org.springframework.boot:spring-boot-starter-flyway")
    runtimeOnly("org.flywaydb:flyway-database-postgresql")
    runtimeOnly("org.postgresql:postgresql")
    testImplementation("org.springframework.boot:spring-boot-starter-test")
    testImplementation("org.testcontainers:testcontainers:2.0.5")
    testImplementation("org.testcontainers:testcontainers-postgresql:2.0.5")
    testImplementation("org.testcontainers:testcontainers-junit-jupiter:2.0.5")
    testImplementation("org.yaml:snakeyaml")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.withType<Test> {
    useJUnitPlatform()
}

detekt {
    toolVersion = "2.0.0-alpha.7"
    config.setFrom("config/detekt.yml")
    buildUponDefaultConfig = true
    ignoreFailures = false
}

val webDirectory = file("../web")
val webDistDirectory = webDirectory.resolve("dist")

val installWebDependencies =
    tasks.register<Exec>("installWebDependencies") {
        workingDir = webDirectory
        commandLine("npm", "ci")
    }

val buildWeb =
    tasks.register<Exec>("buildWeb") {
        workingDir = webDirectory
        commandLine("npm", "run", "build")
        dependsOn(installWebDependencies)
    }

tasks.named<AbstractCopyTask>("processResources") {
    dependsOn(buildWeb)
    from(webDistDirectory) {
        into("static")
    }
}
