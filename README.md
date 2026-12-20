# TischRacer MR

Mixed-Reality-Rennspiel für die **Meta Quest 3S**: 1:50-Autos fahren auf deinem echten Tisch, gesteuert mit den Touch-Controllern. Mit acht Strecken, Streckenbaukasten, Boxengasse, Tuning und Gegnern, die sich deinem Können anpassen.

![Rennen auf dem Tisch](docs/rennen.jpg)

| | |
|---|---|
| ![Viadukt](docs/bruecke.jpg) | ![Vulkania](docs/vulkania.jpg) |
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

Es gibt 23 Teile, darunter:

- **Schikane:** Die rot-weißen Curbs sind der kürzere Weg, aber rutschig. Der Knopf „Zuerst“ spiegelt sie.
- **Breite Kurve:** 120° mit Innen- und Außenlinie. Innen ist kürzer, außen nimmst du mehr Schwung mit.
- Brücke, Steilkurve, Haarnadel, Bodenwelle, Engstelle und drei Boxengassen.

## Gegner

Fünf Bots mit eigenem Charakter: Kurvenkönig (stark in Kurven), Boxenfuchs (macht kaum Fehler), Driftdachs (weite Linien), Vollgas-Vera (schnell auf Geraden) und Schikanen-Siggi (verteidigt hart). Wie ruppig es zugeht, stellst du unter **Steuerung & Optionen → Gegner fahren** ein. Windschatten gilt für alle, auch für dich.

Jeder Bot plant seine Boxenstopps selbst: Reifen, Runde und Anzahl der Stopps werden in jedem Rennen neu verteilt. Hängt einer lange fest, kommt er früher rein. Ist die Box voll, bleibt er noch eine Runde draußen. Kurz vor Schluss wird nur so viel getankt wie nötig.

Die **KI-Stärke** merkt sich das Spiel für jede Strecke einzeln. Sie hat fünf feste Stufen, dazu:

- **Automatisch:** Nach jedem Rennen fahren die Gegner etwas schneller oder langsamer, bis es spannend wird. Während des Rennens ändert sich nichts.
- **Eigene Stärke:** stufenlos per Schieberegler.

## Auto tunen

Fünf Regler je Fahrzeugklasse: Getriebe, Flügel, Bremsen, Lenkung und Motor. Jeder Vorteil kostet etwas, zum Beispiel Endtempo gegen Beschleunigung. Welche Abstimmung am besten ist, hängt von der Strecke ab.

## Boxenstopp

![Große Boxengasse auf Tannengrund](docs/boxengasse.jpg)

Im Baukasten gibt es drei Boxengassen, jeweils rechts oder links der Strecke:

| Größe | Länge | Boxen | Aufbau |
|---|---|---|---|
| Klein | 2 Geraden | 2 | Halt direkt in der Gasse |
| Mittel | 3 Geraden | 3 | Gasse mit eigenen Boxen daneben |
| Groß | 5 Geraden | 5 | lange Einfahrt, breiter Grünstreifen, eigene Boxen |

Jede der acht festen Strecken hat eine Boxengasse.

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

| Strecke | Landschaft | Größe | Länge |
|---|---|---|---|
| Tannengrund | Wald | 3 × 2 m | 8,6 m |
| Hafenring | Hafen | 3 × 2 m | 8,3 m |
| Dünenlauf | Sand | 3 × 2 m | 7,6 m |
| Frostbogen | Schnee und Eis | 3 × 2 m | 10,9 m |
| Vulkania | Lava | 4 × 2,67 m | 13,3 m |
| Albtraum | Wacholderheide | 4,4 × 3,2 m | 16,3 m |
| Viadukt | Acht mit Brücke | 4,3 × 1,4 m | 9,3 m |
| Steilwand | Steilkurven und Schikane | 3,8 × 1,7 m | 8,9 m |

Alle Strecken sind eigens für dieses Spiel entworfen. `tools/make_tracks.py` erzeugt die Matten, `tools/make_built.gd` die 3D-Strecken, `tools/bake_pit.gd` sucht den Platz für die Boxengasse.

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
godot --headless --path . -s tools/tunetest.gd   # Tuning-Balance prüfen
```

Die APK baut auch GitHub Actions (Workflow „APK bauen“). Ohne Headset lässt sich das Spiel am PC mit Pfeiltasten und Maus testen.

`debug.keystore` ist absichtlich öffentlich (Passwort `android`), damit jede gebaute Version die vorige aktualisieren kann. Für eine Store-Veröffentlichung brauchst du einen eigenen, geheimen Schlüssel.

## Rechtliches

Unabhängiges, kostenloses Hobbyprojekt. Strecken, Code, Automodelle, Texturen und Töne sind eigens für dieses Projekt erstellt. Schrift: Titillium Web (SIL OFL). Engine: Godot (MIT), Plugin: Godot OpenXR Vendors (MIT). Meta Quest ist eine Marke von Meta, es besteht keine Verbindung.
