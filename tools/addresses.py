#!/usr/bin/env python3
"""House numbers from Overture Maps (official registers) for one region of packer/regions.json.

    pip install duckdb
    tools/addresses.py <region id> <out.tsv> [overture release]

Writes `lat lon number unit street` separated by tabs, which `search build` takes beside the .osm.pbf files,
and prints the datasets and licences found, so that NOTICE can name them (packer/src/bin/release.rs).
"""

import json
import os
import re
import sys
from pathlib import Path

RELEASE = "2026-12-16.0"
# "CALLE NOGUERA LA" and "AVENIDA DENIA, DE": the Spanish register writes these words behind the name.
TRAILING = re.compile(r"^(\S+) (.+?)[ ,]+(DE LA|DE LAS|DE LOS|DE LES|DE L'|DE L|D'EN|DEL|DELS|DE|LA|LAS|LOS|EL|LES|ELS|L'|D'|THE)$")
SMALL = {"de", "del", "dels", "d", "la", "las", "los", "les", "el", "els", "l", "y", "i", "a", "al", "en", "the"}


def title(word):
    if re.fullmatch(r"[IVX]{2,}|.*\d.*[A-Z].*|.*[A-Z].*\d.*", word):  # XXIII, CV-670
        return word
    return "-".join(p.capitalize() for p in word.split("-"))


def spanish(street):
    """Register capitals → the way a sign writes it. None: not a street."""
    s = " ".join(street.split())
    s = re.sub(r"(?<=\S)-\s*[A-Z]\.[A-Z. ]*$", "", s)  # "-S.A.GOLF", "-A.H.": the register's note of the estate
    s = re.sub(r"^([^ ,]+), \S+ ", r"\1 ", s)  # "PASAJE, PASADIZO SANT ANTONI"
    s = re.sub(r"\b([LD]),\s*(?=\w)", r"\1'", s)  # "L,ALMUNIA"
    if re.fullmatch(r"(LUGAR |DISEMINADOS )?DISEMINADOS", s):  # "scattered houses": numbers repeat all over town
        return None
    if m := TRAILING.match(s):
        s = f"{m[1]} {m[3]}{'' if m[3].endswith(chr(39)) else ' '}{m[2]}"
    out = []
    for i, w in enumerate(s.split()):
        if i and (m := re.fullmatch(r"([LD]')(.+)", w)):
            out.append(m[1].lower() + title(m[2]))
        else:
            out.append(w.lower() if i and w.lower().rstrip("'") in SMALL else title(w))
    return " ".join(out)


def house(number, unit):
    """("12", "a"), or None for "S-N" and the like."""
    m = re.fullmatch(r"0*([1-9]\d{0,3})\s*([A-Za-z]?)", (number or "").strip())
    if not m:
        return None
    unit = (unit or "").strip() or m[2]
    return m[1], unit.lower() if re.fullmatch(r"[A-Za-z]", unit) else ""


def check():
    assert spanish("CALLE NOGUERA LA") == "Calle la Noguera"
    assert spanish("AVENIDA DENIA, DE") == "Avenida de Denia"
    assert spanish("PASAJE, PASADIZO SANT ANTONI") == "Pasaje Sant Antoni"
    assert spanish("URBANIZACION L,ALMUNIA 1A FASE") == "Urbanizacion l'Almunia 1A Fase"
    assert spanish("PLAZA ESGLESIA L'") == "Plaza l'Esglesia"
    assert spanish("CARRETERA CV-670") == "Carretera CV-670"
    assert spanish("LUGAR DISEMINADOS") is None
    assert spanish("CALLE SELLA-S.A.GOLF") == "Calle Sella" and spanish("CALLE BRUSSEL.LES") == "Calle Brussel.les"
    assert house("12", "A") == ("12", "a")
    assert house("S-N", None) is None and house("0", None) is None
    assert house("7", "Ñ") == ("7", "")


def main():
    check()
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    region, out = sys.argv[1:3]
    release = sys.argv[3] if len(sys.argv) == 4 else RELEASE
    if not re.fullmatch(r"[\w.-]+", release):
        sys.exit(f"not a release name: {release}")
    own = Path(__file__).resolve().parent.parent / "packer/regions.json"
    defs = json.loads(Path(os.environ.get("LONGCUT_REGIONS") or own).read_text())
    south, west, north, east = defs[region]["bbox"]
    country = defs[region]["country"]

    import duckdb

    db = duckdb.connect()
    db.execute("install httpfs; load httpfs; set s3_region='us-west-2'; set threads=4; set memory_limit='3GB'")
    url = f"s3://overturemaps-us-west-2/release/{release}/theme=addresses/type=address/*.parquet"
    db.execute(
        f"create table a as select street, number, unit, bbox.ymin lat, bbox.xmin lon, sources from read_parquet('{url}')"
        " where bbox.xmin between ? and ? and bbox.ymin between ? and ? and country = ?",
        [west, east, south, north, country],
    )
    written = skipped = 0
    with open(out, "w", encoding="utf-8") as f:
        for street, number, unit, lat, lon in db.execute(
            "select street, number, unit, lat, lon from a order by all"
        ).fetchall():
            h = house(number, unit)
            name = " ".join((street or "").split())
            if name.isupper() and country == "ES":
                name = spanish(name)
            if h and name:
                f.write(f"{lat:.7f}\t{lon:.7f}\t{h[0]}\t{h[1]}\t{name}\n")
                written += 1
            else:
                skipped += 1
    if not written:
        sys.exit(f"no addresses for {region} in release {release}")
    print(f"{out}: {written} addresses, {skipped} without a usable number or street, Overture {release}")
    for row in db.execute(
        "select s.provider, s.dataset, s.license, count(*) from (select unnest(sources) s from a) group by all order by all"
    ).fetchall():
        print("source: {} {} {} ({})".format(*row))


if __name__ == "__main__":
    main()
