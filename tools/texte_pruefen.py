# Prüft die Übersetzung: Jeder deutsche Text im Code muss in scripts/core/lang_en.gd stehen, und zusammengesetzte Texte
# ("..." % ...) müssen durch L.t() laufen. Aufruf: python tools/texte_pruefen.py  (Rückgabe 1 = es fehlt etwas)
import glob, re, sys

en_src = open('scripts/core/lang_en.gd', encoding='utf-8').read()
en = dict(re.findall(r'^\t"((?:[^"\\]|\\.)*)": "((?:[^"\\]|\\.)*)",', en_src, re.M))
SKIP = ('scripts/test/', 'scripts/core/lang_en', 'scripts/core/boot')
# technische Namen, Marken und Aufschriften, die in beiden Sprachen gleich sind
SAME = set('''DELIVERY CHAOS|Trümmer|Bruchstücke|Was fällt|Fahrer|Haus%d|Berg|Umland|Mitspieler%d|Deutsch|English|Voice%d|QWERTZUIOPÜ|ASDFGHJKLÖÄ|YXCVBNMß|Ultra|Xbox|Nintendo|%d FPS|Tab|Esc|ß|N'''.split('|'))
bad = 0
used = set()
for p in sorted(glob.glob('scripts/**/*.gd', recursive=True)):
    p = p.replace('\\', '/')
    if p.startswith(SKIP):
        continue
    off = False  # GFX: Beschreibungen nur für den Code, angezeigt werden die GFX_GROUPS
    for i, line in enumerate(open(p, encoding='utf-8'), 1):
        if line.startswith('const GFX'):
            off = line.startswith('const GFX:')
        if off:
            continue
        code = re.sub(r'(?<!["\w])#(?=([^"]*"[^"]*")*[^"]*$).*', '', line)
        if re.search(r'\bprint\(|push_error|push_warning|assert\(|res://|get_environment|\.name = |add_part|_solid\(', code):
            continue
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', code):
            t = m.group(1)
            used.add(t)
            if t in en:
                rest = code[m.end():]
                if '%' in t and re.search(r'%[dsf]', t) and rest.lstrip().startswith('%') and not code[:m.start()].endswith('L.t('):
                    print(f'{p}:{i}: ohne L.t(): {t}')
                    bad += 1
                continue
            german = re.search(r'[ÄÖÜäöüß„“]', t) or re.search(r'\b(der|die|das|ein|eine|ist|nicht|und|oder|mit|von|zu|noch|dein|deine|auf|im|bei|alle|Bombe|Runde)\b', t)
            if german and t not in SAME and '/' not in t:
                print(f'{p}:{i}: fehlt auf Englisch: {t}')
                bad += 1
for t in en:
    if t not in used:
        print(f'lang_en.gd: wird nicht mehr benutzt: {t}')
holders = lambda x: re.findall(r'%[.\d]*[dsf%]|\{\w+\}', x)
for t, e in en.items():
    if holders(t) != holders(e) and '% ' not in t:
        print(f'lang_en.gd: Platzhalter passen nicht: {t}')
        bad += 1
print(f'{len(en)} Texte, {bad} Fehler')
sys.exit(1 if bad else 0)
