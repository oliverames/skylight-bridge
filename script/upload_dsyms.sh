#!/usr/bin/env bash
# Usage: script/upload_dsyms.sh [--dry-run] RELEASE_NAME DSYM [DSYM ...]
#   --dry-run (or DRY_RUN=1): print commands that would run; execute nothing.
set -euo pipefail

SENTRY_ORG=ames-consulting-llc
SENTRY_PROJECT=skylight-bridge
TOKEN_REF="${SENTRY_TOKEN_REFERENCE:-op://Development/PingWarden Sentry API Token/credential}"

DRY_RUN="${DRY_RUN:-0}"
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    -h|--help)
      echo "usage: $(basename "$0") [--dry-run] RELEASE_NAME DSYM [DSYM ...]"
      echo "  --dry-run   print commands that would run; execute none (or set DRY_RUN=1)"
      exit 0
      ;;
    *) args+=("$arg") ;;
  esac
done
set -- ${args[@]+"${args[@]}"}
case "$DRY_RUN" in
  1|true|TRUE|True|yes|YES) DRY_RUN=1 ;;
  0|false|FALSE|False|no|NO) DRY_RUN=0 ;;
  *) echo "Error: unrecognized DRY_RUN value '$DRY_RUN' (use 1/0, true/false, or yes/no)." >&2; exit 64 ;;
esac

if (( $# < 2 )); then
  echo "usage: $(basename "$0") [--dry-run] RELEASE_NAME DSYM [DSYM ...] (or set DRY_RUN=1)" >&2
  exit 64
fi
release="$1"
shift

export PATH="$HOME/.local/bin:$PATH"
for dsym in "$@"; do
  [[ -d "$dsym/Contents/Resources/DWARF" ]] || { echo "Error: not a dSYM bundle: $dsym" >&2; exit 1; }
done
if [[ "$DRY_RUN" == "1" ]]; then
  echo "[dry-run] org=$SENTRY_ORG project=$SENTRY_PROJECT release=$release (nothing will be executed)"
  echo "[dry-run] would run: SENTRY_AUTH_TOKEN=\"\$(op read '$TOKEN_REF' 2>/dev/null)\"; export SENTRY_AUTH_TOKEN SENTRY_ORG SENTRY_PROJECT"
  for dsym in "$@"; do
    for dwarf in "$dsym"/Contents/Resources/DWARF/*; do
      echo "[dry-run] would run: sentry-cli debug-files check $dwarf"
      echo "[dry-run] would run: dwarfdump --uuid $dwarf | awk '{print tolower(\$2)}'  # collect UUIDs"
    done
    echo "[dry-run] would run: sentry-cli debug-files upload --wait $dsym"
  done
  echo "[dry-run] would run: python3 - <uuids>  # Sentry API network check (GET https://us.sentry.io/api/0/projects/$SENTRY_ORG/$SENTRY_PROJECT/files/dsyms/?query=<uuid>)"
  echo "[dry-run] would run: sentry-cli releases new $release"
  echo "[dry-run] would run: sentry-cli releases set-commits $release --auto || true"
  echo "[dry-run] would run: sentry-cli releases finalize $release"
  exit 0
fi
for tool in sentry-cli op python3 dwarfdump; do
  command -v "$tool" >/dev/null || { echo "Error: $tool not on PATH." >&2; exit 1; }
done
SENTRY_AUTH_TOKEN="$(op read "$TOKEN_REF" 2>/dev/null)" || { echo "Error: cannot read $TOKEN_REF" >&2; exit 1; }
[[ -n "$SENTRY_AUTH_TOKEN" ]] || { echo "Error: $TOKEN_REF is empty" >&2; exit 1; }
export SENTRY_AUTH_TOKEN SENTRY_ORG SENTRY_PROJECT
trap 'unset SENTRY_AUTH_TOKEN' EXIT

uuids=()
for dsym in "$@"; do
  for dwarf in "$dsym"/Contents/Resources/DWARF/*; do
    sentry-cli debug-files check "$dwarf"
    while read -r uuid; do uuids+=("$uuid"); done < <(dwarfdump --uuid "$dwarf" | awk '{print tolower($2)}')
  done
  sentry-cli debug-files upload --wait "$dsym"
done

python3 - "${uuids[@]}" <<'PY'
import json, os, sys, urllib.parse, urllib.request
org, project, token = os.environ["SENTRY_ORG"], os.environ["SENTRY_PROJECT"], os.environ["SENTRY_AUTH_TOKEN"]
missing = []
for uuid in sys.argv[1:]:
    url = f"https://us.sentry.io/api/0/projects/{org}/{project}/files/dsyms/?query={urllib.parse.quote(uuid)}"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        files = json.load(resp)
    listed = any(f.get("debugId", "").lower().startswith(uuid) for f in files)
    print(f"{'LISTED ' if listed else 'MISSING'} {uuid}")
    if not listed:
        missing.append(uuid)
sys.exit(1 if missing else 0)
PY

sentry-cli releases new "$release"
sentry-cli releases set-commits "$release" --auto || true  # needs the repository integration; non-fatal
sentry-cli releases finalize "$release"
echo "PASS: dSYMs listed and release $release finalized in $SENTRY_ORG/$SENTRY_PROJECT."
