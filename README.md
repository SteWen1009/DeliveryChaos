# Delivery Chaos (Godot 4.7)

**Bombenkurier.** Auf der Karte liegen immer drei scharfe Bomben. Lade sie auf deinen Wagen und bring jede zur Station mit
der passenden Zahl – die mit der kürzesten Zündzeit zuerst. Es gibt keine Rundenzeit: Gezählt wird, **wie viele Bomben du
schaffst, bis eine hochgeht**. Vier Karten, fünf Wagen, zwei Figuren, 34 Kopfbedeckungen zum Freischalten, eine Bestenliste je Karte – und ein Mehrspieler über Steam für bis zu fünf Leute.

| | |
|---|---|
| ![Industriehof](docs/spiel.jpg) | ![Lagerhalle](docs/lagerhalle.jpg) |
| ![Goldmine](docs/goldmine.jpg) | ![Bergdorf](docs/bergdorf.jpg) |
| ![Explosion](docs/explosion.jpg) | ![Ego-Ansicht](docs/ego.jpg) |

![Die fünf Wagen](docs/wagen.jpg)

![Kopfbedeckungen](docs/kopfbedeckungen.jpg)

![Mehrspieler](docs/mehrspieler.jpg)

## Starten (Windows)
**`DeliveryChaos.bat` doppelklicken – mehr ist nicht nötig.**
- Ist Godot nicht vorhanden, lädt `DeliveryChaos.bat` es **einmalig automatisch** herunter (offizielle Version 4.7.2 von
  github.com/godotengine, ca. 86 MB, mit SHA-512-Prüfung) und legt es in den Ordner `godot\` neben der Datei. Dafür braucht man Internet.
- Beim allerersten Start und nach jedem Update richtet das Spiel sich selbst ein (1–3 Minuten, Modelle und Texturen werden umgewandelt),
  danach startet es sofort.
- Beim **ersten Start** fragt das Spiel nach deinem **Fahrernamen** (Pflicht, mit Bildschirmtastatur für den Controller). Damit stehst du in der Online-Bestenliste, jeder Name
  ist nur einmal vergeben. Er steht nie im Repo und ist später im Hauptmenü mit einem Klick auf den Namen änderbar.
- Das Spiel startet im **Vollbild**. Auf Fenster umstellen: **Einstellungen → Anzeige → Anzeigemodus**.
- Ohne Internet: `Godot_v4.7.2-stable_win64.exe` von godotengine.org selbst in den Ordner `godot\` legen.

## Steuerung
Im Spiel nachzulesen unter **Einstellungen → Steuerung**, auch aus der Pause heraus.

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
| FPS anzeigen | F3 | – |

## Grafik einstellen
Hauptmenü → **Einstellungen** → Reiter **Grafik**. Oben eine **Voreinstellung** (Niedrig / Mittel / Hoch / Ultra), darunter sechs
zusammengefasste Zeilen, die sich **einzeln** ändern lassen (dann steht oben „Eigene“):
**Texturen & Details**, **Schatten** (mit Kontaktschatten), **Globale Beleuchtung (SDFGI)**, **Volumennebel**,
**Reflexionen & Bloom** und **Bildschärfe** (Kantenglättung + Render-Auflösung).
So kann ein Laptop z. B. Texturen auf *Hoch* und Licht auf *Aus/Niedrig* fahren, ein starker PC alles auf *Ultra*.
SDFGI und Volumennebel gibt es in fünf Stufen (Aus bis Ultra) und sind auf *Niedrig/Mittel* dezent.
Im Menü werden Texturen, Schatten und Kantenglättung immer mindestens auf *Hoch* gezeichnet, Licht und Nebel bleiben wie eingestellt.

## Anzeige und Ton
- Reiter **Anzeige:** Vollbild oder Fenster, vertikale Synchronisierung, **FPS anzeigen** (ab Werk aus, steht dann oben rechts), Minikarte.
- Reiter **Ton:** **Gesamtlautstärke** für alles, darunter Musik, Effekte und Wagen & Figur einzeln.
- Beides geht auch mitten in der Runde: Pause → **Einstellungen**. Grafik lässt sich nur im Hauptmenü ändern.

## Regeln
- Es liegen immer **3 Bomben** auf der Karte (Dynamit, C4, Kugelbombe, Seemine, Fliegerbombe, Gasflasche, Benzinkanister). Jede hat einen eigenen
  **Zünder** und eine **Zielstation (1–8)**. Oben im Bild laufen ihre Uhren, dazu gibt es Marker in der Welt und auf der Minikarte – welche als nächste platzt, musst du selbst im Blick behalten.
- **Drüberfahren** lädt die Bombe ein, auf das Feld der Station fahren entschärft sie in der Sprengkammer. Danach erscheint sofort eine neue.
- Läuft **ein** Zünder ab, ist die Runde vorbei. Der Zünder läuft auch im Wagen weiter.
- Im Einzelspieler legt **ein einziger riesiger Knall** die halbe Karte in Trümmer (rund 60 m Durchmesser): Häuser zerbersten in Balken, Bretter und Mauerbrocken, Bleche
  und Träger verbiegen sich, Regale knicken ein, Dächer stürzen herunter, Schnee stiebt weg, dazu Staubwalze, Rauchsäule, Krater und Brände. Das Ergebnis kommt nach etwa 8 Sekunden,
  mit **Leertaste/Enter/A** geht es nach 2 Sekunden schneller (`scripts/fx/wreck.gd`, `shatter.gd` zerlegt die Bauwerke, `shaders/debris.gdshader` lässt den Kleinkram fliegen).
- Im **Mehrspieler** bleibt die Explosion kleiner, damit die anderen weiterfahren können: Kisten, Laternen und Schilder fliegen weg, Fenster bersten, Lampen fallen aus.
- Jede neue Bombe hat **weniger Zündzeit**: Am Anfang sind es rund 95 Sekunden, am Ende nur noch 26. In Goldmine und Bergdorf
  brennen sie wegen der Umwege etwas länger (22 % und 12 %, `Maps.detour()`).
- **Punkte:** 1 pro Bombe, +1 für jede dritte in richtiger Reihenfolge am Stück, +1 bei Lieferung in den letzten 5 Sekunden.
- **Kühlspray** taucht ab und zu auf und friert deine Zünder 6 Sekunden ein. **Boost-Felder** und Rampen geben Schub.
- Ein harter Aufprall wirft die Bombe vom Wagen (wie hart, hängt vom Wagen ab). Mit **E** stellst du sie selbst ab, wenn eine andere dringender ist.

## Mehrspieler (über Steam)
Hauptmenü → **Mehrspieler**. Bis zu **5 Spieler**, **5 Minuten**: Wer die meisten Bomben abliefert, gewinnt (bei Gleichstand zählen die Punkte).
- Jeder hat **eigene Bomben**, die der anderen sieht man nicht. Die Wagen der anderen fahren mit, man kann sie rammen.
- Geht dir eine Bombe hoch, bist du **raus** und schaust den anderen zu (links/rechts wechselt). Bleibt nur einer übrig, hat er sofort gewonnen.
- Diese Runden zählen **nicht** für die Bestenliste.

**So kommt man zusammen:** Alle starten Steam und Delivery Chaos (gleiche Version). Einer klickt auf **Neue Runde erstellen** und lädt rechts seine
Steam-Freunde ein. Die anderen nehmen die Einladung in Steam an oder gehen im Spiel auf **Mehrspieler → Beitreten**. Der Gastgeber wählt die Karte und startet.

**Spacewar:** Das Spiel hat keine eigene Steam-Seite und benutzt deshalb Steams Testzugang (App-ID 480). Steam zeigt darum „Spacewar“ als laufendes Spiel an, und wer
eingeladen wird, muss Delivery Chaos **schon offen haben**. Mit einer eigenen App-ID (Steam Direct, einmalig rund 100 US-Dollar) fiele beides weg, geändert würde nur
`APP_ID` in `scripts/net/steam_link.gd`.

Technik: `scripts/net/net.gd` (Lobby, Runde, Ergebnis), `steam_link.gd` (GodotSteam), `remote_cart.gd` (fremde Wagen), `scripts/game/versus_game.gd`, `versus_hud.gd`, `scripts/ui/lobby_screen.gd`.
Jeder rechnet seinen Wagen und seine Bomben selbst und meldet Bewegung und Spielstand. Nur Windows; ohne Steam läuft alles andere normal.

## Karten
Hauptmenü → **Spielen** → Karte wählen.
- **Industriehof:** draußen in der Abendsonne. Containerterminal mit Portalkran, Fabrikfassade, Silos, Röhrenlager, Baustelle,
  Kreisverkehr mit Wasserturm und eine Plattform mit Rampen (`scripts/world/yard.gd`).
- **Lagerhalle:** drinnen im Logistikzentrum. Hochregale, Förderbänder mit Wendelrutsche, Kühlhaus mit glattem Boden, Laderampen,
  Leitstand und fahrende Transportroboter, die vor dir bremsen (`scripts/world/warehouse.gd`).
- **Goldmine:** ein ausgehöhlter Berg in der Wüste. Zwei riesige Hallen mit Goldadern in Wänden und Decke, Goldhaufen, volle Loren,
  Schatztruhe, Gerüste und Flutlicht. Davor Bach mit Goldwäsche, Förderturm, Saloon, Goldamt und eine Grubenbahn quer durch den Berg
  (`scripts/world/mine.gd`, `gold_kit.gd`, `ore_train.gd`; den Berg formt `tools/goldberg.py`).
- **Bergdorf:** Winterabend in den Alpen, es schneit. Chalets, Kirche, Dorfplatz mit leuchtender Tanne, überdachte Brücke, Seilbahn, Rodelhügel
  und spiegelglattes Eis auf Teich und Bach: kaum Halt, fast keine Bremse, dafür Pirouetten. Der Schnee bleibt griffig (`scripts/world/village.gd`, `gondolas.gd`).

Boden und Umland der beiden kommen aus `terrain.gd` (Höhenfeld), Häuser und Kleinteile aus `land_kit.gd`.

## Wagen
Im Hauptmenü mit ◀ ▶ (Klick, Pfeiltasten oder Steuerkreuz) aussuchen. Alle sind etwa gleich stark, fahren sich aber anders:

| Wagen | Stärke | Schwäche |
|---|---|---|
| **Einkaufswagen** | kann alles gleich gut | – |
| **Hubwagen** | beste Haftung und Bremse, die Bombe sitzt am festesten | langsamster Wagen, springt kaum |
| **Schubkarre** | am wendigsten, legt sich tief in die Kurve | rutscht leichter |
| **Sackkarre** | beschleunigt am schnellsten, springt am höchsten | verliert die Bombe am leichtesten |
| **Bollerwagen** | höchstes Tempo | braucht Platz zum Lenken und Bremsen |

Die Werte stehen in `scripts/cart/carts.gd`, die Modelle daneben (`cart_model.gd`, `pallet_jack.gd`, `wheelbarrow.gd`, `hand_truck.gd`, `wagon.gd`).

## Charakter
Name und Farbe stellt man direkt im Hauptmenü ein, alles andere unter **Charakter**: **♂ Mann / ♀ Frau**, eine von acht **Hautfarben** und die **Kopfbedeckung**.
Die Felder stehen immer links, rechts sieht man die Figur live. Dahinter wechselt alle 10 Sekunden die Karte.

- Am Anfang trägt man nichts auf dem Kopf. **Jede abgelieferte Bombe zählt**, auf allen Karten und auch im Mehrspieler, und schaltet nach und nach **34 Kopfbedeckungen** frei:
  vom Bauhelm (2 Bomben) über Kochmütze, Krone, Papiertüte und Quietscheente bis zu Hai, Elefantenhut und Bombenkopf (600).
- Beim Durchblättern probiert die Figur alles gleich an. Noch mal drücken legt die Kopfbedeckung wieder ab.
- Der Stand liegt nur auf dem eigenen PC (`user://fortschritt.cfg`), im ZIP zum Weitergeben ist nichts freigeschaltet.

