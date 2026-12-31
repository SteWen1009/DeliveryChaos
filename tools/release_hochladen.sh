#!/bin/sh
# Lädt die mit tools/release_bauen.py gebaute Version als neues GitHub-Release hoch (braucht das Programm "gh", angemeldet).
# Vorher muss der Commit gepusht sein. Ab dann findet der Updater im Spiel die neue Version.
cd "$(dirname "$0")/.." || exit 1
VER=$(tr -d '\r\n ' < version.txt)
DIR="$(python -c 'import tempfile;print(tempfile.gettempdir().replace(chr(92),"/"))')/delivery-chaos-release/release"
REPO=SteWen1009/DeliveryChaos
grep -q "\"version\": \"$VER\"" "$DIR/update.json" || { echo "In $DIR liegt nicht Version $VER. Erst tools/release_bauen.py starten."; exit 1; }
git fetch -q origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "Erst pushen."; exit 1; }
NOTES="$DIR/../notizen.md"
python -X utf8 - "$VER" "$NOTES" <<'P' || exit 1
import json, sys
ver, out = sys.argv[1:3]
n = json.load(open('tools/neuigkeiten.json', encoding='utf-8'))
base = 'https://github.com/SteWen1009/DeliveryChaos/releases/download/v%s/' % ver
open(out, 'w', encoding='utf-8', newline='\n').write(f'''**English:** {n["en"]}

**Deutsch:** {n["de"]}

| Download | English | Deutsch |
|---|---|---|
| **[DeliveryChaos-Windows.zip]({base}DeliveryChaos-Windows.zip)** | Recommended. Extract, start `DeliveryChaos.exe`. Updates itself from the main menu. | Empfohlen. Entpacken, `DeliveryChaos.exe` starten. Aktualisiert sich im Hauptmenü selbst. |
| [DeliveryChaos-Folder.zip]({base}DeliveryChaos-Folder.zip) | Godot project, start `DeliveryChaos.bat`. No updater. | Godot-Projekt, `DeliveryChaos.bat` starten. Ohne Updater. |

If Windows warns you: *More info → Run anyway*. / Falls Windows warnt: *Weitere Informationen → Trotzdem ausführen*.

The `update-…` files are only for the updater in the game. / Die Dateien `update-…` braucht nur der Updater im Spiel.
''')
P
# Als Entwurf anlegen und erst veröffentlichen, wenn alles oben ist: So findet der Updater nie eine halbe Version.
gh release view "v$VER" --repo $REPO >/dev/null 2>&1 || gh release create "v$VER" --repo $REPO --draft --target "$(git rev-parse HEAD)" --title "Delivery Chaos $VER" --notes-file "$NOTES" || exit 1
gh release upload "v$VER" "$DIR"/* --repo $REPO --clobber || exit 1
gh release edit "v$VER" --repo $REPO --draft=false --latest
