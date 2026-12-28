#!/usr/bin/env bash
#
# Runs the Flutter checks for both packages: dependencies, analyze, tests.
#
#   ./scripts/flutter.sh
#
# Flutter is optional: when it is not installed this warns and exits 0, so
# `npm run check` does not block on machines without it.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! command -v flutter >/dev/null 2>&1; then
  echo "flutter not found; skipping Flutter checks"
  exit 0
fi

for pkg in renderers/flutter apps/flutter; do
  echo "→ $pkg"
  (cd "$pkg" && flutter pub get && flutter analyze && flutter test)
done
