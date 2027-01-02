#!/usr/bin/env bash
set -euo pipefail

ROOT=${PHM_CHECK_ROOT:-$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)}
TOOLS_DIR=${PHM_TOOLS_DIR:-"$ROOT/.tools"}
export GRADLE_USER_HOME=${GRADLE_USER_HOME:-"$TOOLS_DIR/gradle-home"}
# Rancher Desktop's host socket path cannot be bind-mounted into its Linux VM.
if [[ "$(uname -s)" == Darwin ]]; then
    export TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=${TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE:-/var/run/docker.sock}
fi
mkdir -p "$TOOLS_DIR" "$GRADLE_USER_HOME" "$TOOLS_DIR/downloads"

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

if ! command -v curl >/dev/null 2>&1; then
    fail "curl is required to download ktlint and SwiftLint."
fi

if command -v shasum >/dev/null 2>&1; then
    SHA256_COMMAND=(shasum -a 256)
elif command -v sha256sum >/dev/null 2>&1; then
    SHA256_COMMAND=(sha256sum)
else
    fail "A SHA-256 tool is required to verify ktlint and SwiftLint."
fi

sha256() {
    local output
    output=$("${SHA256_COMMAND[@]}" "$1")
    printf '%s\n' "${output%% *}"
}

download() {
    local label=$1
    local url=$2
    local expected=$3
    local destination=$4
    local temporary="${destination}.tmp.$$"
    local actual

    if [[ -f "$destination" ]] && [[ "$(sha256 "$destination")" == "$expected" ]]; then
        return
    fi

    rm -f "$temporary"
    if ! curl -fL --retry 2 -o "$temporary" "$url"; then
        rm -f "$temporary"
        fail "$label could not be downloaded from $url."
    fi
    actual=$(sha256 "$temporary")
    if [[ "$actual" != "$expected" ]]; then
        rm -f "$temporary"
        fail "$label checksum verification failed."
    fi
    mv "$temporary" "$destination"
}

# The executable JAR launcher supports Java 24+; the native macOS binary crashes on Java 25.
KTLINT_ASSET=ktlint
KTLINT_SHA=863fb449dff3d682a28eef9d00efec86e7da80228a413a11d235eda7472478e5

case "$(uname -s)-$(uname -m)" in
    Darwin-arm64|Darwin-x86_64)
        SWIFTLINT_ASSET=portable_swiftlint.zip
        SWIFTLINT_SHA=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
        SWIFTLINT_BINARY=SwiftLint
        ;;
    Linux-x86_64)
        SWIFTLINT_ASSET=swiftlint_linux_amd64.zip
        SWIFTLINT_SHA=caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d
        SWIFTLINT_BINARY=swiftlint-static
        ;;
    Linux-aarch64)
        SWIFTLINT_ASSET=swiftlint_linux_arm64.zip
        SWIFTLINT_SHA=9ffa52f478e6d8eb485d37d14715ffac90abc81c58f3370d598bf75be05605f8
        SWIFTLINT_BINARY=swiftlint-static
        ;;
    *)
        fail "SwiftLint has no pinned binary for $(uname -s) $(uname -m)."
        ;;
esac

