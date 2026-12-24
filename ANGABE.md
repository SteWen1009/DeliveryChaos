# Delivery Chaos – Angabe (Godot-Neubau)

Dieses Dokument beschreibt **alles**, was das Spiel können und wie es aussehen soll. Es ist die Grundlage für den Neubau in **Godot 4.7.2** (Projektordner `delivery-chaos-godot`). Die Unity-Version (Ordner `Delivery Chaos`) bleibt als Vorlage und Sicherung bestehen.

Stand: 23.10.2026. Alles, was mit **[OFFEN]** markiert ist, muss noch entschieden werden (Liste am Ende).

> **Stand 24.12.2026:** Regeln, Karte und Grafik wurden komplett umgebaut (Bomben statt Pakete/Essen, keine Rundenzeit,
> zwei Karten – Industriehof und Lagerhalle –, fünf Wagen zur Auswahl, kein Mehrspieler mehr). Was heute gilt, steht in `README.md`; dieses Dokument bleibt als ursprüngliche Angabe erhalten.

---

## 1. Vision in einem Absatz

Ein witziges, schnelles **Mehrspieler-Rennspiel mit Einkaufswagen**. Man schiebt als Paketbote einen Einkaufswagen durch ein riesiges Hochregal-Lager, sammelt **eigene Pakete** ein und liefert sie an die **Station mit der passenden Zahl** – schneller als die anderen. Am Ende steht der Sieger auf dem **Podest**. Das Spiel gibt es **nur im Mehrspielermodus**; wer keine Freunde hat, füllt die Runde mit **Computergegnern (Bots)** auf. Die Grafik soll **deutlich realistischer** werden als in der Unity-Version.

Leitsatz: *Simple Regeln, super Fahrgefühl, jede Runde ein Lacher.*

---

## 2. Ziele und Nicht-Ziele

### Ziele
1. Ein **richtig gutes Fahrgefühl** (Einkaufswagen mit Schwung, Driften, Springen, Neigen in Kurven).
2. **Realistischere Optik** (echte Materialien, Licht, Schatten, Reflexionen, glaubwürdige Proportionen).
3. **Online-Mehrspieler ohne Router-Einstellungen** (Spielcode + Liste offener Spiele), bis zu **5 Teilnehmer**.
4. **Bots**, damit man auch allein spielen kann (das gilt dann als Mehrspielerrunde mit Computern).
5. Es soll **auf Windows** laufen, **ohne** dass man den Editor braucht (fertige `.exe` zum Weitergeben).
6. **Einfach zu testen und zu starten:** automatische Testläufe per Kommandozeile mit Screenshots.

### Nicht-Ziele (vorerst)
- Kein Splitscreen am selben PC (bewusst gestrichen, siehe Abschnitt 5).
- Keine Konten, keine Bezahlfunktionen, keine Rangliste im Internet.
- Kein Mobile, keine Konsolen.
- Kein eigener, dauerhaft laufender Server nötig (siehe Abschnitt 11) – kann später ergänzt werden.

---

## 3. Technik-Rahmen

| Thema | Vorgabe |
|---|---|
| Engine | **Godot 4.7.2 stable** (Windows 64 Bit). Die Datei `Godot_v4.7.2-stable_win64.exe` liegt in den Downloads. |
| Sprache | **GDScript** (typisiert, `class_name` für wiederverwendbare Klassen). C# nur, wenn es einen klaren Grund gibt. |
| Renderer | **Forward+** (Vulkan/D3D12) für die realistische Optik. Der jetzt angelegte Standard „GL Compatibility“ ist **nur eine Rückfalloption** für schwache PCs. [OFFEN: Qualitätsstufen] |
| Physik | **Jolt Physics** (ist im Projekt schon eingestellt). |
| Grafikkarte der Entwicklung | Intel Iris Xe (integriert) – Optik und Leistung müssen darauf **spielbar** bleiben (siehe Abschnitt 13). |
| Zielbildrate | mindestens **60 FPS** auf mittlerer Qualität, 144 FPS+ auf niedriger. |
| Ordner | `C:\Users\User\OneDrive - htl-grieskirchen.at\GD - Game Development (Medienprogrammierung und Computeranimationen)\5.Klasse\delivery-chaos-godot` |
| Versionsverwaltung | Git, privates Repo bei GitHub (`SteWen1009`). Das `.git`-Verzeichnis **außerhalb von OneDrive** ablegen (OneDrive sperrt sonst Dateien). |
| Assets | Nur **freie Lizenzen** (CC0 bevorzugt): Poly Haven, ambientCG, Kenney, Quaternius u. ä. Quelle und Lizenz in `CREDITS.md` festhalten. **Musik nicht ins Repo** (Rechte unklar). |
| Sprache im Spiel | **Deutsch** (Oberfläche, Meldungen). Code-Kommentare ebenfalls deutsch, kurz. |

---

## 4. Das Spiel auf einen Blick

- **Ort:** ein riesiges **Hochregal-Lager** (Halle ca. 130 × 75 m, Regale ca. 10 m hoch, schmale Gänge).
- **Rolle:** Paketbote, schiebt einen Einkaufswagen.
- **Aufgabe:** **Eigene Pakete** (Farbe = Spielerfarbe) aufheben und zur **Station mit gleicher Zahl** (1–8) bringen.
- **Punkte:** normales Paket **1**, Express-Paket **3**, jede **dritte Lieferung in Folge** **+1 Bonus**.
- **Rundenzeit:** 2, 3 oder 5 Minuten (einstellbar vom Host, Standard 3).
- **Spieler:** 1–5 Teilnehmer (Menschen online + Bots), jeder mit **Namen** und **eigener Farbe** (jede Farbe nur einmal).
- **Ende:** Siegerpodest mit Konfetti, danach „Nochmal“ / „Zur Lobby“ / „Verlassen“.

