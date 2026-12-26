#!/bin/bash
# Frames the phone screenshots for the README and rewrites its <!-- shots --> block from whatever is there.
#   tools/readme-shots.sh [folder with PNGs, default ~/build/umweg/shots]
# Look at every picture before committing: a screenshot can show an address.
set -euo pipefail
cd "$(dirname "$0")/.."
exec uv run -q --with pillow python - "${1:-$HOME/build/umweg/shots}" <<'PY'
import re, sys
from pathlib import Path
from PIL import Image, ImageDraw

src = sorted(Path(sys.argv[1]).glob('*.png'))
assert src, f'no PNG in {sys.argv[1]}'
out = Path('docs/readme/shots')
out.mkdir(parents=True, exist_ok=True)
for old in out.glob('*.webp'):
    old.unlink()

def mask(size, radius):
    big = Image.new('L', (size[0] * 3, size[1] * 3), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, big.width - 1, big.height - 1), radius * 3, fill=255)
    return big.resize(size, Image.LANCZOS)

tags = []
for p in src:
    im = Image.open(p).convert('RGB')
    w, h = im.size
    # Portrait phone shots lose the status and navigation bars (fractions of a 1080x2400 screen).
    if h > w * 1.8:
        im = im.crop((0, round(h * 0.031), w, round(h * 0.946)))
    im = im.resize((460, round(im.height * 460 / im.width)), Image.LANCZOS)
    b = 10
    frame = Image.new('RGBA', (im.width + 2 * b, im.height + 2 * b), (0, 0, 0, 0))
    size = frame.size
    frame.paste(Image.new('RGB', size, '#2A302B'), (0, 0), mask(size, 40))
    frame.paste(im, (b, b), mask(im.size, 30))
    name = re.sub(r'^\d+-', '', p.stem)
    frame.save(out / f'{name}.webp', quality=82, method=6)
    text = name.replace('-', ' ').capitalize()
    tags.append((f'  <img src="docs/readme/shots/{name}.webp" width="160" alt="App screenshot: {text.lower()}">', text))

def row(t):
    return ('<p align="center">\n' + '\n'.join(i for i, _ in t) + '\n</p>\n\n'
            + '<p align="center"><sub>In order: ' + ', '.join(n.lower() for _, n in t) + '.</sub></p>')

# The easter eggs stay behind a fold.
secret = [t for t in tags if t[1].startswith(('Space', 'Easter'))]
block = row([t for t in tags if t not in secret])
if secret:
    block += '\n\n<details>\n<summary>Spoiler: what happens if you keep zooming out</summary>\n\n' + row(secret) + '\n\n</details>'
readme = Path('README.md')
text, n = re.subn(r'(<!-- shots -->\n).*?(<!-- /shots -->)', lambda m: m[1] + block + '\n' + m[2], readme.read_text(), flags=re.S)
assert n == 1, 'README needs exactly one <!-- shots --> block'
readme.write_text(text)
print(f'{len(tags)} shots:', ', '.join(p.name for p in src))
PY
