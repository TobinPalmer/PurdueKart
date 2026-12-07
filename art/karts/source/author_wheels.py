"""Author the Campus Circuit kart wheels: three tires and three rims in art/karts/wheels.glb.

Run from the repository root (Blender 5.2 or newer):
  blender -b --factory-startup --python art/karts/source/author_wheels.py

Tires are authored in tread space, the way racing/kart.gd mounts them: the axle runs
along +Y and kart.gd stretches the tread along it (1.88 rear, 1.58 front). Every tread
vertex stays inside the analytic torus that seats the tires on the road (ring radius
0.236 m, section radius 0.09 m), so the tire clearance checks keep passing. Past each
bead the same surface tucks in behind the rim lip and closes as a dark barrel and hub
disc, so the wheel never shows daylight or a seam.

Rims face +Y. kart.gd turns each one outward and sets it RIM_FACE[model] * scale from the
axle centre, where its lip covers the tire bead. The script prints those offsets.
"""
import sys
from math import cos, pi, sin, sqrt
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import kit  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = HERE.parent
OUT = ROOT / "wheels.glb"
BLEND = HERE / "wheels.blend"
TAU = 2 * pi
RING, SECTION = 0.236, 0.09
SCALES = (1.58, 1.88)
COLUMNS = 30
TIRE_NAMES = ("TireSlick", "TireBlock", "TireTurbine")
RIM_NAMES = ("Rim0", "Rim1", "Rim2")


def envelope(y):
    return RING + sqrt(max(SECTION * SECTION - y * y, 0.0))


def zig(c):
    return .0045 if c % 2 else -.0045


def wave(c):
    return .0032 * sin(TAU * c / 5.0)


# Half profiles from the crown (y = 0) to the bead. Tread rows give (y, inset below the
# torus, flag); side rows give (y, radius). Either value can depend on the column.
TIRES = (
    {   # Club Slicks: tall sidewall, two straight rain grooves.
        "tread": [(0.0, .0005, ""), (.0175, .0006, "lip"), (.0205, .0100, "floor"),
                  (.0255, .0100, "floor"), (.0285, .0006, "lip"), (.046, .0008, ""),
                  (.062, .0010, ""), (.0745, .0030, "")],
        "side": [(.0835, .2640), (.0868, .2420), (.0848, .2190), (.0760, .1990)],
        "crest": .2005,
    },
    {   # Chicane Alloys: zig-zag grooves and stepped shoulder blocks.
        "tread": [(0.0, .0005, ""), (lambda c: .0205 + zig(c), .0006, "lip"),
                  (lambda c: .0235 + zig(c), .0095, "floor"),
                  (lambda c: .0285 + zig(c), .0095, "floor"),
                  (lambda c: .0315 + zig(c), .0006, "lip"),
                  (.046, lambda c: .0008 + (.0035 if c % 2 else 0.0), ""),
                  (.062, lambda c: .0010 + (.0030 if c % 2 else 0.0), ""), (.0745, .0030, "")],
        "side": [(.0835, .2640), (.0868, .2440), (.0852, .2275), (.0775, .2125)],
        "crest": .2140,
    },
    {   # Forged Turbines: low profile, centre channel and waved shoulder grooves.
        "tread": [(0.0, .0090, "floor"), (.0040, .0090, "floor"), (.0068, .0005, "lip"),
                  (.022, .0006, ""), (lambda c: .036 + wave(c), .0007, "lip"),
                  (lambda c: .0412 + wave(c), .0062, "floor"),
                  (lambda c: .0462 + wave(c), .0008, "lip"), (.062, .0010, ""),
                  (.0745, .0030, "")],
        "side": [(.0830, .2660), (.0866, .2500), (.0858, .2380), (.0785, .2265)],
        "crest": .2280,
    },
)


def value(item, c):
    return item(c) if callable(item) else item


BARREL_Y = .040     # hub disc height in tread units, well behind the spokes


def barrel_rows(spec):
    """Rows from the bead tuck in behind the rim lip, down a dark barrel to the hub disc.

    The tuck stays outside the lip's inner wall until it is below the lip on both axles,
    so chrome and rubber never cross.
    """
    tuck_y, tuck_r = spec["side"][-1]
    barrel_r = spec["crest"] - .0125
    return [(tuck_y - .016, tuck_r - .0030, ""), (BARREL_Y, barrel_r, "")]