---

## 5. Mehrspieler-only: was das bedeutet

1. **Es gibt keinen Offline-Modus.** Auch „allein spielen“ läuft als **eigene Runde mit Host = ich selbst** und **Bots** (kein Netzwerk nötig, wenn niemand beitritt – technisch ist man einfach der Host).
2. **Kein Splitscreen.** Jeder PC zeigt genau **einen** Spieler. (Das vereinfacht Kamera, Oberfläche und Leistung enorm.)
3. Das Hauptmenü hat deshalb nur: **Spiel erstellen**, **Spiel beitreten**, **Einstellungen**, **Beenden** (siehe Abschnitt 9).
4. Wer keinen Freund hat: Im Warteraum **Bots hinzufügen** (1–4), dann **Runde starten**.

[OFFEN: Soll die alte Welt „Stadt mit Bombe“ auch kommen? Siehe Abschnitt 15 und Liste am Ende.]

---

## 6. Regeln im Detail

### 6.1 Rundenablauf
1. **Warteraum** (Lobby): Teilnehmer, Namen, Farben, Bots, Rundenzeit. Der **Host** drückt **Runde starten** (jederzeit, keine feste Spielerzahl).
2. **Countdown** 3 – 2 – 1 – LOS (große Zahl, Tick-Ton pro Sekunde, höher werdend). Wagen sind noch gesperrt.
3. **Runde läuft.** Zeit zählt herunter. Pakete erscheinen automatisch nach.
4. **Zeit abgelaufen:** Meldung „ZEIT ABGELAUFEN!“, nach ca. 2,4 s Wechsel zur Podest-Bühne.
5. **Podest:** Sieger-Ansage, Namensschilder, Konfetti, Fanfare, Wagen auf Stufen. Danach Knöpfe (Host: „Nochmal“, „Zum Warteraum“, „Hauptmenü“; Mitspieler: „Verlassen“).

### 6.2 Pakete
- Jeder Teilnehmer hat **immer 6 eigene Pakete** gleichzeitig im Lager (nachgefüllt, sobald eins weg ist).
- Ein Paket hat eine **Zahl 1–8** (= Zielstation), eine **farbige Platte** darunter (Besitzerfarbe) und einen **Leuchtstrahl** nach oben (Besitzerfarbe).
- Der **Strahl ist nur für den Besitzer sichtbar** (wichtig gegen Durcheinander). Die Platte und das Paket selbst sehen alle.
- **Zahlenverteilung:** Es wird bevorzugt die Zahl gewählt, die der Spieler gerade am seltensten hat (alle Stationen kommen dran).
- **Spawn-Regeln:** nur auf freien Paletten-Plätzen; nicht näher als 6 m an einem Wagen; bevorzugt 10–70 m vom Besitzer entfernt; nicht auf Paketplätzen, wo schon ein freies Paket liegt (Mindestabstand 3 m).
- **Aufheben:** Nur der Besitzer, nur wenn er gerade **kein** Paket trägt. Fremde Pakete bleiben liegen (sie „blockieren“ aber nichts).
- **Tragen:** Das Paket liegt im **Korb** des Wagens und macht die Neigung des Wagens mit.
- **Verlieren:** Bei einem **harten Aufprall** (Aufprallgeschwindigkeit ≥ 8 m/s) fällt das Paket aus dem Korb auf den Boden. Der Fahrer kann es **1,5 s lang nicht** wieder aufheben (sonst klebt es sofort wieder fest). Die **Serie** (siehe 6.4) wird zurückgesetzt.

### 6.3 Express-Pakete
- Pro Spieler erscheint **alle 35–55 s** (erstes nach 18–32 s) ein **goldenes Express-Paket** mit **dickerem, goldenem Strahl**.
- Zählt **3 Punkte**.
- **Verschwindet nach 40 s**, wenn es niemand aufhebt.
- Pro Spieler **höchstens ein** Express-Paket gleichzeitig. Meldung: „EXPRESS-Paket aufgetaucht – zählt dreifach!“.
- Der Boden-Pfeil und der Kompass locken zum Express-Paket schon aus doppelter Entfernung (Gewichtung 0,25 beim Entfernungsvergleich).

### 6.4 Punkte und Serie
- Richtige Station: **Punkte = Wert des Pakets** (1 oder 3). Jede **3., 6., 9. … Lieferung in Folge** gibt **+1 Bonus** (Meldung „Serie x3: +1 Bonus!“).
- **Falsche Station:** nichts passiert, Meldung „Falsche Station! Dein Paket gehört zur 5“ (höchstens alle 1,5 s), Fehlerton.
- **Serie** = Anzahl Lieferungen in Folge ohne Paketverlust. Anzeige als Chip „Serie x2“.
- **Gleichstand:** zählt, wer **zuerst** auf diese Punktzahl kam (Zeitpunkt der letzten Lieferung). Bei 0 Punkten: Reihenfolge der Spieler.

### 6.5 Stationen
- 8 Stationen, **Zahl 1–8**, jede mit eigener **Farbe**.
- Station = **7 × 7 m Bodenfläche** mit großer Zahl, dazu eine **Leuchtsäule** (Farbe der Zahl) und ein **hohes Schild** über Regalhöhe, damit man sie von weitem sieht.
- Beim Abliefern **pulsiert** das Schild kurz und ein **Funkenregen** (Spielerfarbe) steigt auf.
- Stationen stehen in der **Arena in der Mitte** der Halle.

