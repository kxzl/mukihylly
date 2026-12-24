#!/usr/bin/env bash
# Create the Google Play upload keystore outside the repository and point android/key.properties at it.
#
#   tools/release/make_upload_key.sh
#
# The keystore goes to ~/.config/mukihylly-release/upload-keystore.jks. The password comes from a
# macOS hidden-input dialog (asked twice) and is never printed or put on a command line that other
# users can see. The script refuses to overwrite an existing keystore. BACK UP the .jks and the
# password in the owner's password manager: with Play App Signing a lost upload key can be reset
# through Play support, but it takes days.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DIR="$HOME/.config/mukihylly-release"
KS="$DIR/upload-keystore.jks"
ALIAS="upload"
PROPS="$ROOT/android/key.properties"

if [ -e "$KS" ]; then
  echo "$KS already exists. Not overwriting it." >&2
  exit 1
fi
if [ -e "$PROPS" ]; then
  echo "$PROPS already exists. Not overwriting it." >&2
  exit 1
fi

# macOS has a `keytool` stub that only says there is no Java, so a real JDK is found here, before
# any password is asked: JAVA_HOME if it works, else Homebrew's. MUKI_BREW_OPT is for the test.
KEYTOOL=""
for home in "${JAVA_HOME:-}" "${MUKI_BREW_OPT:-/opt/homebrew/opt}/openjdk@21" "${MUKI_BREW_OPT:-/opt/homebrew/opt}/openjdk@17"; do
  if [ -n "$home" ] && "$home/bin/keytool" -help >/dev/null 2>&1; then KEYTOOL="$home/bin/keytool"; break; fi
done
if [ -z "$KEYTOOL" ]; then
  echo "No Java (JDK) found, so no key can be made. Install one with: brew install openjdk@17" >&2
  echo "Or set JAVA_HOME to a JDK, then run this again. Nothing was created." >&2
  exit 1
fi

ask() {
  osascript -e "text returned of (display dialog \"$1\" default answer \"\" with hidden answer with title \"Mukihylly upload key\")"
}

pw="$(ask "Choose a password for the Mukihylly upload keystore (at least 8 characters)")"
pw2="$(ask "Type the same password again")"
if [ "$pw" != "$pw2" ]; then echo "The two passwords differ." >&2; exit 1; fi
if [ "${#pw}" -lt 8 ]; then echo "Use at least 8 characters." >&2; exit 1; fi

mkdir -p "$DIR"
chmod 700 "$DIR"

# The password reaches keytool through the environment, not through the argument list.
export MUKI_KS_PW="$pw"
"$KEYTOOL" -genkeypair -v \
  -keystore "$KS" -storetype JKS \
  -alias "$ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass:env MUKI_KS_PW -keypass:env MUKI_KS_PW \
  -dname "CN=Mukihylly upload key" >/dev/null
chmod 600 "$KS"

umask 077
{
  printf 'storeFile=%s\n' "$KS"
  printf 'storePassword=%s\n' "$pw"
  printf 'keyAlias=%s\n' "$ALIAS"
  printf 'keyPassword=%s\n' "$pw"
} > "$PROPS"
unset MUKI_KS_PW pw pw2

echo "Upload keystore: $KS"
echo "Wrote $PROPS (gitignored). Back up the keystore and the password now."
