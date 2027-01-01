# Hauptstadt-Racer für Android

Modernes 3D-Spiel (Godot 4.7, Vulkan) mit zwei Spielarten in Teheran, Wien und Berlin, bei Tag, Abend oder Nacht.
Das Python-Spiel im Hauptordner bleibt davon unberührt.

- **Rennen:** sechs Autos, drei Schwierigkeiten, Drift, Rechen-Turbo (Aufgabe lösen zündet den Turbo). Lenken mit Tasten, Lenkrad oder Neigen.
- **Hubschrauber:** auf zwölf Hochhäusern landen. Jedes zeigt einen persischen Buchstaben oder ein Wort; nach der Landung erscheinen Bild, Schrift, Umschrift und deutsche Bedeutung, dazu die Aussprache. Acht richtige Landungen sind eine Runde.

## Aufbau

| Pfad | Inhalt |
|---|---|
| `scripts/` | `race.gd` Rennen, `car.gd` Fahrphysik, `flight.gd` Hubschrauber, `track.gd` baut Strecke und Stadt, `persian.gd` Wörter und Aussprache, `menu.gd`, `hud.gd`, `flight_hud.gd` |
| `assets/tracks/*.json` | Streckenverlauf und Stadtmerkmale, von Hand änderbar |
| `tools/*.py` | erzeugen Texturen, Modelle und Töne neu (Blender-Modul `bpy`, numpy, scipy, Pillow) |
| `test/shots.gd` | Testläufe mit Bildern und Mehrfinger-Bedienung |

## Persische Buchstaben

Buchstaben-Figuren, Bilder und Stimme stammen aus dem privaten Repo `persische-buchstaben-android` und liegen deshalb nicht in diesem öffentlichen Repo. Ohne sie startet das Spiel ohne Hubschrauber-Modus. Übernehmen:

    python tools/persisch_holen.py <ordner persische-buchstaben-android>
    godot --path . -- hpreview tehran day /tmp/tehran_heli n=3    # Vorschaubild, als assets/ui/tehran_heli.jpg ablegen (ebenso vienna, berlin)

## Bauen und testen

    tools/apk_bauen.sh <godot> <keystore> <alias> <passwort> hauptstadt-racer.apk
    godot --path . -- touch berlin day /tmp/test          # Bedienung
    godot --path . -- race vienna sunset /tmp/test laps=1  # Rennen mit Bildern
    godot --path . -- heli tehran day /tmp/test            # Hubschrauber mit Bildern

Die APK ist für 64-Bit-Geräte (arm64) ab Android 7. Updates müssen mit demselben Schlüssel signiert sein; er gehört nicht ins Repo.

## Quellen

- Automodell: [Car Concept](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept), © 2022 Darmstadt Graphics Group, von Eric Chadwick, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); verändert (vereinfacht, Logos entfernt, neue Materialien)
- Materialien und Himmel: [ambientCG](https://ambientcg.com) (CC0)
- Wortbilder: Noto Emoji (Apache 2.0). Stimme: Piper `fa_IR-ganji-medium` (CC0)
- Schriften: Barlow und Vazirmatn (OFL 1.1). Engine: Godot (MIT)
- Gebäude, Wahrzeichen, Hubschrauber, Geräusche und Musik: eigens für das Spiel erzeugt