### 6.6 Boost-Felder
- ca. **18 Boost-Felder** (Pfeil-Fläche 3 × 5 m) in den Gängen und der Arena.
- Wer darüberfährt, bekommt einen **kräftigen Schub in Fahrtrichtung** (Ton + kurzer Blickwinkel-Kick). Felder zeigen in eine feste Richtung.

### 6.7 Anzeige „was soll ich tun?“
- **Boden-Pfeil:** flacher, **kleiner** Pfeil auf dem Boden kurz vor dem eigenen Wagen, zeigt zum **nächsten eigenen Paket** (ohne Paket) bzw. zur **passenden Station** (mit Paket). Farbe = Ziel (Spielerfarbe, Gold bei Express, Stationsfarbe bei Lieferung). Dunkler Rand, leicht pulsierend, **nur für den Besitzer sichtbar**.
- **Kompass** (oben neben der Paketanzeige): kleiner Pfeil + Entfernung in Metern.
- **Minikarte** (unten links): Halle von oben, Regalblöcke, 8 Stationen (gesuchte pulsiert), **eigene** freie Pakete (Express größer, gold), alle Wagen als Punkte, man selbst als Pfeil in Fahrtrichtung.

---

## 7. Der Spieler (Paketbote) und der Wagen

### 7.1 Der Paketbote – ganz wichtig
In der Unity-Version war die Figur ein Chibi mit riesigem Kopf (0,9 m Kopf, 0,74 m Körper) und sah aus, als **säße sie im Wagen**. Das darf **nicht** wieder passieren.

- **Proportionen realistisch:** ca. **1,75–1,85 m** groß, Kopf ca. 1/7,5 der Körpergröße.
- Steht **klar hinter dem Griff** (Fußabstand zum Griff ca. 0,4 m), **Arme am Griff**, Oberkörper leicht **nach vorn gebeugt** (7° im Stand, bis ca. 20° bei Tempo).
- **Kein Rucksack, keine Platte am Rücken** (ausdrücklicher Wunsch).
- **Laufanimation** passend zum Tempo (Schrittlänge folgt der Geschwindigkeit, bei sehr hohem Tempo nicht mehr schneller animieren). Beine, Knie, Armschwung, leichtes Wippen.
- **Hände greifen den Griff immer genau** (IK), auch bei Neigung und Sprüngen.
- **Kleidung in Spielerfarbe:** Shirt/Jacke und Mütze (z. B. Paketdienst-Look), Hose dunkel, Schuhe dunkel.
- **Jubeln** auf dem Podest (Sieger: beide Arme hoch, winken). Bei Explosion (falls Bomben-Welt kommt) umfallen.
- Im Zielbild: **echtes 3D-Charaktermodell** (z. B. aus Quaternius/Mixamo-ähnlichen freien Quellen oder selbst zusammengesetzt) statt Klötzen. [OFFEN: Quelle des Modells]

### 7.2 Der Einkaufswagen
- Echter **Drahtkorb** (Gitter), Ablageboden, Gestell, Griff mit farbigem **Handgriff in Spielerfarbe**, **vier Räder** (Vorderräder lenken, Räder drehen sich).
- Maße ca.: Länge 1,3 m, Breite 0,75 m, Höhe bis Griff ca. 0,97 m, Masse **25 kg**.
- Realistisches **Metall-Material** (leicht glänzend), Räder aus Gummi mit Felge.
- **Fahne** am Heck (ca. 2,2 m hoch) in Spielerfarbe, damit man andere Wagen von weitem erkennt (für die eigene Kamera unsichtbar).
- **Name** schwebt über anderen Wagen (Name + Punkte).

### 7.3 Fahrphysik (Vorbild: Unity-Version, funktionierende Werte)
Das Fahrgefühl muss **arcade-artig, aber glaubwürdig** sein.
- **Eigenbau-Fahrwerk statt Radphysik:** vier **Raycast-Federbeine** (Federkraft + Dämpfung) halten den Wagen schwebend über dem Boden. Das Chassis berührt den Boden nicht.
- **Reibung des Collider-Materials = 0.** (Sonst blockiert die Physik das Lenken – flache Boxen auf dem Boden bilden Reibungsanker.) Seitenhalt und Bremsen kommen vollständig aus **eigenem Code** (Seitenführung/Rollwiderstand an den Rädern).
- **Boden als Quader**, nicht als unendliche Ebene.
- **Beschleunigung:** spürbar träge am Anfang, dann kräftig. **Höchsttempo** ca. 75 km/h (~21 m/s) ohne Boost. **Rückwärts** begrenzt auf ca. 20 km/h.
- **Lenken auch im Stand** (Wagen dreht sich auf der Stelle). Mit Tempo wird der Lenkeinschlag begrenzt.
- **Driften:** Seitenführung nicht perfekt – bei hohem Tempo und vollem Lenken rutscht das Heck leicht.
- **Springen** (Leertaste/A): ca. **1,98 m** Sprunghöhe, mit Ton; Landung gibt einen Aufprall-Ton.
- **Zurücksetzen** (R/Start): Wagen aufrichten und etwas anheben, falls er feststeckt.
- **Kurvenneigung (wichtig, „früher geiler“):** Der **ganze sichtbare Wagen samt Figur und Paketen** legt sich nach der Fliehkraft in die Kurve (Tempo × Drehgeschwindigkeit), bis ca. **20°**, weich nachziehend, **nur optisch** (Physik bleibt gerade). Drehpunkt am Boden.
- **Aufprall-Ereignis** mit Stärke (für Paketverlust, Bump-Ton, Kamerawackeln).

