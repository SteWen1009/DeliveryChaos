# Baut eine Version zum Veröffentlichen (Windows). Vorher version.txt hochzählen und alles committen.
#   python tools/release_bauen.py            -> <Temp>/delivery-chaos-release/release mit allen Dateien für GitHub,
#                                               die beiden ZIPs zum Weitergeben zusätzlich in build/
#   python tools/release_bauen.py --probe D  -> Paket-Fassung nur nach D bauen (zum Testen, auch ohne Commit)
# Danach: tools/release_hochladen.sh
#
# Die .exe-Fassung besteht aus DeliveryChaos.exe, DeliveryChaos.pck (Programm) und data/*.pck (Modelle, Texturen, Figuren).
# Die Pakete werden immer gleich aufgeteilt. Ändert sich ein Modell, ändert sich nur sein Paket, und das Update bleibt klein.
import gzip, hashlib, json, os, re, shutil, subprocess, sys, tempfile, zipfile, zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
os.chdir(ROOT)
GODOT = os.path.join(ROOT, 'godot', 'Godot_v4.7.2-stable_win64_console.exe')
REPO = 'https://github.com/SteWen1009/DeliveryChaos'
WORK = os.path.join(tempfile.gettempdir(), 'delivery-chaos-release')  # nicht im Projekt: OneDrive würde alles mit hochladen
VERSION = open('version.txt').read().strip()
MODELS, TEXTURES = 8, 6
NOTES = json.load(open('tools/neuigkeiten.json', encoding='utf-8'))


def godot(*args):
    r = subprocess.run([GODOT, '--headless', '--path', '.', *args], env={**os.environ, 'DC_NO_SAVE': '1'}, capture_output=True, text=True, encoding='utf-8', errors='replace')
    bad = [l for l in (r.stdout + r.stderr).splitlines() if re.search(r'SCRIPT ERROR|Parse Error|Export.*fail|Cannot', l)]
    if r.returncode or bad:
        sys.exit('Godot: ' + '\n'.join(bad or (r.stdout + r.stderr).splitlines()[-15:]))


def pack_of(path):
    """In welches Paket gehört eine Datei? '' = Programm."""
    p = path.split('/')
    if p[0] != 'assets':
        return ''
    if p[1] == 'm':
        return 'data/modelle%d.pck' % (zlib.crc32(p[2].encode()) % MODELS + 1)
    if p[1] == 't':
        return 'data/texturen%d.pck' % (zlib.crc32(p[2].encode()) % TEXTURES + 1)
    return 'data/figuren.pck' if p[1] in ('rider', 'rider_f', 'hats') else 'data/welt.pck'


