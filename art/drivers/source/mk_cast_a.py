"""Author Artist A's original cast GLBs for Campus Circuit (Blender 5.2+).

blender --background --factory-startup --python art/drivers/source/mk_cast_a.py -- [slug ...] [--parts] [--bounds]

Six original characters, built at kart-racer quality from the shared driver kit:
smooth subdivided shapes, saturated colour blocking, big glossy eyes with highlights
and chunky silhouettes scaled by weight class.

  nova     driver 7, middleweight    astronaut cadet
  major    driver 9, middleweight    marching-band drum major (tall, lean)
  tank     driver 10, heavyweight    football lineman (wide)
  stretch  driver 15, heavyweight    basketball centre (very tall)
  poppy    driver 3, lightweight     toddler cheer kid
  tinker   driver 16, lightweight    toddler builder

Every GLB keeps the DriverRig contract (Body, Head, Head/Eyes, WheelArm,
CarryArm/CarrySocket) described in author_drivers.py; the campus cast's head, face,
body and limb helpers are imported from there unchanged. Output:
art/drivers/cast/<slug>.glb (import each with art/drivers/driver_import.gd).
"""
import sys
from math import pi, sin, cos
from pathlib import Path

SOURCE = Path(__file__).resolve().parent
if str(SOURCE) not in sys.path:
    sys.path.insert(0, str(SOURCE))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import driver_kit as kit  # noqa: E402
from driver_kit import Character  # noqa: E402
from driver_parts import (  # noqa: E402
    SkullMap, PlaneFrame, above_rim, drop_faces, ellipse_outline, seat_blob, shade, shell)
from author_drivers import (  # noqa: E402
    HEAD_C, SMILE, arc_points, badge, band, body, closed_tube, face, finish_head, freckles, head_base, limbs,
    lobes, rim_piping, rounded_polygon, row_at, BUILDS, wrap_angle)

OUT = SOURCE.parent / "cast"


# ---------------------------------------------------------------------------
# Shared parts for this cast


def star_outline(R, r=None, points=5, spin=0.0, per_edge=3, center=(0.0, 0.0)):
    """Closed outline of a star with `points` tips (outer radius R, inner r).

    A star is star-shaped about its centre, so pillow() and badge() fill it directly.
    per_edge splits each edge so the raised fill follows the surface it lies on.
    """
    r = R * .45 if r is None else r
    corners = []
    for k in range(points * 2):
        a = pi / 2 + spin + pi * k / points
        rr = R if k % 2 == 0 else r
        corners.append((center[0] + rr * cos(a), center[1] + rr * sin(a)))
    C = np.array(corners)
    out = []
    for i in range(len(C)):
        for t in np.linspace(0, 1, per_edge, endpoint=False):
            out.append(C[i] * (1 - t) + C[(i + 1) % len(C)] * t)
    return np.array(out)


def surface_plate(surface_map, az, span, lift, thickness, rows=4):
    """Closed curved plate lying on a SkullMap (visors, brims laid flat, panels).

    az: increasing azimuths along the plate; span(a) -> (el_low, el_high) at each one.
    The inner face sits `lift` off the surface and the plate is `thickness` deep. A cage
    for one Catmull-Clark level, which rounds its edges.
    """
    M, N = len(az), rows
    A, E = [], []
    for a in az:
        lo, hi = span(a)
        for t in np.linspace(0, 1, N):
            A.append(a)
            E.append(lo + (hi - lo) * t)
    inner, normals = surface_map.points(np.array(A), np.array(E), lift)
    outer = inner + normals * thickness
    V = np.vstack((outer, inner))
    off = M * N

    def idx(i, j):
        return i * N + j

    F = []
    for i in range(M - 1):
        for j in range(N - 1):
            q = (idx(i, j), idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1))
            F.append(q)
            F.append(tuple(v + off for v in reversed(q)))
    loop = ([idx(i, 0) for i in range(M)] + [idx(M - 1, j) for j in range(1, N)]
            + [idx(i, N - 1) for i in range(M - 2, -1, -1)] + [idx(0, j) for j in range(N - 2, 0, -1)])
    for k in range(len(loop)):
        p, q = loop[k], loop[(k + 1) % len(loop)]
        F.append((q, p, p + off, q + off))
    return kit.Geo(V, F).outward()


def ring_points(y, rx, rz, cz=0.0, rise=0.0, samples=14):
    """Closed loop round the neck at height y; rise lifts the back."""
    az = 2 * pi * np.arange(samples) / samples
    back = (1 - np.cos(az)) / 2
    return np.column_stack((np.sin(az) * rx, y + rise * back, np.cos(az) * rz + cz))


