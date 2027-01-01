#!/bin/bash
# Baut die signierte APK. Aufruf: apk_bauen.sh <godot> <keystore> <alias> <passwort> <ausgabe.apk>
# Voraussetzungen: Godot 4.7.2 mit Exportvorlagen, Android-SDK (build-tools, platform-tools) und Java 17+ in den Editor-Einstellungen.
set -e
cd "$(dirname "$0")/.."
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$2" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$3" GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$4"
"$1" --headless --path . --import
"$1" --headless --path . --export-release Android "$5"
