# Entwicklung

Notizen zum Aufbau, Testen und Veröffentlichen. Für Spieler gibt es die [README](../README.de.md).

## Veröffentlichen
Es gibt zwei Fassungen, beide liegen bei jeder Version auf GitHub unter „Releases“:

| Datei | Inhalt |
|---|---|
| `DeliveryChaos-Windows.zip` | `DeliveryChaos.exe`, `DeliveryChaos.pck` (Programm) und `data/*.pck` (Modelle, Texturen, Figuren), mit Updater |
| `DeliveryChaos-Folder.zip` | das Godot-Projekt mit `DeliveryChaos.bat`, ohne Updater |
| `update.json`, `update-*.gz` | liest der Updater im Spiel |

So geht eine neue Version:
1. Nummer in `version.txt` erhöhen, Neuigkeiten in `tools/neuigkeiten.json` (deutsch und englisch) eintragen, alles committen und pushen.
2. `python tools/release_bauen.py` baut alle Dateien in den Temp-Ordner und kopiert die beiden ZIPs nach `build/`.
3. `bash tools/release_hochladen.sh` lädt alles als neues Release `v<Nummer>` hoch (braucht `gh`).

Einmalig nötig: die Export-Vorlage `windows_release_x86_64.exe` von Godot 4.7.2 unter `godot/templates/`.

**Updater** (`scripts/core/updater.gd`): läuft nur in der .exe-Fassung. Er liest `update.json` vom neuesten Release, vergleicht die SHA-256-Summen mit den eigenen
Dateien, lädt nur Geändertes, prüft es, tauscht es aus und startet neu. Geht etwas schief, bleibt die alte Version. `scripts/core/boot.gd` lädt die Pakete und räumt nach
einem Update auf. Die Pakete werden immer gleich aufgeteilt: Ändert sich nur Code, ist das Update rund 1 MB groß.

## Sprachen
Die Texte stehen auf Deutsch im Code, die englischen in `scripts/core/lang_en.gd`. Feste Beschriftungen übersetzt Godot selbst, zusammengesetzte Texte laufen durch `L.t("…")`.
`python -X utf8 tools/texte_pruefen.py` meldet Texte ohne Übersetzung. Umgestellt wird unter Einstellungen → Anzeige, beim ersten Start entscheidet die Sprache von Windows.

## Extras und Gemeinheiten
- Extras: Kühlspray, Turbo, Magnet und Schutzschild. Sie geben keine Punkte.
- Gemeinheiten (nur Mehrspieler, aus Kisten mit „?“, einsetzen mit F oder RB): Ölfleck, Eisbombe, Zeitdieb.
- Die Einführung in der ersten Runde steht in `scripts/game/coach.gd`.

## Grafik einstellen
Hauptmenü → **Einstellungen** → Reiter **Grafik**. Oben eine **Voreinstellung** (Niedrig / Mittel / Hoch / Ultra), darunter sechs
zusammengefasste Zeilen, die sich **einzeln** ändern lassen (dann steht oben „Eigene“):
**Texturen & Details**, **Schatten** (mit Kontaktschatten), **Globale Beleuchtung (SDFGI)**, **Volumennebel**,
**Reflexionen & Bloom** und **Bildschärfe** (Kantenglättung + Render-Auflösung).
So kann ein Laptop z. B. Texturen auf *Hoch* und Licht auf *Aus/Niedrig* fahren, ein starker PC alles auf *Ultra*.
SDFGI und Volumennebel gibt es in fünf Stufen (Aus bis Ultra) und sind auf *Niedrig/Mittel* dezent.
Im Menü werden Texturen, Schatten und Kantenglättung immer mindestens auf *Hoch* gezeichnet, Licht und Nebel bleiben wie eingestellt.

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
`APP_ID` in `scripts/net/steam_host.gd`.

**Steam-Helfer:** Mit Steam spricht nicht das Spiel selbst, sondern ein zweiter, unsichtbarer Prozess desselben Programms (`--steam-helper`). Unter der Nummer 480 leitet
Steam nämlich jeden Controller über Steam Input um, sobald das Fenster des angemeldeten Programms vorne ist, und im Spiel kommt nichts mehr an. Der Helfer hat kein Fenster,
also bleibt der Controller beim Spiel. Er endet von selbst mit dem Spiel; sein Protokoll liegt in `logs/steam.log` im Spielstand-Ordner.

Technik: `scripts/net/net.gd` (Lobby, Runde, Ergebnis), `steam_link.gd` (startet den Helfer), `steam_host.gd` (GodotSteam), `pipe.gd` (Leitung dazwischen), `remote_cart.gd` (fremde Wagen), `scripts/game/versus_game.gd`, `versus_hud.gd`, `scripts/ui/lobby_screen.gd`.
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

## Musik und Töne
`assets/audio/Music.mp3` (freie Musik) läuft im Menü und in der Runde, **M** schaltet sie stumm.
Effekte liegen in `assets/audio/sfx/` (teils mit `tools/make_sfx.py` erzeugt), die übrigen Klänge erzeugt `scripts/core/synth.gd` selbst.
Herkunft aller Modelle, Texturen und Klänge: [CREDITS.md](../CREDITS.md).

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

Ursprüngliche Vorgabe (teilweise überholt): [ANGABE.md](ANGABE.md).