def sha(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        while b := f.read(1 << 20):
            h.update(b)
    return h.hexdigest()


def build_app(out):
    """Exportiert das Projekt nach <out> und teilt es in Pakete auf."""
    shutil.rmtree(out, ignore_errors=True)
    tmp = tempfile.mkdtemp()
    os.makedirs(os.path.join(out, 'data'))
    godot('--export-release', 'Windows', os.path.join(tmp, 'DeliveryChaos.exe'))
    for f in ('DeliveryChaos.exe', 'libgodotsteam.windows.template_debug.x86_64.dll', 'steam_api64.dll'):
        shutil.move(os.path.join(tmp, f), os.path.join(out, f))
    # den Inhalt der exportierten .pck auspacken und neu verteilen
    files = os.path.join(tmp, 'files')
    godot('--script', 'res://tools/pakete.gd', '--', 'auspacken', os.path.join(tmp, 'DeliveryChaos.pck'), files)
    names = sorted(os.path.relpath(os.path.join(d, f), files).replace('\\', '/') for d, _, fs in os.walk(files) for f in fs)
    source = {}  # .godot/imported/... -> ursprüngliche Datei
    for n in names:
        if n.endswith('.import'):
            for m in re.findall(r'"res://(\.godot/imported/[^"]+)"', open(os.path.join(files, n), encoding='utf-8').read()):
                source[m] = n[:-7]
    packs = {}
    for n in names:
        packs.setdefault(pack_of(source.get(n, n)), []).append(n)
    data = sorted(p for p in packs if p)
    with open(os.path.join(files, 'packs.txt'), 'w', newline='\n') as f:
        f.write('\n'.join(data) + '\n')
    packs[''].append('packs.txt')
    plan = {os.path.join(out, p or 'DeliveryChaos.pck').replace('\\', '/'): sorted(n) for p, n in packs.items()}
    json.dump({'root': files.replace('\\', '/'), 'packs': plan}, open(os.path.join(tmp, 'plan.json'), 'w'))
    godot('--script', 'res://tools/pakete.gd', '--', 'packen', os.path.join(tmp, 'plan.json'))
    shutil.rmtree(tmp, ignore_errors=True)
    return ['DeliveryChaos.exe', 'DeliveryChaos.pck', 'libgodotsteam.windows.template_debug.x86_64.dll', 'steam_api64.dll'] + data


def feed(app, paths, to, base):
    """update.json und die gepackten Einzeldateien für den Updater."""
    files = []
    for p in paths:
        src = os.path.join(app, p)
        asset = 'update-' + os.path.basename(p) + '.gz'
        with open(src, 'rb') as a, open(os.path.join(to, asset), 'wb') as raw, gzip.GzipFile('', 'wb', 6, raw, mtime=0) as z:
            shutil.copyfileobj(a, z, 1 << 20)
        files.append({'path': p, 'size': os.path.getsize(src), 'sha256': sha(src), 'load': os.path.getsize(os.path.join(to, asset)), 'url': base + asset})
    json.dump({'version': VERSION, 'notes': NOTES, 'files': files}, open(os.path.join(to, 'update.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)


README = '''DELIVERY CHAOS %s

Deutsch
  1. Das ganze ZIP entpacken (nicht nur hineinklicken).
  2. DeliveryChaos.exe doppelklicken.
  Meldet sich Windows ("Der Computer wurde durch Windows geschuetzt"): Weitere Informationen > Trotzdem ausfuehren.
  Gibt es eine neue Version, zeigt das Hauptmenue einen Knopf zum Aktualisieren.

English
  1. Extract the whole ZIP (don't just open it).
  2. Double-click DeliveryChaos.exe.
  If Windows warns you ("Windows protected your PC"): More info > Run anyway.
  When a new version is out, the main menu shows an update button.

%s
'''


def main():
    if '--probe' in sys.argv:
        out = os.path.abspath(sys.argv[sys.argv.index('--probe') + 1])
        for p in build_app(out):
            print('%10.1f MB  %s' % (os.path.getsize(os.path.join(out, p)) / 1e6, p))
        return
    if subprocess.run(['git', 'status', '--porcelain'], capture_output=True, text=True).stdout.strip():
        sys.exit('Es gibt noch Änderungen ohne Commit.')
    rel = os.path.join(WORK, 'release')
    shutil.rmtree(rel, ignore_errors=True)
    os.makedirs(rel)
    app = os.path.join(WORK, 'DeliveryChaos')
    paths = build_app(app)
    feed(app, paths, rel, '%s/releases/download/v%s/' % (REPO, VERSION))
    with zipfile.ZipFile(os.path.join(rel, 'DeliveryChaos-Windows.zip'), 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for p in paths:
            z.write(os.path.join(app, p), 'DeliveryChaos/' + p)
        z.writestr('DeliveryChaos/README.txt', (README % (VERSION, REPO)).replace('\n', '\r\n'))
        z.write('CREDITS.md', 'DeliveryChaos/CREDITS.md')
    subprocess.run(['git', 'archive', '--format=zip', '--prefix=DeliveryChaos/', '-o', os.path.join(rel, 'DeliveryChaos-Folder.zip'), 'HEAD'], check=True)
    names = sorted(os.listdir(rel))
    with open(os.path.join(rel, 'SHA256SUMS.txt'), 'w', newline='\n') as f:
        for n in names:
            f.write('%s  %s\n' % (sha(os.path.join(rel, n)), n))
    os.makedirs('build', exist_ok=True)
    open('build/.gdignore', 'a').close()
    for n in ('DeliveryChaos-Windows.zip', 'DeliveryChaos-Folder.zip'):
        shutil.copy(os.path.join(rel, n), os.path.join('build', n))
    for n in sorted(os.listdir(rel)):
        print('%10.1f MB  %s' % (os.path.getsize(os.path.join(rel, n)) / 1e6, n))


main()
