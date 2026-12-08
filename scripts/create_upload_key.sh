#!/usr/bin/env bash
# Creates the Android upload key for the Play Store and android/key.properties.
#
# Run it ONCE, yourself, in Terminal. It asks for a password (it is never shown
# or saved anywhere except android/key.properties on this Mac).
#
# BACK UP the .jks file and the password (e.g. in a password manager).
# If they are lost, you can't publish updates without a key reset from Google.
#
# Usage:  ./scripts/create_upload_key.sh
set -euo pipefail
cd "$(dirname "$0")/../apps/customer_app/android"

KEYSTORE="upload-keystore.jks"
ALIAS="upload"

if [[ -f "$KEYSTORE" || -f key.properties ]]; then
  echo "android/$KEYSTORE or android/key.properties already exists. Not overwriting."
  exit 1
fi
command -v keytool >/dev/null || { echo "keytool not found (it comes with Java / Android Studio)"; exit 1; }

read -r -s -p "Choose a keystore password (min 8 characters): " PASS; echo
read -r -s -p "Type it again: " PASS2; echo
[[ "$PASS" == "$PASS2" ]] || { echo "Passwords don't match."; exit 1; }
[[ ${#PASS} -ge 8 ]] || { echo "Too short."; exit 1; }

keytool -genkeypair -v -keystore "$KEYSTORE" -alias "$ALIAS" \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass "$PASS" -keypass "$PASS" \
  -dname "CN=SAT MART, O=SAT MART, C=IN" >/dev/null

umask 077
cat > key.properties <<EOF
storeFile=$KEYSTORE
storePassword=$PASS
keyAlias=$ALIAS
keyPassword=$PASS
EOF

echo "Created android/$KEYSTORE and android/key.properties (both ignored by git)."
echo "Now back up android/$KEYSTORE and the password somewhere safe."
