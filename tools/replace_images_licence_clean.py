#!/usr/bin/env python3
"""Replace unverified internet photos with licence-clean assets (23 Dec 2026).

Route (P0 licence blocker, see licence register):
  1. Freely-licensed Wikimedia Commons photo, only when identity is strict:
     - Wikidata item for the place (country Iraq/Turkey/Iran/Syria) with a
       P18 image, or
     - Commons file whose title contains the place name AND whose
       categories/description carry regional context.
     Licence must be Public domain / CC0 / CC BY / CC BY-SA (no NC/ND/GFDL).
     Author, licence, licence URL and source page are recorded per image.
  2. Otherwise an original illustrated place card drawn programmatically
     by this script (own work, deterministic per filename).

Filenames are kept. Places -> 800x600, pictures -> 900x900 (map keeps
aspect, max 1200 wide), flag is drawn from scratch. Cropped/resized
Commons images are adaptations; that is recorded in the credits.

Usage:
  python3 tools/replace_images_licence_clean.py --discover   # report only
  python3 tools/replace_images_licence_clean.py --apply      # write assets
Outputs: assets/data/image_credits.json, /tmp/image-credits-table.md
"""
import argparse, hashlib, html, io, json, math, os, random, re, sys, time
import unicodedata, urllib.parse, urllib.request
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = "KurdJourneyLicenceCleanup/1.0 (educational app; contact via repo owner)"
DATE = "2026-12-23"

ALIASES = {
    "amed": ["Diyarbakır", "Amed"], "antep": ["Gaziantep"], "dersim": ["Tunceli", "Dersim"],
    "gever": ["Yüksekova"], "mus": ["Muş"], "urfa": ["Şanlıurfa"], "i-dil": ["İdil"],
    "igdir": ["Iğdır"], "i-slahiye": ["İslahiye"], "do-an-ehir": ["Doğanşehir"],
    "do-ubayaz-t": ["Doğubayazıt"], "viran-ehir": ["Viranşehir"], "erci": ["Erciş"],
    "bulan-k": ["Bulanık"], "ba-kale": ["Başkale"], "ak-akale": ["Akçakale"],
    "ald-ran": ["Çaldıran"], "be-iri": ["Beşiri"], "beyt-ebap": ["Beytüşşebap"],
    "gir-sp": ["Tell Abyad", "Girê Spî"], "sere-kaniye": ["Ras al-Ayn", "Serê Kaniyê"],
    "tirbesp": ["al-Qahtaniyah", "Tirbespî"], "kobani": ["Kobanî", "Ayn al-Arab"],
    "qamishlo": ["Qamishli"], "hasaka": ["Al-Hasakah"], "ukurca": ["Çukurca"],
    "semdinli": ["Şemdinli"], "sirnak": ["Şırnak"], "hakkari": ["Hakkâri"],
    "bingol": ["Bingöl"], "elazig": ["Elazığ"], "agri": ["Ağrı"], "suru": ["Suruç"],
    "ermik": ["Çermik"], "ng": ["Çüngüş"], "il-axa": ["Çılaxa"],
    "marea": ["Mare'"], "salahaddin": ["Salahaddin, Erbil"],
    "halabja-taza": ["Halabja Taza"], "taza-khurmatu": ["Taza Khurmatu"],
    "tel-hamis": ["Tell Hamis"], "tel-rifaat": ["Tell Rifaat"], "tel-temir": ["Tell Tamer"],
    "ain-issa": ["Ain Issa"], "al-bab": ["al-Bab"], "abu-rasin": ["Abu Rasin"],
    "sarpol-e-zahab": ["Sarpol-e Zahab"], "qasr-e-shirin": ["Qasr-e Shirin"],
    "eslamabad-e-gharb": ["Eslamabad-e Gharb"], "gilan-e-gharb": ["Gilan-e Gharb"],
    "salas-e-babajani": ["Salas-e Babajani"], "sain-qaleh": ["Sain Qaleh"],
    "shahin-dezh": ["Shahin Dezh"], "darreh-shahr": ["Darreh Shahr"],
    "haji-omaran": ["Haji Omaran"], "said-sadiq": ["Said Sadiq"],
    "qarah-hanjir": ["Qarah Hanjir"], "tal-afar": ["Tal Afar"], "taq-taq": ["Taq Taq"],
}

