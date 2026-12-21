#!/usr/bin/env python3
"""Put scenes built by new_scenes.py into the app.

usage: install.py [--pack] SCENES_DIR id [id ...]
With --pack the scene goes to the free scene pack instead: the files to tools/scenes/pack-src/<id>/ and the entry to
tools/scenes/pack-src/scenes.json, nothing bundled (add it to `packScenes` in scenes.dart by hand). Then
tools/scenes/build_pack.py --assets tools/scenes/pack-src --all --out SRC builds the pack. Without --pack it runs tools/pencil/popup_edges.py on each folder (die-cut rims, shadow masks), copies the WebP files to
assets/scenes/<id>/, adds or replaces the entry in assets/scenes/scenes.json, lists the files in pubspec.yaml and adds
the scene to the free list in lib/ui/screens/settings/scenes.dart (unless it is there already).
"""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
args = sys.argv[1:]
pack = args[:1] == ['--pack']
if pack:
    args = args[1:]
src, ids = Path(args[0]), args[1:]
home = ROOT / ('tools/scenes/pack-src' if pack else 'assets/scenes')
for sid in ids:
    d = src / sid
    entry = json.loads((d / 'entry.json').read_text())
    if not any('shadow' in s for s in entry['diorama']['strips']):
        subprocess.run([sys.executable, str(ROOT / 'tools/pencil/popup_edges.py'), '--scene-dir', str(d)], check=True)
        entry = json.loads((d / 'entry.json').read_text())
    dst = home / sid
    dst.mkdir(parents=True, exist_ok=True)
    for f in d.glob('*.webp'):
        shutil.copy2(f, dst / f.name)
    sj = home / 'scenes.json'
    scenes = [s for s in json.loads(sj.read_text()) if s['id'] != sid] + [entry]
    sj.write_text(json.dumps(scenes, indent=2, ensure_ascii=False) + '\n')
    if pack:
        print('installed in the pack sources', sid)
        continue
    pub = ROOT / 'pubspec.yaml'
    text = pub.read_text()
    files = sorted({s['file'] for b in ('diorama', 'diorama_dark') for s in entry[b]['strips']} |
                   {s['shadow'] for b in ('diorama', 'diorama_dark') for s in entry[b]['strips'] if 'shadow' in s} |
                   {entry['diorama']['sky'], entry['diorama_dark']['sky']})
    lines = ''.join(f'    - assets/scenes/{f}\n' for f in files if f'assets/scenes/{f}\n' not in text)
    text = text.replace('    - assets/scenes/scenes.json\n', '    - assets/scenes/scenes.json\n' + lines, 1)
    pub.write_text(text)
    dart = ROOT / 'lib/ui/screens/settings/scenes.dart'
    code = dart.read_text()
    if f"'{sid}'" not in code:
        line = f"  SceneInfo('{sid}', '{entry['title']}', SceneStyleSet.pencil),\n"
        code = re.sub(r"(const List<SceneInfo> scenes = \[\n)", r"\1" + line.replace('\\', '\\\\'), code, count=1)
        dart.write_text(code)
    print('installed', sid)