---

## 8. Kamera

- **Standard: Third Person „über der Schulter“** (Kamera hinter und über dem Wagen, ca. 1,2 m seitlich versetzt), damit Schieber **und** Wagen **nebeneinander** im Bild sind und die Figur den Wagen nicht verdeckt.
  - Abstand ca. 3,9 m, Höhe ca. 3,2 m, Blick leicht vor den Wagen; weiche Verfolgung (Glättung ca. 0,11 s).
  - **Wandvermeidung:** SphereCast, damit die Kamera in engen Gängen nicht in Regalen steckt.
- **Zweite Ansicht: Ego** (Taste C): Augen auf ca. 1,66 m, leicht nach unten geneigt (tempoabhängig: 36° im Stand, 21° bei Tempo), **Kopf unsichtbar** (nur Schatten), Arme/Hände am Griff sichtbar. **Headbob**, **Rappeln** bei hohem Tempo, **Kurven-Lehnen** der Kamera.
- **Sichtfeld:** Third Person ca. 66°, Ego ca. 76°, plus **bis +9° bei Höchsttempo**.
- **Umsehen** mit gedrückter Maustaste bzw. rechtem Stick; schwenkt nach dem Loslassen zurück.
- **Podium-Kamera:** schwenkt langsam vor dem Podest hin und her (±34°).
- **Lobby-Kamera:** langsamer Kreisflug in der Arena (nie durch Regale).

---

## 9. Menüs und Oberfläche (Deutsch)

### 9.1 Hauptmenü
- Titel „DELIVERY CHAOS“, Hintergrund = die echte Halle (langsame Kamerafahrt).
- Knöpfe: **Spiel erstellen**, **Spiel beitreten**, **Einstellungen**, **Beenden**.
- Eingabefeld **Dein Name** (max. 14 Zeichen), wird gespeichert.

### 9.2 Warteraum (Host, Mitspieler)
- Links: **Teilnehmerliste** (5 Plätze): Farbquadrat, Name, Art („Du“, „Host“, „Mitspieler“, „Computer“). Leere Plätze „wartet auf Mitspieler …“.
- Rechts:
  - **Farbe** (8 Farbfelder: Blau, Rot, Gelb, Grün, Orange, Braun, Lila, Pink; **jede Farbe nur einmal** – vergebene sind abgedunkelt mit „x“).
  - **Computergegner** −/+ (nur Host), **Rundenzeit** −/+ (nur Host).
  - **Runde starten** (nur Host), **Spiel beenden/Verlassen**.
- **Host** sieht groß den **Spielcode** (z. B. `HK7-Q2D`) plus Hinweis, dass das Spiel in der Liste steht.
- Computergegner lassen sich einzeln **entfernen** (X) und umfärben.

### 9.3 Spiel beitreten
- Feld „Spielcode oder IP-Adresse“, **Verbinden**, **Zurück**.
- Darunter **Liste offener Spiele** (Host-Name, Spieler, Bots, „läuft schon“, Code) – anklicken tritt bei.
- Fehlermeldungen verständlich (z. B. „Keine Antwort vom Host. Stimmt der Spielcode?“).

### 9.4 In der Runde (HUD)
- **Oben links:** Name + Punkte in Spielerfarbe, darunter **Serie**-Chip.
- **Oben Mitte:** was ich trage („Hol dir ein Paket in deiner Farbe!“ / „Bring es zu Station 4“ mit großer Zahl in Stationsfarbe).
- **Kompass** rechts daneben.
- **Oben rechts:** **Zeit** (rot und pulsierend in den letzten 15 s), darunter **Punktetafel** (alle, sortiert, mit Farbbalken).
- **Unten links:** **Minikarte.**
- **Mitte:** Meldungen (Aufgehoben, Geliefert, Falsch, Paket verloren, Express), **„+1“-Popups** steigen über dem Wagen auf.
- **Namensschilder** über fremden Wagen (Name + Punkte).
- **Countdown** groß in der Mitte, **„ZEIT ABGELAUFEN!“**.
- **F3** = Bildrate/Frametime.

### 9.5 Pause
- Esc/Back: Pause-Menü („Weiter“, „Spiel verlassen“). **Online läuft das Spiel für alle weiter**, nur der eigene Wagen ist gesperrt.

### 9.6 Podium-Ansicht
- Überschrift „RUNDE VORBEI“, groß **„<Name> gewinnt!“** (bei Gleichstand „Unentschieden!“, ohne Lieferungen „Niemand hat geliefert.“).
- **Namensschilder** (Platz, Name, Punkte, Lieferungen) über den Wagen; Platz 1 mit goldener Linie.
- **Konfetti** (bunt, fällt vom Himmel), **Fanfare**.
- Knöpfe unten nebeneinander.

### 9.7 Bedienung der Menüs
Maus, Pfeiltasten/WASD + Enter/Leertaste, **Controller** (Steuerkreuz/Stick, A bestätigen, B/Back zurück). Esc geht zurück. Skalierung der Oberfläche passt sich der Fenstergröße an.

---

## 10. Steuerung

| Aktion | Tastatur | Controller (Xbox) |
|---|---|---|
| Fahren / Rückwärts | W / S | RT / LT |
| Lenken (auch im Stand) | A / D | linker Stick |
| Springen | Leertaste | A |
| Umschauen | Maus gedrückt halten | rechter Stick |
| Kamera wechseln | C | Y |
| Wagen zurücksetzen | R | Start |
| Pause | Esc | Back |
| Musik an/aus | M | – |
| Bildrate anzeigen | F3 | – |