# Curated picture targets: file -> (search queries, required title tokens any-of)
PICTURES = {
    "erbil-citadel.webp": (["Erbil Citadel"], ["erbil"]),
    "rawandiz.webp": (["Rawandiz canyon", "Rawandiz"], ["rawandiz", "rawanduz"]),
    "lalish.webp": (["Lalish temple", "Lalish"], ["lalish", "lalesh"]),
    "amadiya.webp": (["Amadiya Iraq", "Amedi"], ["amadiya", "amedi"]),
    "bekhal.webp": (["Bekhal waterfall", "Bekhal"], ["bekhal", "bekhal"]),
    "gali-ali-bag.webp": (["Gali Ali Bag waterfall", "Gali Ali Beg"], ["gali"]),
    "shanidar.webp": (["Shanidar Cave"], ["shanidar"]),
    "kirkuk-citadel.webp": (["Kirkuk Citadel"], ["kirkuk"]),
    "hawraman.webp": (["Hawraman", "Hawraman valley"], ["hawraman", "huraman", "hawraman"]),
    "palangan.webp": (["Palangan village Iran", "Palangan"], ["palangan"]),
    "taq-bostan.webp": (["Taq Bostan", "Taq-e Bostan"], ["bostan", "bustan"]),
    "diyarbakir.webp": (["Diyarbakır walls", "Diyarbakir city walls"], ["diyarbak"]),
    "hasankeyf.webp": (["Hasankeyf"], ["hasankeyf"]),
    "mardin.webp": (["Mardin Turkey old town", "Mardin"], ["mardin"]),
    "akdamar.webp": (["Akdamar Island church", "Akdamar"], ["akdamar", "akhtamar"]),
    "duhok.webp": (["Duhok city", "Dohuk"], ["duhok", "dohuk"]),
    "azmar.webp": (["Azmar mountain Sulaymaniyah", "Azmar"], ["azmar"]),
    "zagros.webp": (["Zagros Mountains"], ["zagros"]),
    "halabja.webp": (["Halabja monument", "Halabja"], ["halabja"]),
    "soran.webp": (["Soran Erbil district", "Soran Iraq"], ["soran"]),
    "kilim.webp": (["Kurdish kilim rug", "kilim rug"], ["kilim"]),
    "tea.webp": (["Kurdish tea istikan", "tea istikan glass"], ["tea", "chai", "cay"]),
    "daf.webp": (["daf frame drum Kurdish", "daf drum"], ["daf", "daf", "duff"]),
    "newroz.webp": (["Newroz fire Akre", "Newroz celebration Kurdistan"], ["newroz", "nowruz", "nevruz"]),
    "games-traditional.webp": (["Kurdish traditional game", "dama board game"], ["dama", "kurdish"]),
    "kurdistan-map-clean.webp": (["Kurdistan map regions", "Greater Kurdistan map"], ["kurdistan"]),
    # flag.webp: drawn from scratch, never searched.
}

GEO_WORDS = ["iraq", "turkey", "türkiye", "iran", "syria", "kurdistan", "erbil",
             "duhok", "dohuk", "sulaymaniyah", "sulaimaniyah", "kirkuk", "halabja",
             "diyarbak", "mardin", "hakkari", "sanandaj", "kermanshah", "ilam",
             "urmia", "hasakah", "aleppo", "raqqa", "mosul", "nineveh", "van province",
             "batman", "siirt", "sirnak", "şırnak", "bitlis", "bingol", "bingöl",
             "malatya", "elazig", "elazığ", "adiyaman", "sanliurfa", "şanlıurfa",
             "gaziantep", "kars", "agri", "ağrı", "mus province", "muş", "tunceli",
             "mahabad", "sardasht", "saqqez", "baneh", "marivan", "paveh", "zakho",
             "akre", "soran", "ranya", "koya", "shaqlawa", "chamchamal", "kalar",
             "khanaqin", "sinjar", "afrin", "kobani", "qamishli", "manbij", "idlib"]
EXCLUDE = ["map", "flag", "coat of arms", "logo", "seal", "diagram", "satellite",
           "locator", "blank", "emblem", "stamp", "coin", "portrait", "signature",
           "railway station sign", "road sign", "license plate", "screenshot"]
