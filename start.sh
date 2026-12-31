#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

if [ ! -d ".venv" ]; then
  echo "Erstelle Python-Umgebung (.venv) ..."
  python3 -m venv .venv
fi

source .venv/bin/activate
echo "Installiere/prüfe Pakete ..."
pip install -q -r requirements.txt

echo "Starte Hauptstadt-Racer (Teheran) ..."
python3 -m game.main
