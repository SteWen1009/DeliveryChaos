# Delivery Chaos (Godot 4.7)

Rennspiel mit Einkaufswagen im Hochregal-Lager. Aktueller Stand: **Einzelspieler "Paket-Rush"** –
in 2 Minuten so viele Pakete wie möglich zur Station mit der passenden Zahl bringen.

## Starten
`start.bat` doppelklicken. Sie sucht Godot 4.7.2 automatisch (Ordner `godot\` neben der Datei oder `Downloads`)
und richtet das Projekt beim ersten Start selbst ein.

## Steuerung
| Aktion | Tastatur | Controller |
|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT |
| Lenken (auch im Stand) | A / D | linker Stick |
| Springen | Leertaste | A |
| Kamera wechseln | C | Y |
| Umschauen | Maustaste halten | rechter Stick |
| Zurücksetzen | R | Start |
| Pause | Esc | Back |
| Musik an/aus | M | – |
| Bildrate | F3 | – |

## Regeln
- Immer 6 eigene Pakete in der Halle (Zahl 1–8 = Zielstation). Boost-Felder geben Schub.
- Normales Paket 1 Punkt, goldenes Express-Paket 3 Punkte, jede 3. Lieferung in Folge +1 Bonus.
- Harter Aufprall (≥ 8 m/s) lässt das Paket fallen und setzt die Serie zurück.

## Musik und Töne
`assets/audio/Music.mp3` ist **nicht** im Repo (Rechte unklar) – Datei selbst dort ablegen.
Effekte liegen in `assets/audio/sfx/`, die übrigen Klänge erzeugt `scripts/core/synth.gd` selbst.

## Tests
```
Godot_console.exe --path . --resolution 1600x900 -- --test-shots <Ordner>   # Screenshots + [WH]-Log
Godot_console.exe --path . -- --test-shots <Ordner> --perf --quality 1       # Bildrate
```
Details zum Gesamtprojekt: `ANGABE.md`.