COUNTRIES = {"Q796": "Iraq", "Q43": "Turkey", "Q794": "Iran", "Q858": "Syria"}
PLACE_WORDS = ["city", "town", "village", "district", "municipality", "settlement",
               "subdistrict", "capital", "county", "province", "neighbourhood",
               "neighborhood", "resort", "waterfall", "cave", "mountain", "valley",
               "island", "temple", "citadel", "fortress", "region"]


def fold(s):
    s = unicodedata.normalize("NFKD", s or "")
    s = "".join(c for c in s if not unicodedata.combining(c))
    return s.lower().replace("ı", "i").replace("ş", "s").replace("ğ", "g") \
            .replace("ç", "c").replace("ö", "o").replace("ü", "u").replace("ê", "e") \
            .replace("î", "i").replace("û", "u").replace("â", "a")


def api(base, params):
    url = base + "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.load(r)
        except Exception as e:
            if attempt == 2:
                print("  API fail", base, e, file=sys.stderr)
                return {}
            time.sleep(2 * (attempt + 1))


def licence_rank(short):
    s = (short or "").strip()
    if s in ("Public domain", "CC0", "No restrictions"):
        return 0
    if re.fullmatch(r"CC BY( \d\.\d)?", s):
        return 1
    if re.fullmatch(r"CC BY-SA( \d\.\d)?", s):
        return 2
    return None  # NC, ND, GFDL-only, unknown -> reject


def clean_html(s):
    s = re.sub(r"<[^>]+>", " ", s or "")
    return re.sub(r"\s+", " ", html.unescape(s)).strip()


def imageinfo(titles):
    """titles: list of File:... -> {title: info dict}"""
    out = {}
    for i in range(0, len(titles), 40):
        chunk = titles[i:i + 40]
        data = api("https://commons.wikimedia.org/w/api.php", {
            "action": "query", "format": "json", "prop": "imageinfo",
            "iiprop": "url|size|extmetadata", "iiurlwidth": 1100,
            "titles": "|".join(chunk)})
        for page in (data.get("query", {}).get("pages", {}) or {}).values():
            ii = (page.get("imageinfo") or [None])[0]
            if ii:
                out[page["title"]] = ii
    return out


def candidate_from_info(title, ii, source_kind):
    em = ii.get("extmetadata", {}) or {}
    def v(k):
        return clean_html((em.get(k) or {}).get("value", ""))
    short = v("LicenseShortName")
    rank = licence_rank(short)
    if rank is None:
        return None
    w, h = ii.get("width", 0), ii.get("height", 0)
    if min(w, h) < 480 or max(w, h) < 700:
        return None
    if w / max(h, 1) > 2.6 or h / max(w, 1) > 2.6:
        return None
    return {
        "title": title, "thumburl": ii.get("thumburl") or ii.get("url"),
        "width": w, "height": h, "licence": short, "rank": rank,
        "licence_url": v("LicenseUrl"), "author": v("Artist") or "Unknown (see source page)",
        "credit": v("Credit"), "description": v("ImageDescription")[:300],
        "categories": v("Categories"), "source_page": ii.get("descriptionurl", ""),
        "source_kind": source_kind,
    }


def wikidata_image(names, kurdish_name):
    """Return Commons File title via Wikidata P18, identity-checked, or None."""
    seen = []
    for lang, q in [("en", n) for n in names] + [("ckb", kurdish_name)]:
        if not q:
            continue
        data = api("https://www.wikidata.org/w/api.php", {
            "action": "wbsearchentities", "format": "json", "language": lang,
            "uselang": "en", "type": "item", "limit": 5, "search": q})
        for hit in data.get("search", []) or []:
            desc = fold(hit.get("description", ""))
            label = fold(hit.get("label", ""))
            name_ok = any(fold(n) == label or fold(n) in label for n in names) or lang == "ckb"
            if not name_ok:
                continue
            if not any(w in desc for w in PLACE_WORDS):
                continue
            if hit["id"] not in seen:
                seen.append(hit["id"])
    if not seen:
        return None
    data = api("https://www.wikidata.org/w/api.php", {
        "action": "wbgetentities", "format": "json", "ids": "|".join(seen[:10]),
        "props": "claims|descriptions"})
    for qid, ent in (data.get("entities", {}) or {}).items():
        claims = ent.get("claims", {}) or {}
        p18 = claims.get("P18") or []
        if not p18:
            continue
        countries = [c["mainsnak"]["datavalue"]["value"]["id"]
                     for c in claims.get("P17", [])
                     if c.get("mainsnak", {}).get("datavalue")]
        desc = fold((ent.get("descriptions", {}).get("en", {}) or {}).get("value", ""))
        if countries and not (set(countries) & set(COUNTRIES)):
            continue
        if not countries and not any(g in desc for g in GEO_WORDS):
            continue
        fname = p18[0]["mainsnak"]["datavalue"]["value"]
        if any(x in fold(fname) for x in EXCLUDE):
            continue
        return "File:" + fname
    return None


