#!/usr/bin/env python3
"""Restaurants, shops and other places from Overture Maps for one region of packer/regions.json.

    pip install duckdb
    tools/places.py <region id> <out.places.tsv> [overture release | local places .parquet]

Writes `lat lon key=value name phone website address brand` separated by tabs, which `search build` takes beside
the .osm.pbf files (there OSM wins over a duplicate), and prints the datasets and licences of the rows written,
so that NOTICE can name them (packer/src/bin/release.rs).

A wrong place sends somebody to a wrong door, so much is left out.
"""

import json
import os
import math
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

RELEASE = "2026-12-16.0"
# Below this, under 2 in 3 rows that have a namesake in OSM lie within 150 m of it (Dénia; above: mostly 70-93 %).
CONFIDENCE = 0.75
# More rows than this on the very same coordinate: the geocoder's fallback (a street's first number), not a door.
STACK = 10

# Overture taxonomy.primary → the OSM tag that classify() (packer/src/search.rs) and TRADES (core/src/search.rs)
# know. What is missing is left out: homes to rent, services that come to you, offices, makers, nature, sights.
TAGS = {
    tag: words.split()
    for tag, words in {
        "amenity=restaurant": "restaurant buffet_restaurant diner gastropub",
        "amenity=fast_food": "fast_food_restaurant sandwich_shop food_truck_stand",
        "amenity=cafe": "cafe coffee_shop tea_room cafeteria",
        "amenity=bar": "bar tapas_bar pub irish_pub cocktail_bar beer_bar wine_bar sports_bar gay_bar lounge",
        "amenity=biergarten": "beer_garden",
        "amenity=nightclub": "dance_club",
        "amenity=ice_cream": "ice_cream_shop frozen_yogurt_shop",
        "amenity=pharmacy": "pharmacy",
        "amenity=dentist": "dental_clinic general_dentistry cosmetic_dentistry orthodontics",
        "amenity=doctors": "doctors_office family_practice pediatric_clinic public_health_clinic dermatology "
        "ophthalmology cardiology urology obstetrics_and_gynecology psychiatry primary_care_or_general_clinic",
        "healthcare=physiotherapist": "physical_therapy",
        "amenity=veterinary": "veterinarian",
        "amenity=bank": "bank bank_or_credit_union",
        "amenity=atm": "atm",
        "amenity=fuel": "gas_station fueling_station",
        "amenity=charging_station": "ev_charging_station",
        "amenity=car_wash": "car_wash",
        "amenity=car_rental": "car_rental_service",
        "amenity=bicycle_rental": "bike_rental",
        "amenity=cinema": "movie_theater",
        "amenity=theatre": "theatre_venue",
        "tourism=gallery": "art_gallery",
        "tourism=hotel": "hotel resort",
        "tourism=hostel": "hostel",
        "tourism=guest_house": "bed_and_breakfast guest_house lodge",
        "tourism=motel": "motel",
        "tourism=camp_site": "campground",
        "leisure=fitness_centre": "gym fitness_studio yoga_studio pilates_studio boxing_class",
        "shop=supermarket": "grocery_store supermarket organic_grocery_store",
        "shop=convenience": "convenience_store",
        "shop=bakery": "bakery",
        "shop=pastry": "dessert_shop custom_cakes_shop",
        "shop=chocolate": "chocolatier",
        "shop=confectionery": "candy_store",
        "shop=butcher": "butcher_shop",
        "shop=seafood": "fishmonger seafood_market",
        "shop=greengrocer": "produce_store greengrocer",
        "shop=deli": "delicatessen",
        "shop=health_food": "health_food_store",
        "shop=alcohol": "liquor_store beer_wine_spirits_store",
        "shop=hairdresser": "hair_salon barber hair_stylist",
        "shop=beauty": "beauty_salon nail_salon skin_care_and_makeup spa esthetician laser_hair_removal medical_spa",
        "shop=massage": "massage_therapy",
        "shop=tattoo": "tattoo_and_piercing tattoo",
        "shop=cosmetics": "cosmetics_and_fragrance_store beauty_supply_store",
        "shop=clothes": "clothing_store womens_clothing_store mens_clothing_store childrens_clothing_store "
        "fashion_boutique fashion_and_apparel_store lingerie_store bridal_shop formal_wear_store "
        "sportswear_store second_hand_clothing_store",
        "shop=shoes": "shoe_store",
        "shop=shoe_repair": "shoe_repair",
        "shop=tailor": "sewing_and_alterations",
        "shop=jewelry": "jewelry_store",
        "shop=bag": "fashion_accessories_store luggage_store leather_goods_store",
        "shop=optician": "eyewear_store optometry",
        "shop=hearing_aids": "hearing_aid_store",
        "shop=laundry": "laundromat laundry_service",
        "shop=dry_cleaning": "dry_cleaning",
        "shop=locksmith": "key_and_locksmith",
        "shop=chemist": "drugstore",
        "shop=car_repair": "automotive_repair auto_body_shop auto_electrical_repair automotive_service auto_detailing",
        "shop=motorcycle_repair": "motorcycle_repair",
        "shop=tyres": "tire_shop tire_dealer_and_repair",
        "shop=car": "auto_dealer used_auto_dealer",
        "shop=motorcycle": "motorcycle_dealer",
        "shop=car_parts": "auto_parts_store",
        "shop=bicycle": "bike_store",
        "shop=furniture": "furniture_store",
        "shop=bed": "mattress_store",
        "shop=hardware": "hardware_store",
        "shop=doityourself": "home_improvement_store",
        "shop=trade": "building_supply_store lumber_store",
        "shop=houseware": "home_goods_store home_decor_store kitchen_supply_store",
        "shop=electronics": "electronics_store appliance_store",
        "shop=computer": "computer_store",
        "shop=mobile_phone": "mobile_phone_store mobile_phone_repair",
        "shop=books": "bookstore",
        "shop=newsagent": "newspaper_and_magazines_store",
        "shop=stationery": "business_office_supplies_and_stationery office_supply_store",
        "shop=toys": "toy_store",
        "shop=pet": "pet_store",
        "shop=pet_grooming": "pet_groomer",
        "shop=florist": "florist flowers_and_gifts_store",
        "shop=gift": "gift_shop",
        "shop=second_hand": "second_hand_store",
        "shop=antiques": "antique_store",
        "shop=tobacco": "tobacco_shop",
        "shop=e-cigarette": "smoke_and_vape_store",
        "shop=lottery": "lottery_vendor",
        "shop=travel_agency": "travel_agent",
        "shop=sports": "sporting_goods_store",
        "shop=fabric": "fabric_store",
        "shop=carpet": "carpet_store",
        "shop=lighting": "lighting_store",
        "shop=paint": "paint_store",
        "shop=garden_centre": "nursery_and_gardening_store",
        "shop=department_store": "department_store",
        "shop=variety_store": "discount_store",
        "shop=mall": "shopping_mall",
        "shop=yes": "shopping outlet_store specialty_store hobby_shop",
    }.items()
}
TAG = {word: tag for tag, words in TAGS.items() for word in words}

