# 🏎️ Hauptstadt-Racer (Python 3D Kinderspiel-Rennspiel)

Ein kinderfreundliches **3D-Rennspiel in Python** mit **sprechenden Autos** (beweglicher Mund & Augen mit Live-Lip-Sync), **echten Hauptstadt-Strecken** (Start: **Teheran** mit Azadi-Turm, Milad-Turm und Alborz-Gebirge), **natürlichen Motorengeräuschen**, **wählbarer oder eigener Musik** und einem **Samsung Note 20 als echtem Funk-Lenkrad**.

---

## ✨ Alle Funktionen im Überblick

* **Sprechende 3D-Rennautos:** Freundlicher roter Flitzer („Flitzer Rot“), blauer Rivale („Donner Blau“) und gelbes Auto mit blinzelnden Augen, die in die Kurve schauen, Scheinwerfern, Turbo-Flamme und einem **echten beweglichen Mund**, der sich live zur Stimme aus dem Handy-Mikrofon bewegt.
* **Echte Hauptstädte (erweiterbar über JSON):**
  * **Teheran (Startstadt):** Azadi-Turm, Milad-Turm, schneebedecktes Alborz-Gebirge, Platanenallee & Laternen
  * **Wien:** Stephansdom, Riesenrad im Prater, Wienerwald
  * **Berlin:** Brandenburger Tor, Fernsehturm
* **Vollbild & Kindersicherung:** In der **oberen rechten Ecke** gibt es einen kleinen, unauffälligen Punkt. Erst nach **3 Sekunden gedrückt halten** (Fortschrittsring) öffnet sich das Einstellungsmenü (auch per Taste `F10`).
* **Musik nach Wahl oder eigene Musik:**
  * 3 eingebaute Melodien (*Teheran Groove*, *Fröhliche Fahrt*, *Turbo-Rennen*) oder *Nur Naturgeräusche*
  * Eigene `.mp3` / `.wav` / `.ogg` Dateien einfach in den Ordner [`music/`](music/) legen – sie erscheinen automatisch im Menü.
* **Natürliche Geräusche:** Dynamischer Motorensound (steigt und fällt stufenlos mit dem Tempo), Reifenquietschen in Kurven, freundliche Hupe, Zusammenstoß-Ton, Turbo-Boost und Countdown.
* **Samsung Note 20 als Funk-Lenkrad (alle Sensoren genutzt!):**
  * **Gyroskop / Roll (links/rechts drehen):** Lenken (mit *Geradeaus-Reset*-Knopf)
  * **Neigung / Pitch (vor/zurück kippen):** Kamera-Winkel hoch/runter
  * **Multi-Touch auf der Gas-Fläche:** **2 Daumen** = Vollgas · **1 Daumen** = langsames Fahren / Halbgas · **0 Daumen** = ausrollen
  * **Mikrofon:** Live-Sprache ans Spiel senden → PC gibt die Stimme mit lustiger Auto-Klangfarbe aus & der **Auto-Mund spricht synchron**!
  * **Vibrationsmotor (Haptik):** Rückmeldung bei Bordstein, Boost, Hupe und falscher Rechenantwort
  * **Lichtsensor:** Schaltet bei dunklem Zimmer automatisch die Auto-Scheinwerfer ein
  * **Display-Wachhalten (WakeLock):** Handy schläft beim Fahren nicht ein
* **Mehrspieler (2 Handys) & Rennleitung von außen:**
  * **Spieler 1 & Spieler 2** verbinden jeweils ihr eigenes Handy über QR-Code
  * **Rennleitung / Eltern-Regie (`/director`):** Ein 3. Handy, Tablet oder Laptop kann das Rennen starten/pausieren, Stadt & Tageszeit wechseln, Regel-Nachrichten einblenden und **Rechenaufgaben** für einen Turbo-Boost schicken!
* **Rechen-Boosts für Kinder:** Einfache, mittlere oder schwere Rechenaufgaben (`+`, `−`, `×`) geben bei richtiger Antwort sofort **Turbo-Boost & Punkte**.

---

## 🌟 Godot 4 Version (Realistische 3D-Grafik + QR-Code-Startbildschirm)

Für **noch echtere Lichtstimmung, ACES-Tonemapping, 4K-Weichschatten, echte Scheinwerfer, PBR-Asphalt & große scannbare QR-Codes direkt auf dem Startbildschirm**:

