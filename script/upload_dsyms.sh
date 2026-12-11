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
shopt -s nullglob
for dsym in "$@"; do
  [[ -d "$dsym/Contents/Resources/DWARF" ]] || { echo "Error: not a dSYM bundle: $dsym" >&2; exit 1; }
  dwarfs=("$dsym"/Contents/Resources/DWARF/*)
  if (( ${#dwarfs[@]} == 0 )); then
    echo "Error: dSYM bundle has no DWARF files: $dsym" >&2
    exit 1
  fi
done
if [[ "$DRY_RUN" == "1" ]]; then
  echo "[dry-run] org=$SENTRY_ORG project=$SENTRY_PROJECT release=$release (nothing will be executed)"
  echo "[dry-run] would run: SENTRY_AUTH_TOKEN=\"\$(op read '$TOKEN_REF' 2>/dev/null)\"; export SENTRY_AUTH_TOKEN SENTRY_ORG SENTRY_PROJECT"
  for dsym in "$@"; do
    for dwarf in "$dsym"/Contents/Resources/DWARF/*; do
      echo "[dry-run] would run: sentry-cli debug-files check $dwarf"
      echo "[dry-run] would run: dwarfdump --uuid $dwarf  # collect UUIDs (failure, stderr output, or no UUIDs aborts the upload)"
    done
    echo "[dry-run] would run: sentry-cli debug-files upload --wait $dsym"
  done
  echo "[dry-run] would run: DSYM_EXPECTED_MIN_UUIDS=<dwarf-files> python3 - <uuids>  # Sentry API network check (GET https://us.sentry.io/api/0/projects/$SENTRY_ORG/$SENTRY_PROJECT/files/dsyms/?query=<uuid>); fails on any missing UUID"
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
dwarf_err_file=""
trap 'if [[ -n "${dwarf_err_file:-}" ]]; then rm -f "$dwarf_err_file"; fi; unset SENTRY_AUTH_TOKEN' EXIT

uuid_line_pattern='^UUID: ([0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}) \('
uuids=()
dwarf_file_count=0
for dsym in "$@"; do
  dwarfs=("$dsym"/Contents/Resources/DWARF/*)
  if (( ${#dwarfs[@]} == 0 )); then
    echo "Error: dSYM bundle has no DWARF files: $dsym" >&2
    exit 1
  fi
  for dwarf in "${dwarfs[@]}"; do
    dwarf_file_count=$((dwarf_file_count + 1))
    sentry-cli debug-files check "$dwarf"
    # Capture dwarfdump output directly (not in process substitution) so a
    # failure trips this script instead of being silently lost.
    dwarf_err_file="$(mktemp)"
    dwarf_status=0
    dwarf_output="$(dwarfdump --uuid "$dwarf" 2>"$dwarf_err_file")" || dwarf_status=$?
    if (( dwarf_status != 0 )); then
      echo "Error: dwarfdump --uuid failed for $dwarf" >&2
      cat "$dwarf_err_file" >&2
      exit 1
    fi
    if [[ -s "$dwarf_err_file" ]]; then
      echo "Error: dwarfdump --uuid wrote to stderr for $dwarf:" >&2
      cat "$dwarf_err_file" >&2
      exit 1
    fi
    rm -f "$dwarf_err_file"
    dwarf_err_file=""
    dwarf_uuid_count=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ -n "$line" ]] || continue
      if [[ ! "$line" =~ $uuid_line_pattern ]]; then
        echo "Error: unrecognized dwarfdump --uuid output for $dwarf: '$line'" >&2
        exit 1
      fi
      uuid="$(printf '%s' "${BASH_REMATCH[1]}" | tr '[:upper:]' '[:lower:]')"
      uuids+=("$uuid")
      dwarf_uuid_count=$((dwarf_uuid_count + 1))
    done <<< "$dwarf_output"
    if (( dwarf_uuid_count == 0 )); then
      echo "Error: dwarfdump --uuid produced no UUIDs for $dwarf (in dSYM $dsym); refusing to upload or finalize a partial release." >&2
      exit 1
    fi
  done
done

if (( ${#uuids[@]} == 0 )); then
  echo "Error: no dSYM UUIDs collected; refusing to upload or finalize." >&2
  exit 1
fi

for dsym in "$@"; do
  sentry-cli debug-files upload --wait "$dsym"
done

DSYM_EXPECTED_MIN_UUIDS="$dwarf_file_count" python3 - ${uuids[@]+"${uuids[@]}"} <<'PY'
import json, os, sys, urllib.parse, urllib.request
org, project, token = os.environ["SENTRY_ORG"], os.environ["SENTRY_PROJECT"], os.environ["SENTRY_AUTH_TOKEN"]
uuids = sys.argv[1:]
if not uuids:
    print("Error: no dSYM UUIDs to verify.", file=sys.stderr)
    sys.exit(1)
expected_min = int(os.environ.get("DSYM_EXPECTED_MIN_UUIDS", "0"))
if len(uuids) < expected_min:
    print(f"Error: expected at least {expected_min} UUID(s) (one per DWARF file), got {len(uuids)}.", file=sys.stderr)
    sys.exit(1)
missing = []
for uuid in uuids:
    url = f"https://us.sentry.io/api/0/projects/{org}/{project}/files/dsyms/?query={urllib.parse.quote(uuid)}"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        files = json.load(resp)
    listed = any(f.get("debugId", "").lower().startswith(uuid) for f in files)
    print(f"{'LISTED ' if listed else 'MISSING'} {uuid}")
    if not listed:
        missing.append(uuid)
if missing:
    print(f"Error: {len(missing)} UUID(s) not listed in Sentry: {', '.join(missing)}", file=sys.stderr)
    sys.exit(1)
PY

sentry-cli releases new "$release"
sentry-cli releases set-commits "$release" --auto || true  # needs the repository integration; non-fatal
sentry-cli releases finalize "$release"
echo "PASS: dSYMs listed and release $release finalized in $SENTRY_ORG/$SENTRY_PROJECT."