# Legal forms that registers write behind the name and no sign does.
LEGAL = re.compile(
    r"[\s,]+\(?(s\.?\s?l\.?(\s?[ul]\.?)?|s\.?\s?a\.?(\s?u\.?)?|c\.\s?b\.?|s\.\s?c\.(\s?p\.)?|gmbh( & co\.? ?kg)?|e\.\s?k\.|ohg|gbr)\)?$",
    re.I,
)
# "Carrefour Express Calle de la Mar 14 - Denia": the address behind a name would answer for the street.
STREET = re.compile(r"(?<=\w)[\s,|–-]+(calle|carrer|c/|avenida|avinguda|avda\.?)\s.*\d.*$", re.I)
# "Pizza Grill - Denia Alicante - SPAIN": where it is, written for a search engine.
WHERE = re.compile(r"(\s[-–|]\s[^-–|]*\b(spain|españa|alicante)\b[^-–|]*)+$", re.I)
CASH = re.compile(r"cajero|geldautomat", re.I)
HAIR = re.compile(r"peluquer|perruqu|barber|friseur|frisör|hairdress|coiffe", re.I)
FLOWERS = re.compile(r"flor|fleur|blume|flower", re.I)
# Registers and Meta file every flat to let as a hotel; a hotel says that it is one.
INN = re.compile(r"hotel|hôtel|hostal|hostel|parador|pensi[oó]n|pension|resort|\binn\b|albergue|camping|motel|gasthof", re.I)
# Overture's pharmacies include drugstores, clinics and lawyers, its filling stations and banks private people and
# insurance agents. These kinds have to say in their name what they are.
SAYS = {
    tag: re.compile(words, re.I)
    for tag, words in {
        "amenity=pharmacy": r"apothek|pharm|farm[aàá]c|\bfcia\b",
        "amenity=fuel": r"tank|station|estaci|gasoliner|petr|oil|gas|\b(e\.?s\.|eess|shell|aral|esso|total|totalenergies|jet|"
        r"hem|star|orlen|bp|repsol|cepsa|moeve|galp|agip|eni|avia|q8|classic|bft|elan|bonarea|petroprix)\b",
        "amenity=bank": r"bank|banc|banq|caixa|caja|cajero|kasse|geldautomat|cajamar|bbva|santander|sabadell|haspa|\bing\b",
    }.items()
}
DRUGSTORE = re.compile(r"\bdm\b|rossmann|budni|drogerie|drogu?er|schlecker|drogist", re.I)
# "Reformas García" is a craftsman who comes to you, not a shop.
BUILDER = re.compile(r"construc|reforma|obras\b|excavac|bauunternehm", re.I)


