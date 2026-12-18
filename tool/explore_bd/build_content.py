"""Builds the Explore Bangladesh content.

Usage:  python -I tool/explore_bd/build_content.py <cache-dir> [--offline]

Combines the curated guidance in curated.py with sourced facts fetched from
the Wikipedia and Wikimedia Commons APIs:
  * introductions and history (Wikipedia, CC BY-SA 4.0, with the article URL),
  * coordinates (Wikipedia),
  * photographs (Wikimedia Commons; only free licences, with author, licence
    and file page).

Writes:
  lib/features/explore_bd/data/explore_bd_content.g.dart  (demo mode)
  supabase/migrations/20261214000013_explore_bangladesh_content.sql

API responses are cached in <cache-dir> so re-runs are reproducible and do
not hit the network (--offline fails instead of fetching).
"""

import datetime
import hashlib
import json
import os
import re
import socket
import sys
import time
import urllib.parse
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import curated  # noqa: E402

API = "https://en.wikipedia.org/w/api.php"
UA = "TripMateContentBuilder/1.0 (educational travel app; content attribution build)"
CACHE = sys.argv[1]
OFFLINE = "--offline" in sys.argv
RETRIEVED = os.environ.get("RETRIEVED_ON", datetime.date.today().isoformat())
os.makedirs(CACHE, exist_ok=True)

# Some networks stall on IPv6; the APIs are reachable over IPv4.
_getaddrinfo = socket.getaddrinfo
socket.getaddrinfo = lambda host, port, family=0, *a, **k: _getaddrinfo(
    host, port, socket.AF_INET, *a, **k)
sys.stdout.reconfigure(encoding="utf-8")

FREE = re.compile(r"^(CC0|CC BY(-SA)? [0-9.]+|Public domain|PD.*|CC BY [0-9.]+)", re.I)
BAD_FILE = re.compile(r"(map|locator|location|flag|logo|seal|emblem|icon|svg|png|gif|"
                      r"commons-logo|signature|diagram|chart|coat_of_arms|tif)", re.I)


def api(params):
    params = dict(params, format="json", formatversion="2")
    key = hashlib.sha1(json.dumps(params, sort_keys=True).encode()).hexdigest()
    path = os.path.join(CACHE, key + ".json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    if OFFLINE:
        raise SystemExit(f"not cached: {params}")
    url = API + "?" + urllib.parse.urlencode(params)
    for attempt in range(5):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                data = json.load(r)
            break
        except urllib.error.HTTPError as e:  # rate limits
            wait = int(e.headers.get("Retry-After") or 0) or 30 * (attempt + 1)
            print("retry", attempt, e, "waiting", wait)
            time.sleep(wait)
        except Exception as e:  # transient errors
            print("retry", attempt, e)
            time.sleep(10 * (attempt + 1))
    else:
        raise SystemExit("API failed: " + url)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f)
    time.sleep(1.5)
    return data


PAGES = {}


def prefetch(titles):
    """Looks up many titles in few requests (extracts allow 20 per call)."""
    titles = [t for t in dict.fromkeys(titles) if t not in PAGES]
    for i in range(0, len(titles), 20):
        chunk = titles[i:i + 20]
        d = api({"action": "query", "titles": "|".join(chunk), "redirects": 1,
                 "prop": "info|coordinates|pageimages|extracts|pageprops",
                 "inprop": "url", "piprop": "name", "exintro": 1, "exlimit": "max",
                 "explaintext": 1, "ppprop": "disambiguation"})
        q = d["query"]
        alias = {}
        for n in q.get("normalized", []) + q.get("redirects", []):
            alias[n["from"]] = n["to"]
        by_title = {p["title"]: p for p in q["pages"]}
        for t in chunk:
            final = t
            while final in alias:
                final = alias[final]
            PAGES[t] = by_title.get(final)


def resolve(candidates):
    """First candidate that is a real, non-disambiguation article."""
    prefetch(candidates)
    for title in candidates:
        p = PAGES.get(title)
        if not p or p.get("missing") or "disambiguation" in p.get("pageprops", {}):
            continue
        if "may refer to" in p.get("extract", ""):
            continue
        return p
    return None


def clean(text):
    text = re.sub(r"\(\s*[;,]?\s*\)", "", text)
    text = re.sub(r"\(\s*[;,]\s*", "(", text)
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r" ([,.;:])", r"\1", text)
    return text.strip()


