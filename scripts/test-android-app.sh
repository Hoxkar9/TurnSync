#!/usr/bin/env bash
set -euo pipefail
if [[ "${TURNSYNC_LAB:-false}" == true ]]; then
  python3 scripts/check-lab.py || { echo "::error::Offline Android smoke test failed"; exit 1; }
fi
cd android
# Run the app's instrumentation suite independently of Flutter plugin sample apps.
./gradlew :app:connectedDebugAndroidTest --max-workers=2 2>&1 | tee "$RUNNER_TEMP/turnsync-android.log" || {
  tail -45 "$RUNNER_TEMP/turnsync-android.log" | while read -r line; do
    echo "::error::${line:0:300}"
  done
  exit 1
}
