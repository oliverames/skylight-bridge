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

EMPTY_DSYM="$TMP_ROOT/Empty.dSYM"
mkdir -p "$EMPTY_DSYM/Contents/Resources/DWARF"
: > "$EMPTY_DSYM/Contents/Resources/DWARF/Empty"

NO_DWARF_DSYM="$TMP_ROOT/NoDwarf.dSYM"
mkdir -p "$NO_DWARF_DSYM/Contents/Resources/DWARF"

MULTI_DSYM="$TMP_ROOT/Multi.dSYM"
mkdir -p "$MULTI_DSYM/Contents/Resources/DWARF"
: > "$MULTI_DSYM/Contents/Resources/DWARF/Alpha"
: > "$MULTI_DSYM/Contents/Resources/DWARF/Empty"

GOOD_UUID="11111111-2222-3333-4444-555555555555"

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
# python3 stub: the Sentry API check must never touch the network in tests.
make_stub "$STUB_BIN" python3

# dwarfdump stub: behavior selected by $UPLOAD_TEST_DWARFDUMP_MODE.
cat > "$STUB_BIN/dwarfdump" <<'STUB'
#!/bin/bash
printf "dwarfdump %s\n" "$*" >> "${UPLOAD_TEST_CALL_LOG:?UPLOAD_TEST_CALL_LOG is not set}"
mode="${UPLOAD_TEST_DWARFDUMP_MODE:-good}"
last=""
for last in "$@"; do :; done
case "$mode" in
  exit1)
    printf 'dwarfdump: stub failure for %s\n' "$last" >&2
    exit 1
    ;;
  stderr)
    printf 'UUID: 11111111-2222-3333-4444-555555555555 (arm64) %s\n' "$last"
    printf 'dwarfdump: stub stderr warning\n' >&2
    ;;
  badoutput)
    printf 'error: cannot open stub file\n'
    ;;
  badprefix)
    printf 'error: 11111111-2222-3333-4444-555555555555 (arm64) %s\n' "$last"
    ;;
  noarch)
    printf 'UUID: 11111111-2222-3333-4444-555555555555 %s\n' "$last"
    ;;
  empty)
    :
    ;;
  mixed)
    case "$last" in
      *Empty*) : ;;
      *)
        printf 'UUID: 11111111-2222-3333-4444-555555555555 (arm64) %s\n' "$last"
        printf 'UUID: 66666666-7777-8888-9999-aaaaaaaaaaaa (x86_64) %s\n' "$last"
        ;;
    esac
    ;;
  *)
    printf 'UUID: 11111111-2222-3333-4444-555555555555 (arm64) %s\n' "$last"
    ;;
esac
exit 0
STUB
chmod +x "$STUB_BIN/dwarfdump"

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

assert_no_upload_or_finalize() {
  if grep -Eq 'debug-files upload|releases (new|finalize)' "$CALL_LOG"; then
    fail "$1 (stub calls: $(cat "$CALL_LOG"))"
  fi
}

assert_not_unbound() {
  [[ "$output" != *"unbound variable"* ]] \
    || fail "$1 aborted on an unbound variable instead of a clean error (output: $output)"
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

# (e) dwarfdump exiting 1 aborts the real run before any upload or finalize.
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=exit1 HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "dwarfdump exit 1: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dwarfdump --uuid failed for $FAKE_DSYM/Contents/Resources/DWARF/Test"* ]] \
  || fail "dwarfdump exit 1: expected dwarfdump-failure error, got: $output"
[[ "$output" == *"dwarfdump: stub failure"* ]] \
  || fail "dwarfdump exit 1: expected dwarfdump stderr to be reported, got: $output"
assert_not_unbound "dwarfdump exit 1"
assert_no_upload_or_finalize "dwarfdump exit 1 uploaded or finalized"

# (f) dwarfdump producing no output is a clean explicit error, not an
# unbound-variable crash on an empty UUID array (the bash 3.2 failure mode).
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=empty HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "dwarfdump empty output: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dwarfdump --uuid produced no UUIDs for $FAKE_DSYM/Contents/Resources/DWARF/Test"* ]] \
  || fail "dwarfdump empty output: expected no-UUIDs error, got: $output"
assert_not_unbound "dwarfdump empty output"
assert_no_upload_or_finalize "dwarfdump empty output uploaded or finalized"

# (g) One good dSYM plus one empty dSYM aborts before any upload or finalize,
# so a partial collection can never be finalized as complete.
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=mixed HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" "$EMPTY_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "one good + one empty dSYM: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dwarfdump --uuid produced no UUIDs for $EMPTY_DSYM/Contents/Resources/DWARF/Empty"* ]] \
  || fail "one good + one empty dSYM: expected no-UUIDs error for the empty dSYM, got: $output"
