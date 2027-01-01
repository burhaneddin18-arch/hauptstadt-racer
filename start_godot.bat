@echo off
cd /d "%~dp0"

if not exist ".venv" (
    echo Erstelle Python-Umgebung ^(.venv^) ...
    python -m venv .venv
)
call .venv\Scripts\activate.bat
pip install -q aiohttp numpy qrcode[pil] cryptography sounddevice pygame-ce

echo Starte Handy- ^& QR-Code-Bruecke in eigenem Fenster ...
start "Hauptstadt-Racer QR-Bruecke" cmd /c "call .venv\Scripts\activate.bat && python server/godot_bridge.py"

timeout /t 2 /nobreak >nul

where godot4 >nul 2>nul
if %errorlevel%==0 (
    godot4 --path godot
    exit /b 0
)

where godot >nul 2>nul
if %errorlevel%==0 (
    godot --path godot
    exit /b 0
)

echo.
echo Godot 4 wurde nicht automatisch gefunden.
echo Oeffne Godot 4 -> Importieren -> godot\project.godot und druecke F5!
echo Die QR-Code-Bruecke laeuft bereits im zweiten Fenster.
pause
