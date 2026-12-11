#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPLOADER="$SCRIPT_DIR/upload_dsyms.sh"
BASH_BIN="${BASH:-/bin/bash}"

fail() {
  printf 'upload_dsyms test failed: %s\n' "$1" >&2
  exit 1
}

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

CALL_LOG="$TMP_ROOT/calls.log"
: > "$CALL_LOG"
FAKE_HOME="$TMP_ROOT/home"
mkdir -p "$FAKE_HOME"

FAKE_DSYM="$TMP_ROOT/Test.dSYM"
mkdir -p "$FAKE_DSYM/Contents/Resources/DWARF"
: > "$FAKE_DSYM/Contents/Resources/DWARF/Test"

# Logging stubs: every invocation is appended to $UPLOAD_TEST_CALL_LOG.
make_stub() {
  local bin_dir="$1" tool="$2"
  mkdir -p "$bin_dir"
  {
    printf '#!/bin/bash\n'
    # shellcheck disable=SC2016 # expansions belong to the generated stub, not this script
    printf 'printf "%%s %%s\\n" "%s" "$*" >> "${UPLOAD_TEST_CALL_LOG:?UPLOAD_TEST_CALL_LOG is not set}"\n' "$tool"
    if [[ "$tool" == "op" ]]; then
      printf "printf 'stub-token\\n'\n"
    fi
    printf 'exit 0\n'
  } > "$bin_dir/$tool"
  chmod +x "$bin_dir/$tool"
}

STUB_BIN="$TMP_ROOT/stub-bin"
make_stub "$STUB_BIN" sentry-cli
make_stub "$STUB_BIN" op

# op stub only: sentry-cli is absent, so the tool gate must fail before op runs.
MINIMAL_BIN="$TMP_ROOT/minimal-bin"
make_stub "$MINIMAL_BIN" op

EMPTY_BIN="$TMP_ROOT/empty-bin"
mkdir -p "$EMPTY_BIN"

reset_calls() {
  : > "$CALL_LOG"
}

assert_no_calls() {
  [[ ! -s "$CALL_LOG" ]] || fail "$1 (stub calls: $(cat "$CALL_LOG"))"
}

# (a) An unrecognized DRY_RUN value exits 64 without calling op or sentry-cli.
reset_calls
status=0
output="$(DRY_RUN=banana UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 64 ]] || fail "DRY_RUN=banana: expected exit 64, got $status (output: $output)"
[[ "$output" == *"unrecognized DRY_RUN value 'banana'"* ]] \
  || fail "DRY_RUN=banana: expected unrecognized-value error, got: $output"
assert_no_calls "DRY_RUN=banana made stub calls"

# (b) --dry-run succeeds with sentry-cli and op absent from PATH.
if env PATH="$EMPTY_BIN" HOME="$FAKE_HOME" "$BASH_BIN" -c 'command -v sentry-cli >/dev/null || command -v op >/dev/null'; then
  fail "--dry-run fixture: sentry-cli/op unexpectedly on the restricted PATH"
fi
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$EMPTY_BIN" "$BASH_BIN" "$UPLOADER" --dry-run test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 0 ]] || fail "--dry-run without tools: expected exit 0, got $status (output: $output)"
[[ "$output" == *"[dry-run] would run: sentry-cli debug-files upload --wait $FAKE_DSYM"* ]] \
  || fail "--dry-run without tools: missing planned upload in output: $output"
assert_no_calls "--dry-run without tools made stub calls"

# (c) Real mode without sentry-cli fails at the tool gate before reading a token.
reset_calls
status=0
output="$(DRY_RUN=false UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$MINIMAL_BIN" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "real mode without sentry-cli: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: sentry-cli not on PATH."* ]] \
  || fail "real mode without sentry-cli: expected tool-gate error, got: $output"
assert_no_calls "real mode without sentry-cli read a token"

# (d) A nonexistent dSYM is still rejected in dry-run mode.
reset_calls
status=0
missing_dsym="$TMP_ROOT/Missing.dSYM"
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" --dry-run test-release "$missing_dsym" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "dry-run with nonexistent dSYM: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: not a dSYM bundle: $missing_dsym"* ]] \
  || fail "dry-run with nonexistent dSYM: expected dSYM-bundle error, got: $output"
assert_no_calls "dry-run with nonexistent dSYM made stub calls"

printf 'upload_dsyms tests passed.\n'
