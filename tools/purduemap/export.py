#!/usr/bin/env python3
"""Export finished PurdueMap buildings into Campus Circuit (one command).

	python3 tools/purduemap/export.py                    # every finished building at PurdueMap HEAD
	python3 tools/purduemap/export.py --ids bell_tower   # re-export some buildings, keep the rest
	python3 tools/purduemap/export.py --commit 69ab21c5  # a specific PurdueMap commit

Steps: snapshot PurdueMap read-only into build/purduemap_cache/<commit>/ (snapshot.py),
write every raced course's route with Godot (routes.gd), stage the libraries in a
short /tmp directory (Windows Blender cannot open the long worktree paths), run
blender_export.py in a few parallel Blender processes, publish map/buildings/<id>.glb
and map/buildings/manifest.json, then import them in Godot so the .import sidecars
exist. <id> is the game id from game_id(); the manifest keeps the PurdueMap id as
source_object. Re-run it when a course is added or rerouted, since ground slabs are
only dropped near roads. See tools/purduemap/README.md.
"""

import argparse
import concurrent.futures
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import snapshot as snapshots  # noqa: E402

OUT = os.path.join(ROOT, "map", "buildings")
MANIFEST = os.path.join(OUT, "manifest.json")
DEFAULT_BLENDER = "/mnt/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
SCALE = 0.65  # map/campus.gd SCALE_METERS
# Ground slabs (landings, paths, kerbs, low steps) reaching out from a building are
# dropped within this many game units of any raced course's road edge, and kept
# elsewhere. routes.gd writes the routes to ROUTES (res:// path) for each export.
ROAD_REACH = 3.0
ROUTES = "build/purduemap_cache/routes.json"
# Game ids drop PurdueMap's "massing_" prefix, its 7-digit hash suffix and a trailing
# building code that the README name repeats in brackets, so
# massing_stone_hall_ston_d3f479a, "Winthrop E. Stone Hall (STON)" becomes stone_hall.
# RENAMES then shortens or corrects the result. Newer libraries omit the prefix.
RENAMES = {
	"hampton_hall_of_civil_engineering": "hampton_hall",
	"marriot_hall": "marriott_hall",  # PurdueMap's asset id misspells Marriott
}
HASH_SUFFIX = re.compile(r"_[0-9a-f]{7}$")
NAME_CODE = re.compile(r"\(([A-Za-z]+)\)\s*$")
# Source objects left out of particular buildings (by game id), by name prefix, because
# the game keeps its own version tuned for racing. The Physics skybridge crosses Bell
# Tower Circuit with its underside 3.9 game units above the road; the procedural Physics
# Skywalk (map/context_architecture.gd, soffit 5.45) and its course dressing stay.
DROP_OBJECTS = {
	"physics_building": ["PHYS_Ext_Skybridge", "PHYS_Int_Skybridge"],
}
# Buildings exported for their footprint and bounds only: no GLB is published and the
# manifest entry has no "file", so the game keeps its own model. Map a game id to the
# manifest note that says why. (The Memorial Union was one until the game learnt to
# keep its race shell on the Union courses; see map/purduemap_buildings.gd.)
FOOTPRINT_ONLY = {}
# Written before the first Godot import so the sidecar starts with these settings;
# Godot fills in the uid and every other default. The campus shader reads no UVs or
# tangents, so tangents are not generated.
IMPORT_TEMPLATE = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

