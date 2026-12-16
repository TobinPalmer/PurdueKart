"""Build the engine's tree inventory from West Lafayette OpenStreetMap points."""

import argparse
import json
from pathlib import Path
from urllib.request import urlopen
import xml.etree.ElementTree as ET


BOUNDS = (-86.9275, 40.420, -86.908, 40.4365)
SOURCE = "https://api.openstreetmap.org/api/0.6/map?bbox=" + ",".join(map(str, BOUNDS))
ORIGIN = (-86.9137, 40.4274)
METRES_PER_DEGREE = (55127.058, -72176.099)
OUTPUT = Path(__file__).with_name("campus_trees.json")


def convert(source):
    """Convert WGS84 longitude and latitude to the existing authored scene X and Z."""
    for _, node in ET.iterparse(source, events=("end",)):
        if node.tag != "node":
            if node.tag in ("way", "relation"):
                node.clear()
            continue
        if node.get("visible") != "false" and node.find("./tag[@k='natural'][@v='tree']") is not None:
            lon, lat = float(node.get("lon")), float(node.get("lat"))
            if BOUNDS[0] <= lon <= BOUNDS[2] and BOUNDS[1] <= lat <= BOUNDS[3]:
                x = round((lon - ORIGIN[0]) * METRES_PER_DEGREE[0], 2)
                z = round((lat - ORIGIN[1]) * METRES_PER_DEGREE[1], 2)
                yield [int(node.get("id")), x, z]
        node.clear()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--osm-file", type=Path, help="Read a saved OSM XML extract instead of downloading.")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    args = parser.parse_args()
    source = args.osm_file.open("rb") if args.osm_file else urlopen(SOURCE, timeout=60)
    with source:
        rows = sorted(convert(source))
    if not rows:
        parser.error("The extract contains no individual trees inside the campus bounds.")
    args.output.write_text(
        '{\n  "source": ' + json.dumps(SOURCE) + ',\n  "trees": [\n'
        + ",\n".join("    " + json.dumps(row, separators=(",", ",")) for row in rows)
        + "\n  ]\n}\n", encoding="utf-8"
    )
    print(f"Wrote {len(rows):,} individually mapped trees to {args.output}")


if __name__ == "__main__":
    main()
