# Delivery Chaos (Godot 4.7)

Rennspiel mit Einkaufswagen im Hochregal-Lager. Lebensmittel aufladen und zur Station
mit der passenden Zahl bringen – allein (2 Minuten) oder online mit bis zu 5 Teilnehmern.

## Starten (Windows)
**`start.bat` doppelklicken – mehr ist nicht nötig.**
- Ist Godot nicht vorhanden, lädt `start.bat` es **einmalig automatisch** herunter (offizielle Version 4.7.2 von
  github.com/godotengine, ca. 86 MB, mit SHA-512-Prüfung) und legt es in den Ordner `godot\` neben der Datei. Dafür braucht man Internet.
- Beim allerersten Start richtet das Spiel sich selbst ein (ca. 1 Minute), danach startet es sofort.
- Beim **ersten Start** fragt das Spiel nach deinem **Fahrernamen** (Pflicht, mit Bildschirmtastatur für den Controller). Der Name wird nur lokal bei dir
  gespeichert, nie im Repo; später im Menü unter „Dein Name“ änderbar.
- Ohne Internet: `Godot_v4.7.2-stable_win64.exe` von godotengine.org selbst in den Ordner `godot\` legen.

## Steuerung
| Aktion | Tastatur | Controller |
|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT |
| Lenken (auch im Stand) | A / D | linker Stick |
| Springen | Leertaste | A |
| Kamera wechseln | C | Y |
| Umschauen | Maustaste halten | rechter Stick |
| Zurücksetzen | R | X |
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
- Du lieferst **Lebensmittel**: Milch, Pizza, Bananen, Eis, Burger, Salat, Brot, Fisch, Erdbeeren, Hähnchen, Joghurt und Käse.
  Immer **genau 3** davon liegen zur Auswahl in der Halle bereit. Über jedem schwebt die **Zahl der Zielstation** (1–8), sie steht auch
  oben im Bild und auf der Minikarte.
- Das Essen **verdirbt**, sobald es erscheint: Milch wird sauer, Pizza und Burger werden kalt (der Dampf hört auf), Bananen werden braun,
  Eis schmilzt, Salat welkt, Brot, Käse und Erdbeeren schimmeln, Fisch fängt an zu stinken. Wer zu lange braucht, liefert Abgelaufenes –
  das zählt **trotzdem einen Punkt**. Jede 3. Lieferung in Folge gibt +1 Bonus. Boost-Felder geben Schub.
- Harter Aufprall (≥ 8 m/s) lässt das Essen fallen und setzt die Serie zurück.

## Bestenliste
Hauptmenü → **Bestenliste**. Sie zählt den Einzelspieler (2 Minuten). **Jeder Fahrername ist eine eigene Person** und steht mit
seinem besten Ergebnis drin (mehr Lieferungen, bei Gleichstand mehr Punkte). Wer sich verbessert, rückt nach oben; nach jeder Runde
siehst du deinen Platz. Groß-/Kleinschreibung macht keinen neuen Namen. Gespeichert wird nur lokal auf diesem Rechner.

## Mehrspieler (online, ohne Router-Einstellungen)
Hauptmenü → **Mehrspieler** → *Spiel erstellen* oder *Spiel beitreten*.
- **Miteinander:** alle liefern gemeinsam, die Lieferungen zählen fürs Team.
- **Gegeneinander:** jeder für sich, wer die meisten Punkte hat, gewinnt.
- Bis zu **5 Teilnehmer** (Menschen + Computergegner). Der Host stellt im Warteraum Modus, Computergegner (jeder Name nur einmal),
  Rundenzeit (2–5 Minuten) ein; jede Farbe gibt es nur einmal.
- Beitreten mit **Spielcode** (z. B. `HK7Q2D`) oder aus der **Liste offener Spiele**.
- Verbindung über kostenlose öffentliche MQTT-Server (HiveMQ, EMQX, Mosquitto, Port 1883). In Netzen, die Port 1883 sperren
  (Schule, Firma), geht das nicht. Spielcodes nicht öffentlich posten.
- Der Host rechnet alle Regeln (Lebensmittel, Punkte, Zeit, Computergegner), jeder fährt seinen Wagen selbst.

## Controller (Xbox)
Alle Menüs (auch Lobby, Einstellungen, Pause, Ergebnis): Steuerkreuz/linker Stick wählen, **A** bestätigen, **B** zurück. Den Spielcode kann man mit der Bildschirmtastatur eintippen. Im Spiel: **RT** Gas, **LT** Bremse/Rückwärts, linker Stick lenken,
**A** springen, **Y** Kamera, rechter Stick umsehen, **X** zurücksetzen, **Menü-Taste** (die mit den drei Strichen) öffnet das Pause-Menü, **Back** (Ansicht-Taste) schaltet die Minikarte um. Der Controller **vibriert** bei Aufprall, Landung, Sprung, Boost, Essen aufnehmen/abliefern/verlieren, falscher Station,
Countdown und Rundenende, dazu ein leises Rattern beim schnellen Fahren und Driften. Einstellungen → **Steuerung**: Vibration an/aus und Stärke.

## Musik und Töne
`assets/audio/Music.mp3` (freie Musik) läuft im Menü und in der Runde, **M** schaltet sie stumm.
Effekte liegen in `assets/audio/sfx/`, die übrigen Klänge erzeugt `scripts/core/synth.gd` selbst.

## Tests
```
python tools/mini_broker.py 18830                                           # lokaler Test-Broker
Godot_console.exe --headless --path . -- --broker 127.0.0.1:18830 --mp-host 1 1 2 <Ordner>   # Host (Modus 0/1, Bots, Menschen)
Godot_console.exe --headless --path . -- --broker 127.0.0.1:18830 --mp-join <Ordner>        # Mitspieler
Godot_console.exe --path . --resolution 1600x900 -- --test-shots <Ordner>   # Screenshots + [WH]-Log
Godot_console.exe --path . -- --test-shots <Ordner> --perf --quality 1       # Bildrate (Voreinstellung 0-3)
DC_GFX="gi=2,fog=1" Godot_console.exe --path . -- --test-shots <Ordner> --look   # einzelne Grafikwerte (tex, detail, shadow, gi, fog, ao, ssr, bloom, aa, res)
```
Details zum Gesamtprojekt: `ANGABE.md`.
