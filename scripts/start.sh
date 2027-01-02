#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
TOOLS_DIR="$ROOT/.tools"
export GRADLE_USER_HOME=${GRADLE_USER_HOME:-"$TOOLS_DIR/gradle-home"}
mkdir -p "$GRADLE_USER_HOME"

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

java_major() {
    "$1" -version 2>&1 | sed -n 's/.*version "\([0-9][0-9]*\)\..*/\1/p' | head -n 1 || true
}

JAVA25_BIN=
if [[ -n ${JAVA_HOME:-} ]]; then
    JAVA25_BIN="$JAVA_HOME/bin/java"
elif command -v java >/dev/null 2>&1; then
    JAVA25_BIN=$(command -v java)
fi
if [[ -z ${JAVA_HOME:-} ]] && { [[ -z "$JAVA25_BIN" ]] || [[ "$(java_major "$JAVA25_BIN")" != 25 ]]; }; then
    if [[ -x /usr/libexec/java_home ]]; then
        JAVA25_HOME=$(/usr/libexec/java_home -v 25 2>/dev/null || true)
        if [[ -n "$JAVA25_HOME" ]]; then
            JAVA25_BIN="$JAVA25_HOME/bin/java"
        fi
    fi
fi
if [[ -z "$JAVA25_BIN" ]] || [[ "$(java_major "$JAVA25_BIN")" != 25 ]]; then
    fail "Java 25 is required."
fi
JAVA25_HOME=$("$JAVA25_BIN" -XshowSettings:properties -version 2>&1 | sed -n 's/^[[:space:]]*java.home = //p' | head -n 1)
if [[ -z "$JAVA25_HOME" ]]; then
    fail "Java 25 is required."
fi
export JAVA_HOME="$JAVA25_HOME"
export PATH="$JAVA25_HOME/bin:$PATH"

if ! command -v node >/dev/null 2>&1; then
    fail "Node 24 is required."
fi
NODE_MAJOR=$(node --version 2>/dev/null | sed -n 's/^v\([0-9][0-9]*\)\..*/\1/p' | head -n 1 || true)
if [[ "$NODE_MAJOR" != 24 ]]; then
    fail "Node 24 is required."
fi

if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
    fail "Docker is not running."
fi
if ! docker compose version >/dev/null 2>&1; then
    fail "Docker Compose is required."
fi

if (exec 3<>/dev/tcp/127.0.0.1/8080) 2>/dev/null; then
    fail "Port 8080 is already in use."
fi

COMPOSE=(docker compose -f "$ROOT/compose.yaml")
if ! "${COMPOSE[@]}" up -d postgres >/dev/null; then
    fail "The database could not be started."
fi

DEADLINE=$((SECONDS + 60))
while ! "${COMPOSE[@]}" exec -T postgres pg_isready -U phrase_match -d phrase_match >/dev/null 2>&1; do
    if ((SECONDS >= DEADLINE)); then
        fail "The database was not ready within 60 seconds."
    fi
    sleep 1
done

if ! (cd "$ROOT/backend" && ./gradlew --no-daemon clean assemble); then
    fail "The server could not be built."
fi

JAR=
for candidate in "$ROOT"/backend/build/libs/*.jar; do
    if [[ -f "$candidate" ]] && [[ "$candidate" != *-plain.jar ]] && [[ "$candidate" != *-sources.jar ]]; then
        JAR=$candidate
        break
    fi
done
if [[ -z "$JAR" ]]; then
    fail "The server could not be built."
fi

export SPRING_DATASOURCE_URL="jdbc:postgresql://127.0.0.1:5433/phrase_match"
export SPRING_DATASOURCE_USERNAME=phrase_match
printf '%s\n' 'http://127.0.0.1:8080'
exec "$JAVA25_HOME/bin/java" -jar "$JAR"
