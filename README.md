# TischRacer MR

Mixed-Reality-Rennspiel für die **Meta Quest 3S**: 1:50-Autos fahren auf deinem echten Tisch, gesteuert mit den Touch-Controllern. Im Stil von Carrera Hybrid, DR!FT und dem Online-Simulator NanoRacer.

![Rennen auf dem Tisch](docs/rennen.jpg)

| | |
|---|---|
| ![Achter mit Brücke](docs/bruecke.jpg) | ![Boxengasse und Brücke](docs/bergundtal.jpg) |
| ![Streckenbaukasten](docs/baukasten.jpg) | ![Boxenstopp](docs/box.jpg) |

*Die Bilder stammen aus dem Bildschirmtest mit künstlichem Tisch. Auf der Quest siehst du stattdessen dein Zimmer.*

## Installieren

1. Entwicklermodus der Quest in der Meta-Horizon-App einschalten.
2. APK aus den [Releases](../../releases) laden und mit SideQuest oder `adb install -r TischRacerMR.apk` installieren.
3. Auf der Quest unter Apps → „Unbekannte Quellen“ → **TischRacer MR** starten.

Ab Version 1.1.0 meldet die App neue Versionen selbst: oben im Hauptmenü auf **UPDATE** tippen. Dafür fragt sie beim Start die Releases dieses Repos bei GitHub ab, andere Daten werden nicht übertragen.

## Strecke aufstellen

Im Menü **Tisch / Position**:

- **3-Punkt-Messung** (am genauesten): Rechten Controller nacheinander an drei Stellen flach auflegen und jeweils **A** drücken. Die Strecke übernimmt Höhe und Neigung.
- **Auf den Boden** oder **Tisch suchen** nutzt den Raum-Scan der Quest.
- Schnell: Controller auf die Fläche legen und **A** drücken.
- **Höhe ± 1 / 5 mm** gleicht den Rest aus und wird für die nächste Messung gemerkt.
- Grifftaste: verschieben und drehen. Beide Grifftasten: Größe. Bei „Höhe fixiert“ bleibt die Strecke dabei auf der Fläche.

## Eigene Strecken bauen

Im Hauptmenü **Eigenbau → Neue Strecke bauen**. Neue Teile kommen hinter das blau markierte Teil. Auf ein Teil zeigen und Trigger drücken wählt es aus, **A** wiederholt das letzte Teil, **Automatisch schließen** sucht passende Teile bis zum Start.

Maße: Gerade 25 × 43,3 cm, Standardkurve 60° mit 37,5 cm Radius, weite Kurve 30° mit 112,5 cm Radius. Haarnadel, Steilkurve, Engstelle, Bodenwelle, Rampen, Boxengasse und halbe Gerade sind eigene Interpretationen ohne offizielle Maße.

## Gegner

Fünf Bots mit eigenem Charakter: Kurvenkönig (stark in Kurven), Boxenfuchs (macht kaum Fehler), Driftdachs (weite Linien), Vollgas-Vera (schnell auf Geraden) und Schikanen-Siggi (verteidigt hart). Wie ruppig es zugeht, stellst du unter **Steuerung & Optionen → Gegner fahren** ein. Windschatten gilt für alle, auch für dich.

## Boxenstopp

![Große Boxengasse auf Cerbelona](docs/boxengasse.jpg)

Im Baukasten gibt es drei Boxengassen, jeweils rechts oder links der Strecke:

| Größe | Länge | Boxen | Aufbau |
|---|---|---|---|
| Klein | 2 Geraden | 2 | Halt direkt in der Gasse |
| Mittel | 3 Geraden | 3 | Gasse mit eigenen Boxen daneben |
| Groß | 5 Geraden | 5 | lange Einfahrt, breiter Grünstreifen, eigene Boxen |

Originalstrecken: Cerbelona und Eifelcombo haben die große Gasse, Carlo und Twin die mittlere, Heckenhoim und Strandvoort die kleine. Auf Downunder und Hymat ist kein Platz, dort liegen Haltefelder am Streckenrand.

Mit **Sprit & Reifen** (Aus, Normal, Schnell) leeren sich Tank und Reifen. Durch die Einfahrt in die Boxengasse fahren (Tempolimit), in einer freien blauen Box anhalten, bis „Fertig“ erscheint. Weiche Reifen haben mehr Grip und halten kürzer, harte umgekehrt.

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
godot --headless --path . -s tools/aitest.gd     # Verhalten der Gegner messen
./tools/xrtest.sh                # Headset-Ablauf mit Monado simulieren
godot --headless --path . -s tools/updtest.gd    # Updater prüfen
```

Die APK baut auch GitHub Actions (Workflow „APK bauen“). Ohne Headset lässt sich das Spiel am PC mit Pfeiltasten und Maus testen.

`debug.keystore` ist absichtlich öffentlich (Passwort `android`), damit jede gebaute Version die vorige aktualisieren kann. Für eine Store-Veröffentlichung brauchst du einen eigenen, geheimen Schlüssel.

## Rechtliches

Inoffizielles Fanprojekt ohne Verbindung zu NanoRacer, Carrera, Sturmkind (DR!FT), Roll-Rennstrecke oder Die Ideallinie. Marken und Streckennamen gehören ihren Inhabern. Code, Automodelle, Texturen und Töne sind eigens für dieses Projekt erstellt. Schrift: Titillium Web (SIL OFL). Engine: Godot (MIT), Plugin: Godot OpenXR Vendors (MIT).
