#!/usr/bin/env python3
"""Keep WidgetKit archive images below its pixel-area limit; preserve app originals."""
import json
from pathlib import Path
import shutil
import subprocess
root = Path(__file__).resolve().parents[1]
source = root / 'Shared/Assets.xcassets'
target = root / 'Widget/Assets.xcassets'
target.mkdir(exist_ok=True)
shutil.copy2(source / 'Contents.json', target / 'Contents.json')
for item in source.glob('*.imageset'):
    dest = target / item.name
    shutil.copytree(item, dest, dirs_exist_ok=True)
    for image in dest.glob('*.png'):
        subprocess.run(['sips', '-Z', '960', str(image)], check=True, stdout=subprocess.DEVNULL)
    # Asset dimensions are explicitly set by the clock geometry, not intrinsic size.
    contents = json.loads((dest / 'Contents.json').read_text())
    (dest / 'Contents.json').write_text(json.dumps(contents, indent=2) + '\n')