def commons_search(query, required_tokens, want_landscape, exact_names=()):
    data = api("https://commons.wikimedia.org/w/api.php", {
        "action": "query", "format": "json", "generator": "search",
        "gsrsearch": f'intitle:"{query}" filetype:bitmap', "gsrnamespace": 6,
        "gsrlimit": 25, "prop": "imageinfo", "iiprop": "url|size|extmetadata",
        "iiurlwidth": 1100})
    cands = []
    for page in (data.get("query", {}).get("pages", {}) or {}).values():
        ii = (page.get("imageinfo") or [None])[0]
        if not ii:
            continue
        c = candidate_from_info(page["title"], ii, "commons-search")
        if not c:
            continue
        title_f = fold(page["title"].replace("File:", ""))
        if any(x in title_f for x in EXCLUDE) and "map" not in fold(query):
            continue
        if required_tokens and not any(t in title_f for t in required_tokens):
            continue
        context = fold(c["categories"] + " " + c["description"] + " " + page["title"])
        geo = any(g in context for g in GEO_WORDS)
        exact = any(fold(n) in title_f for n in exact_names)
        if not geo and not exact:
            continue
        score = 100 - c["rank"] * 18
        score += 25 if geo else 0
        score += 10 if exact else 0
        score += min(c["width"], 2000) / 200
        aspect = c["width"] / max(c["height"], 1)
        if want_landscape:
            score += 12 if aspect >= 1.15 else (-10 if aspect < 0.85 else 0)
        else:
            score += 12 if 0.8 <= aspect <= 1.4 else 0
        c["score"] = round(score, 1)
        cands.append(c)
    return sorted(cands, key=lambda c: -c["score"])


def find_photo(names, kurdish_name, want_landscape, required_tokens=None):
    wd = wikidata_image(names, kurdish_name)
    if wd:
        infos = imageinfo([wd])
        if wd in infos:
            c = candidate_from_info(wd, infos[wd], "wikidata-p18")
            if c:
                c["score"] = 200 - c["rank"] * 18
                return c
    best = None
    for name in names:
        tokens = required_tokens or [fold(t) for t in re.split(r"[\s\-']+", name) if len(t) > 2]
        for c in commons_search(name, tokens, want_landscape, exact_names=names):
            if best is None or c["score"] > best["score"]:
                best = c
        if best and best["score"] >= 130:
            break
    return best


# ---------------------------------------------------------------- generator
PALETTES = [  # sky top, sky bottom, far mt, near mt, field, accent
    ((38, 70, 130), (250, 190, 110), (86, 104, 150), (44, 84, 72), (96, 140, 74), (212, 160, 32)),
    ((24, 48, 96), (240, 140, 90), (70, 84, 130), (36, 70, 66), (80, 124, 70), (230, 170, 40)),
    ((70, 130, 180), (220, 240, 235), (110, 140, 170), (58, 104, 84), (116, 160, 84), (196, 48, 49)),
    ((52, 44, 104), (246, 170, 120), (92, 84, 140), (48, 76, 70), (90, 132, 76), (240, 190, 60)),
    ((30, 90, 110), (250, 214, 150), (76, 116, 128), (40, 88, 70), (104, 150, 80), (212, 160, 32)),
    ((96, 60, 110), (252, 196, 130), (120, 96, 140), (54, 84, 72), (98, 142, 78), (230, 170, 40)),
]


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def ridge(rng, w, base_y, amp, peaks):
    pts = [(0, base_y)]
    xs = sorted(rng.uniform(0, w) for _ in range(peaks))
    for x in xs:
        pts.append((x, base_y - rng.uniform(amp * 0.45, amp)))
        pts.append((min(w, x + rng.uniform(30, 90)), base_y - rng.uniform(0, amp * 0.25)))
    pts.append((w, base_y))
    return pts