Alle Tasten sollen in **Einstellungen → Steuerung** umbelegbar sein. [OFFEN: Umbelegen im ersten Wurf?]

---

## 11. Online-Mehrspieler (technisch genau)

### 11.1 Anforderungen
- **Kein Router-Einstellen, keine IP-Eingabe nötig**, auch **zwischen verschiedenen Netzwerken**.
- **Spielcode** (z. B. `HK7-Q2D`) und **Liste offener Spiele**.
- Direkter Weg im **selben WLAN** zusätzlich per **IP** (geringste Verzögerung).
- Bis **5 Teilnehmer** (Host + 4 Mitspieler, Bots zählen dazu).
- Wer in der Runde geht, wird durch einen **Bot** ersetzt (Punkte bleiben).

### 11.2 Verbindung (Vorbild: funktionierende Unity-Lösung)
- Ein **kostenloser öffentlicher MQTT-Server** vermittelt Nachrichten (ersatzweise mehrere): `broker.hivemq.com`, `broker.emqx.io`, `test.mosquitto.org`, Port **1883** (TCP, ohne Verschlüsselung).
- **Spielcode** = erstes Zeichen sagt den Server (H = HiveMQ, E = EMQX, M = Mosquitto) + 5 zufällige Zeichen (ohne verwechselbare wie 0/O, 1/I).
- **Themen:** `deliverychaos/v1/<code>/up` (Mitspieler → Host), `deliverychaos/v1/<code>/dn/<sitzung>` (Host → ein Mitspieler), `deliverychaos/v1/rooms/<code>` (Eintrag für die Liste, **retained**, mit **Last Will** leer, damit geschlossene Spiele verschwinden).
- Der **Host** veröffentlicht alle ~4 s einen Listen-Eintrag (`v1|Hostname|Menschen|Bots|L oder R`). Die **Liste** fragt alle Server ab und blendet Einträge aus, die älter als ~20 s sind.
- **Ausfallsicherheit (aus Erfahrung nötig!):** Öffentliche Server antworten **manchmal nicht**. Deshalb: Host weicht auf den nächsten Server aus; Beitritt **bis zu 3 Versuche**, Liste **bis zu 4 Versuche** pro Server, mit kurzer Pause (1–2,5 s). Gesamtzeit für Beitritt ca. 26 s.
- Eigener, schlanker **MQTT-3.1.1-Client** (CONNECT, SUBSCRIBE, PUBLISH, PINGREQ alle 12 s, Last Will). In Godot über `StreamPeerTCP`.
- **Direktweg:** TCP-Server auf **Port 7777** (ENet oder eigenes TCP – Wahl offen). [OFFEN]

### 11.3 Spielmodell
- **Host-Autorität für das Spiel**, **Client-Autorität für die eigene Bewegung:**
  - Jeder Spieler fährt seinen **eigenen Wagen lokal** (gutes Gefühl, keine Verzögerung) und meldet **~30× pro Sekunde** Position, Drehung, Geschwindigkeit, Lenkwinkel, „Boden berührt“.
  - Der **Host** entscheidet: **Aufheben, Abliefern, Punkte, Serie, Zeit, Pakete (Spawn/Verschwinden), Bots**, Podest-Start.
  - Der Host sendet **~20× pro Sekunde** einen **Snapshot** (Zustand, Restzeit, Countdown, alle Wagen, alle Pakete mit Besitzer, Punkte, wer was trägt).
- **Fremde Wagen** sind bei jedem **kinematische Proxys**: sie werden **weich** zur gemeldeten Position geführt (Interpolation/Extrapolation), Räder und Figur animieren mit.
- **Ereignisse** (Aufgehoben, Geliefert, Falsch, Verloren, Express) schickt der Host **gezielt an den betroffenen Spieler** (Text, Farbe, Dauer, Klang).
- **Aufprälle** meldet der Mitspieler an den Host (Stärke), der entscheidet über Paketverlust.
- **Lobby-Zustand** (Teilnehmer, Namen, Farben, Rundenzeit) sendet der Host regelmäßig und bei jeder Änderung.
- **Farbwunsch** eines Mitspielers geht an den Host; der prüft, ob die Farbe frei ist, und gibt sie weiter.
- **Protokoll-Version** wird beim Beitritt geprüft (bei Abweichung „Unterschiedliche Spielversionen“).
- **Verbindungsüberwachung:** Ping vom Mitspieler, „Bye“-Nachricht beim Verlassen, Timeout ca. 10 s → „Der Host antwortet nicht mehr.“

### 11.4 Nachrichtenarten (Vorlage)
Hello, Welcome, Lobby, Start, CartState, Snapshot, Event, Impact, ToLobby, Full, Ping, Bye, Profile. (Inhalte siehe Unity-Projekt `Net.cs`.)

### 11.5 Hinweise für Spieler (Text im Spiel/README)
- Öffentliche Gratis-Server sind ein Angebot Dritter ohne Garantie; Spielcodes nicht öffentlich posten.
- In Netzen, die Port 1883 sperren (Schule, Firma), geht nur der direkte Weg im selben Netzwerk.
- Windows fragt beim ersten Hosten nach der Firewall → „Zugriff zulassen“.

---

## 12. Computergegner (Bots)

