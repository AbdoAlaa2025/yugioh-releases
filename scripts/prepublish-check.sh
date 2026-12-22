#!/bin/bash
# The same four rules the release gate applies, run BEFORE publishing, on the
# apk that is about to go out. Usage:
#   scripts/prepublish-check.sh path/to/new.apk [tag-to-compare-against]
# Exits 1 and prints the reason if Android would refuse the upgrade.
set -uo pipefail

NEW_APK=${1:?usage: prepublish-check.sh path/to/new.apk [from_tag]}
FROM_TAG=${2:-}

SDK=${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}
AAPT=$(ls "$SDK"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1)
SIGNER=$(ls "$SDK"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)
[ -n "$AAPT" ] || { echo "no aapt2 in $SDK/build-tools"; exit 2; }

if [ -z "$FROM_TAG" ]; then
  FROM_TAG=$(gh release list --exclude-drafts --limit 30 --json tagName,createdAt \
    --jq 'sort_by(.createdAt) | reverse | .[].tagName' | head -1)
fi
if [ -z "$FROM_TAG" ]; then
  echo "no published release yet: nothing to compare against"
  exit 0
fi

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
gh release download "$FROM_TAG" -p '*.apk' -D "$TMP" >/dev/null 2>&1
OLD_APK=$(ls "$TMP"/*.apk 2>/dev/null | head -1)
[ -n "$OLD_APK" ] || { echo "could not download the apk of $FROM_TAG"; exit 2; }

read_pkg() { "$AAPT" dump badging "$1" | sed -n "s/^package: name='\([^']*\)'.*versionCode='\([0-9]*\)'.*/\1 \2/p" | head -1; }
read_min() {
  v=$("$AAPT" dump xmltree --file AndroidManifest.xml "$1" | grep -o 'minSdkVersion(0x0101020c)=[0-9]*' | head -1 | cut -d= -f2)
  echo "${v:-1}"
}
read_cert() {
  c=$("$SIGNER" verify --print-certs "$1" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: *//p' | head -1 | tr -d ' \r')
  if [ -z "$c" ]; then
    c=$(keytool -printcert -jarfile "$1" 2>/dev/null | sed -n 's/.*SHA256: *//p' | head -1 | tr -d ':\r' | tr 'A-F' 'a-f')
  fi
  echo "$c"
}

read -r old_pkg old_vc <<< "$(read_pkg "$OLD_APK")"
read -r new_pkg new_vc <<< "$(read_pkg "$NEW_APK")"
old_min=$(read_min "$OLD_APK"); new_min=$(read_min "$NEW_APK")
old_cert=$(read_cert "$OLD_APK"); new_cert=$(read_cert "$NEW_APK")

printf '%-12s %-44s %-44s\n' property "published ($FROM_TAG)" "this build"
printf '%-12s %-44s %-44s\n' package "$old_pkg" "$new_pkg"
printf '%-12s %-44s %-44s\n' versionCode "$old_vc" "$new_vc"
printf '%-12s %-44s %-44s\n' minSdk "$old_min" "$new_min"
printf '%-12s %-44s %-44s\n' cert "$old_cert" "$new_cert"

fail=0
[ "$old_pkg" = "$new_pkg" ] || { echo "REFUSED: package changed ($old_pkg -> $new_pkg)"; fail=1; }
if [ -z "$old_cert" ] || [ "$old_cert" != "$new_cert" ]; then echo "REFUSED: signing certificate changed"; fail=1; fi
if ! [ "$new_vc" -gt "$old_vc" ] 2>/dev/null; then echo "REFUSED: versionCode did not go up ($old_vc -> $new_vc)"; fail=1; fi
if ! [ "$new_min" -le "$old_min" ] 2>/dev/null; then echo "REFUSED: minSdk went up ($old_min -> $new_min)"; fail=1; fi
[ "$fail" = "0" ] && echo "OK: this build installs over $FROM_TAG"
exit $fail
