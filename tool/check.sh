#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export OPENSPEC_TELEMETRY=0
npx --yes @fission-ai/openspec@2.4.2 validate --all --strict
python3 .agents/skills/field-counter-import/scripts/validate.py examples/*.json .agents/skills/field-counter-import/examples/*.json
flutter pub get --enforce-lockfile
dart format --set-exit-if-changed --output=none lib test integration_test
flutter analyze --no-pub
flutter test --no-pub
