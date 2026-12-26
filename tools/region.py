#!/usr/bin/env python3
"""What tools/region.sh has to work out: which downloads cover a region and what a requested one is called.

    region.py grow <S,W,N,E> <km>                      the box with a margin, as W,S,E,N
    region.py extracts <S,W,N,E> <geofabrik index>     URLs of the smallest set of extracts
    region.py tiles <S,W,N,E>                          "dem|wc|chm name url [srcwin]" per raster tile
    region.py overture                                 the release in tools/places.py, else the newest one
    region.py name <S,W,N,E> <places.geojsonseq> <geofabrik index> [taken id …]
    region.py terrain <sources.csv> <attribution.json> credit lines, one per source of Mapterhorn's coverage
"""

import io
import json
import math
import re
import sys
import unicodedata
import urllib.request
import zipfile
from itertools import combinations
from pathlib import Path

CONTINENTS = {"africa", "antarctica", "asia", "australia-oceania", "central-america", "europe", "north-america", "south-america"}
# The packer looks 10 km beyond the crop, for the coast and for what is in sight.
MARGIN_KM = 11


def get(url, method="GET"):
    req = urllib.request.Request(url, method=method, headers={"User-Agent": "Longcut"})
    return urllib.request.urlopen(req, timeout=60)


def grow(box, km):
    """(south, west, north, east) with a margin."""
    south, west, north, east = box
    lat = km / 111.195
    lon = lat / math.cos(math.radians((south + north) / 2))
    return south - lat, west - lon, north + lat, east + lon


def polygons(geometry):
    return geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]


def crossings(geometry, lat):
    """Longitudes where the outline crosses a latitude: a point is inside when an odd number lies east of it."""
    xs = []
    for polygon in polygons(geometry):
        for ring in polygon:
            for (ax, ay, *_), (bx, by, *_) in zip(ring, ring[1:]):
                if (ay > lat) != (by > lat):
                    xs.append(ax + (lat - ay) / (by - ay) * (bx - ax))
    return sorted(xs)


def holds(geometry, lat, lon):
    return sum(x > lon for x in crossings(geometry, lat)) % 2 == 1


def covered(geometry, lats, lons):
    """Bit set of the grid points inside."""
    bits = 0
    for i, lat in enumerate(lats):
        xs = crossings(geometry, lat)
        for j, lon in enumerate(lons):
            if sum(x > lon for x in xs) % 2:
                bits |= 1 << (i * len(lons) + j)
    return bits


def cheapest(masks, need, size):
    """Ids with the least bytes in total that cover `need`. Sizes are asked for only where it matters."""
    masks = {k: m & need for k, m in masks.items() if m & need}
    sizes = {k: size(k) for k in masks}
    # Drop what another one does at least as well for no more bytes.
    for a in sorted(masks, key=lambda k: -sizes[k]):
        if any(b != a and masks[a] | masks[b] == masks[b] and sizes[b] <= sizes[a] for b in masks):
            del masks[a]
    best = None
    for n in range(1, min(len(masks), 5) + 1):
        for some in combinations(sorted(masks), n):
            have = 0
            for k in some:
                have |= masks[k]
            total = sum(sizes[k] for k in some)
            if have == need and (best is None or total < best[0]):
                best = total, list(some)
    if not best:
        sys.exit("no set of up to 5 extracts covers the region")
    return best[1]


def extracts(box, index):
    south, west, north, east = grow(box, MARGIN_KM - 1)
    n = 41
    lats = [south + (north - south) * i / (n - 1) for i in range(n)]
    lons = [west + (east - west) * i / (n - 1) for i in range(n)]
    features = {f["properties"]["id"]: f for f in index["features"] if f["properties"]["id"] not in CONTINENTS}
    masks = {k: covered(f["geometry"], lats, lons) for k, f in features.items()}
    # Land is what the finest extracts hold; the sea inside a country's outline is not worth its gigabytes.
    parents = {f["properties"].get("parent") for f in features.values()}
    need = 0
    for k, mask in masks.items():
        if k not in parents:
            need |= mask
    if not need:
        sys.exit("no OpenStreetMap extract holds this place")

    def size(k):
        with get(features[k]["properties"]["urls"]["pbf"], "HEAD") as r:
            return int(r.headers["Content-Length"])

    return [features[k]["properties"]["urls"]["pbf"] for k in cheapest(masks, need, size)]


