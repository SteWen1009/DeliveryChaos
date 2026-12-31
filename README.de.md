<p align="center"><img src="docs/banner.jpg" alt="Delivery Chaos" width="100%"></p>

<p align="center">
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Windows.zip"><img src="docs/btn-exe-de.svg" alt="Download für Windows"></a>
  &nbsp;
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Folder.zip"><img src="docs/btn-folder-de.svg" alt="Ordner-Version herunterladen"></a>
</p>

<p align="center">
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest"><img src="https://img.shields.io/github/v/release/SteWen1009/DeliveryChaos?label=Version&color=d6286b" alt="Neueste Version"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-24303f" alt="Windows 10 / 11">
  <img src="https://img.shields.io/badge/Godot-4.7-478cbf" alt="Godot 4.7">
  <img src="https://img.shields.io/badge/Sprache-Deutsch%20%7C%20English-24303f" alt="Deutsch und Englisch">
</p>

<p align="center"><a href="README.md">English</a> · <b>Deutsch</b></p>

**Du bist Bombenkurier.** Auf der Karte liegen immer drei scharfe Bomben, jede mit eigenem Zünder. Lade sie auf deinen Wagen und
bring jede zur Station mit der passenden Zahl, die mit der kürzesten Zündzeit zuerst. Es gibt keine Rundenzeit: Es zählt,
**wie viele Bomben du schaffst, bis eine hochgeht**. Und die Zünder werden immer kürzer.

| | |
|---|---|
| ![Industriehof](docs/spiel.jpg) | ![Lagerhalle](docs/lagerhalle.jpg) |
| ![Goldmine](docs/goldmine.jpg) | ![Bergdorf](docs/bergdorf.jpg) |

## Das steckt drin
- **Vier Karten:** Industriehof, Lagerhalle, Goldmine und ein verschneites Bergdorf mit spiegelglattem Eis.
- **Fünf Wagen**, die sich alle anders fahren: Einkaufswagen, Hubwagen, Schubkarre, Sackkarre und Bollerwagen.
- **Extras:** Kühlspray, Turbo, ein Magnet, der Bomben anzieht, und ein Schutzschild, der eine Explosion übersteht.
- **Mehrspieler über Steam** für bis zu fünf Leute, mit Ölfleck, Eisbombe und Zeitdieb.
- **Riesige Explosionen:** Im Einzelspieler legt ein einziger Knall die halbe Karte in Trümmer.
- **34 Kopfbedeckungen zum Freischalten**, vom Bauhelm bis zum Elefanten. Mann oder Frau, acht Hautfarben.
- **Online-Bestenliste** für jede Karte.
- **Deutsch und Englisch**, umstellbar in den Einstellungen.
- Tastatur, Xbox- und Nintendo-Controller mit den passenden Knopf-Symbolen.

![Explosion](docs/explosion.jpg)

## Herunterladen und spielen
Empfohlen ist Windows 10 oder 11 (64 Bit) mit eigener Grafikkarte. Schwächere PCs können eine niedrigere Grafikstufe einstellen.

### Möglichkeit 1: die .exe mit automatischen Updates (empfohlen)
1. **[DeliveryChaos-Windows.zip](https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Windows.zip)** herunterladen (rund 610 MB).
2. **Das ganze ZIP entpacken**, in einen eigenen Ordner, zum Beispiel auf dem Desktop (nicht unter `Programme`).
3. `DeliveryChaos.exe` doppelklicken.

Gibt es eine neue Version, zeigt das Hauptmenü einen **Update-Knopf**. Das Spiel lädt nur die geänderten Dateien, prüft sie und startet neu.

> **Windows meldet „Der Computer wurde durch Windows geschützt“?** Das Spiel ist nicht signiert, weil ein Zertifikat Geld kostet.
> Klick auf **Weitere Informationen → Trotzdem ausführen**. Die Prüfsummen stehen bei jeder Version in `SHA256SUMS.txt`.

### Möglichkeit 2: die Ordner-Version ohne Updates
1. **[DeliveryChaos-Folder.zip](https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Folder.zip)** herunterladen (rund 400 MB) und entpacken.
2. `DeliveryChaos.bat` doppelklicken.

