#!/usr/bin/env bash
# Builds the release APK with the API keys from the local, git-ignored
# secrets.json compiled in as defaults (staff screen values still override).
#
#   cp secrets.example.json secrets.json   # once, then paste your keys
#   tool/build_apk.sh
#
# Never commit secrets.json and never share an APK built with it.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -f secrets.json ]]; then
  if ! git check-ignore -q secrets.json; then
    echo "secrets.json is not git-ignored. Refusing to build." >&2
    exit 1
  fi
  echo "Building with built-in keys from secrets.json"
  flutter build apk --release --dart-define-from-file=secrets.json "$@"
else
  echo "No secrets.json: building without built-in keys (enter them on the staff screen)"
  flutter build apk --release "$@"
fi