- Fahren **den Wagen wie ein Spieler** (gleiche Physik, gleiche Steuer-Eingabe, nur automatisch gesetzt).
- **Navigation:** Wegfindung über **NavMesh**. **Wichtig:** Agentenradius ca. **0,95 m** (Wagenbreite + Rand), sonst bleiben Bots an Kanten und Stapeln hängen. NavMesh vor Trigger-Zonen/Bühne erzeugen.
- **Ziele:** ohne Paket das nächste **eigene** freie Paket (Express bevorzugt), mit Paket die **passende Station**.
- **Fahrverhalten:** **Wunschtempo-Regelung** (nach Abstand und Ausrichtung zum Wegpunkt, rechtzeitig bremsen), **zwei Fühlerstrahlen** gegen Hindernisse und andere Wagen, **Steckenbleiben-Erkennung** mit kurzem Zurücksetzen. **Fähigkeit** pro Bot zufällig (0,62–0,82), damit nicht alle gleich gut sind.
- Bots rühren **fremde Pakete nicht an**.
- Namen „Bot 1“, „Bot 2“ …, eigene Farbe, jederzeit einzeln entfernbar (im Warteraum).

---

## 13. Grafik – hier soll es **viel besser** werden

Der Hauptgrund für den Neubau: **die Unity-Version sieht zu simpel aus.** Zielbild: **glaubwürdiges, realistisches Lager** statt bunter Klötze.

### 13.1 Look
- **Realistische Materialien (PBR):** Beton-Boden mit Fugen, leicht **spiegelnd** (Pfützen/Glanz), Metall-Regale mit **Kratzern**, Pappkartons mit **Beschriftung/Klebeband**, Kunststoffkisten, Paletten aus Holz, Folienwickel, Gitterboxen.
- **Regale:** echte **Hochregale** (Stützen, Querträger, Bodenebenen) mit **vielen verschiedenen Kartons und Paletten**, nicht zufällige Quader; **Sicherheitsfarben** (Blau/Orange), Gangschilder, Nummern, Warnstreifen.
- **Halle:** Stahlträger, Dachbinder, **Leuchtbänder** (industrielle Hallenlampen), Hallentore (Rolltore), Rampen, Gabelstapler, Hubwagen, Förderbänder, Container, Säulen mit Anfahrschutz.
- **Licht:** **globale Beleuchtung** (Godot **SDFGI** oder **VoxelGI/LightmapGI**), weiche Schatten, **SSAO**, **SSR** (Reflexionen auf dem Boden), **Volumetrischer Nebel** leicht (Staub im Licht), **Bloom** für Lampen und leuchtende Strahlen.
- **Post-Processing:** Tonemapping (Filmic/ACES), leichte Vignette, Farbkorrektur, evtl. leichtes Filmkorn. **Kein** übertriebener Look.
- **Farbe bleibt als Spielhilfe:** Spielerfarben (Pakete, Strahlen, Platten, Fahnen, Kleidung), Stationsfarben, Boost-Felder – aber in **realistischem Rahmen** (leuchtende Markierungen, Kreidespray-/Lackmarkierungen am Boden, keine Neonfarben überall).
- **Wagen und Figur** realistisch modelliert und texturiert (siehe Abschnitt 7).

### 13.2 Siegerbühne
- **Eigener Raum** hinter der Halle (Studio-Look): dunkle Wand mit **farbigen Lichtstreifen**, **Scheinwerfer** (weiß von oben, Farbe von den Seiten), glänzender dunkler Boden, **Podest** mit Stufen (Gold/Silber/Bronze, Zahlen 1–3, Plätze 4–5 daneben), **Konfetti-Partikel**, Rauch/Lichtstrahlen.
- Wagen stehen **kinematisch** auf den Stufen (leicht zur Kamera gedreht); der **Sieger hüpft und jubelt**.

### 13.3 Effekte
- **Funkenregen/Konfetti** bei Lieferung (Spielerfarbe).
- **Boost:** kurze Funken/Windlinien und Blickwinkel-Kick.
- **Staub/Reifenspuren** bei Drift (dezent).
- **Leuchtstrahlen** (Pakete, Stationen) als weich leuchtende Volumen, nicht als harte Zylinder.
- **Wagenschatten** weich und realistisch.

### 13.4 Leistung (wichtig auf Intel Iris Xe!)
- **Qualitätsstufen** (Niedrig/Mittel/Hoch/Ultra) in den Einstellungen: Schatten, GI, SSAO/SSR, Nebel, Auflösungsskalierung (FSR).
- **Niedrig** ≈ einfache Beleuchtung, keine GI, Compatibility-ähnlich → 100+ FPS.
- **Instanzierung** (MultiMesh) für Regale/Kartons, **Occlusion Culling**, **LODs**, **Nur ein Kamerabild** (kein Splitscreen).
- Bildrate in der Entwicklung per F3 und per Test messen. **Ziel: mittlere Stufe ≥ 60 FPS auf der Entwicklungs-Grafik.**

---

## 14. Audio

- **Wagen:** Rollgeräusch (Tempo = Lautstärke/Tonhöhe), **Gitterrappeln** ab mittlerem Tempo, **Bump** beim Anstoßen (Stärke → Lautstärke, Tonhöhe leicht zufällig), **Absprung**, **Landung**, **Boost**.
- **Spiel:** **Paket aufheben** (Pop), **Abliefern** (drei steigende Glockentöne), **Falsch/Verloren** (dumpfer Summer), **Countdown-Ticks** (höher werdend), **LOS**, **Express aufgetaucht**, **Siegerfanfare**.
- **Umgebung:** leises Hallenrauschen, entfernte Gabelstapler/Förderband, Hall passend zur Halle.
- **Musik:** läuft im Menü und in der Runde, **M** schaltet stumm. **Musikdatei nicht ins Repo** (`Audio/Music.*` in `.gitignore`).
- **Eigene Töne** können in einen Ordner gelegt werden und ersetzen die mitgelieferten (Name = Funktion). Fehlt eine Datei, spielt ein **selbst erzeugter Ersatzton**.
- **Lautstärken** in den Einstellungen (Musik, Effekte, Wagen).