Technik: `scripts/cart/rider.gd` (Figuren), `hats.gd` (Liste, Schwellen und Bau), `hat.gd` (Wackeln), `scripts/core/progress.gd` (Zähler), `skin_tone.gd` (Hautfarben), `scripts/ui/character_screen.gd`, `gender_row.gd`, `swatch_row.gd`; das Netz der Frau baut `tools/frau_bauen.gd`.
Vorschaubilder nach Änderungen neu rendern: `tools/hut_bilder.gd`.

## Bestenliste
Hauptmenü → **Bestenliste**, für **jede Karte eine eigene** (LB/RB wechselt). **Jeder Fahrername ist eine eigene Person** und steht
mit seinem besten Ergebnis drin (mehr Bomben, bei Gleichstand mehr Punkte). Wer sich verbessert, rückt nach oben; nach jeder Runde
siehst du deinen Platz. Groß-/Kleinschreibung macht keinen neuen Namen. 

Die Liste ist **online und für alle gleich**. Abgeglichen wird beim Start, nach jeder Runde und beim Öffnen der Bestenliste. Ohne Internet
läuft das Spiel normal weiter, dein Ergebnis geht beim nächsten Mal hinaus. Hochgeladen werden nur Name, Bomben, Punkte, Zeit, Rundenzahl und Datum.
Ein Name gehört dem Rechner, der ihn zuerst benutzt; auf einem zweiten Rechner brauchst du einen anderen.