KTLINT_URL=${PHM_KTLINT_URL:-https://github.com/ktlint/ktlint/releases/download/2.0.0/$KTLINT_ASSET}
SWIFTLINT_URL=${PHM_SWIFTLINT_URL:-https://github.com/realm/SwiftLint/releases/download/0.65.1/$SWIFTLINT_ASSET}
KTLINT_BIN="$TOOLS_DIR/ktlint-2.0.0"
SWIFTLINT_ZIP="$TOOLS_DIR/downloads/swiftlint-0.65.1-$SWIFTLINT_ASSET"
SWIFTLINT_DIR="$TOOLS_DIR/swiftlint-0.65.1"
SWIFTLINT_BIN="$SWIFTLINT_DIR/$SWIFTLINT_BINARY"

download ktlint "$KTLINT_URL" "$KTLINT_SHA" "$KTLINT_BIN"
chmod +x "$KTLINT_BIN"
if ! "$KTLINT_BIN" --version >/dev/null 2>&1; then
    fail "ktlint could not be run."
fi

download SwiftLint "$SWIFTLINT_URL" "$SWIFTLINT_SHA" "$SWIFTLINT_ZIP"
if [[ ! -x "$SWIFTLINT_BIN" ]]; then
    if [[ -e "$SWIFTLINT_BIN" ]]; then
        fail "SwiftLint installation is incomplete."
    fi
    if ! command -v unzip >/dev/null 2>&1; then
        fail "SwiftLint requires unzip to extract its pinned archive."
    fi
    EXTRACT_DIR=$(mktemp -d "$TOOLS_DIR/.swiftlint-extract.XXXXXX")
    if ! unzip -q "$SWIFTLINT_ZIP" -d "$EXTRACT_DIR"; then
        rm -rf "$EXTRACT_DIR"
        fail "SwiftLint archive could not be extracted."
    fi
    if [[ ! -f "$EXTRACT_DIR/$SWIFTLINT_BINARY" ]]; then
        rm -rf "$EXTRACT_DIR"
        fail "SwiftLint archive does not contain $SWIFTLINT_BINARY."
    fi
    mkdir -p "$SWIFTLINT_DIR"
    mv "$EXTRACT_DIR/$SWIFTLINT_BINARY" "$SWIFTLINT_BIN"
    rm -rf "$EXTRACT_DIR"
fi
chmod +x "$SWIFTLINT_BIN"
if ! "$SWIFTLINT_BIN" --version >/dev/null 2>&1; then
    fail "SwiftLint could not be run."
fi

KOTLIN_FILES=()
while IFS= read -r -d '' file; do
    KOTLIN_FILES+=("$file")
done < <(
    find "$ROOT" \
        \( -path "$ROOT/.git" -o -path "$TOOLS_DIR" -o -type d -name build -o -type d -name .gradle \) -prune -o \
        -type f \( -name '*.kt' -o -name '*.kts' \) -print0
)
if ((${#KOTLIN_FILES[@]} == 0)); then
    printf '%s\n' 'ktlint has no Kotlin files to check.'
else
    if ! (cd "$ROOT" && "$KTLINT_BIN" "${KOTLIN_FILES[@]}"); then
        fail "ktlint found issues or could not run."
    fi
fi

if ! (cd "$ROOT/backend" && ./gradlew --no-daemon detektMain detektTest); then
    fail "detekt could not be obtained or run; see the output above."
fi

if ! (cd "$ROOT/backend" && ./gradlew --no-daemon clean assemble test); then
    fail "Backend build or tests failed."
fi

if ! (cd "$ROOT/web" && npm run typecheck); then
    fail "Web type check failed."
fi
if ! (cd "$ROOT/web" && npm test); then
    fail "Web unit tests failed."
fi
if ! (cd "$ROOT/web" && npm run build); then
    fail "Web build failed."
fi

# Browser tests need a real server and are not run in recursive script fixtures.
if [[ ${PHM_CHECK_CHILD:-0} != 1 ]]; then
    export PLAYWRIGHT_BROWSERS_PATH="$TOOLS_DIR/playwright"
    if ! (cd "$ROOT/web" && ./node_modules/.bin/playwright install chromium); then
        fail "Playwright Chromium could not be downloaded."
    fi
    if ! (cd "$ROOT/web" && npm run test:browser); then
        fail "Browser tests failed."
    fi
fi

SWIFT_FILES=()
while IFS= read -r -d '' file; do
    SWIFT_FILES+=("$file")
done < <(
    find "$ROOT" \
        \( -path "$ROOT/.git" -o -path "$TOOLS_DIR" -o -type d -name build -o -type d -name .gradle \) -prune -o \
        -type f -name '*.swift' -print0
)
if ((${#SWIFT_FILES[@]} == 0)); then
    printf '%s\n' 'SwiftLint has no Swift files to check.'
elif ! (cd "$ROOT" && "$SWIFTLINT_BIN" --strict --config "$ROOT/.swiftlint.yml" "${SWIFT_FILES[@]}"); then
    fail "SwiftLint found issues or could not run."
fi

# Child checks avoid recursively running the script-test suite.
if [[ ${PHM_CHECK_CHILD:-0} != 1 ]]; then
    if ! "$ROOT/scripts/tests/check_test.sh"; then
        fail "Script tests failed."
    fi
    if ! "$ROOT/scripts/tests/start_test.sh"; then
        fail "Start script tests failed."
    fi
fi