def neck_ring(ch, build, color, *, drop=.028, thick=(.018, .024), finish="metal", rise=.012, name="neck_ring",
              samples=14):
    """Closed ring round the neck opening (a suit's helmet ring, a turtleneck roll).

    Like author_drivers.collar(), it stays half its thickness outside the tapered neck
    so the neck rises out of it.
    """
    b = BUILDS[build]
    y = b["neck"] - drop
    rx, rz, cz = row_at(b["rows"], y)
    outside = .053 * b["head"][0] + .5 * thick[1]
    loop = ring_points(y, max(rx + .014, outside), max(rz + .012, outside), cz, rise, samples)
    return ch.add("Body", closed_tube(loop, thick, K=8), color, finish, 1, name)


def part_geo(ch, name, pivot=None):
    """Final geometry of the first part called `name` (on `pivot`)."""
    for p in ch.parts:
        if p.name == name and (pivot is None or p.pivot == pivot):
            return p.geo
    raise KeyError(name)


# ---------------------------------------------------------------------------
# Nova (cast/nova.glb), driver 7, middleweight: an astronaut cadet. A glossy white
# open-face space helmet with cheek guards and a padded silver-blue face seal, an
# old-gold stripe over the crown meeting a gold locking ring round the back of its base,
# a gold visor flipped up onto it between two charcoal comm pods, a dark curly fringe
# and freckles; a white flight suit with old-gold sleeve stripes, a silver neck ring,
# a chest control box, a star-and-orbit mission patch, and a life-support pack with a
# gold star for the chase camera.

NOVA_SKIN = "#d99a6c"
NOVA_SKIN_LIGHT = "#e9b48a"
NOVA_BLUSH = "#ea7a64"
NOVA_FRECKLE = "#a65a34"
NOVA_HAIR = "#33201a"
NOVA_HAIR_LIGHT = "#6e4630"
NOVA_BROW = "#2a160e"
NOVA_WHITE = "#f6f8fc"
NOVA_WHITE_LOW = "#cfd7e4"
NOVA_GOLD = "#e3ac3c"
NOVA_GOLD_LOW = "#b8842a"
NOVA_VISOR = "#ffd166"
NOVA_VISOR_LOW = "#c98a2c"
NOVA_TRIM = "#2b2f3a"
NOVA_RING = "#b9c6da"
NOVA_NAVY = "#1f2f6b"
NOVA_RED = "#ff4a3d"
NOVA_CYAN = "#38d3ff"

NOVA_EYE = dict(rx=.033, ry=.054, tilt=.05, power=2.1, lid=(0.0, .009), lashes=((.45, .0055, .2),),
                iris=(.0228, .046, -.002, .006), iris_colors=("#3b1b0b", "#b8742e"),
                pupil=(.0115, .0215, 0.0, .001), samples=24)


def nova_helmet_rim(a):
    """Round face opening framed by cheek guards: an arch over the fringe whose corners
    round off past the brows and come down past the blush to the jaw, so the white shell
    shows beside the cheeks from the front (a space helmet, not a racing helmet's straight
    brow and straps)."""
    w = wrap_angle(a)
    return .62 - 1.34 * kit.smoothstep(0.0, 1.12, w) ** 2.2 + .1 * kit.smoothstep(1.7, pi, w)


def nova_visor_span(a):
    """Flipped-up visor: wide over the brow and crown, narrowing to an arm at each comm
    pod, its lower edge always clear of the padded face edge."""
    w = min(abs(a), 1.5)
    lo = .72 - .66 * kit.smoothstep(.45, 1.5, w)
    hi = 1.14 - .98 * kit.smoothstep(.3, 1.5, w)
    return max(lo, nova_helmet_rim(a) + .12), hi


