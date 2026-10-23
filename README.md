# Delivery Chaos

Ein Einkaufswagen, eine tickende Bombe und eine Stadt voller Abkürzungen. Gebaut in **Unity 6** (URP, neues Input System) als Schulprojekt.

Das Spiel hat **drei Welten**:

| Welt | Was passiert |
|---|---|
| **Stadt** (`CityTiles`) | Schieb den Wagen mit der Bombe durch die Stadt und liefere im hellblauen Kreis ab, bevor die Zündschnur durch ist. Jede Lieferung gibt eine neue, kürzere Schnur. |
| **Testfeld** (`Playground`) | Das alte Fahrfeld mit Rampe – gleiches Spiel, aber ohne Lieferpunkte. |
| **Lager** (`Warehouse`) | **Paket-Rush:** ein enges Hochregallager (10 m hohe Regale, schmale Gänge), 8 Stationen in der Mitte. **Jeder Spieler hat eigene Pakete** (Leuchtstrahl und Platte in seiner Farbe): Hol sie und bring sie zur Station mit **derselben Zahl**. Wer in der Rundenzeit die meisten Punkte holt, steht am Ende auf dem **Siegerpodest**. Bis zu **5 Spieler** (Menschen am selben PC, online, Computergegner), eigener Name und eigene Farbe, Express-Pakete (zählen dreifach), Serien-Bonus, Boost-Felder und **Online-Mehrspieler**. |

## Spielen ohne Unity (Windows)

Unter **Releases** liegt eine fertige `DeliveryChaos-Windows.zip`: entpacken, `DeliveryChaos.exe` starten, fertig.
Windows meldet beim ersten Start evtl. „Der Computer wurde durch Windows geschützt“ (das Programm ist nicht signiert): **Weitere Informationen → Trotzdem ausführen**.

## Im Unity-Editor starten

1. **Unity 6000.3.15f1** installieren (Unity Hub → Installs). Genau diese Version, sonst importiert Unity alles um.
2. Dieses Repo klonen oder als ZIP laden, im Unity Hub **Add → Add project from disk** und den Ordner wählen.
3. Beim ersten Öffnen importiert Unity einige Minuten (der `Library`-Ordner wird neu erzeugt).
4. `Assets/_Project/Scenes/CityTiles.unity` öffnen und **Play** drücken. Das Hauptmenü erscheint.
   Das Lager startest du im Menü über **Mehrspieler** (oder direkt `Warehouse.unity` öffnen).

> Tipp: Den Ordner in einem **kurzen Pfad** ablegen (z. B. `C:\Spiele\DeliveryChaos`). Sehr lange Pfade (z. B. tief in OneDrive) lösen unter Windows seltsame Fehlermeldungen in der Konsole aus.

Szenen neu erzeugen (nur nötig, wenn du am Code etwas änderst): Menü **Tools → Delivery Chaos**
`1` Testszene, `3` Stadt, `4` Lagerhalle, `8` Windows-Programm bauen, `5` Figur-Animation zurücksetzen.

## Steuerung

| | Tastatur | Controller |
|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT |
| Lenken (auch im Stand) | A / D | linker Stick |
| Springen | Leertaste | A |
| Umschauen | Maus gedrückt halten | rechter Stick |
| Kamera wechseln | C | Y |
| Neustart / Wagen aufrichten | R | Start |
| Pause | Esc | Back |
| Musik an/aus · FPS anzeigen | M · F3 | |

## Lager: Spielregeln