def country(lat, lon, index):
    """ISO 3166-1 alpha-2 of the finest extract at the spot that names one."""
    ids = {f["properties"]["id"]: f["properties"] for f in index["features"]}

    def depth(p):
        return 1 + depth(ids[p["parent"]]) if p.get("parent") in ids else 0

    found = []
    for f in index["features"]:
        p = f["properties"]
        codes = p.get("iso3166-1:alpha2") or sorted({c[:2] for c in p.get("iso3166-2", [])})
        if len(codes) == 1 and holds(f["geometry"], lat, lon):
            found.append((depth(p), codes[0]))
    if found:
        return max(found)[1]
    # Extracts of two countries together (Ireland and Northern Ireland).
    # The nearest town of GeoNames' list (CC BY 4.0) decides.
    with get("https://download.geonames.org/export/dump/cities500.zip") as r:
        rows = zipfile.ZipFile(io.BytesIO(r.read())).read("cities500.txt").decode().splitlines()
    towns = (row.split("\t") for row in rows)
    squeeze = math.cos(math.radians(lat))
    return min(towns, key=lambda t: math.hypot(float(t[4]) - lat, (float(t[5]) - lon) * squeeze))[8]


def clean(name):
    """An OSM name as the app may show it: one line, no control or direction characters."""
    return " ".join("".join(c for c in str(name) if unicodedata.category(c)[0] != "C" or c.isspace()).split())[:60]