def half_profile(spec, c):
    rows = []
    for y, inset, flag in spec["tread"]:
        y = value(y, c)
        rows.append((y, envelope(y) - value(inset, c), flag))
    for y, rho in spec["side"]:
        rows.append((value(y, c), value(rho, c), ""))
    return rows + barrel_rows(spec)


def full_profile(spec, c):
    half = half_profile(spec, c)
    inner = [(-y, rho, flag) for y, rho, flag in reversed(half[1:])]
    return inner + half


def tread_point(y, rho, theta):
    return Vector((rho * cos(theta), y, -rho * sin(theta)))


def build_tire(kart, index, rubber):
    spec = TIRES[index]
    name = TIRE_NAMES[index]
    columns = [full_profile(spec, c) for c in range(COLUMNS)]
    count = len(columns[0])
    verts, faces, sharp = [], [], []
    worst = 1.0
    for c, rows in enumerate(columns):
        theta = TAU * c / COLUMNS
        for y, rho, _ in rows:
            verts.append(tread_point(y, rho, theta))
            margin = SECTION - sqrt((rho - RING) ** 2 + y * y) if rho >= RING else SECTION - abs(y)
            worst = min(worst, margin)
    assert worst >= 0.0, f"{name} leaves the tire envelope by {-worst:.4f} m"

    def vid(c, r):
        return (c % COLUMNS) * count + r

    # Walk the profile from the inner hub disc to the outer one with columns turning the
    # same way as kit.lathe, so faces point outward (into the wheel well on the barrel).
    for c in range(COLUMNS):
        for r in range(count - 1):
            faces.append((vid(c, r), vid(c + 1, r), vid(c + 1, r + 1), vid(c, r + 1)))
    inner_pole, outer_pole = len(verts), len(verts) + 1
    verts += [Vector((0.0, -BARREL_Y, 0.0)), Vector((0.0, BARREL_Y, 0.0))]
    for c in range(COLUMNS):
        faces.append((inner_pole, vid(c + 1, 0), vid(c, 0)))
        faces.append((vid(c, count - 1), vid(c + 1, count - 1), outer_pole))
    flags = [flag for _, _, flag in columns[0]]
    for r, flag in enumerate(flags):
        if flag:
            for c in range(COLUMNS):
                sharp.append((vid(c, r), vid(c + 1, r)))
    tire = kart.add(name + "Tread", verts, faces, rubber, sharp=sharp)
    print(f"{name}: envelope margin {worst * 1000:.2f} mm, {count} profile rows")
    return tire


def lip_profile(rc):
    return [(rc + .0035, -.024), (rc + .0085, -.0075), (rc + .0075, .0025), (rc, .0088),
            (rc - .0042, .0066), (rc - .0072, -.0010), (rc - .0090, -.0360)]


def polyline_at(points, x):
    """Interpolate y on a polyline of (x, y) pairs at x, or None outside its span."""
    best = None
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        lo, hi = min(ax, bx), max(ax, bx)
        if lo - 1e-9 <= x <= hi + 1e-9 and hi > lo:
            y = ay + (by - ay) * (x - ax) / (bx - ax)
            best = y if best is None else max(best, y)
    return best


def rim_face(index):
    """Smallest rim offset (tread units) at which the lip hides the bead on both axles."""
    spec = TIRES[index]
    rc = spec["crest"]
    front = [(r, h) for r, h in lip_profile(rc)[1:]]
    side = [(rho, y) for y, rho in spec["side"]]
    tuck = spec["side"][-1][1]
    face = 0.0
    r = tuck
    while r <= rc + .004:
        lip_h = polyline_at(front, r)
        tire_y = polyline_at(side, r)
        if lip_h is not None and tire_y is not None:
            for scale in SCALES:
                face = max(face, tire_y + .0008 - lip_h / scale)
        r += .0002
    return round(face + 5e-5, 4)