def clean(text):
    return " ".join((text or "").replace(";", ",").split())


def name_of(raw):
    """The name as a sign would write it, or None."""
    n = clean(raw)
    n = LEGAL.sub("", WHERE.sub("", STREET.sub("", n))).strip(" .,-|•")
    if len(n) < 2 or "_" in n or "@" in n or not any(c.isalpha() for c in n):
        return None
    return n.title() if n.isupper() and len(n.split()) > 1 else n


def tag_of(primary, name):
    tag = TAG.get(primary) or ("amenity=restaurant" if (primary or "").endswith("_restaurant") else None)
    if tag and CASH.match(name):
        return "amenity=atm"
    if tag in SAYS and not SAYS[tag].search(name):
        return "shop=chemist" if tag == "amenity=pharmacy" and DRUGSTORE.search(name) else None
    if tag == "shop=beauty" and HAIR.search(name):
        return "shop=hairdresser"
    if tag == "shop=florist" and not FLOWERS.search(name):
        return "shop=gift"
    if tag and tag.startswith("tourism=") and tag != "tourism=gallery" and not INN.search(name):
        return None
    if tag in ("shop=doityourself", "shop=trade") and BUILDER.search(name):
        return None
    return tag


def address(freeform, postcode, town):
    street = clean(freeform).strip(" ,")
    if not street:
        return ""
    rest = " ".join(w for w in (clean(postcode), clean(town)) if w and w.lower() not in street.lower())
    return f"{street}, {rest}" if rest else street


def metres(a, b):
    return math.hypot(a[0] - b[0], (a[1] - b[1]) * math.cos(math.radians(a[0]))) * 111_195