def nova():
    ch = Character("nova", "Nova")
    C = HEAD_C
    skull = head_base(ch, NOVA_SKIN, NOVA_BLUSH, "middle", light=NOVA_SKIN_LIGHT)
    face(ch, skull, eye=NOVA_EYE, el=0.0, skin=NOVA_SKIN, brow_color=NOVA_BROW,
         brow=((-.03, .058), (-.008, .068), (.016, .071), (.04, .064)), smile=SMILE)
    freckles(ch, skull, [(.3, -.33), (.38, -.3), (.46, -.34), (.34, -.4), (.42, -.41), (.5, -.28)], NOVA_FRECKLE,
             radius=.0068)

    # Chunky curls of a dark fringe peeking from under the helmet's padded edge.
    hair = shade(NOVA_HAIR, spots=[((0.0, .64, .2), .09, NOVA_HAIR_LIGHT, .5)])
    lobes(ch, skull, [(0.0, .56, (.05, .038, .027), 0.0, .45), (.29, .53, (.045, .036, .025), .4, .45)],
          hair, finish="satin", name="curl")

    # Helmet: a big round glossy white dome with cheek guards and a padded silver-blue
    # seal round the face opening.
    rim = nova_helmet_rim

    def helmet_offset(a, s):
        return -.006 if s < 0 else .028 + .024 * kit.smoothstep(0, .5, s)

    white = shade(NOVA_WHITE, vertical=(.38, .7, NOVA_WHITE_LOW, NOVA_WHITE))
    helmet_geo = ch.add("Head", shell(skull, rim, helmet_offset,
                                      samples=(-.05, 0.0, .06, .16, .3, .45, .6, .74, .87), K=40),
                        white, "gloss", 1, "helmet")
    drop_faces(ch, "skull", above_rim(C, rim, .08))
    helmet = SkullMap(helmet_geo, C)
    ch.add("Head", rim_piping(skull, rim, .016, (.019, .016), samples=72), NOVA_RING, "satin", 0, "helmet_edge")

    # One wide old-gold stripe from under the visor over the crown and down the back.
    t = np.linspace(1.05, pi + .55, 14)
    P, _ = arc_points(helmet, [np.array((0.0, sin(v), cos(v))) for v in t])
    band(ch, "Head", kit.Surface(helmet_geo), P, .026, .003, NOVA_GOLD, finish="gloss", samples=14, K=8,
         name="helmet_stripe")
    # Gold locking ring round the back of the helmet's base, just above the seal: with the
    # stripe it puts a gold T on the white dome for the chase camera.
    az = np.linspace(1.42, 2 * pi - 1.42, 17)
    P, N = helmet.points(az, [rim(a) + .1 for a in az], .004)
    ch.add("Head", kit.tube(P, np.tile((.011, .02), (len(P), 1)), K=8, normals=N), NOVA_GOLD, "metal", 1,
           "helmet_ring")

    # Gold visor flipped up over the brow and crown, its arms pivoting in the comm pods.
    visor_color = shade(NOVA_VISOR, vertical=(.62, .8, NOVA_VISOR_LOW, NOVA_VISOR))
    ch.add("Head", surface_plate(helmet, np.linspace(-1.5, 1.5, 17), nova_visor_span, .004, .01, rows=4),
           visor_color, "metal", 1, "visor")
    for side in (1.0, -1.0):
        p, n = helmet.point(side * 1.5, .08)
        ch.add("Head", seat_blob(p, n, (.046, .046, .02), sink=.3, n=2, exps=(2.2, 2.2, 3.0)), NOVA_TRIM, "satin",
               1, "pod")
        ch.add("Head", seat_blob(p + n * .022, n, (.03, .03, .01), sink=.3, n=2), NOVA_GOLD, "metal", 1, "pod_cap")

    # Flight suit: white with old-gold sleeve stripes and a gold yoke across the chest.
    suit_shade = shade(NOVA_WHITE, vertical=(.02, .34, NOVA_WHITE_LOW, NOVA_WHITE))
    suit = body(ch, "middle", [suit_shade])
    band(ch, "Body", suit, [(-.13, .378, .06), (-.07, .37, .12), (0.0, .366, .14), (.07, .37, .12),
                            (.13, .378, .06)], .011, .004, NOVA_GOLD, finish="satin", samples=14, name="yoke")
    neck_ring(ch, "middle", NOVA_RING)

    # Mission patch (a gold star on a navy disc in a white orbit) and a navy name tape.
    frame = PlaneFrame(suit, np.array((.085, .29, .25)), np.array((.4, .15, 1.0)))
    badge(ch, frame, [(ellipse_outline(.036, .036, 28), NOVA_GOLD, .003, "satin"),
                      (ellipse_outline(.0298, .0298, 28), NOVA_NAVY, .0042, "satin"),
                      (ellipse_outline(.0256, .0105, 24, tilt=.35), NOVA_WHITE, .0052, "satin"),
                      (ellipse_outline(.02, .0065, 24, tilt=.35), NOVA_NAVY, .0062, "satin"),
                      (star_outline(.0158, .007), NOVA_GOLD, .0074, "satin")], name="mission")
    frame = PlaneFrame(suit, np.array((-.085, .29, .25)), np.array((-.4, .15, 1.0)))
    badge(ch, frame, [(rounded_polygon([(-.032, -.012), (.032, -.012), (.032, .012), (-.032, .012)], .005),
                       NOVA_NAVY, .003, "satin"),
                      (rounded_polygon([(-.025, -.0026), (.025, -.0026), (.025, .0026), (-.025, .0026)], .002),
                       NOVA_GOLD, .0044, "satin")], name="name_tape")

    # Chest control box with three bright buttons.
    p, n = suit.seat(np.array((0.0, .2, .2)), np.array((0.0, .25, 1.0)))
    box_geo = ch.add("Body", seat_blob(p, n, (.058, .036, .024), sink=.35, n=2, exps=(3.4, 3.4, 2.6)), NOVA_TRIM,
                     "satin", 1, "chest_box")
    box = kit.Surface(box_geo)
    for x, color in ((-.029, NOVA_RED), (0.0, NOVA_GOLD), (.029, NOVA_CYAN)):
        q, m = box.seat(p + np.array((x, .002, 0.0)), n)
        ch.add("Body", seat_blob(q, m, (.0098, .0098, .0065), sink=.4, n=1), color, "gloss", 1, "button")

    # Silver-blue life-support pack high on the back (it reads against the white suit from
    # the chase camera), with a charcoal panel and a big gold star.
    p, n = suit.seat(np.array((0.0, .33, -.2)), np.array((0.0, .1, -1.0)))
    pack_color = shade(NOVA_RING, vertical=(.24, .42, "#8e9bb2", NOVA_RING))
    pack_geo = ch.add("Body", seat_blob(p, n, (.125, .098, .048), sink=.25, n=2, exps=(3.0, 3.0, 2.4)), pack_color,
                      "satin", 1, "pack")
    frame = PlaneFrame(kit.Surface(pack_geo), p, n)
    badge(ch, frame, [(rounded_polygon([(-.082, -.064), (.082, -.064), (.082, .064), (-.082, .064)], .022), NOVA_TRIM,
                       .003, "satin"),
                      (star_outline(.046, .02, center=(0.0, .005)), NOVA_GOLD, .0046, "satin")], name="pack_panel")

    limbs(ch, "middle", sleeve=suit_shade, glove=NOVA_WHITE, pants=suit_shade, shoe=NOVA_TRIM, sole=NOVA_WHITE,
          cuff_color=NOVA_GOLD, stripe=(NOVA_GOLD, .013))
    finish_head(ch, "middle", NOVA_SKIN)
    # The suit's white comfort liner rises out of the neck ring into the helmet, so the
    # helmet reads as sealed to the suit instead of perched on a bare neck.
    for p in ch.parts:
        if p.pivot == "Body" and p.name == "neck":
            p.colors = [shade(NOVA_WHITE, vertical=(.44, .56, NOVA_WHITE_LOW, NOVA_WHITE))]
            p.finishes = ["satin"]
    return ch


