@echo off
cd /d "%~dp0"

if not exist ".venv" (
    echo Erstelle Python-Umgebung ^(.venv^) ...
    python -m venv .venv
)

call .venv\Scripts\activate.bat
echo Installiere/pruefe Pakete ...
pip install -q -r requirements.txt

echo Starte Hauptstadt-Racer ^(Teheran^) ...
python -m game.main
pause
