#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
TOOLS_DIR=${PHM_TOOLS_DIR:-"$ROOT/.tools"}
mkdir -p "$TOOLS_DIR"
TEST_TMP=$(mktemp -d "$TOOLS_DIR/check-tests.XXXXXX")
trap 'rm -rf "$TEST_TMP"' EXIT

make_fixture() {
    local destination=$1
    mkdir -p "$destination/backend"
    cp "$ROOT/backend/gradlew" "$ROOT/backend/gradlew.bat" "$destination/backend/"
    cp -R "$ROOT/backend/gradle" "$ROOT/backend/src" "$ROOT/backend/config" "$destination/backend/"
    cp "$ROOT/backend/settings.gradle.kts" "$ROOT/backend/build.gradle.kts" "$destination/backend/"
    cp "$ROOT/.editorconfig" "$ROOT/.swiftlint.yml" "$destination/"
    cp -R "$ROOT/contract" "$destination/"
    mkdir -p "$destination/web"
    cp "$ROOT/web/package.json" "$ROOT/web/package-lock.json" "$ROOT/web/tsconfig.json" \
        "$ROOT/web/vite.config.ts" "$ROOT/web/vitest.config.ts" "$ROOT/web/playwright.config.ts" \
        "$ROOT/web/index.html" "$destination/web/"
    cp -R "$ROOT/web/src" "$ROOT/web/tests" "$destination/web/"
}

run_check() {
    local fixture=$1
    local log=$2
    shift 2
    env PHM_CHECK_ROOT="$fixture" PHM_CHECK_CHILD=1 PHM_TOOLS_DIR="$TOOLS_DIR" \
        "$@" "$ROOT/scripts/check.sh" >"$log" 2>&1
}

assert_log() {
    local log=$1
    local text=$2
    if ! grep -F -- "$text" "$log" >/dev/null 2>&1; then
        printf 'Expected log to contain: %s\n' "$text" >&2
        cat "$log" >&2
        return 1
    fi
}

expect_check_failure() {
    local fixture=$1
    local log=$2
    shift 2
    if run_check "$fixture" "$log" "$@"; then
        printf 'Expected check to fail in %s\n' "$fixture" >&2
        return 1
    fi
}

test_check_fails_on_findings_and_names_file() {
    local fixture="$TEST_TMP/unused-import"
    local log="$TEST_TMP/unused-import.log"
    make_fixture "$fixture"
    cat >"$fixture/backend/src/main/kotlin/com/phrasematch/UnusedImportProbe.kt" <<'EOF'
package com.phrasematch

import java.util.UUID

class UnusedImportProbe
EOF
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "UnusedImportProbe.kt"

    fixture="$TEST_TMP/detekt-finding"
    log="$TEST_TMP/detekt-finding.log"
    make_fixture "$fixture"
    cat >"$fixture/backend/src/main/kotlin/com/phrasematch/DetektProbe.kt" <<'EOF'
package com.phrasematch

class DetektProbe {
    fun answer(): Int = 42
}
EOF
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "DetektProbe.kt"

    fixture="$TEST_TMP/failing-test"
    log="$TEST_TMP/failing-test.log"
    make_fixture "$fixture"
    cat >"$fixture/backend/src/test/kotlin/com/phrasematch/FailingProbeTest.kt" <<'EOF'
package com.phrasematch

import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test

class FailingProbeTest {
    @Test
    fun fails() {
        assertEquals(1, 2)
    }
}
EOF
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "Backend build or tests failed."

    fixture="$TEST_TMP/typescript-error"
    log="$TEST_TMP/typescript-error.log"
    make_fixture "$fixture"
    cat >"$fixture/web/src/TypeErrorProbe.ts" <<'EOF'
export const value: string = 1;
EOF
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "TypeErrorProbe.ts"
}

test_swiftlint_passes_without_swift_and_fails_on_finding() {
    local fixture="$TEST_TMP/swiftlint"
    local log="$TEST_TMP/swiftlint.log"
    make_fixture "$fixture"
    run_check "$fixture" "$log"
    assert_log "$log" "SwiftLint has no Swift files to check."

    cat >"$fixture/Probe.swift" <<'EOF'
let x = y as! Int
EOF
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "Probe.swift"
}

test_missing_linter_is_an_error() {
    local fixture="$TEST_TMP/missing-ktlint"
    local log="$TEST_TMP/missing-ktlint.log"
    local empty_tools="$TEST_TMP/empty-ktlint-tools"
    make_fixture "$fixture"
    mkdir -p "$empty_tools"
    expect_check_failure "$fixture" "$log" \
        PHM_TOOLS_DIR="$empty_tools" PHM_KTLINT_URL="file:///missing-ktlint"
    assert_log "$log" "ktlint"

    local bad_download="$TEST_TMP/bad-ktlint"
    printf 'not a ktlint binary\n' >"$bad_download"
    expect_check_failure "$fixture" "$log" \
        PHM_TOOLS_DIR="$empty_tools" PHM_KTLINT_URL="file://$bad_download"
    assert_log "$log" "ktlint checksum verification failed."

    fixture="$TEST_TMP/missing-swiftlint"
    log="$TEST_TMP/missing-swiftlint.log"
    local swift_tools="$TEST_TMP/missing-swiftlint-tools"
    make_fixture "$fixture"
    mkdir -p "$swift_tools"
    cp "$TOOLS_DIR/ktlint-2.0.0" "$swift_tools/ktlint-2.0.0"
    expect_check_failure "$fixture" "$log" \
        PHM_TOOLS_DIR="$swift_tools" PHM_SWIFTLINT_URL="file:///missing-swiftlint"
    assert_log "$log" "SwiftLint"

    fixture="$TEST_TMP/missing-detekt"
    log="$TEST_TMP/missing-detekt.log"
    make_fixture "$fixture"
    sed 's/id("dev.detekt") version "2.0.0-alpha.7"/id("dev.detekt") version "0.0.0"/' \
        "$fixture/backend/build.gradle.kts" >"$fixture/backend/build.gradle.kts.tmp"
    mv "$fixture/backend/build.gradle.kts.tmp" "$fixture/backend/build.gradle.kts"
    expect_check_failure "$fixture" "$log"
    assert_log "$log" "detekt"
}

test_check_fails_on_findings_and_names_file
printf '%s\n' 'ok - test_check_fails_on_findings_and_names_file'
test_swiftlint_passes_without_swift_and_fails_on_finding
printf '%s\n' 'ok - test_swiftlint_passes_without_swift_and_fails_on_finding'
test_missing_linter_is_an_error
printf '%s\n' 'ok - test_missing_linter_is_an_error'
