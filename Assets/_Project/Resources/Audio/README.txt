SOUNDS EINBAUEN
================
Datei hier in diesen Ordner ziehen und GENAU so benennen (Endung egal: wav, mp3, ogg).
Mehr ist nicht noetig - kein Einstellen im Editor, keine Szene anfassen.

  Music        Hintergrundmusik (Schleife)          <- deine Musik
  Explosion    Knall, wenn die Bombe hochgeht       <- dein Explosionssound
  CartRoll     Rollgeraeusch des Wagens (Schleife)  optional
  CartRattle   Gitter-Geklapper (Schleife)          optional, ohne Datei still
  Bump         Anstossen an Waende, Landung nach Sprung  optional
  Jump         Absprung                             optional
  Pickup       Paket aufgehoben (Lagerhalle)        optional
  Wrong        Falsche Station / Paket verloren     optional
  Boost        Boost-Feld (Lagerhalle)              optional
  Delivery     Ablieferung geschafft                optional
  BombTick     Ticken der Bombe                     optional
  Fuse         Zuendschnur-Zischen (Schleife)       optional

Fehlt eine Datei, spielt das Spiel einen selbst erzeugten Ersatzton.
Nur bei "Music" bleibt es still, bis eine Datei da ist.

Tipps
- Music: im Import-Fenster "Load Type: Streaming" waehlen (spart Speicher).
- CartRoll / CartRattle / Fuse muessen sich nahtlos wiederholen lassen.
  Lautstaerke und Tonhoehe steuert das Spiel selbst nach Tempo.
- Lautstaerke aendern: Skript GameAudio.cs, oben die Felder _musicVolume,
  _effectsVolume, _cartVolume.
- Im Spiel: M schaltet die Musik stumm.
