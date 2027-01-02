#!/usr/bin/env bash
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
TOOLS_DIR=${PHM_TOOLS_DIR:-"$ROOT/.tools"}
mkdir -p "$TOOLS_DIR"
TEST_TMP=$(mktemp -d "$TOOLS_DIR/start-tests.XXXXXX")
START_PID=
PORT_PID=

cleanup() {
    if [[ -n "$START_PID" ]] && kill -0 "$START_PID" 2>/dev/null; then
        kill -TERM "$START_PID" 2>/dev/null || true
        wait "$START_PID" 2>/dev/null || true
    fi
    if [[ -n "$PORT_PID" ]] && kill -0 "$PORT_PID" 2>/dev/null; then
        kill -TERM "$PORT_PID" 2>/dev/null || true
        wait "$PORT_PID" 2>/dev/null || true
    fi
    rm -rf "$TEST_TMP"
}
trap cleanup EXIT

fail() {
    printf '%s\n' "$*" >&2
    exit 1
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

assert_error_log() {
    local log=$1
    local text=$2
    assert_log "$log" "$text"
    if [[ $(wc -l <"$log") -ne 1 ]] || grep -E 'Exception|stack trace|^[[:space:]]+at ' "$log" >/dev/null 2>&1; then
        printf 'Expected one plain error sentence.\n' >&2
        cat "$log" >&2
        return 1
    fi
}

start_server() {
    local log=$1
    (
        cd "$ROOT"
        scripts/start.sh
    ) >"$log" 2>&1 &
    START_PID=$!
}

stop_server() {
    local pid=$1
    if kill -0 "$pid" 2>/dev/null; then
        kill -INT "$pid" 2>/dev/null || true
    fi
    for _ in {1..20}; do
        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi
        sleep 0.25
    done
    if kill -0 "$pid" 2>/dev/null; then
        kill -TERM "$pid" 2>/dev/null || true
    fi
    wait "$pid" 2>/dev/null || true
    START_PID=
}

wait_for_health() {
    local log=$1
    for _ in {1..120}; do
        if curl -fsS --max-time 2 http://127.0.0.1:8080/api/health >"$TEST_TMP/health.json" 2>/dev/null; then
            return 0
        fi
        if ! kill -0 "$START_PID" 2>/dev/null; then
            cat "$log" >&2
            return 1
        fi
        sleep 1
    done
    cat "$log" >&2
    return 1
}

assert_localhost_only() {
    if ! grep -F 'address: 127.0.0.1' "$ROOT/backend/src/main/resources/application.yaml" >/dev/null 2>&1; then
        fail 'The server address is not loopback-only.'
    fi
    local network_address
    network_address=$(hostname -i 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9]+\.' | grep -v '^127\.' | head -n 1 || true)
    if [[ -n "$network_address" ]] && curl --noproxy '*' -fsS --max-time 2 "http://$network_address:8080/api/health" >/dev/null 2>&1; then
        fail 'The server is reachable on a network address.'
    fi
}

test_start_script_serves_page_on_localhost_only() {
    local log="$TEST_TMP/start.log"
    start_server "$log"
    wait_for_health "$log"
    assert_log "$log" 'http://127.0.0.1:8080'
    assert_log "$TEST_TMP/health.json" '"status":"ok"'
    assert_log "$TEST_TMP/health.json" '"database":"up"'
    curl -fsS --max-time 2 http://127.0.0.1:8080/ >"$TEST_TMP/page.html"
    assert_log "$TEST_TMP/page.html" 'Phrase Match'
    assert_localhost_only

    local version
    version=$(docker compose -f "$ROOT/compose.yaml" exec -T postgres \
        psql -U phrase_match -d phrase_match -tAc "SELECT version FROM flyway_schema_history WHERE version = '1';")
    if [[ "$version" != 1 ]]; then
        fail 'The Flyway migration did not run.'
    fi
    stop_server "$START_PID"

    log="$TEST_TMP/restart.log"
    start_server "$log"
    wait_for_health "$log"
    stop_server "$START_PID"
}

test_start_script_explains_missing_requirements() {
    local fake_bin="$TEST_TMP/docker-down-bin"
    mkdir -p "$fake_bin"
    cat >"$fake_bin/docker" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$fake_bin/docker"
    local log="$TEST_TMP/docker-down.log"
    if (cd "$ROOT" && PATH="$fake_bin:$PATH" JAVA_HOME= scripts/start.sh) >"$log" 2>&1; then
        fail 'The start script succeeded with Docker down.'
    fi
    assert_error_log "$log" 'Docker is not running.'

    local fake_java="$TEST_TMP/missing-java"
    mkdir -p "$fake_java/bin"
    cat >"$fake_java/bin/java" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$fake_java/bin/java"
    log="$TEST_TMP/missing-java.log"
    if (cd "$ROOT" && PATH="$fake_java/bin:$PATH" JAVA_HOME="$fake_java" scripts/start.sh) >"$log" 2>&1; then
        fail 'The start script succeeded without Java 25.'
    fi
    assert_error_log "$log" 'Java 25 is required.'

    fake_bin="$TEST_TMP/missing-node-bin"
    mkdir -p "$fake_bin"
    cat >"$fake_bin/node" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "$fake_bin/node"
    log="$TEST_TMP/missing-node.log"
    if (cd "$ROOT" && PATH="$fake_bin:$PATH" JAVA_HOME= scripts/start.sh) >"$log" 2>&1; then
        fail 'The start script succeeded without Node 24.'
    fi
    assert_error_log "$log" 'Node 24 is required.'

    node -e 'require("node:net").createServer().listen(8080, "127.0.0.1")' &
    PORT_PID=$!
    sleep 1
    if ! kill -0 "$PORT_PID" 2>/dev/null; then
        fail 'Could not occupy port 8080 for the test.'
    fi
    log="$TEST_TMP/port-in-use.log"
    if (cd "$ROOT" && JAVA_HOME= scripts/start.sh) >"$log" 2>&1; then
        fail 'The start script succeeded with port 8080 occupied.'
    fi
    assert_error_log "$log" 'Port 8080 is already in use.'
    if ! kill -0 "$PORT_PID" 2>/dev/null; then
        fail 'The process on port 8080 was stopped.'
    fi
    kill -TERM "$PORT_PID"
    wait "$PORT_PID" 2>/dev/null || true
    PORT_PID=

    fake_bin="$TEST_TMP/database-not-ready-bin"
    mkdir -p "$fake_bin"
    cat >"$fake_bin/docker" <<'EOF'
#!/usr/bin/env bash
case " $* " in
    *" info "*|*" compose version "*|*" up -d postgres "*) exit 0 ;;
    *) exit 1 ;;
esac
EOF
    chmod +x "$fake_bin/docker"
    log="$TEST_TMP/database-not-ready.log"
    if (cd "$ROOT" && PATH="$fake_bin:$PATH" JAVA_HOME= scripts/start.sh) >"$log" 2>&1; then
        fail 'The start script succeeded with an unready database.'
    fi
    assert_error_log "$log" 'The database was not ready within 60 seconds.'
}

test_start_script_serves_page_on_localhost_only
printf '%s\n' 'ok - test_start_script_serves_page_on_localhost_only'
test_start_script_explains_missing_requirements
printf '%s\n' 'ok - test_start_script_explains_missing_requirements'
