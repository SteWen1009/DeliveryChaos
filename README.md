<p align="center"><img src="docs/banner.jpg" alt="Delivery Chaos" width="100%"></p>

<p align="center">
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Windows.zip"><img src="docs/btn-exe-en.svg" alt="Download for Windows"></a>
  &nbsp;
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Folder.zip"><img src="docs/btn-folder-en.svg" alt="Download the folder version"></a>
</p>

<p align="center">
  <a href="https://github.com/SteWen1009/DeliveryChaos/releases/latest"><img src="https://img.shields.io/github/v/release/SteWen1009/DeliveryChaos?label=version&color=d6286b" alt="Latest version"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-24303f" alt="Windows 10 / 11">
  <img src="https://img.shields.io/badge/Godot-4.7-478cbf" alt="Godot 4.7">
  <img src="https://img.shields.io/badge/language-English%20%7C%20Deutsch-24303f" alt="English and German">
</p>

<p align="center"><b>English</b> · <a href="README.de.md">Deutsch</a></p>

**You are a bomb courier.** There are always three live bombs on the map, each with its own fuse. Load them onto your cart and
take each one to the station with the matching number, the shortest fuse first. There is no round timer: what counts is
**how many bombs you deliver before one goes off**. And the fuses keep getting shorter.

| | |
|---|---|
| ![Industrial yard](docs/spiel.jpg) | ![Warehouse](docs/lagerhalle.jpg) |
| ![Gold mine](docs/goldmine.jpg) | ![Alpine village](docs/bergdorf.jpg) |

## Features
- **Four maps:** industrial yard, warehouse, gold mine and a snowy alpine village with mirror-smooth ice.
- **Five carts** that all drive differently: shopping cart, pallet jack, wheelbarrow, hand truck and wagon.
- **Pick-ups:** cooling spray, turbo, a magnet that pulls bombs to you and a shield that survives one explosion.
- **Multiplayer over Steam** for up to five players, with oil slicks, freeze bombs and a time thief.
- **Huge explosions:** in single player, one blast tears down half the map.
- **34 hats to unlock**, from a hard hat to an elephant. Man or woman, eight skin tones.
- **Online leaderboard** for each map.
- **English and German**, switchable in the settings.
- Keyboard, Xbox and Nintendo controllers with matching button icons.

![Explosion](docs/explosion.jpg)

## Download and play
Windows 10 or 11 (64-bit) with a dedicated graphics card is recommended. Weaker PCs can pick a lower graphics preset.

### Option 1: the .exe with automatic updates (recommended)
1. Download **[DeliveryChaos-Windows.zip](https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Windows.zip)** (about 600 MB).
2. **Extract the whole ZIP** to a folder of your own, for example on the desktop (not `Program Files`).
3. Double-click `DeliveryChaos.exe`.

When a new version is out, the main menu shows an **update button**. The game downloads only the files that changed, checks them and restarts.

> **Windows says "Windows protected your PC"?** The game is not signed because a certificate costs money. Click **More info → Run anyway**.
> Every release lists its checksums in `SHA256SUMS.txt`.

### Option 2: the folder version without updates
1. Download **[DeliveryChaos-Folder.zip](https://github.com/SteWen1009/DeliveryChaos/releases/latest/download/DeliveryChaos-Folder.zip)** (about 380 MB) and extract it.
2. Double-click `DeliveryChaos.bat`.

This is the complete Godot project. If Godot 4.7.2 is missing, the file downloads it once from the official source and checks it.
The first start takes a few minutes. There is no updater here, so you download the new ZIP for each new version.

Both versions share your name, settings, hats and best scores.

## Controls
You can also find these in the game under **Settings → Controls**.

| Action | Keyboard | Xbox | Nintendo |
|---|---|---|---|
| Drive / reverse | W / S | RT / LT | ZR / ZL |
| Steer | A / D | left stick | left stick |
| Jump | Space | A | B |
| Put the bomb down | E or Q | B | A |
| Use a trick (multiplayer) | F | RB | R |
| Change camera | C | Y | X |
| Look around | hold mouse button | right stick | right stick |
| Get back up | R | X | Y |
| Pause | Esc | Menu | + |
| Minimap / music / FPS | N / M / F3 | View / – / – | − / – / – |

## Rules
- **Drive over** a bomb to load it. Drive onto the station with the same number to defuse it. A new bomb appears right away.
- If **one** fuse runs out, the round is over. Fuses keep burning on your cart.
- **Points:** 1 per bomb, +1 for every third bomb in a row delivered in the right order, +1 for a delivery in the last 5 seconds.
- A hard hit throws the bomb off your cart.

![Pick-ups](docs/extras.jpg)

## Multiplayer
Up to **5 players, 5 minutes**: whoever delivers the most bombs wins. Everyone has their own bombs, but you can ram each other.
If one of your bombs goes off, you are out. The last one standing wins right away. Crates marked **?** give you a trick to use against the others.
Multiplayer rounds don't count for the leaderboard.

1. Everyone starts Steam and Delivery Chaos **in the same version**.
2. One player picks **Multiplayer → Create new round** and invites Steam friends.
3. The others accept in Steam or join from the multiplayer menu.

Steam shows "Spacewar" while you play. That is the name of Steam's free test access, because the game has no Steam page of its own.
Friends need Delivery Chaos **open before** they accept the invitation.

![Multiplayer](docs/mehrspieler.jpg)

## Leaderboard and privacy
The game uploads only your player name, bombs, points, time, number of rounds and the date, and everyone with the game can see them.
A name belongs to the PC that used it first. You can play without internet, and your result is uploaded later.

## Characters and carts
![Characters and hats](docs/kopfbedeckungen.jpg)
![Carts](docs/wagen.jpg)

## For developers
Made with [Godot 4.7.2](https://godotengine.org) in GDScript. Open `project.godot` or run `DeliveryChaos.bat`.
How the game is built, tested and released is described in [docs/ENTWICKLUNG.md](docs/ENTWICKLUNG.md) (German).

Found a bug? [Open an issue](https://github.com/SteWen1009/DeliveryChaos/issues).

## Credits and licence
Most models and textures come from [Poly Haven](https://polyhaven.com) and [ambientCG](https://ambientcg.com) (CC0), the characters from
Microsoft Rocketbox (MIT). The full list is in [CREDITS.md](CREDITS.md). Third-party assets keep their own licences.
There is no open-source licence for the game's own code so far.
Steam is a trademark of Valve Corporation. This is not an official Steam game.
