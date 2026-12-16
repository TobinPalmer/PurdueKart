#!/usr/bin/env python3
"""Copy a consistent, read-only snapshot of PurdueMap into build/purduemap_cache/<commit>/.

PurdueMap is edited by other agents while we export, so nothing is read from its
working tree. Text files come from `git show <commit>:<path>` and building
libraries come from the Git LFS object named by the pointer in that commit, then
their SHA-256 is checked. Every git call uses --no-optional-locks so it never
takes index.lock, and nothing is written under the PurdueMap folder.

Usage:
	python3 tools/purduemap/snapshot.py [--purduemap DIR] [--commit REV] [--ids a,b,...]

Prints the snapshot directory on the last line of stdout. export.py calls
make_snapshot() directly.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

DEFAULT_PURDUEMAP = "/mnt/c/Users/Tobin/Documents/Blender/PurdueMap"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CACHE = os.path.join(ROOT, "build", "purduemap_cache")
# Plain git objects the exporter reads next to the building libraries.
DATA_FILES = [
	"finished_buildings/README.md",
	"modular/manifest.json",
	"modular/source_transforms.json",
]
FINISHED_ROW = re.compile(r"^\|\s*(?P<name>[^|]+?)\s*\|\s*`(?P<id>[a-z0-9_]+)`\s*\|\s*`(?P<revision>[^`]+)`")


def git(purduemap, *args):
	result = subprocess.run(["git", "--no-optional-locks", "-C", purduemap, *args],
		check=True, stdout=subprocess.PIPE)
	return result.stdout


def finished_buildings(readme):
	rows = []
	for line in readme.splitlines():
		match = FINISHED_ROW.match(line.strip())
		if match:
			rows.append({"id": match["id"], "name": match["name"], "revision": match["revision"]})
	return rows


def sha256(path):
	digest = hashlib.sha256()
	with open(path, "rb") as handle:
		for block in iter(lambda: handle.read(1 << 20), b""):
			digest.update(block)
	return digest.hexdigest()


def copy_library(purduemap, commit, path, target):
	"""Copy one .blend at `commit`, resolving its Git LFS pointer. Returns its SHA-256."""
	blob = git(purduemap, "show", f"{commit}:{path}")
	if not blob.startswith(b"version https://git-lfs.github.com/spec/v1"):
		with open(target, "wb") as handle:
			handle.write(blob)
		return hashlib.sha256(blob).hexdigest()
	pointer = dict(line.split(" ", 1) for line in blob.decode().strip().splitlines())
	oid = pointer["oid"].split(":", 1)[1]
	if os.path.exists(target) and sha256(target) == oid:
		return oid
	source = os.path.join(purduemap, ".git", "lfs", "objects", oid[:2], oid[2:4], oid)
	if not os.path.exists(source):
		raise SystemExit(f"{path}: LFS object {oid} for {commit[:8]} is not in the local store")
	shutil.copyfile(source, target + ".part")
	if sha256(target + ".part") != oid:
		os.remove(target + ".part")
		raise SystemExit(f"{path}: LFS object {oid} failed its SHA-256 check")
	os.replace(target + ".part", target)
	return oid


def make_snapshot(purduemap=DEFAULT_PURDUEMAP, revision="HEAD", ids=None):
	"""Snapshot `revision` of PurdueMap for the given ids (default: every finished building).

	Returns (snapshot_dir, record) where record is the snapshot.json content."""
	commit = git(purduemap, "rev-parse", revision).decode().strip()
	snapshot = os.path.join(CACHE, commit[:8])
	os.makedirs(os.path.join(snapshot, "modular", "buildings"), exist_ok=True)
	os.makedirs(os.path.join(snapshot, "finished_buildings"), exist_ok=True)
	# Keep Godot's importer away from the cached .blend libraries: in headless mode it
	# cannot run Blender and the failure stops the whole project import.
	open(os.path.join(CACHE, ".gdignore"), "a").close()
	for path in DATA_FILES:
		with open(os.path.join(snapshot, path), "wb") as handle:
			handle.write(git(purduemap, "show", f"{commit}:{path}"))

	with open(os.path.join(snapshot, "finished_buildings", "README.md"), encoding="utf-8") as handle:
		finished = finished_buildings(handle.read())
	if ids:
		known = {row["id"]: row for row in finished}
		finished = [known.get(item, {"id": item, "name": item, "revision": "unfinished"}) for item in ids]
	if not finished:
		raise SystemExit("no building ids to export")

	with open(os.path.join(snapshot, "modular", "manifest.json"), encoding="utf-8") as handle:
		assets = {asset["id"]: asset for asset in json.load(handle)["assets"]}
	buildings = []
	for row in finished:
		asset = assets.get(row["id"])
		if asset is None:
			print(f"skip {row['id']}: not in modular/manifest.json", file=sys.stderr)
			continue
		library = "modular/" + asset["file"]
		digest = copy_library(purduemap, commit, library, os.path.join(snapshot, library))
		# Detailed assets are modelled around a local origin that the master file
		# places at placement_origin_xy_m; massing assets keep campus coordinates.
		local = asset.get("local_coordinates") or "stored in local coordinates" in asset.get("placement_transform", "")
		placement = asset.get("placement_origin_xy_m") if local else None
		buildings.append({**row, "file": library, "collection": asset["collection"], "sha256": digest,
			"placement_xy": placement, "display_name": asset.get("display_name", row["name"])})
		print(f"{row['id']:52s} {row['revision']:14s} {digest[:12]}", file=sys.stderr)

	record = {
		"purduemap_commit": commit,
		"purduemap_subject": git(purduemap, "log", "-1", "--format=%s", commit).decode().strip(),
		"purduemap_date": git(purduemap, "log", "-1", "--format=%cI", commit).decode().strip(),
		"buildings": buildings,
	}
	with open(os.path.join(snapshot, "snapshot.json"), "w", encoding="utf-8") as handle:
		json.dump(record, handle, indent="\t")
		handle.write("\n")
	return snapshot, record


def main():
	parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
	parser.add_argument("--purduemap", default=os.environ.get("PURDUEMAP", DEFAULT_PURDUEMAP))
	parser.add_argument("--commit", default="HEAD", help="PurdueMap revision to export (default HEAD)")
	parser.add_argument("--ids", default="", help="comma-separated building ids (default: finished_buildings/README.md)")
	options = parser.parse_args()
	ids = [item.strip() for item in options.ids.split(",") if item.strip()]
	snapshot, _ = make_snapshot(options.purduemap, options.commit, ids)
	print(snapshot)


if __name__ == "__main__":
	main()
