#!/usr/bin/env python3
"""Fetch accurate OpenStreetMap geometry for Bamberg Altstadt & Inselstadt and emit
Resources/bamberg-accurate.json in true metric meters (origin = Altes Rathaus 49.89163, 10.88687).
Map data (c) OpenStreetMap contributors, ODbL.
"""
import json
import math
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

LAT0 = 49.89163  # Altes Rathaus exact Google Maps / OSM centroid
LON0 = 10.88687
KX = 111320.0 * math.cos(math.radians(LAT0))  # meters per degree longitude (~71,720 m/deg)
KY = 110574.0                                 # meters per degree latitude

# Exact Bamberg Altstadt + Inselstadt + Domberg + Sandgebiet + Kettenbrücke + Concordia (~1.35km x 1.35km)
S, W, N, E = 49.8856, 10.8785, 49.8976, 10.8965

MIRRORS = [
    "https://overpass.private.coffee/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass-api.de/api/interpreter",
]

CACHE_PATH = Path("/tmp/bamberg_overpass_v45.json")
OUT_PATH = Path(__file__).resolve().parent.parent / "Sources/ViceCoast/Resources/bamberg-accurate.json"


def proj(lat: float, lon: float):
    # x = East (m), y = South (m) so North is -y
    return [round((lon - LON0) * KX, 2), round(-(lat - LAT0) * KY, 2)]


def fetch_osm():
    if CACHE_PATH.exists() and CACHE_PATH.stat().st_size > 100_000:
        print(f"Using cached Overpass dump: {CACHE_PATH}")
        return json.loads(CACHE_PATH.read_text())

    ql = f"""
[out:json][timeout:60];
(
  way["highway"~"^(primary|secondary|tertiary|unclassified|residential|living_street|pedestrian|service)$"]({S},{W},{N},{E});
  way["building"]({S+0.0005},{W+0.0005},{N-0.0005},{E-0.0005});
  way["waterway"~"^(river|canal|stream)$"]({S-0.002},{W-0.002},{N+0.002},{E+0.002});
  way["natural"="water"]({S-0.002},{W-0.002},{N+0.002},{E+0.002});
  relation["natural"="water"]({S-0.002},{W-0.002},{N+0.002},{E+0.002});
  way["leisure"~"^(park|garden)$"]({S},{W},{N},{E});
);
out body;
>;
out skel qt;
"""
    data = urllib.parse.urlencode({"data": ql}).encode("utf-8")
    for mirror in MIRRORS:
        print(f"Trying {mirror} ...", flush=True)
        try:
            req = urllib.request.Request(
                mirror,
                data=data,
                headers={"User-Agent": "AtelierAstra-ViceCoast/4.5 (Bamberg 3D map)"},
            )
            with urllib.request.urlopen(req, timeout=55) as resp:
                raw = resp.read()
                parsed = json.loads(raw)
                if parsed.get("elements"):
                    CACHE_PATH.write_bytes(raw)
                    print(f"Success from {mirror}: {len(raw)/1024:.1f} KB, {len(parsed['elements'])} elements", flush=True)
                    return parsed
        except Exception as exc:
            print(f"  Mirror failed ({mirror}): {exc}", flush=True)
            time.sleep(1.5)
    raise RuntimeError("All Overpass mirrors failed")


def simplify(pts, eps):
    if len(pts) < 3:
        return pts
    (x1, y1), (x2, y2) = pts[0], pts[-1]
    dx, dy = x2 - x1, y2 - y1
    L = math.hypot(dx, dy) or 1e-9
    best, idx = 0.0, 0
    for i in range(1, len(pts) - 1):
        x, y = pts[i]
        d = abs(dy * x - dx * y + x2 * y1 - y2 * x1) / L
        if d > best:
            best, idx = d, i
    if best <= eps:
        return [pts[0], pts[-1]]
    return simplify(pts[: idx + 1], eps)[:-1] + simplify(pts[idx:], eps)


def simplify_ring(pts, eps):
    if len(pts) >= 2 and pts[0] == pts[-1]:
        pts = pts[:-1]
    if len(pts) <= 4:
        return pts
    far = max(range(len(pts)), key=lambda i: math.hypot(pts[i][0] - pts[0][0], pts[i][1] - pts[0][1]))
    a = simplify(pts[: far + 1], eps)
    b = simplify(pts[far:] + [pts[0]], eps)
    out = a[:-1] + b[:-1]
    return out if len(out) >= 3 else pts