def kilim_band(d, w, y, h, rng, accent):
    d.rectangle([0, y, w, y + h], fill=(58, 30, 44))
    cols = [(196, 48, 49), (240, 190, 60), (240, 234, 214), (38, 110, 92), accent]
    step = 44
    for i, x in enumerate(range(step // 2, w, step)):
        c = cols[i % len(cols)]
        cy = y + h // 2
        d.polygon([(x, cy - h // 3), (x + 15, cy), (x, cy + h // 3), (x - 15, cy)], fill=c)
        d.polygon([(x, cy - 6), (x + 6, cy), (x, cy + 6), (x - 6, cy)], fill=(58, 30, 44))
    d.line([(0, y + 2), (w, y + 2)], fill=(240, 190, 60), width=3)
    d.line([(0, y + h - 3), (w, y + h - 3)], fill=(240, 190, 60), width=3)


def draw_illustration(seed_key, size=(800, 600), motif=None):
    """Original illustrated place card: Zagros valley, village, kilim band."""
    seed = int(hashlib.sha256(seed_key.encode()).hexdigest()[:12], 16)
    rng = random.Random(seed)
    w, h = size
    pal = PALETTES[seed % len(PALETTES)]
    sky_top, sky_bot, far, near, field, accent = pal
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img, "RGBA")
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(sky_top, sky_bot, (y / h) ** 1.25))
    # sun with rays (Kurdistan sun motif)
    sx, sy, sr = rng.uniform(w * 0.62, w * 0.85), rng.uniform(h * 0.14, h * 0.26), rng.uniform(34, 48)
    for i in range(21):
        a = 2 * math.pi * i / 21
        d.line([(sx + math.cos(a) * (sr + 4), sy + math.sin(a) * (sr + 4)),
                (sx + math.cos(a) * (sr + 26), sy + math.sin(a) * (sr + 26))],
               fill=(255, 196, 40, 220), width=5)
    d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(255, 205, 55))
    d.ellipse([sx - sr * 0.72, sy - sr * 0.72, sx + sr * 0.72, sy + sr * 0.72], fill=(255, 222, 110))
    # clouds + birds
    for _ in range(4):
        cx, cy, cw = rng.uniform(0, w), rng.uniform(h * 0.06, h * 0.3), rng.uniform(90, 190)
        for k in range(4):
            d.ellipse([cx + k * cw / 4, cy + rng.uniform(-6, 6),
                       cx + k * cw / 4 + cw / 2.2, cy + cw / 5], fill=(255, 255, 255, 90))
    for _ in range(5):
        bx, by, bs = rng.uniform(w * 0.08, w * 0.6), rng.uniform(h * 0.1, h * 0.32), rng.uniform(7, 13)
        d.arc([bx - bs, by - bs / 2, bx, by + bs / 2], 200, 330, fill=(30, 34, 52, 200), width=3)
        d.arc([bx, by - bs / 2, bx + bs, by + bs / 2], 210, 340, fill=(30, 34, 52, 200), width=3)
    # far ridge with snow caps
    far_pts = ridge(rng, w, h * 0.62, h * 0.34, 5)
    d.polygon(far_pts + [(w, h), (0, h)], fill=far)
    for x, y in far_pts:
        if y < h * 0.42:
            d.polygon([(x - 26, y + 30), (x, y), (x + 26, y + 30), (x + 10, y + 20),
                       (x, y + 30), (x - 10, y + 20)], fill=(245, 248, 252))
    # near ridge
    near_pts = ridge(rng, w, h * 0.78, h * 0.26, 4)
    d.polygon(near_pts + [(w, h), (0, h)], fill=near)
    # terraced fields
    for i in range(4):
        yy = h * (0.78 + i * 0.045)
        d.polygon([(0, yy + rng.uniform(-4, 8)), (w, yy + rng.uniform(-8, 4)),
                   (w, yy + h * 0.05), (0, yy + h * 0.05)],
                  fill=lerp(field, (196, 170, 84), i / 4))
    # river
    rx = rng.uniform(w * 0.3, w * 0.55)
    river = [(rx + math.sin(t * 5 + seed) * 26 * t, h * (0.66 + 0.3 * t)) for t in
             [i / 24 for i in range(25)]]
    for i in range(len(river) - 1):
        d.line([river[i], river[i + 1]], fill=(110, 182, 218), width=int(5 + i * 0.55))
    d.line(river, fill=(196, 232, 248), width=3)
    # village houses on the slope
    motif = motif or rng.choice(["citadel", "minaret", "houses", "bridge", "waterfall"])
    base_y = h * 0.86
    for i in range(rng.randint(9, 15)):
        hx = rng.uniform(w * 0.05, w * 0.92)
        hy = base_y - rng.uniform(0, h * 0.1) - abs(hx - w / 2) * 0.03
        hw, hh = rng.uniform(34, 62), rng.uniform(26, 46)
        wall = rng.choice([(238, 226, 198), (230, 210, 180), (244, 236, 214), (222, 198, 168)])
        d.ellipse([hx - 3, hy - 4, hx + hw + 3, hy + 5], fill=(0, 0, 0, 46))
        d.rectangle([hx, hy - hh, hx + hw, hy], fill=wall)
        d.polygon([(hx - 4, hy - hh), (hx + hw / 2, hy - hh - hw * 0.34), (hx + hw + 4, hy - hh)],
                  fill=rng.choice([(150, 74, 52), (128, 62, 48), (96, 84, 78)]))
        for _ in range(rng.randint(1, 3)):
            wx, wy = hx + rng.uniform(5, hw - 11), hy - hh + rng.uniform(6, hh - 14)
            d.rectangle([wx, wy, wx + 7, wy + 9], fill=(255, 196, 80))
    if motif == "citadel":
        cx, cy = w * rng.uniform(0.36, 0.5), h * 0.72
        d.polygon([(cx - 90, cy + 60), (cx - 60, cy - 40), (cx + 60, cy - 40), (cx + 90, cy + 60)],
                  fill=(196, 164, 120))
        for i in range(-2, 3):
            d.rectangle([cx + i * 26 - 9, cy - 58, cx + i * 26 + 9, cy - 38], fill=(176, 144, 102))
        d.rectangle([cx - 13, cy + 8, cx + 13, cy + 60], fill=(92, 64, 44))
        d.polygon([(cx, cy - 108), (cx + 34, cy - 92), (cx, cy - 76)], fill=(196, 48, 49))
        d.line([(cx, cy - 58), (cx, cy - 108)], fill=(70, 50, 36), width=4)
    elif motif == "minaret":
        mx, my = w * rng.uniform(0.6, 0.74), h * 0.88
        d.rectangle([mx - 26, my - 66, mx + 26, my], fill=(238, 226, 198))
        d.ellipse([mx - 30, my - 92, mx + 30, my - 52], fill=(38, 128, 110))
        d.rectangle([mx + 34, my - 150, mx + 46, my], fill=(230, 214, 186))
        d.polygon([(mx + 30, my - 150), (mx + 40, my - 182), (mx + 50, my - 150)], fill=(38, 128, 110))
        d.rectangle([mx + 30, my - 118, mx + 50, my - 110], fill=(196, 164, 120))
    elif motif == "bridge":
        bx, by = w * 0.5, h * 0.9
        d.arc([bx - 150, by - 70, bx + 150, by + 40], 180, 360, fill=(196, 164, 120), width=16)
        for i in range(-3, 4):
            d.line([(bx + i * 40, by - 52 + abs(i) * 7), (bx + i * 40, by + 6)],
                   fill=(176, 144, 102), width=7)
    elif motif == "waterfall":
        fx = w * rng.uniform(0.16, 0.3)
        d.polygon([(fx - 70, h * 0.52), (fx + 70, h * 0.52), (fx + 46, h * 0.88), (fx - 46, h * 0.88)],
                  fill=(104, 110, 118))
        for i in range(-2, 3):
            d.line([(fx + i * 13, h * 0.53), (fx + i * 10, h * 0.87)],
                   fill=(200, 234, 248), width=9)
        d.ellipse([fx - 70, h * 0.85, fx + 70, h * 0.93], fill=(150, 208, 232))
    # trees
    for _ in range(16):
        tx, ty = rng.uniform(0, w), rng.uniform(h * 0.8, h * 0.95)
        ts = rng.uniform(12, 26)
        d.rectangle([tx - 2, ty - ts * 0.5, tx + 2, ty], fill=(92, 64, 44))
        d.polygon([(tx - ts * 0.55, ty - ts * 0.4), (tx, ty - ts * 1.5), (tx + ts * 0.55, ty - ts * 0.4)],
                  fill=(34, 96, 62))
    kilim_band(d, w, h - 34, 34, rng, accent)
    img = img.filter(ImageFilter.GaussianBlur(0.4))
    return img


def draw_flag(size=(900, 900)):
    """Kurdistan flag drawn from scratch (own rendering of the flag design)."""
    w, h = size
    img = Image.new("RGB", (w, h), (24, 34, 58))
    d = ImageDraw.Draw(img, "RGBA")
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp((24, 34, 58), (58, 84, 122), y / h))
    # waving flag
    fx0, fy0, fw, fh = w * 0.08, h * 0.2, w * 0.84, h * 0.56
    flag = Image.new("RGB", (int(fw), int(fh)))
    fd = ImageDraw.Draw(flag)
    fd.rectangle([0, 0, fw, fh / 3], fill=(218, 41, 28))
    fd.rectangle([0, fh / 3, fw, 2 * fh / 3], fill=(255, 255, 255))
    fd.rectangle([0, 2 * fh / 3, fw, fh], fill=(39, 138, 65))
    cx, cy, r = fw / 2, fh / 2, fh * 0.21
    for i in range(21):
        a = 2 * math.pi * i / 21 - math.pi / 2
        fd.polygon([(cx + math.cos(a - 0.055) * r * 0.72, cy + math.sin(a - 0.055) * r * 0.72),
                    (cx + math.cos(a) * r * 1.28, cy + math.sin(a) * r * 1.28),
                    (cx + math.cos(a + 0.055) * r * 0.72, cy + math.sin(a + 0.055) * r * 0.72)],
                   fill=(250, 189, 0))
    fd.ellipse([cx - r * 0.72, cy - r * 0.72, cx + r * 0.72, cy + r * 0.72], fill=(250, 189, 0))
    # wave shading
    shade = Image.new("L", flag.size, 0)
    sd = ImageDraw.Draw(shade)
    for x in range(flag.width):
        v = int(46 * (0.5 + 0.5 * math.sin(x / flag.width * math.pi * 3.2)))
        sd.line([(x, 0), (x, flag.height)], fill=v)
    dark = Image.new("RGB", flag.size, (0, 0, 0))
    flag = Image.composite(dark, flag, shade.point(lambda p: int(p * 0.55)))
    img.paste(flag, (int(fx0), int(fy0)))
    d.rectangle([fx0, fy0, fx0 + fw, fy0 + fh], outline=(240, 220, 170), width=4)
    kilim_band(d, w, h - 40, 40, random.Random(7), (212, 160, 32))
    return img


def crop_to(img, size):
    tw, th = size
    scale = max(tw / img.width, th / img.height)
    img = img.resize((math.ceil(img.width * scale), math.ceil(img.height * scale)),
                     Image.LANCZOS)
    x = (img.width - tw) // 2
    y = max(0, (img.height - th) // 3)  # favour upper part (skyline/landmark)
    return img.crop((x, y, x + tw, y + th))


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGB")


def targets():
    album = json.load(open(os.path.join(ROOT, "assets/data/album.json")))
    places = [(c["photo"], c["name"]) for c in album if c["kind"] == "place"]
    pics = sorted(os.listdir(os.path.join(ROOT, "assets/pictures")))
    return pics, places


def discover():
    pics, places = targets()
    results = {}
    for f in pics:
        if f == "flag.webp":
            results[f"pictures/{f}"] = {"kind": "own-drawing"}
            print(f, "OWN DRAWING (flag)")
            continue
        queries, tokens = PICTURES[f]
        best = None
        for q in queries:
            for c in commons_search(q, tokens, want_landscape=False):
                if best is None or c["score"] > best["score"]:
                    best = c
        # also try wikidata for landmark names
        wd = find_photo([queries[0]], "", want_landscape=False, required_tokens=tokens)
        if wd and (best is None or wd["score"] > best["score"]):
            best = wd
        results[f"pictures/{f}"] = best or {"kind": "illustration"}
        print(f, "->", (best["title"] + f" [{best['licence']}] s={best['score']}")
              if best else "ILLUSTRATION")
    n_photo = 0
    for i, (f, ku) in enumerate(places):
        slug = f[:-5]
        names = ALIASES.get(slug, [slug.replace("-", " ").title()])
        c = find_photo(names, ku, want_landscape=True)
        results[f"places/{f}"] = c or {"kind": "illustration"}
        n_photo += 1 if c else 0
        print(f"[{i+1}/242] {f} {names} ->",
              (c["title"] + f" [{c['licence']}] s={c['score']} {c['source_kind']}")
              if c else "ILLUSTRATION")
    json.dump(results, open("/tmp/discovery.json", "w"), ensure_ascii=False, indent=1)
    print(f"\nPlaces with Commons photo: {n_photo}/242")
    print("Pictures:", sum(1 for k, v in results.items()
                            if k.startswith("pictures") and v.get("title")), "/27")
    return results


def apply(results):
    credits = []
    for rel, c in sorted(results.items()):
        dest = os.path.join(ROOT, "assets", rel)
        is_map = rel.endswith("kurdistan-map-clean.webp")
        size = (800, 600) if rel.startswith("places/") else (900, 900)
        entry = {"file": f"assets/{rel}", "checked": DATE}
        img = None
        if rel == "pictures/flag.webp":
            img = draw_flag()
            entry.update(kind="own-drawing", author="Hedi Haji / Kurd Journey project",
                         licence="Own work — drawn programmatically for this project",
                         source="tools/replace_images_licence_clean.py draw_flag()",
                         note="Original rendering of the Kurdistan flag design.")
        elif c.get("title"):
            try:
                raw = download(c["thumburl"])
                img = raw if is_map else crop_to(raw, size)
                if is_map and img.width > 1200:
                    img = img.resize((1200, int(img.height * 1200 / img.width)), Image.LANCZOS)
                entry.update(kind="wikimedia-commons", title=c["title"],
                             author=c["author"], licence=c["licence"],
                             licence_url=c["licence_url"], source=c["source_page"],
                             via=c["source_kind"],
                             note="Cropped/resized and re-encoded to WebP for the app."
                             if not is_map else "Resized and re-encoded to WebP for the app.")
            except Exception as e:
                print("DOWNLOAD FAIL", rel, e, "-> illustration")
                img = None
        if img is None:
            motif = {"pictures/games-traditional.webp": "houses"}.get(rel)
            img = draw_illustration(rel, size=size, motif=motif)
            entry.update(kind="own-illustration",
                         author="Hedi Haji / Kurd Journey project",
                         licence="Own work — generated programmatically for this project",
                         source="tools/replace_images_licence_clean.py draw_illustration()",
                         note=f"Original illustrated card, deterministic seed from filename '{rel}'. "
                              "No third-party image used (no strict Commons match).")
        img.save(dest, "WEBP", quality=84, method=6)
        entry["bytes"] = os.path.getsize(dest)
        credits.append(entry)
        print(rel, entry["kind"], entry.get("licence", ""), entry["bytes"])
    # culture placeholders: same own-illustration treatment (bonus, 5 files)
    culture_dir = os.path.join(ROOT, "assets/culture")
    for f in sorted(os.listdir(culture_dir)):
        if not f.endswith(".png"):
            continue
        img = draw_illustration(f"culture/{f}", size=(800, 600))
        img.save(os.path.join(culture_dir, f), "PNG", optimize=True)
        credits.append({"file": f"assets/culture/{f}", "checked": DATE,
                        "kind": "own-illustration",
                        "author": "Hedi Haji / Kurd Journey project",
                        "licence": "Own work — generated programmatically for this project",
                        "source": "tools/replace_images_licence_clean.py draw_illustration()",
                        "note": "Replaced unverified placeholder with original illustration.",
                        "bytes": os.path.getsize(os.path.join(culture_dir, f))})
    json.dump(credits, open(os.path.join(ROOT, "assets/data/image_credits.json"), "w"),
              ensure_ascii=False, indent=1)
    with open("/tmp/image-credits-table.md", "w") as fh:
        fh.write("| File | Kind | Author | Licence | Source |\n|---|---|---|---|---|\n")
        for e in credits:
            fh.write(f"| `{e['file']}` | {e['kind']} | {e['author'][:80]} | "
                     f"{e['licence']} | {e['source']} |\n")
    from collections import Counter
    print(Counter(e["kind"] for e in credits))
    print(Counter(e["licence"] for e in credits))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--discover", action="store_true")
    ap.add_argument("--apply", action="store_true")
    a = ap.parse_args()
    if a.apply and os.path.exists("/tmp/discovery.json"):
        apply(json.load(open("/tmp/discovery.json")))
    else:
        r = discover()
        if a.apply:
            apply(r)