---

## 15. Welten / Umfang in Stufen

| Stufe | Inhalt | Wichtigkeit |
|---|---|---|
| **A – Kern** | Lager „Paket-Rush“ komplett (Abschnitte 4–14) | **muss** |
| **B – Politur** | Qualitätsstufen, Umbelegen der Steuerung, mehr Dekoration, mehr Effekte | soll |
| **C – Zusatz** | Zweite Karte (anderes Lager/Hafen/Supermarkt) | kann |
| **D – Alt** | Welt „Stadt mit Bombe“ (Ego, Lieferzone, Zündschnur 75 s, Explosion) als eigener Modus | kann [OFFEN] |

Die **Stadt-Welt** der Unity-Version: Ego-Perspektive, Wagen mit **scharfer Bombe** durch eine Stadt, Lieferzone (hellblauer Kreis) vor Ablauf der **Zündschnur** erreichen; jede Lieferung gibt eine neue, kürzere Schnur; Explosion mit Feuerball, Druckwelle, Wackeln, Zeitlupe. Wenn sie in Godot kommt, dann **als Mehrspieler-Modus** (z. B. wer zuerst liefert).

---

## 16. Testen und Bauen (muss von Anfang an einfach sein)

1. **Starten per Kommandozeile:** `Godot_v4.7.2-stable_win64.exe --path <Projektordner>` (Editor) bzw. `--headless`/`--quit-after` für Tests.
2. **Automatische Testläufe** (wie `run_wh.sh` in Unity): ein Testmodus per Startparameter (`--test-shots <Ordner>`), der eine Runde mit Bots automatisch spielt, **Screenshots** speichert und **Zahlen ins Log** schreibt (`[WH]`): Lobby, Fahren, Kurve (Neigung), Aufheben, Abliefern (richtig/falsch), Express, Boost, Bots, Podest, Bildrate.
3. **Online-Test** (wie `net_test.sh`): zwei Programme (Host + Mitspieler) über den Spielcode, prüft Lobby, Farbwechsel (keine doppelte Farbe), Fahren, Aufheben/Abliefern, Podest; Log `[NET]`.
4. **Screenshots ansehen** gehört zum Standard-Ablauf nach jeder optischen Änderung.
5. **Exportvorlage Windows** einrichten, Skript `build_windows.sh` erzeugt `DeliveryChaos-Windows.zip` (ohne Musik) für GitHub-Releases.
6. **Frische-Klon-Test:** Repo in neuen Ordner klonen und prüfen, dass es startet.
7. Fehlerbehandlung: Skriptfehler im Log müssen den Testlauf **laut scheitern lassen**.

---

## 17. Ordnerstruktur (Vorschlag)

```
delivery-chaos-godot/
  project.godot
  ANGABE.md              dieses Dokument
  README.md              Kurzanleitung (Deutsch)
  CREDITS.md             Quellen und Lizenzen aller Assets
  scenes/
	main_menu.tscn  lobby.tscn  warehouse.tscn  podium.tscn  hud.tscn
	cart.tscn  rider.tscn  package.tscn  station.tscn  boost_pad.tscn
  scripts/
	core/    game.gd (Rundenablauf)  player_data.gd  colors.gd  audio.gd
	cart/    cart_controller.gd  cart_lean.gd  camera_rig.gd  rider.gd
	world/   package.gd  station.gd  boost_pad.gd  spawner.gd
	bots/    bot_driver.gd
	net/     mqtt_client.gd  relay.gd  session.gd  protocol.gd  proxy_cart.gd
	ui/      menu.gd  waiting_room.gd  hud.gd  minimap.gd  podium_ui.gd
	test/    test_run.gd  net_test.gd
  assets/
	models/  textures/  hdri/  audio/  fonts/
  tools/                 Skripte zum Starten/Testen/Bauen
```

---

## 18. Meilensteine (Vorschlag für ca. 6 Monate, grob)

1. **Woche 1 – Grundlagen:** Projekt einrichten (Forward+), Git/Repo, Testablauf per Kommandozeile mit Screenshot, kleine **Realismus-Probeszene** (Halle, Licht, Material) auf der Entwicklungs-Grafik messen.
2. **Woche 2–4 – Fahren:** Wagen mit Raycast-Federung, Lenkung, Springen, Neigung, Kamera (Third/Ego), einfache Halle zum Fahren. Fahrgefühl **abnicken**.
3. **Woche 5–7 – Spiel (lokal als Host):** Pakete, Stationen, Punkte, Express, Serie, Boost, Timer, Rundenablauf, HUD, Minikarte, Boden-Pfeil.
4. **Woche 8–9 – Bots:** NavMesh, Fahrer, Tests mit 4 Bots.
5. **Woche 10–12 – Lobby und Podest:** Namen, Farben (eindeutig), Warteraum, Podium-Szene.
6. **Woche 13–16 – Netzwerk:** MQTT-Client, Spielcode, Liste, Host/Client-Modell, Proxys, Snapshots, Ausfallsicherheit; Online-Test.
7. **Woche 17–20 – Grafik-Ausbau:** realistische Assets, Beleuchtung (GI), Effekte, Figur/Wagen-Modelle, Qualitätsstufen, Leistungs-Arbeit.
8. **Woche 21–23 – Audio, Politur, Einstellungen, Umbelegen**, Fehlersuche, Dauertest.
9. **Woche 24 – Release:** Windows-Export, README, GitHub-Release, Frische-Klon-Test.

