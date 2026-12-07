"""Author the Campus Circuit kart wheels: three tires and three rims in art/karts/wheels.glb.

Run from the repository root (Blender 5.2 or newer):
  blender -b --factory-startup --python art/karts/source/author_wheels.py

Tires are authored in tread space, the way racing/kart.gd mounts them: the axle runs
along +Y and kart.gd stretches the tire along it (1.88 rear, 1.58 front). Each tire is a
lathed carcass in two finishes, a dark Tread over the crown, shoulders and barrel and a
lighter Sidewall with a raised ring at three quarters of the radius, plus a ring of tread
blocks whose faces stand GROOVE above the groove floor. Every vertex, blocks included,
stays inside the analytic torus that seats the tires on the road (ring radius 0.236 m,
section radius 0.09 m), so the tire clearance checks keep passing. Past each bead the
carcass tucks in behind the rim lip and closes as a dark barrel and hub disc, so the
wheel never shows daylight or a seam.

Both sides of the kart mount the same tire turned the same way, so every tread pattern is
mirrored across the crown. Driving forward turns the tread toward lower theta, so the
Turbine chevrons lead with their tips.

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
COLUMNS = 40
TIRE_NAMES = ("TireSlick", "TireBlock", "TireTurbine")
RIM_NAMES = ("Rim0", "Rim1", "Rim2")
TOP = .0005         # block faces and the slick rib sit this far inside the torus
GROOVE = .020       # block faces stand this far above the groove floor
FLOOR = TOP + GROOVE
EMBED = .006        # block roots sink below the floor, past the floor's chord sag
DRAFT = .0018       # block walls lean out this far from face to root


def envelope(y):
    return RING + sqrt(max(SECTION * SECTION - y * y, 0.0))


def margin(y, rho):
    """Distance inside the seating torus (negative outside it)."""
    return SECTION - sqrt((rho - RING) ** 2 + y * y) if rho >= RING else SECTION - abs(y)


# Half profiles from the crown (y = 0) to the bead. Tread rows give (y, inset below the
# torus, flag); side rows give (y, radius) and an optional flag. Flagged rows are sharp.
# Blocks give (inner y, outer y, width and skew from the inner to the outer end in
# pitches, pitch offset, extra offset of the -y half, axial segments).
TIRES = (
    {   # Club Slicks: a smooth centre rib, 24 shoulder lugs a side and a tall sidewall.
        "tread": [(0.0, TOP, ""), (.038, TOP + .0004, "lip"), (.0405, FLOOR, "floor"),
                  (.0745, FLOOR, "")],
        "side": [(.0835, .2640), (.0889, .2478, "ring"), (.0889, .2412, "ring"),
                 (.0866, .2365), (.0848, .2190), (.0760, .1990)],
        "crest": .2005,
        "pitches": 24,
        "blocks": [(.0440, .0790, .58, .12, 0.0, .5, 1)],
    },
    {   # Chicane Alloys: four staggered rows of blocks, skewed into zig-zag grooves.
        "tread": [(0.0, FLOOR, ""), (.040, FLOOR, ""), (.0745, FLOOR, "")],
        "side": [(.0835, .2640), (.0889, .2478, "ring"), (.0889, .2412, "ring"),
                 (.0866, .2365), (.0852, .2275), (.0775, .2125)],
        "crest": .2140,
        "pitches": 24,
        "blocks": [(.0055, .0375, .64, .10, 0.0, .5, 1),
                   (.0435, .0790, .64, -.10, .5, .5, 1)],
    },
    {   # Forged Turbines: 28 directional chevrons over a centre channel, low sidewall.
        "tread": [(0.0, FLOOR, ""), (.040, FLOOR, ""), (.0745, FLOOR, "")],
        "side": [(.0830, .2660), (.0886, .2478, "ring"), (.0886, .2412, "ring"),
                 (.0858, .2380), (.0785, .2265)],
        "crest": .2280,
        "pitches": 28,
        "blocks": [(.0045, .0790, .52, .85, 0.0, 0.0, 2)],
    },
)


BARREL_Y = .040     # hub disc height in tread units, well behind the spokes


def side_rows(spec):
    return [(row[0], row[1], row[2] if len(row) > 2 else "") for row in spec["side"]]


def barrel_rows(spec):
    """Rows from the bead tuck in behind the rim lip, down a dark barrel to the hub disc.

    The tuck stays outside the lip's inner wall until it is below the lip on both axles,
    so chrome and rubber never cross.
    """
    tuck_y, tuck_r = spec["side"][-1][:2]
    barrel_r = spec["crest"] - .0125
    return [(tuck_y - .016, tuck_r - .0030, ""), (BARREL_Y, barrel_r, "")]


def half_profile(spec):
    """(y, radius, flag, part) rows from the crown to the hub disc."""
    rows = [(y, envelope(y) - inset, flag, "tread") for y, inset, flag in spec["tread"]]
    rows += [(y, rho, flag, "side") for y, rho, flag in side_rows(spec)]
    return rows + [(y, rho, flag, "barrel") for y, rho, flag in barrel_rows(spec)]


def full_profile(spec):
    half = half_profile(spec)
    inner = [(-y, rho, flag, part) for y, rho, flag, part in reversed(half[1:])]
    return inner + half


def tread_point(y, rho, theta):
    return Vector((rho * cos(theta), y, -rho * sin(theta)))


def carcass(kart, name, profile, first, last, mat, poles=(False, False)):
    """Lathe profile rows first..last into one part, closing either end with a hub disc."""
    count = last - first + 1
    verts, faces, sharp = [], [], []
    for c in range(COLUMNS):
        theta = TAU * c / COLUMNS
        for y, rho, _, _ in profile[first:last + 1]:
            verts.append(tread_point(y, rho, theta))

    def vid(c, r):
        return (c % COLUMNS) * count + r

    # Walk the profile from the inner hub disc to the outer one with columns turning the
    # same way as kit.lathe, so faces point outward (into the wheel well on the barrel).
    for c in range(COLUMNS):
        for r in range(count - 1):
            faces.append((vid(c, r), vid(c + 1, r), vid(c + 1, r + 1), vid(c, r + 1)))
    if poles[0]:
        pole = len(verts)
        verts.append(Vector((0.0, profile[first][0], 0.0)))
        for c in range(COLUMNS):
            faces.append((pole, vid(c + 1, 0), vid(c, 0)))
    if poles[1]:
        pole = len(verts)
        verts.append(Vector((0.0, profile[last][0], 0.0)))
        for c in range(COLUMNS):
            faces.append((vid(c, count - 1), vid(c + 1, count - 1), pole))
    for r in range(count):
        if profile[first + r][2]:
            for c in range(COLUMNS):
                sharp.append((vid(c, r), vid(c + 1, r)))
    return kart.add(name, verts, faces, mat, sharp=sharp)


def oriented(face, verts, outward):
    """face wound so that its Newell normal points along outward."""
    normal = Vector((0.0, 0.0, 0.0))
    for i, a in enumerate(face):
        va, vb = verts[a], verts[face[(i + 1) % len(face)]]
        normal += Vector(((va.y - vb.y) * (va.z + vb.z), (va.z - vb.z) * (va.x + vb.x),
                          (va.x - vb.x) * (va.y + vb.y)))
    return tuple(face) if normal.dot(outward) >= 0.0 else tuple(reversed(face))


def block(verts, faces, sharp, flat, ys, side, centre, half_width, skew):
    """One tread block on the side (+1 or -1) of the crown, at axial stations ys.

    Its face follows the torus, its centre turns by skew radians from the inner to the
    outer end, and its root sinks EMBED below the groove floor so it never floats.
    """
    base, count = len(verts), len(ys)
    span = ys[-1] - ys[0]

    def turn(y):
        return centre + skew * (y - ys[0]) / span

    for i, y in enumerate(ys):
        top, root = envelope(y) - TOP, envelope(y) - FLOOR - EMBED
        root_y = y - DRAFT if i == 0 else y + DRAFT if i == count - 1 else y
        spread = half_width + DRAFT / root
        verts += [tread_point(side * y, top, turn(y) - half_width),
                  tread_point(side * y, top, turn(y) + half_width),
                  tread_point(side * root_y, root, turn(y) - spread),
                  tread_point(side * root_y, root, turn(y) + spread)]

    def v(i, k):
        return base + 4 * i + k

    for i in range(count - 1):
        theta = turn((ys[i] + ys[i + 1]) * .5)
        radial = Vector((cos(theta), 0.0, -sin(theta)))
        ahead = Vector((sin(theta), 0.0, cos(theta)))     # toward lower theta
        faces.append(oriented((v(i, 0), v(i, 1), v(i + 1, 1), v(i + 1, 0)), verts, radial))
        flat.append(len(faces))
        faces.append(oriented((v(i, 2), v(i, 0), v(i + 1, 0), v(i + 1, 2)), verts, ahead))
        flat.append(len(faces))
        faces.append(oriented((v(i, 1), v(i, 3), v(i + 1, 3), v(i + 1, 1)), verts, -ahead))
        sharp += [(v(i, 0), v(i + 1, 0)), (v(i, 1), v(i + 1, 1))]
    crown = Vector((0.0, -side, 0.0))
    for i, outward in ((0, crown), (count - 1, -crown)):
        flat.append(len(faces))
        faces.append(oriented((v(i, 0), v(i, 1), v(i, 3), v(i, 2)), verts, outward))
        sharp.append((v(i, 0), v(i, 1)))


def stations(y0, y1, segments):
    return [y0 + (y1 - y0) * u for u in ((0.0, 1.0) if segments == 1 else (0.0, .62, 1.0))]


def build_tire(kart, index, tread, sidewall):
    spec = TIRES[index]
    name = TIRE_NAMES[index]
    profile = full_profile(spec)
    last = len(profile) - 1
    parts = [row[3] for row in profile]
    # Five lathed runs: barrel, sidewall, the tread band with both shoulder ledges,
    # sidewall and barrel. Each pair of runs shares its boundary row.
    side_in, side_out = parts.index("side"), parts.index("tread") - 1
    runs = (("BarrelIn", 0, side_in, tread, (True, False)),
            ("SidewallIn", side_in, side_out, sidewall, (False, False)),
            ("Crown", side_out, last - side_out, tread, (False, False)),
            ("SidewallOut", last - side_out, last - side_in, sidewall, (False, False)),
            ("BarrelOut", last - side_in, last, tread, (False, True)))
    for label, first, final, mat, poles in runs:
        carcass(kart, name + label, profile, first, final, mat, poles)
    worst = min(margin(y, rho) for y, rho, _, _ in profile)

    verts, faces, sharp, flat = [], [], [], []
    pitch = TAU / spec["pitches"]
    blocks = 0
    for y0, y1, width, skew, offset, shift, segments in spec["blocks"]:
        ys = stations(y0, y1, segments)
        for side in (1.0, -1.0):
            phase = offset + (shift if side < 0.0 else 0.0)
            for p in range(spec["pitches"]):
                block(verts, faces, sharp, flat, ys, side, pitch * (p + phase),
                      width * pitch * .5, skew * pitch)
                blocks += 1
    worst = min([worst] + [margin(v.y, sqrt(v.x * v.x + v.z * v.z)) for v in verts])
    assert worst >= 0.0, f"{name} leaves the tire envelope by {-worst:.4f} m"
    kart.add(name + "Blocks", verts, faces, tread, sharp=sharp, flat_faces=flat)
    print(f"{name}: envelope margin {worst * 1000:.2f} mm, {len(profile)} profile rows, "
          f"{blocks} blocks")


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
    side = [(rho, y) for y, rho, _ in side_rows(spec)]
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
    tread = kit.material("Tread", "#1c1d22", 0.0, .90)
    sidewall = kit.material("Sidewall", "#3a3c44", 0.0, .65)
    for mat in (tread, sidewall):
        mat.use_backface_culling = True     # the tires are closed, so skip their far side
    chrome = kit.material("Chrome", "#c9cdd5", .80, .25)     # the bodies' steel-grey chrome
    accent = kit.material("KartAccent", "#f2d27a", .24, .26)
    groups = []
    for index in range(3):
        tire = kit.Kart(TIRE_NAMES[index])
        build_tire(tire, index, tread, sidewall)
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
