#!/bin/sh
# Restore binary assets from ci-assets/*.b64 (same step CI runs).
# Usage: sh tool/restore_assets.sh   (from repo root, fresh clone)
set -eu
find ci-assets -name '*.b64' | while read -r f; do
  out="${f#ci-assets/}"; out="${out%.b64}"
  mkdir -p "$(dirname "$out")"
  base64 -d "$f" > "$out"
done
chmod +x android/gradlew 2>/dev/null || true
echo "Assets restored. Now: flutter pub get && flutter test"