# ---------------------------------------------------------------------------

# slug: builder. Builders are added as each character lands.
DRIVERS = {
    "nova": nova,
}


def print_bounds(ch):
    seen = []
    for p in ch.parts:
        if (p.pivot, p.name) not in seen:
            seen.append((p.pivot, p.name))
    for pivot, name in seen:
        lo, hi = ch.bounds(name, pivot)
        print(f"  {pivot + '/' + name:22s} x {lo[0]:+.3f}..{hi[0]:+.3f}  y {lo[1]:+.3f}..{hi[1]:+.3f}"
              f"  z {lo[2]:+.3f}..{hi[2]:+.3f}")


def build_and_export(slug, materials, parts=False, bounds=False):
    ch = DRIVERS[slug]()
    collection = bpy.data.collections.new(slug)
    bpy.context.scene.collection.children.link(collection)
    ao = kit.bake_occlusion(ch)
    root = ch.build(collection, materials, ao)
    OUT.mkdir(parents=True, exist_ok=True)
    kit.export_glb(collection, root, OUT / f"{slug}.glb")
    groups, finishes = ch.report()
    total = sum(groups.values())
    detail = ", ".join(f"{k} {v}" for k, v in groups.items())
    print(f"[cast_a] {slug:10s} {total:6d} tris  ({detail})  finishes: {', '.join(finishes)}")
    if parts:
        named = {}
        for p in ch.parts:
            key = f"{p.pivot}/{p.name}"
            named[key] = named.get(key, 0) + p.geo.triangles()
        print("  " + ", ".join(f"{k} {v}" for k, v in sorted(named.items(), key=lambda kv: -kv[1])))
    if bounds:
        print_bounds(ch)
    for obj in collection.objects:
        obj.name = f"{slug}_{obj.name}"
    return total


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parts = "--parts" in argv
    bounds = "--bounds" in argv
    slugs = [a for a in argv if not a.startswith("--")] or list(DRIVERS)
    kit.reset_scene()
    materials = kit.shared_materials()
    for slug in slugs:
        build_and_export(slug, materials, parts, bounds)


if __name__ == "__main__":
    main()