(Reihenfolge ist flexibel; **zuerst das Fahrgefühl und die Optik-Probe**, dann Spielregeln, dann Netzwerk.)

---

## 19. Abnahmekriterien (wann ist es „fertig“?)

- [ ] 5 Teilnehmer (Menschen und Bots) spielen eine komplette Runde online ohne Absturz.
- [ ] Beitritt per **Spielcode** und aus der **Liste** klappt zwischen zwei verschiedenen Netzwerken, auch wenn ein öffentlicher Server einmal nicht antwortet.
- [ ] Jeder Spieler sieht **nur seine eigenen Strahlen**, kann **nur eigene Pakete** aufheben.
- [ ] **Keine Farbe doppelt** (auch bei gleichzeitigem Wunsch).
- [ ] Fahrgefühl: Springen, Driften, Neigen, Boost wie beschrieben; Wagen **kippt nicht** um.
- [ ] Der Paketbote **steht hinter dem Wagen**, hat realistische Proportionen, **kein Rucksack**.
- [ ] Optik: Screenshots wirken **deutlich realistischer** als die Unity-Version (Bildvergleich).
- [ ] **≥ 60 FPS** auf mittlerer Stufe (Entwicklungs-Grafik), Niedrig-Stufe 100+ FPS.
- [ ] Podest mit Sieger, Konfetti und Fanfare funktioniert bei **allen** Mitspielern.
- [ ] Fertige `.exe` startet auf einem anderen Windows-PC ohne Editor.
- [ ] Automatische Tests laufen per Kommandozeile und erzeugen Screenshots + Logs.

---

## 20. Lehren aus der Unity-Version (nicht wiederholen!)

1. **Chibi-Figur mit riesigem Kopf** wirkte, als säße sie im Wagen → realistische Proportionen von Anfang an.
2. **Reibung 0** am Wagen-Collider, sonst blockiert die Physik das Lenken.
3. **Raycast-Federung** statt Radphysik; Chassis schwebt.
4. **NavMesh-Radius** an die Wagenbreite anpassen, **NavMesh vor Triggern** bauen.
5. **Start-Bahnen frei halten** (keine Hindernisse in den ersten 20 m).
6. **UI-Drehungen** immer mit eigener Matrix/eigenem Transform rechnen, nicht mit Hilfsfunktionen, die bei Skalierung verrutschen.
7. **Durchsichtige Materialien + Leuchten** (Emission) können über den durchsichtigen Stellen leuchten → Pfeile unbeleuchtet (Unlit) zeichnen.
8. **Öffentliche MQTT-Server sind unzuverlässig** → Wiederholversuche und mehrere Server.
9. **Projekt in OneDrive** verursacht Dateisperren und lange Pfade (Windows MAX_PATH) → `.git` außerhalb, kurze Pfade, Cache-Ordner nicht synchronisieren.
10. **Generator-Skripte pro Wagen** verloren Einstellungen bei mehreren Wagen → in Godot Szenen/Ressourcen **einmal** bauen und **instanzieren**.
11. **Musik nie ins Repo.**
12. **Jede optische Änderung per Screenshot prüfen**, nicht raten.

---

## 21. Offene Fragen (bitte beantworten)

1. **[OFFEN]** Soll die **Stadt mit Bombe** auch in den Neubau (Stufe D), oder nur das **Lager**?
2. **[OFFEN]** **Wie realistisch genau?** (Foto-Look wie ein Simulator, oder „realistisch, aber stilisiert“ wie bei großen Arcade-Spielen?)
3. **[OFFEN]** **Figur:** Soll ein **fertiges freies 3D-Modell** (Mensch) benutzt werden, oder soll ich eine einfache Figur selbst bauen?
4. **[OFFEN]** **Direktweg im WLAN:** ENet (Godot-Netzwerk) oder eigenes TCP wie in Unity?
5. **[OFFEN]** **Umbelegen der Steuerung** schon im ersten Wurf?
6. **[OFFEN]** **Mindest-PC:** Soll es auch auf sehr schwachen PCs laufen (Compatibility-Renderer als Rückfall)?
7. **[OFFEN]** Soll es später einen **eigenen Server** geben (statt öffentlicher MQTT-Server)?
8. **[OFFEN]** Name des Spiels bleibt „Delivery Chaos“?

---

## 22. Kurzfassung (zum Merken)

> Online-Mehrspieler-Lager-Rennen: 1–5 Teilnehmer (Menschen + Bots), jeder mit Namen und eigener Farbe. Man schiebt als **realistisch proportionierter Paketbote** einen **Einkaufswagen mit tollem Fahrgefühl** (Springen, Driften, Neigen) durch ein **realistisch aussehendes Hochregal-Lager**, holt **eigene Pakete** (Farbstrahl nur für einen selbst) und liefert sie an die **Station mit gleicher Zahl**. Express = 3 Punkte, Serien-Bonus, Boost-Felder. Am Ende **Siegerpodest** mit Konfetti. Beitritt per **Spielcode/Liste** ohne Router-Einstellungen. Gebaut in **Godot 4.7.2**, getestet per Kommandozeile mit Screenshots.