meshes/ensure_tangents=false
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=1
gltf/naming_version=2
"""


def game_id(source_id, name):
	"""Game id for a PurdueMap building id and its finished_buildings/README.md name."""
	gid = source_id
	if gid.startswith("massing_") or HASH_SUFFIX.search(gid):
		gid = HASH_SUFFIX.sub("", gid.removeprefix("massing_"))
		code = NAME_CODE.search(name or "")
		if code and gid.endswith("_" + code[1].lower()):
			gid = gid[: -len(code[1]) - 1]
	return RENAMES.get(gid, gid)


def source_ids(purduemap, revision, ids):
	"""Maps command-line ids, game or PurdueMap ids, to PurdueMap ids."""
	readme = snapshots.git(purduemap, "show", f"{revision}:finished_buildings/README.md").decode()
	by_game = {game_id(row["id"], row["name"]): row["id"] for row in snapshots.finished_buildings(readme)}
	return [by_game.get(item, item) for item in ids]


def host_path(path, windows):
	if not windows:
		return path
	return subprocess.run(["wslpath", "-w", path], check=True, stdout=subprocess.PIPE, text=True).stdout.strip()


def stage_library(source, target):
	try:
		os.link(source, target)
	except OSError:
		shutil.copyfile(source, target)


def course_roads(godot):
	"""Every raced course's route as {course: [[x, y, half_width], ...]} in campus
	metres, written by routes.gd from the game's own course catalog."""
	path = os.path.join(ROOT, ROUTES)
	if os.path.exists(path):
		os.remove(path)
	os.makedirs(os.path.dirname(path), exist_ok=True)
	result = subprocess.run([godot, "--headless", "--path", ROOT, "--script", "res://tools/purduemap/routes.gd",
		"--", "res://" + ROUTES], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
	if result.returncode or not os.path.exists(path):
		print(result.stdout)
		raise SystemExit(f"routes.gd failed ({godot}); the slab rule needs the course routes")
	with open(path, encoding="utf-8") as handle:
		courses = json.load(handle)["courses"]
	return {int(course): [[round(x / SCALE, 2), round(-z / SCALE, 2), round(half / SCALE, 2)] for x, z, half in points]
		for course, points in courses.items()}


def run_blender(blender, windows, stage, index, buildings, options, roads):
	job = {
		"out_dir": host_path(os.path.join(stage, "out"), windows),
		"budget": options.budget,
		"keep_site": options.keep_site,
		"roads": [roads[course] for course in sorted(roads)],
		"road_reach_m": ROAD_REACH / SCALE,
		"buildings": [{
			"id": b["id"],
			"blend": host_path(os.path.join(stage, b["id"] + ".blend"), windows),
			"collection": b["collection"],
			"placement_xy": b["placement_xy"],
			"drop_objects": DROP_OBJECTS.get(b["id"], []),
		} for b in buildings],
	}
	job_path = os.path.join(stage, f"job_{index}.json")
	with open(job_path, "w") as handle:
		json.dump(job, handle, indent="\t")
	log_path = os.path.join(stage, f"job_{index}.log")
	command = [blender, "--background", "--factory-startup", "-t", "2",
		"--python", host_path(os.path.join(stage, "blender_export.py"), windows),
		"--", host_path(job_path, windows)]
	with open(log_path, "w") as log:
		process = subprocess.Popen(command, cwd=stage, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
		for line in process.stdout:
			log.write(line)
			if line.startswith("[purduemap]"):
				print(line.rstrip(), flush=True)
		process.wait()
	return process.returncode, log_path


def load_manifest():
	if os.path.exists(MANIFEST):
		with open(MANIFEST, encoding="utf-8") as handle:
			return json.load(handle)
	return {"buildings": []}


def ring_area(ring):
	return abs(sum(ring[k][0] * ring[(k + 1) % len(ring)][1] - ring[(k + 1) % len(ring)][0] * ring[k][1]
		for k in range(len(ring)))) * 0.5


def main():
	parser = argparse.ArgumentParser(description="Export finished PurdueMap buildings to map/buildings/.")
	parser.add_argument("--purduemap", default=os.environ.get("PURDUEMAP", snapshots.DEFAULT_PURDUEMAP),
		help="PurdueMap checkout, read-only (default %(default)s)")
	parser.add_argument("--commit", default="HEAD", help="PurdueMap revision (default HEAD)")
	parser.add_argument("--ids", default="", help="comma-separated ids; others stay as they are in the manifest")
	parser.add_argument("--jobs", type=int, default=3, help="parallel Blender processes (default 3)")
	parser.add_argument("--budget", type=int, default=18000, help="triangle budget per building (default 18000)")
	parser.add_argument("--keep-site", action="store_true", help="keep loose site props (benches, racks) clear of the building")
	parser.add_argument("--blender", default=os.environ.get("BLENDER", DEFAULT_BLENDER))
	parser.add_argument("--godot", default=os.environ.get("GODOT", shutil.which("godot-linux") and "godot-linux" or "godot"))
	parser.add_argument("--no-import", action="store_true", help="skip the Godot import step")
	parser.add_argument("--keep-stage", action="store_true", help="keep the /tmp staging directory")
	options = parser.parse_args()

	ids = [item.strip() for item in options.ids.split(",") if item.strip()]
	ids = source_ids(options.purduemap, options.commit, ids)
	snapshot_dir, record = snapshots.make_snapshot(options.purduemap, options.commit, ids)
	buildings = [{**b, "source_object": b["id"], "id": game_id(b["id"], b["name"])} for b in record["buildings"]]
	manifest = load_manifest()
	entries = {entry["id"]: entry for entry in manifest.get("buildings", [])}
	owners = {}
	for b in buildings:
		other = owners.setdefault(b["id"], b["source_object"])
		if ids and b["id"] in entries:
			previous = entries[b["id"]].get("source_object", other)
			# Newer libraries dropped the massing prefix without changing identity.
			if previous.removeprefix("massing_") != other.removeprefix("massing_"):
				other = previous
		if other != b["source_object"]:
			raise SystemExit(f"{b['source_object']} and {other} both become game id {b['id']}; add a RENAMES entry")
	commit = record["purduemap_commit"]
	print(f"PurdueMap {commit[:8]}: {record['purduemap_subject']}")
	roads = course_roads(options.godot)
	print(f"dropping ground slabs within {ROAD_REACH:g} units of courses {', '.join(str(c) for c in sorted(roads))}")
	print(f"exporting {len(buildings)} buildings")

	windows = options.blender.lower().endswith(".exe")
	stage = tempfile.mkdtemp(prefix="purduemap-", dir="/tmp")
	os.makedirs(os.path.join(stage, "out"))
	shutil.copyfile(os.path.join(HERE, "blender_export.py"), os.path.join(stage, "blender_export.py"))
	for b in buildings:
		stage_library(os.path.join(snapshot_dir, b["file"]), os.path.join(stage, b["id"] + ".blend"))

	# Balance the Blender processes by library size, largest first.
	jobs = max(1, min(options.jobs, len(buildings)))
	groups = [[] for _ in range(jobs)]
	sizes = [0] * jobs
	for b in sorted(buildings, key=lambda b: -os.path.getsize(os.path.join(stage, b["id"] + ".blend"))):
		k = sizes.index(min(sizes))
		groups[k].append(b)
		sizes[k] += os.path.getsize(os.path.join(stage, b["id"] + ".blend"))
	with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
		futures = [pool.submit(run_blender, options.blender, windows, stage, k, group, options, roads)
			for k, group in enumerate(groups) if group]
		results = [future.result() for future in futures]

	reports_dir = os.path.join(snapshot_dir, "reports")
	os.makedirs(reports_dir, exist_ok=True)
	os.makedirs(OUT, exist_ok=True)
	exported, failed = [], []
	for b in buildings:
		glb = os.path.join(stage, "out", b["id"] + ".glb")
		report_path = os.path.join(stage, "out", b["id"] + ".json")
		if not (os.path.exists(glb) and os.path.exists(report_path)):
			failed.append(b["id"])
			continue
		with open(report_path, encoding="utf-8") as handle:
			report = json.load(handle)
		shutil.copyfile(report_path, os.path.join(reports_dir, b["id"] + ".json"))
		target = os.path.join(OUT, b["id"] + ".glb")
		entry = {
			"id": b["id"],
			"name": b["display_name"],
			"source_object": b["source_object"],
			"revision": b["revision"],
			"purduemap_commit": commit,
			"source": b["file"],
			"source_sha256": b["sha256"],
			"file": "res://map/buildings/%s.glb" % b["id"],
			"frame": report["frame"],
			"placement_m": report["placement_m"],
			"bounds_m": report["bounds_m"],
			"footprint_m": report["footprint_m"],
			"triangles": report["triangles"],
			"glb_bytes": report["glb_bytes"],
			"surfaces": report["surfaces"],
			"slab_courses": sorted(roads),
		}
		if b["id"] in FOOTPRINT_ONLY:
			del entry["file"]
			entry["note"] = FOOTPRINT_ONLY[b["id"]]
			for suffix in ("", ".import"):
				if os.path.exists(target + suffix):
					os.remove(target + suffix)
		else:
			shutil.copyfile(glb, target)
			sidecar = target + ".import"
			if not os.path.exists(sidecar):
				with open(sidecar, "w") as handle:
					handle.write(IMPORT_TEMPLATE)
		entries[b["id"]] = entry
		exported.append(report)

	if not ids:
		# A full run defines the set; drop buildings that are no longer finished and
		# entries left under an older id.
		wanted = {b["id"] for b in buildings}
		for stale in sorted(set(entries) - wanted):
			print(f"removing {stale}: not a finished building under this id")
			del entries[stale]
			for suffix in (".glb", ".glb.import"):
				path = os.path.join(OUT, stale + suffix)
				if os.path.exists(path):
					os.remove(path)
	manifest = {
		"purduemap_commit": commit,
		"purduemap_subject": record["purduemap_subject"],
		"purduemap_date": record["purduemap_date"],
		"exported": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
		"exporter": "tools/purduemap/export.py",
		"scale": SCALE,
		"triangle_budget": options.budget,
		"slab_road_reach": ROAD_REACH,
		"coordinates": "campus metres, x east, y north, z up; origin 40.4274 N, -86.9137 E. "
			"Game point = (x * scale, z, -y * scale). Each GLB is centred on placement_m.",
		"buildings": sorted(entries.values(), key=lambda e: e["id"]),
	}
	with open(MANIFEST, "w", encoding="utf-8") as handle:
		json.dump(manifest, handle, indent="\t")
		handle.write("\n")

	if not options.no_import and exported:
		print(f"importing in Godot ({options.godot})")
		subprocess.run([options.godot, "--headless", "--path", ROOT, "--editor", "--import", "--quit"],
			check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
		for report in exported:
			if report["id"] in FOOTPRINT_ONLY:
				continue
			sidecar = os.path.join(OUT, report["id"] + ".glb.import")
			with open(sidecar, encoding="utf-8") as handle:
				if "uid=" not in handle.read():
					print(f"WARNING {report['id']}: Godot did not import it")

	if options.keep_stage:
		print("stage kept at", stage)
	else:
		shutil.rmtree(stage, ignore_errors=True)

	print("\n%-32s %7s %6s %8s %6s %5s  %s" % ("building", "tris", "MB", "area m2", "slabs", "kept", "surfaces"))
	for report in exported:
		area = sum(ring_area(ring) for ring in report["footprint_m"])
		print("%-32s %7d %6.2f %8.0f %6d %5d  %s%s" % (report["id"], report["triangles"], report["glb_bytes"] / 1048576.0,
			area, report.get("dropped_slabs", 0), report.get("kept_slabs", 0), ",".join(report["surfaces"]),
			"  (footprint only)" if report["id"] in FOOTPRINT_ONLY else ""))
	for code, log_path in results:
		if code:
			print("Blender log with errors:", log_path if options.keep_stage else "(stage removed; rerun with --keep-stage)")
	if failed:
		print("FAILED:", ", ".join(failed))
		sys.exit(1)


if __name__ == "__main__":
	main()
