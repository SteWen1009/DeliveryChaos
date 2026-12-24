# Delivery Chaos (Godot 4.7)

**Bombenkurier mit Einkaufswagen.** Auf einem alten Industriehof liegen immer drei scharfe Bomben. Lade sie in deinen
Einkaufswagen und bring jede zur Station mit der passenden Zahl – die mit der kürzesten Zündzeit zuerst.
Es gibt keine Rundenzeit: Gezählt wird, **wie viele Bomben du schaffst, bis eine hochgeht**. Allein oder online mit bis zu 5 Teilnehmern.

| | |
|---|---|
| ![Mit einer Bombe unterwegs](docs/spiel.jpg) | ![Explosion](docs/explosion.jpg) |
| ![Ego-Ansicht](docs/ego.jpg) | ![Regalhalle](docs/regalhalle.jpg) |

## Starten (Windows)
**`start.bat` doppelklicken – mehr ist nicht nötig.**
- Ist Godot nicht vorhanden, lädt `start.bat` es **einmalig automatisch** herunter (offizielle Version 4.7.2 von
  github.com/godotengine, ca. 86 MB, mit SHA-512-Prüfung) und legt es in den Ordner `godot\` neben der Datei. Dafür braucht man Internet.
- Beim allerersten Start und nach jedem Update richtet das Spiel sich selbst ein (1–3 Minuten, Modelle und Texturen werden umgewandelt),
  danach startet es sofort.
- Beim **ersten Start** fragt das Spiel nach deinem **Fahrernamen** (Pflicht, mit Bildschirmtastatur für den Controller). Der Name wird nur lokal bei dir
  gespeichert, nie im Repo; später im Menü unter „Dein Name“ änderbar.
- Ohne Internet: `Godot_v4.7.2-stable_win64.exe` von godotengine.org selbst in den Ordner `godot\` legen.

## Steuerung
| Aktion | Tastatur | Controller |
|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT |
| Lenken (auch im Stand) | A / D | linker Stick |
| Springen | Leertaste | A |
| Bombe abstellen | E oder Q | B |
| Kamera wechseln | C | Y |
| Umschauen | Maustaste halten | rechter Stick |
| Aufstellen / zurücksetzen | R | X |
| Pause-Menü | Esc | Menü-Taste (drei Striche) |
| Minikarte umschalten | N | Back (Ansicht-Taste) |
| Musik an/aus | M | – |
| Bildrate | F3 | – |

## Grafik einstellen
Hauptmenü → **Einstellungen** → Reiter **Grafik**. Oben eine **Voreinstellung** (Niedrig / Mittel / Hoch / Ultra), darunter sechs
zusammengefasste Zeilen, die sich **einzeln** ändern lassen (dann steht oben „Eigene“):
**Texturen & Details**, **Schatten** (mit Kontaktschatten), **Globale Beleuchtung (SDFGI)**, **Volumennebel**,
**Reflexionen & Bloom** und **Bildschärfe** (Kantenglättung + Render-Auflösung).
So kann ein Laptop z. B. Texturen auf *Hoch* und Licht auf *Aus/Niedrig* fahren, ein starker PC alles auf *Ultra*.
SDFGI und Volumennebel gibt es in fünf Stufen (Aus bis Ultra) und sind auf *Niedrig/Mittel* dezent.
Im Menü werden Texturen, Schatten und Kantenglättung immer mindestens auf *Hoch* gezeichnet, Licht und Nebel bleiben wie eingestellt.

## Regeln
- Es liegen immer **3 Bomben** auf dem Hof (Dynamit, C4, Kugelbombe, Seemine, Fliegerbombe, Gasflasche, Benzinkanister). Jede hat einen eigenen
  **Zünder** und eine **Zielstation (1–8)**. Oben im Bild laufen ihre Uhren, dazu gibt es Marker in der Welt und auf der Minikarte – welche als nächste platzt, musst du selbst im Blick behalten.
- **Drüberfahren** lädt die Bombe ein, auf das Feld der Station fahren entschärft sie in der Sprengkammer. Danach erscheint sofort eine neue.
- Läuft **ein** Zünder ab, ist die Runde vorbei. Der Zünder läuft auch im Wagen weiter.
- Jede neue Bombe hat **weniger Zündzeit**. Im Mehrspieler wählt der Host die Stufe: Leicht, Normal, Schwer oder Wahnsinn.
- **Punkte:** 1 pro Bombe, +1 für jede dritte in richtiger Reihenfolge am Stück, +1 bei Lieferung in den letzten 5 Sekunden.
- **Kühlspray** taucht ab und zu auf und friert deine Zünder 6 Sekunden ein. **Boost-Felder** und Rampen geben Schub.
- Harter Aufprall (≥ 9 m/s) wirft die Bombe aus dem Wagen. Mit **E** stellst du sie selbst ab, wenn eine andere dringender ist.

## Der Hof
Regalhalle (die letzten Hochregale), Containerterminal mit Portalkran, Fabrikfassade, Silos, Röhrenlager, Verladerampe,
Kreisverkehr und eine erhöhte Plattform mit Rampen in der Mitte. Gebaut in `scripts/world/yard.gd`.

## Bestenliste
Hauptmenü → **Bestenliste**. Sie zählt den Einzelspieler. **Jeder Fahrername ist eine eigene Person** und steht mit seinem besten
Ergebnis drin (mehr Bomben, bei Gleichstand mehr Punkte). Wer sich verbessert, rückt nach oben; nach jeder Runde
siehst du deinen Platz. Groß-/Kleinschreibung macht keinen neuen Namen. Gespeichert wird nur lokal auf diesem Rechner.

## Mehrspieler (online, ohne Router-Einstellungen)
Hauptmenü → **Mehrspieler** → *Spiel erstellen* oder *Spiel beitreten*.
- **Miteinander:** alle räumen denselben Vorrat an Bomben. Geht irgendeine hoch, ist für das ganze Team Schluss.
- **Gegeneinander:** jeder hat seine eigenen drei Bomben. Wem eine hochgeht, der ist raus – der Letzte gewinnt.
- Bis zu **5 Teilnehmer** (Menschen + Computergegner). Der Host stellt im Warteraum Modus, Computergegner (jeder Name nur einmal),
  Schwierigkeit ein; jede Farbe gibt es nur einmal.
- Beitreten mit **Spielcode** (z. B. `HK7Q2D`) oder aus der **Liste offener Spiele**.
- Verbindung über kostenlose öffentliche MQTT-Server (HiveMQ, EMQX, Mosquitto, Port 1883). In Netzen, die Port 1883 sperren
  (Schule, Firma), geht das nicht. Spielcodes nicht öffentlich posten.
- Der Host rechnet alle Regeln (Bomben, Zünder, Punkte, Computergegner), jeder fährt seinen Wagen selbst.

## Controller (Xbox)
Alle Menüs (auch Lobby, Einstellungen, Pause, Ergebnis): Steuerkreuz/linker Stick wählen, **A** bestätigen, **B** zurück. Den Spielcode kann man mit der Bildschirmtastatur eintippen. Im Spiel: **RT** Gas, **LT** Bremse/Rückwärts, linker Stick lenken,
**A** springen, **Y** Kamera, rechter Stick umsehen, **X** zurücksetzen, **Menü-Taste** (die mit den drei Strichen) öffnet das Pause-Menü, **Back** (Ansicht-Taste) schaltet die Minikarte um. Der Controller **vibriert** bei Aufprall, Landung, Sprung, Boost, Bombe aufnehmen/abliefern/verlieren, Explosion
und Countdown, dazu ein leises Rattern beim schnellen Fahren und Driften. Einstellungen → **Steuerung**: Vibration an/aus und Stärke.

## Musik und Töne
`assets/audio/Music.mp3` (freie Musik) läuft im Menü und in der Runde, **M** schaltet sie stumm.
Effekte liegen in `assets/audio/sfx/` (teils mit `tools/make_sfx.py` erzeugt), die übrigen Klänge erzeugt `scripts/core/synth.gd` selbst.
Herkunft aller Modelle, Texturen und Klänge: `CREDITS.md`.

## Tests
```
python tools/mini_broker.py 18830                                           # lokaler Test-Broker
Godot_console.exe --headless --path . -- --broker 127.0.0.1:18830 --mp-host 1 1 2 <Ordner>   # Host (Modus 0/1, Bots, Menschen)
Godot_console.exe --headless --path . -- --broker 127.0.0.1:18830 --mp-join <Ordner>        # Mitspieler
Godot_console.exe --path . --resolution 1600x900 -- --test-shots <Ordner>   # Screenshots + [WH]-Log
Godot_console.exe --path . -- --test-shots <Ordner> --perf --quality 1       # Bildrate (Voreinstellung 0-3)
DC_GFX="gi=2,fog=1" Godot_console.exe --path . -- --test-shots <Ordner> --look   # einzelne Grafikwerte (tex, detail, shadow, gi, fog, ao, ssr, bloom, aa, res)
```
`DC_PLAY=<Sekunden>` lässt dabei einen Autopiloten eine Runde spielen, `DC_SIM=<Stufe 0-3>` misst ohne Bilder, wie weit er kommt
(mit `--headless --fixed-fps 60` in Sekunden). **Nach neuen oder geänderten Assets die Nummer in `version.txt` erhöhen** – dann
richtet `start.bat` das Projekt beim nächsten Start neu ein.

Details zum Gesamtprojekt: `ANGABE.md`.
