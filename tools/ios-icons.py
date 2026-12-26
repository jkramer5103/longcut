#!/usr/bin/env python3
"""Writes the icons of the iPhone app from the vector drawables of the Android app.

Every app/src/main/res/drawable/ic_*.xml becomes a template SVG imageset of the same name in
ios/App/Assets.xcassets/icons. Run it after a change to a drawable:
    tools/ios-icons.py          writes the imagesets
    tools/ios-icons.py --check  fails if they are out of date
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from xml.sax.saxutils import quoteattr

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "app/src/main/res/drawable"
OUT = ROOT / "ios/App/Assets.xcassets/icons"
ANDROID = "{http://schemas.android.com/apk/res/android}"
INFO = {"author": "xcode", "version": 1}


def colour(value):
    """(colour, alpha). The shape is all that counts: the app tints the icons."""
    if value == "@android:color/white":
        return "#FFFFFF", 1.0
    digits = value.lstrip("#")
    if len(digits) in (3, 4):
        digits = "".join(c * 2 for c in digits)
    alpha = 1.0
    if len(digits) == 8:
        alpha, digits = int(digits[:2], 16) / 255, digits[2:]
    int(digits, 16)
    return f"#{digits}", alpha


def path(e):
    known = {"pathData", "fillColor", "fillType", "fillAlpha", "strokeColor", "strokeWidth", "strokeAlpha",
             "strokeLineCap", "strokeLineJoin", "strokeMiterLimit", "name"}
    a = attributes(e, known)
    out = {"d": a["pathData"], "fill": "none"}
    for kind in ("fill", "stroke"):
        if f"{kind}Color" in a:
            value, alpha = colour(a[f"{kind}Color"])
            alpha *= float(a.get(f"{kind}Alpha", 1))
            out[kind] = value
            if alpha != 1:
                out[f"{kind}-opacity"] = f"{alpha:g}"
    if a.get("fillType") == "evenOdd":
        out["fill-rule"] = "evenodd"
    for android, svg in (("strokeWidth", "stroke-width"), ("strokeLineCap", "stroke-linecap"),
                         ("strokeLineJoin", "stroke-linejoin"), ("strokeMiterLimit", "stroke-miterlimit")):
        if android in a:
            out[svg] = a[android]
    return "<path " + " ".join(f"{k}={quoteattr(v)}" for k, v in out.items()) + "/>"


def group(e):
    a = attributes(e, {"translateX", "translateY", "scaleX", "scaleY", "rotation", "pivotX", "pivotY", "name"})
    n = lambda key, default=0: float(a.get(key, default))
    # Android: move the pivot to the origin, scale, rotate, move back and translate.
    t = (f"translate({n('translateX') + n('pivotX'):g} {n('translateY') + n('pivotY'):g}) rotate({n('rotation'):g}) "
         f"scale({n('scaleX', 1):g} {n('scaleY', 1):g}) translate({-n('pivotX'):g} {-n('pivotY'):g})")
    return f'<g transform="{t}">' + children(e) + "</g>"


def attributes(e, known):
    a = {k.removeprefix(ANDROID): v for k, v in e.attrib.items()}
    if unknown := a.keys() - known:
        sys.exit(f"<{e.tag}>: not converted: {', '.join(sorted(unknown))}")
    return a


def children(e):
    convert = {"path": path, "group": group}
    if other := [c.tag for c in e if c.tag not in convert]:
        sys.exit(f"not converted: <{other[0]}>")
    return "".join(convert[c.tag](c) for c in e)


def dump(data):
    return json.dumps(data, indent=2) + "\n"


def main():
    files = {OUT / "Contents.json": dump({"info": INFO})}
    for source in sorted(SOURCE.glob("ic_*.xml")):
        v = ET.parse(source).getroot()
        # No language of the app runs right to left, so `autoMirrored` has nothing to do.
        width, height = (v.get(f"{ANDROID}{k}").removesuffix("dp") for k in ("width", "height"))
        box = f'0 0 {v.get(ANDROID + "viewportWidth")} {v.get(ANDROID + "viewportHeight")}'
        folder = OUT / f"{source.stem}.imageset"
        files[folder / f"{source.stem}.svg"] = (
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="{box}">{children(v)}</svg>\n')
        files[folder / "Contents.json"] = dump({
            "images": [{"filename": f"{source.stem}.svg", "idiom": "universal"}], "info": INFO,
            "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
        })
    if "--check" in sys.argv:
        old = [str(p.relative_to(ROOT)) for p, s in files.items() if not p.exists() or p.read_text() != s]
        old += [str(p.relative_to(ROOT)) for p in OUT.glob("*/*") if p not in files]
        if old:
            sys.exit(f"out of date, run tools/ios-icons.py: {', '.join(old)}")
    else:
        for p, s in files.items():
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(s)
        print((len(files) - 1) // 2, "icons")


main()