1. **Godot 4.3+** herunterladen (kostenlos): https://godotengine.org/download/
2. **Starten:**
   * **Windows:** Doppelklick auf **`start_godot.bat`** (startet die Handy-QR-Brücke automatisch!)
   * **Linux:** `chmod +x start_godot.sh && ./start_godot.sh`
   * *Oder manuell:* In Godot **`godot/project.godot`** importieren → `F5` drücken (und `python server/godot_bridge.py` starten).
3. **Handy verbinden:** Einfach einen der **3 großen QR-Codes direkt auf dem Startbildschirm** mit dem **Samsung Note 20** scannen – sofort erscheint **„🟢 P1 Verbunden!“**!

---

## 🚀 Schnellstart (Python / Ursina Version)

### Linux
```bash
chmod +x start.sh
./start.sh
```

### Windows
Einfach **`start.bat`** doppelklicken.

> Beim ersten Start erstellt das Spiel automatisch eine lokale Python-Umgebung (`.venv`), installiert die Pakete aus `requirements.txt` und erzeugt ein lokales HTTPS-Zertifikat (`certs/`), damit Chrome auf dem Samsung Note 20 **Mikrofon & Bewegungssensoren** freigibt.

---

## 📱 Samsung Note 20 als Lenkrad koppeln

1. PC und Handy müssen im **selben WLAN** sein.
2. Im Spiel den **kleinen Punkt oben rechts 3 Sekunden gedrückt halten** (oder `F10`), um die **QR-Codes** und Links zu sehen:
   * Spieler 1: `https://<DEINE-PC-IP>:8443/?player=1`
   * Spieler 2: `https://<DEINE-PC-IP>:8443/?player=2`
   * Rennleitung / Eltern: `https://<DEINE-PC-IP>:8443/director`
3. Beim ersten Öffnen im Handy-Browser den Hinweis zum lokalen Zertifikat mit **„Erweitert → Weiter zu …“** bestätigen (nur einmal nötig, weil es dein eigener PC ist).
4. Auf **„Verbinden & Sensoren starten“** tippen und das Handy **quer** halten.

---

## ⌨️ Tastatur-Steuerung (zum schnellen Testen ohne Handy)

* `W` / `↑` : Gas geben
* `S` / `↓` : Bremsen
* `A` / `D` oder `←` / `→` : Lenken
* `Leertaste` : Hupen
* `M` : Sprechenden Auto-Mund testen
* `R` : Rechen-Boost-Aufgabe auslösen
* `F10` (oder Punkt oben rechts 3s halten) : Einstellungen & QR-Codes
* `Esc` : Beenden

---

## 🧪 Tests ausführen

```bash
python3 -m unittest discover -s tests -v
```

---

## 📁 Projektstruktur

```text
hauptstadt-racer/
├── config.json                 # Gespeicherte Einstellungen
├── requirements.txt            # Python-Pakete
├── start.sh / start.bat        # Starter für Linux & Windows
├── music/                      # Eigene MP3/WAV/OGG-Dateien hier ablegen
├── tracks/                     # Hauptstadt-Strecken (tehran.json, vienna.json, berlin.json)
├── game/
│   ├── main.py                 # 3D-Hauptspiel (Ursina Engine)
│   ├── car_model.py            # Sprechende 3D-Autos mit Augen & Lip-Sync-Mund
│   ├── world_builder.py        # Echte Stadt-Kulissen & Wahrzeichen
│   ├── audio_engine.py         # Motorensound, Melodien, eigene Musik & Live-Stimme
│   ├── math_challenge.py       # Rechenaufgaben für Turbo-Boosts
│   ├── state.py                # Thread-sicherer Spielzustand
│   ├── settings.py             # Config-, Strecken- & Musik-Loader
│   └── ui_overlay.py           # Vollbild-HUD, 3s-Long-Press-Punkt & Menü
├── server/
│   ├── certs.py                # Automatisches HTTPS-Zertifikat
│   ├── controller_server.py    # HTTPS + WebSocket-Server & QR-Codes
│   └── web/                    # Handy-Lenkrad (index.html, controller.js/css, director.html)
└── tests/
    └── test_core.py            # Automatisierte Tests
```