- **Eigene Pakete:** Du kannst nur Pakete in deiner Farbe aufheben. Die der anderen bleiben liegen – jeder jagt andere Pakete.
- **Richtung:** Ein Pfeil auf dem Boden vor dem Wagen zeigt zum nächsten Paket bzw. zur passenden Station, dazu ein kleiner Kompass mit Entfernung oben.
- **Punkte:** normales Paket 1, **Express** (goldener Strahl, verschwindet nach einer Weile) 3, jede **dritte Lieferung in Folge** gibt einen Bonuspunkt. Wer ein Paket verliert (harter Aufprall), beginnt die Serie neu.
- **Boost-Felder** schieben den Wagen an, der Wagen **legt sich in Kurven** in die Kurve.
- Am Ende der Runde wechselt das Bild zum **Siegerpodest** mit Fanfare und Konfetti.
- **Spielen an einem PC:** In der Lobby unter „Mitspieler am PC“ weitere Spieler hinzufügen (Tastatur WASD, Pfeiltasten, Controller – geteilter Bildschirm) und Computergegner dazunehmen.

## Online-Mehrspieler (Lager)

Bis zu **5 Teilnehmer** (Menschen und Computergegner gemischt). **Kein Router-Einstellen, keine IP nötig:**

1. **Host:** Hauptmenü → **Mehrspieler** → **Online spielen** → **Spiel erstellen**. Im Warteraum steht ein **Spielcode** (z. B. `HK7-Q2D`).
2. **Mitspieler:** Hauptmenü → Mehrspieler → Online spielen → **Spiel beitreten**. Dort erscheint das Spiel des Hosts in der **Liste offener Spiele** – anklicken. Oder den Spielcode eintippen.
3. Im Warteraum sucht sich jeder seine **Farbe** aus (jede Farbe nur einmal). Der Host fügt Computergegner hinzu, stellt die Rundenzeit ein und drückt **Runde starten**, sobald alle da sind – eine Spielerzahl muss niemand einstellen.

So funktioniert es: Ein kostenloser öffentlicher MQTT-Server (HiveMQ, ersatzweise EMQX oder Mosquitto) vermittelt die Nachrichten zwischen den Spielern. Jeder fährt seinen Wagen selbst, der Host entscheidet über Pakete und Punkte.
Im selben WLAN geht zusätzlich der direkte Weg: im Warteraum steht die **IP-Adresse** des Hosts (Port 7777, TCP), die der Mitspieler statt des Codes eintippt – das hat die geringste Verzögerung.

Gut zu wissen:
- Die öffentlichen Server sind ein Gratis-Angebot Dritter ohne Garantie. Fällt einer aus, nimmt das Spiel automatisch den nächsten. Für ernsthafte Spiele bräuchte es einen eigenen Server.
- Sie sehen nur Spielcodes und Positionsdaten, keine Konten. Trotzdem: Codes nicht öffentlich posten.
- Blockiert ein Netzwerk (Schule, Firmen-WLAN) den Port 1883, klappt nur der direkte Weg im selben Netzwerk.
- Windows fragt beim ersten Hosten nach der Firewall: **Zugriff zulassen**.

## Eigene Musik und Töne

Dateien in `Assets/_Project/Resources/Audio/` legen und genau so benennen (`Music`, `Explosion`, …). Die vollständige Liste steht in der dortigen `README.txt`. Fehlt eine Datei, spielt das Spiel einen selbst erzeugten Ersatzton (nur bei `Music` bleibt es still).
Die Musikdatei ist nicht Teil dieses Repos.

## Projektaufbau

```
Assets/_Project/
  Scripts/         Spielcode (Cart, Core, Items, UI, Warehouse) – Editor/ enthält die Szenen-Generatoren
  Scenes/          CityTiles, Warehouse, Playground
  ImportedAssets/  Kenney-Modelle (CC0)
  Resources/Audio/ Töne (werden per Name geladen)
```

Wichtige Teile: `CartController` (Fahrphysik mit vier Federbeinen und Seitenführung), `WarehouseGame` (Rundenablauf, Host/Mitspieler), `OnlineSession` + `Relay` + `Mqtt` (Netzwerk), `BotDriver` (Computergegner mit NavMesh).

## Credits

- 3D-Modelle (Stadt, Straßen, Figuren): [Kenney](https://kenney.nl) – **CC0**.
- Alles andere (Code, Lager, Ziffern-Texturen, Töne) im Projekt selbst erzeugt.
