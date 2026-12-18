#!/bin/bash
# Explicit public build. This never replaces the local app or uploads the website.
set -euo pipefail
cd "$(dirname "$0")"
mode=${1:---check}
case "$mode" in
  --check|--submit) ;;
  *) echo "Use ./release.sh --check ou ./release.sh --submit" >&2; exit 2 ;;
esac
for tool in notarytool stapler; do xcrun --find "$tool" >/dev/null; done
for tool in python3 syspolicy_check codesign spctl ditto; do command -v "$tool" >/dev/null; done
identities=$(security find-identity -v -p codesigning | awk '/"Developer ID Application: / {print $2}')
missing=0
if [[ -z "$identities" ]]; then
  echo "Instale um certificado Developer ID Application válido com a chave privada." >&2
  missing=1
elif [[ -z "${ORBIT_SIGN_ID:-}" ]] || ! grep -Fxq "$ORBIT_SIGN_ID" <<< "$identities"; then
  echo "Configure ORBIT_SIGN_ID com o hash de uma identidade Developer ID Application válida." >&2
  missing=1
fi
bundle_id=${ORBIT_BUNDLE_ID:-}
if [[ ! "$bundle_id" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ || "$bundle_id" == local.orbit.mac.preview ]]; then
  echo "Defina ORBIT_BUNDLE_ID com o identificador público definitivo." >&2
  missing=1
fi
if [[ -z "${ORBIT_NOTARY_PROFILE:-}" ]]; then
  echo "Defina ORBIT_NOTARY_PROFILE com o nome do perfil do notarytool no Chaves." >&2
  missing=1
fi
if [[ "$missing" != 0 ]]; then exit 1; fi
if [[ "$mode" == --check ]]; then
  echo "Configuração local encontrada. A autenticação na Apple será verificada no envio."
  exit 0
fi

mkdir -p .build
work=$(mktemp -d "$PWD/.build/distribution.XXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/AIHub.app"
ORBIT_OUTPUT="$app" ./build.sh -O
plutil -replace CFBundleIdentifier -string "$ORBIT_BUNDLE_ID" "$app/Contents/Info.plist"
codesign --force --sign "$ORBIT_SIGN_ID" --options runtime --timestamp "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/AIHub" --self-test
ditto -c -k --keepParent "$app" "$work/submission.zip"
xcrun notarytool submit "$work/submission.zip" --keychain-profile "$ORBIT_NOTARY_PROFILE" \
  --wait --output-format json > "$work/result.json"
plutil -extract id raw -o - "$work/result.json"
if [[ "$(plutil -extract status raw -o - "$work/result.json")" != Accepted ]]; then
  echo "A Apple não aprovou o pacote. Consulte o registro pelo ID acima." >&2
  exit 1
fi
xcrun stapler staple "$app"
python3 ../tools/prepare-site.py --release-app "$app"
