# TischRacer MR

Mixed-Reality-Rennspiel für die **Meta Quest 3S**: 1:50-Autos fahren auf deinem echten Tisch, gesteuert mit den Touch-Controllern. Im Stil von Carrera Hybrid, DR!FT und dem Online-Simulator NanoRacer.

![Rennen auf dem Tisch](docs/rennen.jpg)

| | |
|---|---|
| ![Autos](docs/autos.jpg) | ![Menü](docs/menue.jpg) |

*Die Bilder stammen aus dem Bildschirmtest mit künstlichem Tisch. Auf der Quest siehst du stattdessen dein Zimmer.*

## Installieren

1. Entwicklermodus der Quest in der Meta-Horizon-App einschalten.
2. APK aus den [Releases](../../releases) laden und mit SideQuest oder `adb install -r TischRacerMR.apk` installieren.
3. Auf der Quest unter Apps → „Unbekannte Quellen“ → **TischRacer MR** starten.

## Strecke aufstellen

- Rechten Controller in der Mitte auf den Tisch legen und **A** drücken, oder
- **Tisch automatisch suchen** (braucht die Freigabe „Räumliche Daten“ und einen im Raum-Setup markierten Tisch).
- Grifftaste: verschieben und drehen. Beide Grifftasten: Größe. „Original 1:50“ legt die Matte in echter Größe auf den Boden.

## Steuerung

| Eingabe | Funktion |
|---|---|
| Rechter Trigger | Gas (stufenlos) |
| Linker Trigger | Bremse / Rückwärts |
| Linker Stick | Lenken (wahlweise „Lenkrad“ mit beiden Händen oder rechte Hand neigen) |
| A | Auto zurücksetzen |
| B / Y | Pause |

## Strecken

| Strecke | Größe | Länge |
|---|---|---|
| Heckenhoim | 3 × 2 m | 9,2 m |
| Strandvoort | 3 × 2 m | 9,2 m |
| Carlo del Monte | 3 × 2 m | 9,4 m |
| Down Under | 3 × 2 m | 10,6 m |
| HyMat Circuit | 3 × 2 m | 10,8 m |
| Cerbelona | 6,2 × 2,7 m (geschätzt) | 20,3 m |
| EifelCombo | 4,4 × 3,4 m (geschätzt) | 21,3 m |
| Twin Straights Raceway | 4 × 2,67 m | 16,3 m |

Die Verläufe sind nachgezeichnet, die Oberflächen komplett selbst erzeugt.

## Selbst bauen

Godot 4.6.3 mit Android-Export-Vorlagen, dann:

```bash
./tools/setup.sh                 # OpenXR-Plugin laden
godot --path . --import
godot --headless --path . -s tools/sim.gd        # Rundenzeiten aller Strecken prüfen
godot --path . -s tools/demo.gd -- --out=/tmp/x  # Testbilder ohne Headset
```

Die APK baut auch GitHub Actions (Workflow „APK bauen“). Ohne Headset lässt sich das Spiel am PC mit Pfeiltasten und Maus testen.

`debug.keystore` ist absichtlich öffentlich (Passwort `android`), damit jede gebaute Version die vorige aktualisieren kann. Für eine Store-Veröffentlichung brauchst du einen eigenen, geheimen Schlüssel.

## Rechtliches

Inoffizielles Fanprojekt ohne Verbindung zu NanoRacer, Carrera, Sturmkind (DR!FT), Roll-Rennstrecke oder Die Ideallinie. Marken und Streckennamen gehören ihren Inhabern. Code, Automodelle, Texturen und Töne sind eigens für dieses Projekt erstellt. Schrift: Titillium Web (SIL OFL). Engine: Godot (MIT), Plugin: Godot OpenXR Vendors (MIT).
