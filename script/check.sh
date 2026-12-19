#!/bin/bash
# Fast pre-PR checks for skylight-bridge. Runs on macOS and on Linux cloud sessions from a fresh clone.
# The Swift package is a macOS app with a private dependency, so swift build and swift test
# (script/run_tests.sh) stay in the verify skill behind a build slot.
set -uo pipefail
cd "$(dirname "$0")/.."

FAILED=()
run() { local name="$1"; shift; echo "== $name"; "$@" || FAILED+=("$name"); }
skip() { echo "== $1: skipped ($2)"; }

run "appcast helper tests" bash script/test_appcast_helpers.sh
run "dSYM upload tests" bash script/test_upload_dsyms.sh
run "CloudKit schema tests" env PYTHONDONTWRITEBYTECODE=1 python3 script/test_cloudkit_schema.py

run "python compiles" python3 -c 'import ast,sys; [ast.parse(open(f).read(), f) for f in sys.argv[1:]]' script/*.py
for f in script/*.sh; do run "bash -n $f" bash -n "$f"; done
run "plists parse" python3 -c 'import plistlib,sys; [plistlib.load(open(f,"rb")) for f in sys.argv[1:]]' \
  Resources/Info.plist Resources/SkylightBridge.entitlements
run "appcast XML parses" python3 -c 'import xml.dom.minidom as m; m.parse("appcast.xml")'
run "icon.json parses" python3 -c 'import json; json.load(open("Resources/AppIcon.icon/icon.json"))'

skip "swift build and swift test" "macOS app with a private package; run script/run_tests.sh from the verify skill"

if [ ${#FAILED[@]} -gt 0 ]; then
  printf 'Failed checks:\n'; printf '  - %s\n' "${FAILED[@]}"; exit 1
fi
echo "All checks passed"