def slug(name):
    name = name.lower().translate(str.maketrans({"ß": "ss", "ø": "o", "ł": "l", "æ": "ae", "œ": "oe", "đ": "d", "ı": "i"}))
    plain = "".join(c for c in unicodedata.normalize("NFKD", name) if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", "-", plain).strip("-")[:40].strip("-")


RANKS = {"city": 3, "town": 2, "village": 1}


def place(features, box):
    """The biggest city, town or village in the box, the nearest to the middle among equals: (names, lat, lon)."""
    south, west, north, east = box
    mid = (south + north) / 2, (west + east) / 2
    best = None
    for f in features:
        tags, (lon, lat) = f["properties"], f["geometry"]["coordinates"][:2]
        rank = RANKS.get(tags.get("place"))
        if not rank or not clean(tags.get("name", "")) or not (south <= lat <= north and west <= lon <= east):
            continue
        digits = re.sub(r"[ .,']", "", str(tags.get("population", "")))
        # Without a figure the kind of place has to stand for it.
        people = int(digits) if digits.isdecimal() else 10 ** (rank + 2)
        far = math.hypot(lat - mid[0], (lon - mid[1]) * math.cos(math.radians(mid[0])))
        key = people, rank, -far
        if not best or key > best[0]:
            best = key, {lang: clean(tags.get(f"name:{lang}", "")) or clean(tags["name"]) for lang in ("de", "en", "es")}, lat, lon
    return best and best[1:]


def unique(names, box, taken):
    south, west, north, east = box
    base = slug(names["en"]) or slug(f"map {round((south + north) * 50)} {round((west + east) * 50)}")
    out, n = base, 1
    while out in taken:
        n += 1
        out = f"{base}-{n}"
    return out


def tiles(box):
    south, west, north, east = grow(box, MARGIN_KM)

    def corner(lat, lon):
        return f"{'S' if lat < 0 else 'N'}{abs(lat):02}", f"{'W' if lon < 0 else 'E'}{abs(lon):03}"

    def steps(a, b, size):
        return range(math.floor(a / size) * size, math.floor(b / size) * size + 1, size)

    for lat in steps(south, north, 1):
        for lon in steps(west, east, 1):
            name = "Copernicus_DSM_COG_10_{}_00_{}_00_DEM".format(*corner(lat, lon))
            yield "dem", name, f"https://copernicus-dem-30m.s3.amazonaws.com/{name}/{name}.tif", ""
    for lat in steps(south, north, 3):
        for lon in steps(west, east, 3):
            name = "".join(corner(lat, lon))
            yield "wc", name, f"https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_{name}_Map.tif", ""

    # Canopy heights: Web Mercator tiles of zoom 7, 32768 pixels a side; only the window of the region is read.
    half, side = math.pi * 6_378_137, 32768
    size = 2 * half / 128
    pixel = size / side
    mx = lambda lon: math.radians(lon) * 6_378_137
    my = lambda lat: math.asinh(math.tan(math.radians(lat))) * 6_378_137
    for x in range(int((mx(west) + half) // size), int((mx(east) + half) // size) + 1):
        for y in range(int((half - my(north)) // size), int((half - my(south)) // size) + 1):
            key = "".join(str((x >> i & 1) + 2 * (y >> i & 1)) for i in range(6, -1, -1))
            left, top = -half + x * size, half - y * size
            x0, x1 = max(0, math.floor((mx(west) - left) / pixel)), min(side, math.ceil((mx(east) - left) / pixel))
            y0, y1 = max(0, math.floor((top - my(north)) / pixel)), min(side, math.ceil((top - my(south)) / pixel))
            url = f"https://dataforgood-fb-data.s3.amazonaws.com/forests/v2/global/dinov3_global_chm_v2_ml3_10m_p95/chm/{key}.tif"
            yield "chm", key, url, f"{x0} {y0} {x1 - x0} {y1 - y0}"


def overture():
    wanted = re.search(r'^RELEASE = "([\w.-]+)"', (Path(__file__).resolve().parent / "places.py").read_text(), re.M)[1]
    with get("https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/") as r:
        there = re.findall(r"<Prefix>release/([\w.-]+)/</Prefix>", r.read().decode())
    return wanted if wanted in there else max(there)


def terrain(sources, attribution):
    by_id = {s["source"]: s for s in attribution}
    lines = set()
    for key in sources:
        if key == "glo30":
            lines.add("Terrain: Copernicus GLO-30, see above")
        elif key.startswith("es"):
            lines.add("Terrain: MDT02 / MDT05, Instituto Geográfico Nacional, CC-BY 4.0 scne.es")
        else:
            # An unknown source stops the build: it must not go without its credit.
            lines.add(f"Terrain: {clean_line(by_id[key]['producer'])}, {clean_line(by_id[key]['license'])}")
    if not lines:
        sys.exit("Mapterhorn's coverage names no source for this region")
    return sorted(lines)


def clean_line(text):
    return " ".join(text.split())


def check():
    square = {"type": "Polygon", "coordinates": [[[0, 0], [4, 0], [4, 4], [0, 4], [0, 0]], [[1, 1], [2, 1], [2, 2], [1, 2], [1, 1]]]}
    assert holds(square, 3, 3) and not holds(square, 1.5, 1.5) and not holds(square, 5, 1)
    sizes = {"all": 100, "west": 30, "east": 30, "tiny": 1}
    assert cheapest({"all": 0b11, "west": 0b10, "east": 0b01, "tiny": 0}, 0b11, sizes.get) == ["east", "west"]
    assert cheapest({"all": 0b11, "west": 0b10}, 0b11, sizes.get) == ["all"]
    assert slug("Alicante / Alacant") == "alicante-alacant" and slug("Łódź") == "lodz" and slug("東京") == ""
    assert clean("A\u202e\x07  B\n") == "A B"
    point = lambda lat, lon, **tags: {"geometry": {"coordinates": [lon, lat]}, "properties": tags}
    names, *_ = place(
        [
            point(1, 1, place="village", name="Near", population="90000"),
            point(1.5, 1.5, place="city", name="Far", population="120 000", **{"name:es": "Lejos"}),
            point(9, 9, place="city", name="Outside", population="9000000"),
            point(1, 1, place="hamlet", name="Hamlet", population="999999"),
        ],
        (0, 0, 2, 2),
    )
    assert names == {"de": "Far", "en": "Far", "es": "Lejos"}
    assert place([point(1, 1, place="hamlet", name="x")], (0, 0, 2, 2)) is None
    assert unique(names, (0, 0, 2, 2), {"far", "far-2"}) == "far-3"
    assert unique({"en": "東京"}, (35.5, 139.5, 35.9, 139.9), set()) == "map-3570-13970"
    got = {(kind, name) for kind, name, *_ in tiles((38.15, -0.80, 38.52, -0.30))}
    assert got == {
        ("dem", "Copernicus_DSM_COG_10_N38_00_W001_00_DEM"),
        ("wc", "N36W003"),
        ("chm", "0331113"),
    }, got
    assert terrain(["es2a", "es5b", "glo30"], []) == [
        "Terrain: Copernicus GLO-30, see above",
        "Terrain: MDT02 / MDT05, Instituto Geográfico Nacional, CC-BY 4.0 scne.es",
    ]


def main():
    check()
    cmd, args = (sys.argv[1], sys.argv[2:]) if len(sys.argv) > 1 else ("", [])
    box = lambda: tuple(float(v) for v in args[0].split(","))
    if cmd == "check":
        print("ok")
    elif cmd == "grow":
        south, west, north, east = grow(box(), float(args[1]))
        print(f"{west:.5f},{south:.5f},{east:.5f},{north:.5f}")
    elif cmd == "extracts":
        print("\n".join(extracts(box(), json.loads(Path(args[1]).read_text()))))
    elif cmd == "tiles":
        for tile in tiles(box()):
            print(*tile)
    elif cmd == "overture":
        print(overture())
    elif cmd == "name":
        with open(args[1], encoding="utf-8") as f:
            found = place([json.loads(line.lstrip("\x1e")) for line in f if line.strip("\x1e\n ")], box())
        if not found:
            print("no city, town or village here", file=sys.stderr)
            sys.exit(3)
        names, lat, lon = found
        index = json.loads(Path(args[2]).read_text())
        out = {"id": unique(names, box(), set(args[3:])), "name": names, "country": country(lat, lon, index)}
        print(json.dumps(out, ensure_ascii=False))
    elif cmd == "terrain":
        rows = Path(args[0]).read_text().split()
        print("\n".join(terrain(sorted({r.strip('"') for r in rows[1:]}), json.loads(Path(args[1]).read_text()))))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
