#!/bin/bash
# Baut die signierte APK. Aufruf: apk_bauen.sh <godot> <keystore> <alias> <passwort> <ausgabe.apk>
# Voraussetzungen: Godot 4.7.2 mit Exportvorlagen, Android-SDK (build-tools, platform-tools) und Java 17+ in den Editor-Einstellungen,
# dazu ANDROID_BUILD_TOOLS=<sdk>/build-tools/<version>.
set -e
cd "$(dirname "$0")/.."
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$2" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$3" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$4"
"$1" --headless --path . --import
T=$(mktemp -d)
"$1" --headless --path . --export-release Android "$T/a.apk"
python3 tools/apk_packen.py "$T/a.apk" "$T/b.apk"
"$ANDROID_BUILD_TOOLS/zipalign" -f -P 16 4 "$T/b.apk" "$T/c.apk"
KS_PASS="$4" "$ANDROID_BUILD_TOOLS/apksigner" sign --ks "$2" --ks-key-alias "$3" --ks-pass env:KS_PASS --out "$5" "$T/c.apk"
rm -rf "$T" "$5.idsig"