def poly_area(pts):
    a = 0.0
    n = len(pts)
    for i in range(n):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % n]
        a += x1 * y2 - x2 * y1
    return abs(a) * 0.5


def stitch_ways(way_list, nodes):
    """Stitch relation outer ways into closed polygons."""
    segs = []
    for w in way_list:
        pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
        if len(pts) >= 2:
            segs.append(pts)
    rings = []
    while segs:
        cur = segs.pop(0)
        changed = True
        while changed and (cur[0] != cur[-1]):
            changed = False
            for i, seg in enumerate(segs):
                if seg[0] == cur[-1]:
                    cur = cur + seg[1:]
                    segs.pop(i)
                    changed = True
                    break
                if seg[-1] == cur[-1]:
                    cur = cur + list(reversed(seg[:-1]))
                    segs.pop(i)
                    changed = True
                    break
                if seg[-1] == cur[0]:
                    cur = seg[:-1] + cur
                    segs.pop(i)
                    changed = True
                    break
                if seg[0] == cur[0]:
                    cur = list(reversed(seg[1:])) + cur
                    segs.pop(i)
                    changed = True
                    break
        if len(cur) >= 4:
            rings.append(simplify_ring(cur, 1.2))
    return rings


def main():
    d = fetch_osm()
    nodes = {}
    ways = {}
    rels = []
    for el in d["elements"]:
        t = el["type"]
        if t == "node":
            nodes[el["id"]] = (el["lat"], el["lon"])
        elif t == "way":
            ways[el["id"]] = el
        elif t == "relation":
            rels.append(el)

    # 1. Streets & Bridges
    ROAD_WIDTHS = {
        "primary": 11.0,
        "secondary": 9.5,
        "tertiary": 8.5,
        "unclassified": 7.0,
        "residential": 6.5,
        "living_street": 6.0,
        "pedestrian": 6.5,
        "service": 4.8,
    }
    roads = []
    bridges = []
    for w in ways.values():
        tags = w.get("tags", {})
        hw = tags.get("highway")
        if hw not in ROAD_WIDTHS:
            continue
        # Skip closed pedestrian plaza areas that aren't streets (keep actual street ways)
        if tags.get("area") == "yes":
            continue
        pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
        if len(pts) < 2:
            continue
        pts = simplify(pts, 0.7)
        name = tags.get("name", "")
        width = ROAD_WIDTHS[hw]
        is_bridge = tags.get("bridge") in ("yes", "viaduct", "arch")
        entry = {"name": name, "kind": hw, "width": width, "bridge": is_bridge, "pts": pts}
        roads.append(entry)
        if is_bridge:
            bridges.append(entry)

    # 2. Water polygons (Regnitz Linker & Rechter Arm + Main-Donau-Kanal)
    water_polys = []
    water_lines = []
    for w in ways.values():
        tags = w.get("tags", {})
        if tags.get("natural") == "water":
            pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
            if len(pts) >= 4:
                ring = simplify_ring(pts, 1.2)
                if len(ring) >= 3 and poly_area(ring) > 80:
                    water_polys.append(ring)
        elif tags.get("waterway") in ("river", "canal"):
            pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
            if len(pts) >= 2:
                water_lines.append({"name": tags.get("name", "Regnitz"), "pts": simplify(pts, 1.5)})

    for rel in rels:
        tags = rel.get("tags", {})
        if tags.get("natural") == "water":
            outer_ways = [ways[m["ref"]] for m in rel.get("members", []) if m["type"] == "way" and m.get("role") in ("outer", "") and m["ref"] in ways]
            for ring in stitch_ways(outer_ways, nodes):
                if len(ring) >= 3 and poly_area(ring) > 120:
                    water_polys.append(ring)

    # 3. Parks & Gardens (Rosengarten, Hain, Geyerswörth, etc.)
    parks = []
    for w in ways.values():
        tags = w.get("tags", {})
        if tags.get("leisure") in ("park", "garden"):
            pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
            if len(pts) >= 4:
                ring = simplify_ring(pts, 1.5)
                if len(ring) >= 3 and poly_area(ring) > 150:
                    parks.append({"name": tags.get("name", ""), "pts": ring})

    # 4. Exact Real Bamberg Building Footprints (keep true oriented polygons!)
    buildings = []
    for w in ways.values():
        tags = w.get("tags", {})
        btype = tags.get("building")
        if not btype:
            continue
        pts = [proj(nodes[nid][0], nodes[nid][1]) for nid in w.get("nodes", []) if nid in nodes]
        if len(pts) < 4:
            continue
        ring = simplify_ring(pts, 0.75)
        if len(ring) < 3:
            continue
        area = poly_area(ring)
        if area < 28.0:  # skip tiny sheds/garages to keep 60fps silky
            continue
        cx = sum(p[0] for p in ring) / len(ring)
        cy = sum(p[1] for p in ring) / len(ring)
        # Keep within core playable city (-620..+640m)
        if abs(cx) > 650 or abs(cy) > 650:
            continue
        levels = 3.0
        if "building:levels" in tags:
            try:
                levels = float(tags["building:levels"].split(";")[0])
            except ValueError:
                pass
        height_m = max(6.0, min(32.0, levels * 3.4 + 1.5))
        if "height" in tags:
            try:
                hm = float(tags["height"].replace("m", "").strip())
                if 4.0 <= hm <= 50.0:
                    height_m = hm
            except ValueError:
                pass
        name = tags.get("name", "")
        roof_shape = tags.get("roof:shape", "gabled")
        buildings.append({
            "pts": ring,
            "cx": round(cx, 2),
            "cy": round(cy, 2),
            "h": round(height_m, 1),
            "name": name,
            "roof": roof_shape,
            "area": round(area, 1),
        })

    # Prioritize larger & central buildings up to 950 real Bamberg buildings for crisp 60fps Metal rendering
    buildings.sort(key=lambda b: (math.hypot(b["cx"], b["cy"]) * 0.25 - min(b["area"], 900) * 0.12))
    buildings = buildings[:950]

    # 5. Verified Google Maps / OSM Coordinates for Bamberg's 8 Iconic Landmarks
    landmarks = [
        {"kind": "rathaus", "name": "ALTES RATHAUS", "pos": proj(49.89163, 10.88687), "yaw": -0.52},
        {"kind": "dom", "name": "BAMBERGER DOM", "pos": proj(49.89070, 10.88250), "yaw": 0.42},
        {"kind": "neue_residenz", "name": "NEUE RESIDENZ", "pos": proj(49.89185, 10.88205), "yaw": 0.35},
        {"kind": "rosengarten", "name": "ROSENGARTEN", "pos": proj(49.89225, 10.88180), "yaw": 0.35},
        {"kind": "schlenkerla", "name": "SCHLENKERLA", "pos": proj(49.89172, 10.88492), "yaw": 0.18},
        {"kind": "venedig", "name": "KLEIN-VENEDIG", "pos": proj(49.89460, 10.88355), "yaw": 0.58},
        {"kind": "maxplatz", "name": "MAXPLATZ", "pos": proj(49.89425, 10.88940), "yaw": 0.0},
        {"kind": "concordia", "name": "CONCORDIA", "pos": proj(49.88665, 10.88845), "yaw": -0.45},
    ]

    out = {
        "origin_lat": LAT0,
        "origin_lon": LON0,
        "units": "real_meters_1to1",
        "landmarks": landmarks,
        "roads": roads,
        "bridges": bridges,
        "water_polys": water_polys,
        "water_lines": water_lines,
        "parks": parks,
        "buildings": buildings,
    }
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(json.dumps(out, separators=(",", ":")))
    named_count = len(set(r["name"] for r in roads if r["name"]))
    print(f"Wrote {OUT_PATH} ({OUT_PATH.stat().st_size/1024:.1f} KB)")
    print(f"  Roads: {len(roads)} ({named_count} named streets), Bridges: {len(bridges)}")
    print(f"  Water polys: {len(water_polys)}, Water lines: {len(water_lines)}, Parks: {len(parks)}")
    print(f"  True-polygon Buildings: {len(buildings)}")
    print("  Landmarks (m):", [(l["kind"], l["pos"]) for l in landmarks])


if __name__ == "__main__":
    main()
