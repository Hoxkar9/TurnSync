#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${TURNSYNC_TEST_PASSWORD:?Missing TURNSYNC_TEST_PASSWORD}"
: "${TURNSYNC_TEST_KEYSTORE:?Missing TURNSYNC_TEST_KEYSTORE}"
TURNSYNC_TEST_PASSWORD=${TURNSYNC_TEST_PASSWORD%$'\n'}
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
printf '%s' "$TURNSYNC_TEST_KEYSTORE" | tr -d '\r\n' | base64 --decode > "$temp/test.p12"
unset TURNSYNC_TEST_KEYSTORE
input=build/app/outputs/flutter-apk/app-debug.apk
apksigner sign --ks "$temp/test.p12" --ks-type PKCS12 --ks-key-alias turnsync \
  --ks-pass env:TURNSYNC_TEST_PASSWORD --key-pass env:TURNSYNC_TEST_PASSWORD \
  --out "$temp/signed.apk" "$input"
unset TURNSYNC_TEST_PASSWORD
apksigner verify --print-certs "$temp/signed.apk"
actual=$(aapt dump badging "$temp/signed.apk" | sed -n '1p')
expected="package: name='app.turnsync.mobile' versionCode='$1' versionName='$2'"
[[ "$actual" == "$expected"* ]] || { echo "$actual"; exit 1; }
echo "$actual"
mv "$temp/signed.apk" "$3"
