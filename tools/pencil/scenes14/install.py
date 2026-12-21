#!/usr/bin/env python3
"""Put scenes built by new_scenes.py into the app.

usage: install.py SCENES_DIR id [id ...]
Runs tools/pencil/popup_edges.py on each folder (die-cut rims, shadow masks), copies the WebP files to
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
src, ids = Path(sys.argv[1]), sys.argv[2:]
for sid in ids:
    d = src / sid
    entry = json.loads((d / 'entry.json').read_text())
    if not any('shadow' in s for s in entry['diorama']['strips']):
        subprocess.run([sys.executable, str(ROOT / 'tools/pencil/popup_edges.py'), '--scene-dir', str(d)], check=True)
        entry = json.loads((d / 'entry.json').read_text())
    dst = ROOT / 'assets/scenes' / sid
    dst.mkdir(parents=True, exist_ok=True)
    for f in d.glob('*.webp'):
        shutil.copy2(f, dst / f.name)
    sj = ROOT / 'assets/scenes/scenes.json'
    scenes = [s for s in json.loads(sj.read_text()) if s['id'] != sid] + [entry]
    sj.write_text(json.dumps(scenes, indent=2, ensure_ascii=False) + '\n')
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
