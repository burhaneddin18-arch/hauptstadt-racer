#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if [ ! -d ".venv" ]; then
  echo "Erstelle Python-Umgebung (.venv) ..."
  python3 -m venv .venv
fi
source .venv/bin/activate
pip install -q aiohttp numpy "qrcode[pil]" cryptography sounddevice pygame-ce

echo "Starte Handy- & QR-Code-Brücke ..."
python3 server/godot_bridge.py &
BRIDGE_PID=$!
trap 'kill "$BRIDGE_PID" 2>/dev/null || true' EXIT

sleep 1.2

if command -v godot4 >/dev/null 2>&1; then
  godot4 --path godot
elif command -v godot >/dev/null 2>&1; then
  godot --path godot
else
  echo ""
  echo "Godot 4 wurde nicht im PATH gefunden."
  echo "Öffne einfach Godot 4 -> Importieren -> godot/project.godot und drücke F5."
  echo "Die Handy-Brücke mit QR-Codes läuft im Hintergrund (Strg+C zum Beenden)."
  wait "$BRIDGE_PID"
fi