Technik: Firebase Realtime Database, Projekt `delivery-chaos-bomben`, Abgleich in `scripts/core/online.gd`, Regeln in `server/database.rules.json`
(hochladen mit `firebase deploy --only database` im Ordner `server`). Einträge löschen: Firebase-Konsole → Realtime Database → `scores`.
Die Regeln verhindern fremde Namen, schlechtere und unmögliche Ergebnisse; ein erfundenes, aber plausibles Ergebnis können sie nicht erkennen.

## Weitergeben
`tools/zip_bauen.sh` baut aus dem letzten Commit `build/DeliveryChaos.zip`. Entpacken, `DeliveryChaos.bat` doppelklicken, fertig (Windows 64 Bit).

## Controller (Xbox und Nintendo)
Alle Menüs (auch Karten- und Wagenauswahl, Einstellungen, Pause, Ergebnis): Steuerkreuz/linker Stick wählen, **A** bestätigen, **B** zurück, **LB/RB** Reiter wechseln. Gedrückt halten läuft weiter. Die passenden Knöpfe stehen direkt auf den Feldern, sobald du den Controller benutzt; mit der Maus ist nur markiert, worüber der Zeiger steht. Den Namen kann man mit der Bildschirmtastatur eintippen (**X** löscht, **Y** Leerzeichen). Im Spiel: **RT** Gas, **LT** Bremse/Rückwärts, linker Stick lenken,
**A** springen, **Y** Kamera, rechter Stick umsehen, **X** zurücksetzen, **Menü-Taste** (die mit den drei Strichen) öffnet das Pause-Menü, **Back** (Ansicht-Taste) schaltet die Minikarte um. Der Controller **vibriert** bei Aufprall, Landung, Sprung, Boost, Bombe aufnehmen/abliefern/verlieren, Explosion
und Countdown, dazu ein leises Rattern beim schnellen Fahren und Driften. Einstellungen → **Steuerung**: Vibration an/aus und Stärke.