Das ist das komplette Godot-Projekt. Fehlt Godot 4.7.2, lädt die Datei es einmalig aus der offiziellen Quelle und prüft es.
Der erste Start dauert ein paar Minuten. Einen Updater gibt es hier nicht, für eine neue Version lädst du das neue ZIP herunter.

Name, Einstellungen, Kopfbedeckungen und Bestwerte teilen sich beide Versionen.

## Steuerung
Steht auch im Spiel unter **Einstellungen → Steuerung**.

| Aktion | Tastatur | Xbox | Nintendo |
|---|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT | ZR / ZL |
| Lenken | A / D | linker Stick | linker Stick |
| Springen | Leertaste | A | B |
| Bombe abstellen | E oder Q | B | A |
| Gemeinheit einsetzen (Mehrspieler) | F | RB | R |
| Kamera wechseln | C | Y | X |
| Umschauen | Maustaste halten | rechter Stick | rechter Stick |
| Wagen aufstellen | R | X | Y |
| Pause | Esc | Menü-Taste | + |
| Minikarte / Musik / FPS | N / M / F3 | Ansicht-Taste / – / – | − / – / – |

## Regeln
- **Drüberfahren** lädt die Bombe ein. Auf dem Feld mit der gleichen Zahl wird sie entschärft. Danach erscheint sofort eine neue.
- Läuft **ein** Zünder ab, ist die Runde vorbei. Auf dem Wagen brennen die Zünder weiter.
- **Punkte:** 1 pro Bombe, +1 für jede dritte in richtiger Reihenfolge am Stück, +1 bei Lieferung in den letzten 5 Sekunden.
- Ein harter Aufprall wirft die Bombe vom Wagen.

![Extras](docs/extras.jpg)

## Mehrspieler
Bis zu **5 Spieler, 5 Minuten**: Wer die meisten Bomben abliefert, gewinnt. Jeder hat eigene Bomben, rammen könnt ihr euch trotzdem.
Geht dir eine Bombe hoch, bist du raus. Bleibt nur einer übrig, hat er sofort gewonnen. Kisten mit **?** geben dir eine Gemeinheit gegen die anderen.
Diese Runden zählen nicht für die Bestenliste.

1. Alle starten Steam und Delivery Chaos **in der gleichen Version**.
2. Einer klickt auf **Mehrspieler → Neue Runde erstellen** und lädt Steam-Freunde ein.
3. Die anderen nehmen die Einladung in Steam an oder treten im Mehrspieler-Menü bei.

Steam zeigt dabei „Spacewar“ an. So heißt Steams kostenloser Testzugang, denn das Spiel hat keine eigene Steam-Seite.
Wer eingeladen wird, muss Delivery Chaos **schon offen haben**.

![Mehrspieler](docs/mehrspieler.jpg)

## Bestenliste und Daten
Das Spiel lädt nur Spielername, Bomben, Punkte, Zeit, Rundenzahl und Datum hoch. Das kann jeder sehen, der das Spiel hat.
Ein Name gehört dem PC, der ihn zuerst benutzt. Ohne Internet kannst du normal spielen, dein Ergebnis wird später hochgeladen.

## Figuren und Wagen
![Figuren und Kopfbedeckungen](docs/kopfbedeckungen.jpg)
![Wagen](docs/wagen.jpg)

## Für Entwickler
Gemacht mit [Godot 4.7.2](https://godotengine.org) in GDScript. Öffne `project.godot` oder starte `DeliveryChaos.bat`.
Aufbau, Tests und Veröffentlichen stehen in [docs/ENTWICKLUNG.md](docs/ENTWICKLUNG.md).

Fehler gefunden? [Hier melden](https://github.com/SteWen1009/DeliveryChaos/issues).

## Quellen und Lizenz
Die meisten Modelle und Texturen stammen von [Poly Haven](https://polyhaven.com) und [ambientCG](https://ambientcg.com) (CC0), die Figuren aus
Microsoft Rocketbox (MIT). Die ganze Liste steht in [CREDITS.md](CREDITS.md). Fremde Inhalte behalten ihre eigene Lizenz.
Für den eigenen Code des Spiels gibt es bisher keine Open-Source-Lizenz.
Steam ist eine Marke der Valve Corporation. Delivery Chaos ist kein offizielles Steam-Spiel.