assert_no_upload_or_finalize "one good + one empty dSYM uploaded or finalized"

# (g2) A single dSYM with two DWARF files where one produces multiple UUIDs
# (e.g. universal binary) and the other produces 0 UUIDs still fails instead of
# masking the missing DWARF file behind the bundle total.
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=mixed HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$MULTI_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "multi-DWARF with one empty file: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dwarfdump --uuid produced no UUIDs for $MULTI_DSYM/Contents/Resources/DWARF/Empty"* ]] \
  || fail "multi-DWARF with one empty file: expected no-UUIDs error, got: $output"
assert_no_upload_or_finalize "multi-DWARF with one empty file uploaded or finalized"

# (g3) A dSYM with an empty DWARF directory (0 files) fails cleanly in both
# dry-run and real modes.
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" --dry-run test-release "$NO_DWARF_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "empty DWARF dir (dry-run): expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dSYM bundle has no DWARF files: $NO_DWARF_DSYM"* ]] \
  || fail "empty DWARF dir (dry-run): expected no-DWARF-files error, got: $output"
assert_no_calls "empty DWARF dir (dry-run) made stub calls"

reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$NO_DWARF_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "empty DWARF dir (real): expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dSYM bundle has no DWARF files: $NO_DWARF_DSYM"* ]] \
  || fail "empty DWARF dir (real): expected no-DWARF-files error, got: $output"
assert_no_calls "empty DWARF dir (real) made stub calls"

# (h) dwarfdump writing to stderr (exit 0) also aborts before upload/finalize
# and leaves no temporary stderr file behind.
reset_calls
case_tmp="$TMP_ROOT/case-stderr-tmp"
mkdir -p "$case_tmp"
status=0
output="$(TMPDIR="$case_tmp" DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=stderr HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 1 ]] || fail "dwarfdump stderr output: expected exit 1, got $status (output: $output)"
[[ "$output" == *"Error: dwarfdump --uuid wrote to stderr for $FAKE_DSYM/Contents/Resources/DWARF/Test"* ]] \
  || fail "dwarfdump stderr output: expected stderr-output error, got: $output"
assert_no_upload_or_finalize "dwarfdump stderr output uploaded or finalized"
[[ -z "$(ls -A "$case_tmp")" ]] || fail "dwarfdump stderr output leaked temp file(s): $(ls -A "$case_tmp")"

# (i) Error text on dwarfdump's stdout (exit 0) is not mistaken for a UUID,
# including lines whose second token happens to look like a UUID.
for bad_mode in badoutput badprefix noarch; do
  reset_calls
  status=0
  output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE="$bad_mode" HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
  [[ "$status" -eq 1 ]] || fail "dwarfdump $bad_mode: expected exit 1, got $status (output: $output)"
  [[ "$output" == *"Error: unrecognized dwarfdump --uuid output for $FAKE_DSYM/Contents/Resources/DWARF/Test"* ]] \
    || fail "dwarfdump $bad_mode: expected unrecognized-output error, got: $output"
  assert_no_upload_or_finalize "dwarfdump $bad_mode uploaded or finalized"
done

# (j) Happy path: check, collect, upload, verify, then create and finalize
# the release, in that order.
reset_calls
status=0
output="$(DRY_RUN=0 UPLOAD_TEST_CALL_LOG="$CALL_LOG" UPLOAD_TEST_DWARFDUMP_MODE=good HOME="$FAKE_HOME" PATH="$STUB_BIN:$PATH" "$BASH_BIN" "$UPLOADER" test-release "$FAKE_DSYM" 2>&1)" || status=$?
[[ "$status" -eq 0 ]] || fail "happy path: expected exit 0, got $status (output: $output)"
[[ "$output" == *"PASS: dSYMs listed and release test-release finalized"* ]] \
  || fail "happy path: expected PASS line, got: $output"
expected_calls="$(printf '%s\n' \
  "op read op://Development/PingWarden Sentry API Token/credential" \
  "sentry-cli debug-files check $FAKE_DSYM/Contents/Resources/DWARF/Test" \
  "dwarfdump --uuid $FAKE_DSYM/Contents/Resources/DWARF/Test" \
  "sentry-cli debug-files upload --wait $FAKE_DSYM" \
  "python3 - $GOOD_UUID" \
  "sentry-cli releases new test-release" \
  "sentry-cli releases set-commits test-release --auto" \
  "sentry-cli releases finalize test-release")"
[[ "$(cat "$CALL_LOG")" == "$expected_calls" ]] \
  || fail "happy path: unexpected stub call order (stub calls: $(cat "$CALL_LOG"))"

printf 'upload_dsyms tests passed.\n'