**Nintendo (Switch Pro Controller, Joy-Con-Paar):** wird erkannt, dann stehen überall die Nintendo-Knöpfe. Im Menü bestätigt **A** (rechts) und **B** (unten) geht zurück.
In der Runde zählt die Lage: **B** (unten) springt, **A** (rechts) stellt die Bombe ab, **Y** (links) stellt den Wagen auf, **X** (oben) wechselt die Kamera, **ZR/ZL** Gas und Bremse,
**+** Pause. Wird er falsch erkannt: Einstellungen → Steuerung → **Knöpfe anzeigen wie**.

## Musik und Töne
`assets/audio/Music.mp3` (freie Musik) läuft im Menü und in der Runde, **M** schaltet sie stumm.
Effekte liegen in `assets/audio/sfx/` (teils mit `tools/make_sfx.py` erzeugt), die übrigen Klänge erzeugt `scripts/core/synth.gd` selbst.
Herkunft aller Modelle, Texturen und Klänge: `CREDITS.md`.

## Tests
```
Godot_console.exe --path . --resolution 1600x900 -- --test-shots <Ordner>   # Screenshots + [WH]-Log
Godot_console.exe --path . -- --test-shots <Ordner> --perf --quality 1       # Bildrate (Voreinstellung 0-3)
DC_GFX="gi=2,fog=1" Godot_console.exe --path . -- --test-shots <Ordner> --look   # einzelne Grafikwerte (tex, detail, shadow, gi, fog, ao, ssr, bloom, aa, res)
```
`DC_PLAY=<Sekunden>` lässt dabei einen Autopiloten eine Runde spielen, `DC_MAP=0…3` wählt die Karte, `DC_CART=0…4` den Wagen, `DC_SIDE=1` filmt
von der Seite. `DC_SIM=1` misst mit `--headless --fixed-fps 60` ohne Bilder, wie weit der Autopilot kommt. Tests ändern nie deine Einstellungen.
`DC_WRECK=<0–9>` zündet eine Bombe an einem Platz mit viel (0) oder wenig (9) Kram ringsum, `DC_HATS=1` prüft Figur und Kopfbedeckungen, `DC_HATS=wechsel` den Kartenwechsel im Menü,
`DC_TOTAL=<Zahl>` tut so, als wären so viele Bomben abgeliefert, `DC_HAT=<Kürzel>` und `DC_WOMAN=1` wählen das Aussehen.
Mehrspieler ohne Steam testen: `python tools/lobby_test.py 8800` starten, dann mehrere Spiele mit `DC_LOBBY=host:2` bzw. `DC_LOBBY=join` und `-- --test-shots <Ordner> --relay 8800 --relay-id <1, 2, …>`.
**Nach neuen oder geänderten Assets die Nummer in `version.txt` erhöhen** – dann
richtet `DeliveryChaos.bat` das Projekt beim nächsten Start neu ein.

Details zum Gesamtprojekt: `ANGABE.md`.
