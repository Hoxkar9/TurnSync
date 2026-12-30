#!/usr/bin/env bash
set -euo pipefail
cd android
# Run the app's instrumentation suite independently of Flutter plugin sample apps.
./gradlew :app:connectedDebugAndroidTest --max-workers=2 2>&1 | tee "$RUNNER_TEMP/turnsync-android.log" || {
  tail -45 "$RUNNER_TEMP/turnsync-android.log" | while read -r line; do
    echo "::error::${line:0:300}"
  done
  exit 1
}