def clip(text, limit):
    """Whole sentences, at most `limit` characters (at least one sentence)."""
    text = clean(text)
    paras = [p.strip() for p in text.split("\n") if p.strip()]
    out = ""
    for para in paras:
        for s in re.split(r"(?<=[.!?])\s+(?=[A-Z0-9\"'(])", para):
            if out and len(out) + len(s) + 1 > limit:
                return out.strip()
            out += (" " if out and not out.endswith("\n\n") else "") + s
        out += "\n\n"
        if len(out) > limit * 0.7:
            break
    return out.strip()


def history_of(title):
    d = api({"action": "query", "titles": title, "prop": "extracts",
             "explaintext": 1, "exsectionformat": "wiki"})
    text = d["query"]["pages"][0].get("extract", "")
    m = re.search(r"\n==+\s*(History|Historical background|Background)\s*==+\n(.*?)(\n==[^=]|\Z)", text, re.S)
    if not m:
        return ""
    body = re.sub(r"\n===+.*?===+\n", "\n", m.group(2))
    return clip(body, 900)


def in_bangladesh(lat, lon):
    return 20.5 <= lat <= 26.7 and 88.0 <= lon <= 92.8


def image_infos(files, width):
    out = {}
    for i in range(0, len(files), 50):
        d = api({"action": "query", "titles": "|".join("File:" + f for f in files[i:i + 50]),
                 "prop": "imageinfo", "iiprop": "url|extmetadata|size",
                 "iiurlwidth": width})
        for p in d["query"]["pages"]:
            if p.get("missing") and not p.get("imageinfo"):
                continue
            ii = (p.get("imageinfo") or [None])[0]
            if not ii or p.get("imagerepository") != "shared":
                continue
            out[p["title"][5:]] = ii
    return out


