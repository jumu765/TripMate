"""Adds Bangla (bn) text to the Explore Bangladesh content.

Run after build_content.py (which writes the English content):

    python -I tool/explore_bd/build_bn.py

Reads   tool/explore_bd/translations_bn/bn.json  (English text -> Bangla text)
Updates lib/features/explore_bd/data/explore_bd_content.g.dart  (adds *_bn fields)
Writes  supabase/migrations/20261215000017_explore_bangladesh_bn_content.sql

The Bangla text is a translation of the English text that is already stored
with its sources; it adds no new facts. Any English text without a
translation gets a NULL / null Bangla field, which the app shows as
"Bangla content is not available" instead of silently showing English.
The script prints a coverage report and fails if a translation is longer
than the database allows.
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
DART = ROOT / "lib/features/explore_bd/data/explore_bd_content.g.dart"
BN = ROOT / "tool/explore_bd/translations_bn/bn.json"
SQL = ROOT / "supabase/migrations/20261215000017_explore_bangladesh_bn_content.sql"

# Must match the CHECK limits in migration 016.
LIMITS = {
    "name": 160, "district": 80, "upazila": 80, "division": 40, "summary": 600,
    "why_famous": 1500, "introduction": 6000, "history": 6000,
    "attraction_name": 160, "attraction_description": 3000,
    "activity_name": 240, "activity_description": 1500,
    "guide_title": 240, "guide_body": 4500,
    "category_name": 120, "category_description": 450,
}

GUIDE_TABLES = {
    "travel_guides": "explore_travel_guides",
    "transport_guides": "explore_transport_guides",
    "accommodation_guides": "explore_accommodation_guides",
    "food_guides": "explore_food_guides",
    "safety_tips": "explore_safety_tips",
}


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    bn = json.loads(BN.read_text(encoding="utf-8"))
    source = DART.read_text(encoding="utf-8")
    start = source.index("r'''") + 4
    end = source.rindex("'''")
    data = json.loads(source[start:end])

    stats = {"fields": 0, "translated": 0, "missing": []}

    def tr(text, kind, where):
        if not text:
            return None
        stats["fields"] += 1
        value = bn.get(text)
        if value is None:
            stats["missing"].append(f"{where}: {text[:60]}")
            return None
        if len(value) > LIMITS[kind]:
            raise SystemExit(f"Too long for {kind} ({len(value)} > {LIMITS[kind]}): {where}")
        stats["translated"] += 1
        return value

    for c in data["categories"]:
        c["name_bn"] = tr(c["name"], "category_name", f"category {c['id']}")
        c["description_bn"] = tr(c.get("description", ""), "category_description",
                                 f"category {c['id']}")

    for d in data["destinations"]:
        w = d["id"]
        d["name_bn"] = tr(d["name"], "name", w)
        d["district_bn"] = tr(d["district"], "district", w)
        d["upazila_bn"] = tr(d.get("upazila"), "upazila", w)
        d["division_bn"] = tr(d["division"], "division", w)
        d["summary_bn"] = tr(d["summary"], "summary", w)
        d["why_famous_bn"] = tr(d.get("why_famous", ""), "why_famous", w)
        d["introduction_bn"] = tr(d.get("introduction", ""), "introduction", w)
        d["history_bn"] = tr(d.get("history", ""), "history", w)
        for a in d["attractions"]:
            a["name_bn"] = tr(a["name"], "attraction_name", f"{w}/{a['id']}")
            a["description_bn"] = tr(a.get("description", ""), "attraction_description",
                                     f"{w}/{a['id']}")
        for a in d["activities"]:
            a["name_bn"] = tr(a["name"], "activity_name", f"{w}/activity {a['sort_order']}")
            a["description_bn"] = tr(a.get("description", ""), "activity_description",
                                     f"{w}/activity {a['sort_order']}")
        for key in GUIDE_TABLES:
            for g in d[key]:
                g["title_bn"] = tr(g["title"], "guide_title", f"{w}/{key} {g['sort_order']}")
                g["body_bn"] = tr(g["body"], "guide_body", f"{w}/{key} {g['sort_order']}")

    payload = json.dumps(data, ensure_ascii=False, indent=1)
    if "'''" in payload:
        raise SystemExit("content contains ''' and cannot be embedded")
    DART.write_text(source[:start] + payload + source[end:], encoding="utf-8")
    SQL.write_text(sql_for(data), encoding="utf-8")

    complete = [d["id"] for d in data["destinations"] if destination_complete(d)]
    print(f"translated {stats['translated']} of {stats['fields']} text fields")
    print(f"destinations with complete Bangla content: {len(complete)} of {len(data['destinations'])}")
    for m in stats["missing"]:
        print("  missing:", m)


def destination_complete(d):
    def ok(en, bn_):
        return not en or bn_ is not None
    if not all(ok(d.get(k), d.get(k + "_bn")) for k in
               ("name", "district", "upazila", "division", "summary", "why_famous",
                "introduction", "history")):
        return False
    for a in d["attractions"] + d["activities"]:
        if not ok(a["name"], a["name_bn"]) or not ok(a.get("description"), a["description_bn"]):
            return False
    for key in GUIDE_TABLES:
        for g in d[key]:
            if not ok(g["title"], g["title_bn"]) or not ok(g["body"], g["body_bn"]):
                return False
    return True


def q(value):
    if value is None:
        return "null"
    return "'" + value.replace("'", "''") + "'"


def sql_for(data):
    out = [
        "-- =============================================================================",
        "-- TripMate · 017 · Explore Bangladesh: Bangla content (generated)",
        "--",
        "-- Generated by tool/explore_bd/build_bn.py from",
        "-- tool/explore_bd/translations_bn/bn.json. Do not edit by hand.",
        "--",
        "-- Only fills the *_bn columns added in 016. English text, sources,",
        "-- verification status and every other column are left unchanged.",
        "-- Each UPDATE names its row by primary key or (destination_id, sort_order).",
        "-- =============================================================================",
        "",
    ]
    for c in data["categories"]:
        out.append(f"update public.explore_categories set name_bn = {q(c['name_bn'])}, "
                   f"description_bn = {q(c['description_bn'])} where id = {q(c['id'])};")
    out.append("")
    for d in data["destinations"]:
        out.append(f"-- {d['id']}")
        out.append(
            "update public.explore_destinations set "
            f"name_bn = {q(d['name_bn'])}, district_bn = {q(d['district_bn'])}, "
            f"upazila_bn = {q(d['upazila_bn'])}, division_bn = {q(d['division_bn'])}, "
            f"summary_bn = {q(d['summary_bn'])}, why_famous_bn = {q(d['why_famous_bn'])}, "
            f"introduction_bn = {q(d['introduction_bn'])}, history_bn = {q(d['history_bn'])} "
            f"where id = {q(d['id'])};")
        for a in d["attractions"]:
            out.append(
                f"update public.explore_attractions set name_bn = {q(a['name_bn'])}, "
                f"description_bn = {q(a['description_bn'])} where id = {q(a['id'])};")
        for a in d["activities"]:
            out.append(
                f"update public.explore_activities set name_bn = {q(a['name_bn'])}, "
                f"description_bn = {q(a['description_bn'])} "
                f"where destination_id = {q(d['id'])} and sort_order = {a['sort_order']};")
        for key, table in GUIDE_TABLES.items():
            for g in d[key]:
                out.append(
                    f"update public.{table} set title_bn = {q(g['title_bn'])}, "
                    f"body_bn = {q(g['body_bn'])} "
                    f"where destination_id = {q(d['id'])} and sort_order = {g['sort_order']};")
        out.append("")
    return "\n".join(out)


if __name__ == "__main__":
    main()
