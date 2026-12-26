#!/usr/bin/env python3
"""Writes the string catalogues of the iPhone app from the strings of the Android app.

app/src/main/res/values*/ is the source; ios/strings/values*/ has the same layout and holds what only
the iPhone needs or words differently. Run it after a change to either:
    tools/ios-strings.py          writes ios/App/Resources/{Localizable,InfoPlist}.xcstrings
    tools/ios-strings.py --check  fails if they are out of date or a language differs in keys or placeholders
"""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ios/App/Resources"
LANGUAGES = ["en", "de", "es", "fr", "it", "pt", "nl", "pl", "tr", "ca"]
# Info.plist key -> string key.
INFO = {
    "NSLocationWhenInUseUsageDescription": "location_why",
    "NSMicrophoneUsageDescription": "mic_why",
    "NSSpeechRecognitionUsageDescription": "speech_why",
    # A purpose key of NSLocationTemporaryUsageDescriptionDictionary (project.yml).
    "Guidance": "location_precise_why",
}
PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?([sd])")


def unescape(s):
    """The rules of Android string resources."""
    s = s.strip()
    if len(s) > 1 and s[0] == s[-1] == '"' and s[-2] != "\\":
        s = s[1:-1]
    else:
        s = re.sub(r"\s+", " ", s)
    known = {"n": "\n", "t": "\t"}
    return re.sub(r"\\(u[0-9a-fA-F]{4}|.)", lambda m: chr(int(m[1][1:], 16)) if len(m[1]) == 5 else known.get(m[1], m[1]), s)


def swift(s):
    n = 0

    def one(m):
        nonlocal n
        n += 1
        return f"%{m[1] or n}${'@' if m[2] == 's' else 'ld'}"
    return PLACEHOLDER.sub(one, unescape(s))


def read(folder):
    """key -> text, or {quantity: text} for a plural. Item i of an array becomes key_i."""
    out = {}
    for f in sorted(folder.glob("*.xml")):
        for e in ET.parse(f).getroot():
            name = e.get("name")
            if e.tag == "string":
                out[name] = swift("".join(e.itertext()))
            elif e.tag == "plurals":
                out[name] = {i.get("quantity"): swift("".join(i.itertext())) for i in e}
            elif e.tag == "string-array":
                out |= {f"{name}_{n}": swift("".join(i.itertext())) for n, i in enumerate(e)}
    return out


def untranslated(folder):
    return {e.get("name") for f in folder.glob("*.xml") for e in ET.parse(f).getroot() if e.get("translatable") == "false"}


def holes(text):
    texts = text.values() if isinstance(text, dict) else [text]
    return {tuple(sorted(re.findall(r"%\d+\$(?:@|ld)", t))) for t in texts}


def unit(text):
    if isinstance(text, dict):
        return {"variations": {"plural": {q: unit(t) for q, t in text.items()}}}
    return {"stringUnit": {"state": "translated", "value": text}}


def catalogue(strings):
    return json.dumps({"sourceLanguage": "en", "strings": strings, "version": "1.0"}, ensure_ascii=False, indent=1, sort_keys=True) + "\n"


def main():
    every, only_english = {}, set()
    for lang in LANGUAGES:
        values = "values" if lang == "en" else f"values-{lang}"
        every[lang] = {}
        for base in (ROOT / "app/src/main/res", ROOT / "ios/strings"):
            every[lang] |= read(base / values)
            if lang == "en":
                only_english |= untranslated(base / values)
    base = {k: v for k, v in every["en"].items() if k not in only_english}
    problems = [
        f"{lang}: {k}" for lang in LANGUAGES[1:] for k in sorted(base.keys() | every[lang].keys())
        if k not in base or k not in every[lang] or holes(base[k]) != holes(every[lang][k])
    ]
    if problems:
        sys.exit("keys or placeholders differ:\n" + "\n".join(problems))
    files = {
        OUT / "Localizable.xcstrings": catalogue({
            k: {"extractionState": "manual", "localizations": {l: unit(every[l][k]) for l in LANGUAGES if k in every[l]}}
            for k in every["en"]
        }),
        OUT / "InfoPlist.xcstrings": catalogue({
            k: {"localizations": {l: unit(every[l][key]) for l in LANGUAGES}} for k, key in INFO.items()
        }),
    }
    if "--check" in sys.argv:
        old = [p.name for p, s in files.items() if p.read_text() != s]
        if old:
            sys.exit(f"out of date, run tools/ios-strings.py: {', '.join(old)}")
    else:
        for p, s in files.items():
            p.write_text(s)
        print(len(every["en"]), "keys in", len(LANGUAGES), "languages")


main()