def spoke(kart, name, mat, theta0, r0, r1, sweep, h0, h1, w0, w1, thick, samples=4,
          pitch=0.0, k=2, exponent=.6, flare=0.0):
    """A spoke from radius r0 to r1 whose front face runs from height h0 to h1.

    w0/w1 are half widths at the hub and lip; flare widens the last stretch where the
    spoke meets the lip, the way a cast spoke blends into its barrel.
    """
    path = []
    for i in range(samples):
        u = i / (samples - 1)
        r = r0 + (r1 - r0) * u
        theta = theta0 + sweep * u ** 1.3
        path.append((Vector((r * cos(theta), h0 + (h1 - h0) * u - thick, -r * sin(theta))), u))
    out = []
    for i, (centre, u) in enumerate(path):
        a = path[max(i - 1, 0)][0]
        b = path[min(i + 1, samples - 1)][0]
        forward = (b - a).normalized()
        across = Vector((0.0, 1.0, 0.0)).cross(forward).normalized()
        if pitch:
            up = forward.cross(across)
            across = across * cos(pitch) + up * sin(pitch)
        out.append((centre, across, forward, w0 + (w1 - w0) * u + flare * u ** 4, thick))
    return kart.sweep(name, out, mat, k=k, exponent=exponent)


def build_rim(kart, index, chrome, accent):
    name = RIM_NAMES[index]
    rc = TIRES[index]["crest"]
    kart.lathe(name + "Lip", lip_profile(rc), chrome, axis="y", segments=32)
    inner = rc - .0078
    if index == 0:
        # Club: six broad, gently swept painted spokes around a chrome-ringed cap.
        for i in range(6):
            spoke(kart, f"{name}Spoke{i}", accent, TAU * i / 6, .050, inner + .0018, .14,
                  .003, -.013, .0255, .0150, .0062, k=3, exponent=.36, flare=.0065)
        kart.lathe(name + "Hub", [(.066, -.026), (.067, -.004), (.061, .0062), (.050, .0066),
                                  (.0465, .002)], chrome, axis="y", segments=18)
        kart.lathe(name + "Cap", [(.0495, .004), (.041, .0135), (.022, .0185), (0.0, .0195)],
                   accent, axis="y", segments=18)
    elif index == 1:
        # Chicane: five broad alloy spokes over a painted dish.
        kart.lathe(name + "Dish", [(inner + .0004, -.026), (.072, -.044)], accent, axis="y",
                   segments=32)
        for i in range(5):
            spoke(kart, f"{name}Spoke{i}", chrome, TAU * i / 5 + .2, .056, inner + .0012, -.03,
                  .004, -.011, .027, .0165, .0085, k=3, exponent=.42)
        kart.lathe(name + "Hub", [(.070, -.028), (.071, -.004), (.064, .007), (.054, .0072),
                                  (.051, .003)], chrome, axis="y", segments=18)
        kart.lathe(name + "Cap", [(.054, .005), (.044, .0130), (.024, .0178), (0.0, .0186)],
                   accent, axis="y", segments=18)
    else:
        # Forged Turbines: nine pitched blades around a painted spinner.
        for i in range(9):
            spoke(kart, f"{name}Blade{i}", chrome, TAU * i / 9, .056, inner + .0012, .42,
                  .006, -.015, .021, .0115, .0052, pitch=.42)
        kart.lathe(name + "Spinner", [(.060, -.022), (.0615, .003), (.052, .0155), (.032, .0275),
                                      (.013, .0335), (0.0, .0345)], accent, axis="y", segments=18)


def main():
    kit.reset_scene("Campus Circuit Wheels")
    rubber = kit.material("Rubber", "#23242b", 0.0, .62)
    chrome = kit.material("Chrome", "#e4e8ec", 1.0, .14)
    accent = kit.material("KartAccent", "#f2d27a", .24, .26)
    groups = []
    for index in range(3):
        tire = kit.Kart(TIRE_NAMES[index])
        build_tire(tire, index, rubber)
        rim = kit.Kart(RIM_NAMES[index])
        build_rim(rim, index, chrome, accent)
        groups += [tire, rim]
    joined = [group.join() for group in groups]
    counts = kit.export_objects(OUT, joined)
    faces = [rim_face(index) for index in range(3)]
    for index in range(3):
        print(f"wheel {index}: {counts[index * 2] + counts[index * 2 + 1]} triangles, "
              f"rim face {faces[index]:.4f}")
    print("RIM_FACE := [" + ", ".join(f"{face:.4f}" for face in faces) + "]")
    # Lay the parts out side by side in the .blend so each one can be inspected.
    for index, group in enumerate(groups):
        for part in group.parts:
            part.location += kit.to_blender((index // 2 * .8, 0.0, (index % 2) * -.8))
    kit.save_blend(BLEND, 3.0)


main()
