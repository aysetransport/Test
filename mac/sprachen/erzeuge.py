#!/usr/bin/env python3
"""Erzeugt <Ziel>/<Sprache>.lproj/Localizable.strings aus web/sprachen.json und mac/sprachen/fahrer.json (Vorrang).
Aufruf: erzeuge.py <Ziel>   oder   erzeuge.py --fehlt <Datei.swift> …  (Texte ohne Übersetzung)"""
import itertools, json, pathlib, re, sys

hier = pathlib.Path(__file__).resolve().parent
quellen = hier.parent / 'Sources'
# Anderes Wort auf dem Mac, gleiche Bedeutung wie in der Web-App
GLEICH = {'Sichern': 'Speichern'}

def texte(s):
  """Alle Texte einer Swift-Datei als Liste von Teilen; zwischen zwei Teilen steht je ein eingesetzter Wert."""
  i, n, raus = 0, len(s), []
  def text(i):
    teile, t = [], ''
    while i < n and s[i] != '"':
      if s[i] == '\\' and s[i + 1] == '(':
        teile.append(t); t = ''; i += 2; tiefe = 1
        while tiefe:
          if s[i] == '"': i = text(i + 1)
          else:
            tiefe += {'(': 1, ')': -1}.get(s[i], 0); i += 1
      elif s[i] == '\\': t += {'n': '\n', 't': '\t'}.get(s[i + 1], s[i + 1]); i += 2
      elif s[i] == '\n': return i
      else: t += s[i]; i += 1
    raus.append(teile + [t]); return i + 1
  while i < n:
    if s.startswith('//', i): i = s.find('\n', i) if '\n' in s[i:] else n
    elif s.startswith('"""', i): i = s.find('"""', i + 3) + 3
    elif s[i] == '"': i = text(i + 1)
    else: i += 1
  return raus

def buch():
  web = json.loads((hier.parent.parent / 'web/sprachen.json').read_text())
  b = {s: dict(zip(web['schluessel'], l)) for s, l in web['uebersetzung'].items()}
  eigene = json.loads((hier / 'fahrer.json').read_text()) if (hier / 'fahrer.json').exists() else {}
  for i, s in enumerate(eigene.get('sprachen', [])): b[s].update({k: l[i] for k, l in eigene['texte'].items()})
  return b

def finde(d, teile):
  """(Übersetzung mit # je Wert) oder None; „…“, Punkt, Doppelpunkt und feste Zahlen dürfen abweichen."""
  roh = '#'.join(teile)
  if '#' in ''.join(teile) or not re.search(r'[A-Za-zÄÖÜäöü]{2}', roh): return None
  kern = re.sub(r'\s*[….:?!*]+$', '', roh); ende = roh[len(kern):]
  for k in [roh, GLEICH.get(kern, kern), kern + ' …', kern + '…', kern + '.', kern + ':', kern + '?', kern + '!']:
    for zahlen in ([], re.findall(r'\d+', k)):
      schluessel = re.sub(r'\d+', '#', k) if zahlen else k; t = d.get(schluessel)
      if not t or t.count('#') != schluessel.count('#'): continue
      if zahlen:
        werte = iter([m if m != '#' else '#' for m in re.findall(r'\d+|#', k)]); t = re.sub('#', lambda _: next(werte), t)
      return t if k == roh else re.sub(r'\s*[….:?!]+$', '', t) + ende
  return None

def alle(dateien): return {tuple(t) for p in dateien for t in texte(p.read_text())}

if __name__ == '__main__':
  b = buch()
  if sys.argv[1] == '--fehlt':
    for t in sorted(alle(map(pathlib.Path, sys.argv[2:]))):
      if re.search(r'[A-Za-zÄÖÜäöü]{3}', ''.join(t)) and any(finde(d, t) is None for d in b.values()): print('#'.join(t))
    sys.exit()
  ziel, l = pathlib.Path(sys.argv[1]), sorted(alle(quellen.rglob('*.swift')))
  q = lambda s: s.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')
  def prozent(teile, arten): return ''.join(a + b for a, b in itertools.zip_longest([x.replace('%', '%%') for x in teile], arten, fillvalue=''))
  for s, d in {'de': {}, **b}.items():
    zeilen = {}
    for t in l:
      u = finde(d, t)
      if u is None or len(t) > 5: continue
      if len(t) == 1: zeilen[t[0]] = u; continue
      for arten in itertools.product(['%@', '%lld'], repeat=len(t) - 1): zeilen[prozent(t, arten)] = prozent(u.split('#'), arten)
    o = ziel / f'{s}.lproj'; o.mkdir(parents=True, exist_ok=True)
    (o / 'Localizable.strings').write_text('/* erzeugt aus web/sprachen.json und mac/sprachen/fahrer.json */\n' + ''.join(f'"{q(k)}" = "{q(v)}";\n' for k, v in sorted(zeilen.items())))