def strays(rows):
    """Indexes of rows whose position can't be right. `rows`: ((lat, lon), locality, postcode)."""
    stack = Counter(at for at, *_ in rows)
    towns = defaultdict(list)
    for at, *names in rows:
        for key in enumerate(names):
            towns[key].append(at)
    # A town's or postcode's middle and how far it reaches (nine rows in ten); a row far outside names another
    # town's street.
    reach = {}
    for town, ats in towns.items():
        if town[1] and len(ats) >= 20:
            mid = tuple(sorted(axis)[len(axis) // 2] for axis in zip(*ats))
            far = sorted(metres(mid, at) for at in ats)[len(ats) * 9 // 10]
            reach[town] = mid, max(10_000, 3 * far)
    return {
        i
        for i, (at, *names) in enumerate(rows)
        if stack[at] > STACK or any(key in reach and metres(reach[key][0], at) > reach[key][1] for key in enumerate(names))
    }


def check():
    assert name_of("Neumáticos Eleuterio S.l.") == "Neumáticos Eleuterio"
    assert name_of("Pescados B Juan S L") == "Pescados B Juan"
    assert name_of("CAMISETAS LOGOCOLOR") == "Camisetas Logocolor" and name_of("BBVA") == "BBVA"
    assert name_of("Carrefour Express Calle de la Mar 14 - Denia - Alicante") == "Carrefour Express"
    assert name_of("Bar La Calle") == "Bar La Calle" and name_of("Calle 8") == "Calle 8"
    assert name_of("farmacia_server") is None and name_of("24") is None
    assert tag_of("spanish_restaurant", "x") == "amenity=restaurant"
    assert tag_of("fast_food_restaurant", "x") == "amenity=fast_food"
    assert tag_of("beauty_salon", "Peluquería Rubio") == "shop=hairdresser"
    assert tag_of("beauty_salon", "Euforia Nails") == "shop=beauty"
    assert tag_of("hotel", "Villa Rosina") is None and tag_of("hotel", "Hostal Carrio") == "tourism=hotel"
    assert tag_of("holiday_rental_home", "Hotel") is None and tag_of("real_estate_agent", "x") is None
    assert tag_of("pharmacy", "Farmàcia Puig") == "amenity=pharmacy" and tag_of("pharmacy", "Amplifon Hörgeräte") is None
    assert tag_of("pharmacy", "dm-drogerie markt") == "shop=chemist"
    assert tag_of("gas_station", "JET Tankstelle") == "amenity=fuel" and tag_of("gas_station", "Sajjad Hosseini") is None
    assert tag_of("bank_or_credit_union", "Thomas Oelrich") is None and tag_of("bank_or_credit_union", "La Caixa") == "amenity=bank"
    assert address("Calle Loreto 5", "03700", "Dénia") == "Calle Loreto 5, 03700 Dénia"
    assert address("Plaza Mayor, 1 03502", "03502", "Benidorm") == "Plaza Mayor, 1 03502, Benidorm"
    assert address("", "03700", "Dénia") == ""
    town = [((38.84 + i * 1e-4, 0.1), "Dénia", "03700") for i in range(30)]
    assert strays(town + [((38.5, -0.2), "Dénia", "")]) == {30}
    assert strays(town + [((38.5, -0.2), "Xàbia", "03700")]) == {30}
    same = [((38.6, 0.1), "", "")]
    assert strays(same * 11) == set(range(11)) and not strays(same * 10)
    assert name_of("Pizza Grill - Denia AliCante - SPAIN") == "Pizza Grill" and name_of("Wemoto España") == "Wemoto España"
    assert tag_of("second_hand_store", "Cajero Euro Automatic Cash") == "amenity=atm"


def main():
    check()
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    region, out = sys.argv[1:3]
    release = sys.argv[3] if len(sys.argv) == 4 else RELEASE
    local = release.endswith(".parquet")
    if not local and not re.fullmatch(r"[\w.-]+", release):
        sys.exit(f"not a release name: {release}")
    if not out.endswith(".places.tsv"):
        sys.exit(f"the name must end in .places.tsv, else search build takes it for addresses: {out}")
    own = Path(__file__).resolve().parent.parent / "packer/regions.json"
    defs = json.loads(Path(os.environ.get("LONGCUT_REGIONS") or own).read_text())
    south, west, north, east = defs[region]["bbox"]

    import duckdb

    db = duckdb.connect()
    if not local:
        db.execute("install httpfs; load httpfs; set s3_region='us-west-2'; set threads=4; set memory_limit='3GB'")
    url = release if local else f"s3://overturemaps-us-west-2/release/{release}/theme=places/type=place/*.parquet"
    rows = db.execute(
        "select bbox.ymin, bbox.xmin, addresses[1].locality, operating_status, confidence, taxonomy.primary,"
        " names.primary, phones[1], websites[1], addresses[1].freeform, addresses[1].postcode, brand.names.primary,"
        " sources from read_parquet(?) where bbox.xmin between ? and ? and bbox.ymin between ? and ? order by id",
        [url, west, east, south, north],
    ).fetchall()
    bad = strays([((r[0], r[1]), r[2] or "", r[10] or "") for r in rows])

    written, why, sources = 0, Counter(), Counter()
    with open(out, "w", encoding="utf-8") as f:
        for i, (lat, lon, town, status, sure, primary, raw, phone, web, freeform, postcode, brand, src) in enumerate(rows):
            name = name_of(raw)
            tag = name and tag_of(primary, name)
            if status in ("permanently_closed", "temporarily_closed"):
                why["closed"] += 1
            elif not tag:
                why["not a place to drive to, or no usable name"] += 1
            elif (sure or 0) < CONFIDENCE:
                why["low confidence"] += 1
            elif i in bad:
                why["position"] += 1
            else:
                web = clean(web)
                if not web.startswith(("https://", "http://")):
                    web = ""
                line = [tag, name, clean(phone), web, address(freeform, postcode, town), clean(brand)]
                f.write(f"{lat:.7f}\t{lon:.7f}\t" + "\t".join(line) + "\n")
                written += 1
                sources.update({(s["dataset"], s["license"]) for s in src or []})
    if not written:
        sys.exit(f"no places for {region} in {release}")
    print(f"{out}: {written} places of {len(rows)}, Overture {release}")
    for reason, n in why.most_common():
        print(f"left out: {n} {reason}")
    for (dataset, licence), n in sorted(sources.items()):
        print(f"source: {dataset} {licence} ({n})")


if __name__ == "__main__":
    main()
