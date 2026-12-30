#!/usr/bin/env bash
# Run once from a trusted administrator's machine.
set -euo pipefail
umask 077
repo=Hoxkar9/TurnSync
for cmd in gh openssl keytool base64; do command -v "$cmd" >/dev/null; done
existing=$(gh secret list -R "$repo" --json name --jq '.[].name')
if grep -Eq '^TURNSYNC_TEST_(PASSWORD|KEYSTORE)$' <<<"$existing"; then
  echo 'Ya existe algún secreto de firma. Conserva la clave original.' >&2
  exit 1
fi
cd "$HOME"
if git rev-parse --git-dir >/dev/null 2>&1; then
  echo 'El directorio personal está bajo control de versiones.' >&2
  exit 1
fi
mkdir .turnsync-test-signing
cd .turnsync-test-signing
openssl rand -hex 32 > password.txt
keytool -genkeypair -alias turnsync -keyalg RSA -keysize 3072 -validity 10000 \
  -storetype PKCS12 -keystore test.p12 -storepass:file password.txt \
  -dname 'CN=TurnSync Test'
tr -d '\r\n' < password.txt | gh secret set TURNSYNC_TEST_PASSWORD -R "$repo"
base64 < test.p12 | tr -d '\r\n' | gh secret set TURNSYNC_TEST_KEYSTORE -R "$repo"
echo 'Guarda test.p12 y password.txt de ~/.turnsync-test-signing en una copia cifrada.'