def strip_html(s):
    s = re.sub(r"<[^>]+>", "", s or "")
    s = re.sub(r"&amp;", "&", s)
    s = re.sub(r"&#0?39;|&apos;", "'", s)
    s = re.sub(r"&quot;", '"', s)
    s = re.sub(r"&[a-z]+;", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def tidy_url(url):
    """Canonical upload.wikimedia.org URL without tracking parameters."""
    url = url.split("?", 1)[0]
    return url.replace("https://thumb.wikimedia.org/", "https://upload.wikimedia.org/", 1)


def photo(name, big, small):
    meta = big.get("extmetadata", {})
    lic = strip_html(meta.get("LicenseShortName", {}).get("value", ""))
    if not FREE.match(lic):
        return None
    if big.get("width", 0) < 640:
        return None
    author = strip_html(meta.get("Artist", {}).get("value", "")) or "Unknown author"
    caption = strip_html(meta.get("ImageDescription", {}).get("value", ""))
    caption = clip(caption, 160) if caption else ""
    if len(caption) > 200:
        caption = caption[:197].rsplit(" ", 1)[0] + "…"
    return {
        "url": tidy_url(big.get("thumburl") or big["url"]),
        "thumb_url": tidy_url(small.get("thumburl") or big.get("thumburl") or big["url"]),
        "caption": caption,
        "author": author[:120],
        "license": lic,
        "license_url": meta.get("LicenseUrl", {}).get("value", ""),
        "source_url": big["descriptionurl"],
        "file": name,
    }


IMAGES = {}
INFO = {}


def prefetch_images(pages):
    titles = [p["title"] for p in pages if p["title"] not in IMAGES]
    for i in range(0, len(titles), 25):
        chunk = titles[i:i + 25]
        cont = {}
        while True:
            d = api(dict({"action": "query", "titles": "|".join(chunk),
                          "prop": "images", "imlimit": "max"}, **cont))
            for p in d["query"]["pages"]:
                IMAGES.setdefault(p["title"], [])
                IMAGES[p["title"]] += [im["title"][5:] for im in p.get("images", [])]
            if "continue" not in d:
                break
            cont = d["continue"]


def candidates_for(page, extra=(), first=False):
    names = []
    if page and page.get("pageimage"):
        names.append(page["pageimage"].replace("_", " "))
    for n in IMAGES.get(page["title"], []) if page else []:
        if n not in names:
            names.append(n)
    names = [n for n in names if re.search(r"\.jpe?g$", n, re.I) and not BAD_FILE.search(n)
             and n not in curated.PHOTO_REJECT][:8]
    if first:
        return list(extra) + [n for n in names if n not in extra]
    return names + [n for n in extra if n not in names]


def prefetch_info(files):
    files = [f for f in dict.fromkeys(files) if f not in INFO]
    big = image_infos(files, 1280)
    small = image_infos(files, 500)
    for f in files:
        INFO[f] = (big.get(f), small.get(f))


def photos_for(page, limit, extra=(), first=False):
    out = []
    for n in candidates_for(page, extra, first):
        big, small = INFO.get(n, (None, None))
        if big and small:
            p = photo(n, big, small)
            if p:
                out.append(p)
        if len(out) >= limit:
            break
    return out


def plausible(page, near=None):
    """Rejects articles about another place (coordinates abroad or far away)."""
    c = (page.get("coordinates") or [None])[0]
    if not c:
        return True
    if not in_bangladesh(c["lat"], c["lon"]):
        return False
    if near and near[0] is not None:
        import math
        dist = math.dist((c["lat"], c["lon"]), near) * 111
        return dist < 150
    return True


def source_for(page, sources):
    sid = "wikipedia-" + re.sub(r"[^a-z0-9]+", "-", page["title"].lower()).strip("-")
    if sid not in sources:
        sources[sid] = {
            "id": sid,
            "title": page["title"] + " (Wikipedia)",
            "publisher": "Wikipedia",
            "url": page["fullurl"],
            "license": "CC BY-SA 4.0",
            "retrieved_on": RETRIEVED,
        }
    return sid


def coords(page):
    c = (page.get("coordinates") or [None])[0]
    if c and in_bangladesh(c["lat"], c["lon"]):
        return round(c["lat"], 6), round(c["lon"], 6)
    return None, None


def build():
    sources = {}
    cats = [{"id": c[0], "name": c[1], "description": c[2], "icon": c[3], "sort_order": i}
            for i, c in enumerate(curated.CATEGORIES)]
    cat_ids = {c["id"] for c in cats}
    dests = []
    report = []
    # Batched prefetch: pages, their image lists, then image details.
    prefetch([t for d in curated.D for t in d["wiki"]] +
             [t for d in curated.D for a in d["attractions"] for t in a[2]])
    pages = [p for p in (resolve(d["wiki"]) for d in curated.D) if p]
    pages += [p for p in (resolve(a[2]) for d in curated.D for a in d["attractions"]) if p]
    prefetch_images(pages)
    prefetch_info([n for p in pages for n in candidates_for(p)] +
                  [n for v in curated.EXTRA_PHOTOS.values() for n in v] +
                  list(curated.ATTRACTION_PHOTOS.values()))
    for di, d in enumerate(curated.D):
        assert d["division"] in curated.DIVISIONS, d["id"]
        assert all(c in cat_ids for c in d["categories"]), d["id"]
        page = resolve(d["wiki"])
        primary = d["categories"][0]
        intro = history = ""
        intro_src = hist_src = coord_src = None
        lat = lon = None
        images = []
        if page:
            sid = source_for(page, sources)
            intro = clip(page.get("extract", ""), 900)
            intro_src = sid if intro else None
            heritage = {"historical", "religious"} & set(d["categories"])
            history = history_of(page["title"]) if heritage else ""
            hist_src = sid if history else None
            lat, lon = coords(page)
            coord_src = sid if lat is not None else None
        images = photos_for(page, 4, curated.EXTRA_PHOTOS.get(d["id"], ()),
                            d["id"] in curated.EXTRA_FIRST)
        attractions = []
        for ai, (aid, aname, awiki, acat, anote) in enumerate(d["attractions"]):
            ap = resolve(awiki) if awiki else None
            if ap and not plausible(ap, (lat, lon)):
                print("  rejected attraction article", aid, "->", ap["title"])
                ap = None
            a = {"id": aid, "name": aname, "category_id": acat, "sort_order": ai,
                 "description": anote, "description_source_id": None,
                 "latitude": None, "longitude": None, "coordinates_source_id": None,
                 "image": None, "verification_status": "unverified"}
            if ap:
                asid = source_for(ap, sources)
                text = clip(ap.get("extract", ""), 420)
                if text:
                    a["description"] = text
                    a["description_source_id"] = asid
                    a["verification_status"] = "source_cited"
                a["latitude"], a["longitude"] = coords(ap)
                if a["latitude"] is not None:
                    a["coordinates_source_id"] = asid
            extra = [curated.ATTRACTION_PHOTOS[aid]] if aid in curated.ATTRACTION_PHOTOS else []
            pics = photos_for(ap, 1, extra, first=True) if (ap or extra) else []
            a["image"] = pics[0] if pics else None
            attractions.append(a)

        g = lambda title, body, **kw: dict({"title": title, "body": body,
                                            "verification_status": "unverified"}, **kw)
        safety = list(d["safety"])
        for c in d["categories"][:2]:
            safety += [t for t in curated.SAFETY.get(c, []) if t not in safety]
        if d["border"]:
            safety.append(curated.BORDER_TIP)
        safety.append(curated.EMERGENCY_TIP)
        dest = {
            "id": d["id"], "name": d["name"], "alt_names": d["aliases"],
            "district": d["district"], "upazila": d["upazila"], "division": d["division"],
            "primary_category_id": primary, "category_ids": d["categories"],
            "summary": d["why"], "why_famous": d["why"],
            "introduction": intro, "intro_source_id": intro_src,
            "history": history, "history_source_id": hist_src,
            "latitude": lat, "longitude": lon, "coordinates_source_id": coord_src,
            "is_featured": d["featured"], "popularity_rank": d["rank"],
            "status": "published",
            "verification_status": "source_cited" if intro_src else "unverified",
            "last_verified_on": None,
            "source_ids": sorted({s for s in [intro_src, hist_src, coord_src] +
                                  [a["description_source_id"] for a in attractions] if s}),
            "images": [dict(p, sort_order=i) for i, p in enumerate(images)],
            "attractions": attractions,
            "activities": [{"name": a, "description": "", "sort_order": i,
                            "verification_status": "unverified"}
                           for i, a in enumerate(d["activities"])],
            "travel_guides": [
                g("Best time to visit", d["best"] or curated.BEST_TIME[primary], topic="best_time", sort_order=0),
                g("Estimated budget",
                  "TripMate does not list prices for this destination because they change often and "
                  "have not been verified. Use the budget estimator with quotes you collect from "
                  "transport operators, hotels and guides.", topic="budget", sort_order=1),
            ],
            "transport_guides": [g(t[0].capitalize() if t[0] != "local" else "Getting around",
                                   t[1], mode=t[0], sort_order=i)
                                 for i, t in enumerate(d["transport"])],
            "accommodation_guides": [g("Where to stay", d["stay"], sort_order=0)],
            "food_guides": [g(t, b, sort_order=i) for i, (t, b) in enumerate(d["food"])],
            "safety_tips": [g(t, b, sort_order=i) for i, (t, b) in enumerate(safety)],
        }
        for t in dest["transport_guides"]:
            t["title"] = {"air": "By air", "rail": "By train", "road": "By road",
                          "water": "By water", "Getting around": "Getting around"}.get(
                t["title"] if t["mode"] != "local" else "Getting around", t["title"])
        dests.append(dest)
        report.append(f"{d['id']:20} page={'Y' if page else '-'} title={page['title'] if page else '':34} "
                      f"intro={len(intro):4} hist={len(history):4} coords={'Y' if lat else '-'} "
                      f"photos={len(images)} attractions={sum(1 for a in attractions if a['description_source_id'])}/{len(attractions)}")
    return {"generated_on": RETRIEVED, "categories": cats,
            "divisions": curated.DIVISIONS,
            "sources": sorted(sources.values(), key=lambda s: s["id"]),
            "destinations": dests}, report


# ---------------------------------------------------------------- SQL output --
def q(v):
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, list):
        return "array[" + ", ".join(q(x) for x in v) + "]::text[]" if v else "'{}'::text[]"
    return "'" + str(v).replace("'", "''") + "'"


def insert(table, cols, rows, conflict):
    if not rows:
        return ""
    lines = [f"insert into public.{table} ({', '.join(cols)}) values"]
    lines.append(",\n".join("  (" + ", ".join(q(r[c]) for c in cols) + ")" for r in rows))
    return "\n".join(lines) + f"\non conflict {conflict} do nothing;\n\n"


def sql(content):
    out = [
        "-- =============================================================================",
        "-- TripMate · 013 · Explore Bangladesh: initial published content",
        "--",
        "-- GENERATED by tool/explore_bd/build_content.py from curated.py and the",
        f"-- Wikipedia / Wikimedia Commons APIs (retrieved {content['generated_on']}). Do not edit by hand.",
        "--",
        "-- * Introductions, history, coordinates and attraction descriptions marked",
        "--   'source_cited' are quoted from the Wikipedia article in source_id",
        "--   (CC BY-SA 4.0). Photos are Wikimedia Commons files under free licences.",
        "-- * Everything else is TripMate guidance marked 'unverified'.",
        "-- * No prices, opening hours, contact details, distances or travel times.",
        "-- * last_verified_on stays null until someone verifies the content.",
        "-- * ON CONFLICT DO NOTHING: re-running never overwrites admin edits.",
        "-- =============================================================================",
        "",
    ]
    out.append(insert("explore_categories", ["id", "name", "description", "icon", "sort_order"],
                      content["categories"], "(id)"))
    out.append(insert("explore_content_sources",
                      ["id", "title", "publisher", "url", "license", "retrieved_on"],
                      content["sources"], "(id)"))
    D = content["destinations"]
    out.append(insert("explore_destinations",
                      ["id", "name", "alt_names", "district", "upazila", "division",
                       "primary_category_id", "summary", "why_famous", "introduction",
                       "intro_source_id", "history", "history_source_id", "latitude",
                       "longitude", "coordinates_source_id", "is_featured",
                       "popularity_rank", "status", "verification_status"], D, "(id)"))
    out.append(insert("explore_destination_categories", ["destination_id", "category_id"],
                      [{"destination_id": d["id"], "category_id": c}
                       for d in D for c in d["category_ids"]], "do nothing".replace("do nothing", "(destination_id, category_id)")))
    out.append(insert("explore_destination_sources", ["destination_id", "source_id"],
                      [{"destination_id": d["id"], "source_id": s}
                       for d in D for s in d["source_ids"]], "(destination_id, source_id)"))
    out.append(insert("explore_destination_images",
                      ["destination_id", "url", "thumb_url", "caption", "author", "license",
                       "license_url", "source_url", "sort_order"],
                      [dict(i, destination_id=d["id"]) for d in D for i in d["images"]],
                      "(destination_id, sort_order)"))
    att = []
    for d in D:
        for a in d["attractions"]:
            img = a["image"] or {}
            att.append(dict(a, destination_id=d["id"], image_url=img.get("url"),
                            image_thumb_url=img.get("thumb_url"), image_author=img.get("author"),
                            image_license=img.get("license"), image_source_url=img.get("source_url")))
    out.append(insert("explore_attractions",
                      ["id", "destination_id", "name", "category_id", "description",
                       "description_source_id", "latitude", "longitude",
                       "coordinates_source_id", "image_url", "image_thumb_url", "image_author",
                       "image_license", "image_source_url", "verification_status",
                       "sort_order"], att, "(id)"))
    common = ["destination_id", "title", "body", "sort_order", "verification_status"]
    for key, table, extra in [
        ("travel_guides", "explore_travel_guides", ["topic"]),
        ("transport_guides", "explore_transport_guides", ["mode"]),
        ("accommodation_guides", "explore_accommodation_guides", []),
        ("food_guides", "explore_food_guides", []),
        ("safety_tips", "explore_safety_tips", []),
    ]:
        out.append(insert(table, common + extra,
                          [dict(r, destination_id=d["id"]) for d in D for r in d[key]],
                          "(destination_id, sort_order)"))
    out.append(insert("explore_activities",
                      ["destination_id", "name", "description", "sort_order", "verification_status"],
                      [dict(r, destination_id=d["id"]) for d in D for r in d["activities"]],
                      "(destination_id, sort_order)"))
    return "\n".join(out).rstrip() + "\n"


if __name__ == "__main__":
    content, report = build()
    print("\n".join(report))
    dart = os.path.join(ROOT, "lib", "features", "explore_bd", "data",
                        "explore_bd_content.g.dart")
    os.makedirs(os.path.dirname(dart), exist_ok=True)
    text = json.dumps(content, ensure_ascii=False, indent=1)
    assert "'''" not in text
    with open(dart, "w", encoding="utf-8", newline="\n") as f:
        f.write("// GENERATED by tool/explore_bd/build_content.py. Do not edit by hand.\n"
                "// The same content is loaded into Supabase by migration 013.\n"
                "// Demo mode reads it from here; Supabase mode reads the database.\n\n"
                "// ignore_for_file: lines_longer_than_80_chars\n\n"
                "const exploreBdContentJson = r'''\n" + text + "\n''';\n")
    mig = os.path.join(ROOT, "supabase", "migrations",
                       "20261214000013_explore_bangladesh_content.sql")
    with open(mig, "w", encoding="utf-8", newline="\n") as f:
        f.write(sql(content))
    print("destinations", len(content["destinations"]), "sources", len(content["sources"]))
