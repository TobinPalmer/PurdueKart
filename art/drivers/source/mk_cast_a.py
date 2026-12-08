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
from math import pi, sin, cos, tan
from pathlib import Path

SOURCE = Path(__file__).resolve().parent
if str(SOURCE) not in sys.path:
    sys.path.insert(0, str(SOURCE))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import driver_kit as kit  # noqa: E402
from driver_kit import Character, UP  # noqa: E402
from driver_parts import (  # noqa: E402
    SkullMap, PlaneFrame, above_rim, add_eyes, drop_faces, ellipse_outline, seat_blob, shade, shell, skull_blob)
from author_drivers import (  # noqa: E402
    GRIN, HEAD_C, SKULL_BUMPS, SMILE, SMIRK, arc_points, arm_pivot, badge, band, body, brows, closed_tube, face,
    finish_head, freckles, front_azimuths, gloved_arms, head_base, jaw, limbs, lobes, mirrored_add, rim_piping,
    rounded_polygon, row_at, seated_legs, smile_mouth, tip_dips, BUILDS, wrap_angle)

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


class Sheet:
    """Parametric sheet f(u, v) -> point answering surface_plate()'s points() query.

    Normals come from finite differences, turned toward `up`, so a plate built on it grows
    upward from the sheet (a peak laid out from a crown's base).
    """

    def __init__(self, f, up):
        self.f = f
        self.up = np.asarray(up, float)

    def points(self, U, V, lift=0.0):
        U = np.atleast_1d(np.asarray(U, float))
        V = np.broadcast_to(np.asarray(V, float), U.shape)
        e = 1e-4
        P = np.array([self.f(u, v) for u, v in zip(U, V)])
        du = np.array([self.f(u + e, v) - self.f(u - e, v) for u, v in zip(U, V)])
        dv = np.array([self.f(u, v + e) - self.f(u, v - e) for u, v in zip(U, V)])
        N = kit.norm(np.cross(du, dv))
        N = np.where((N @ self.up)[:, None] < 0, -N, N)
        lift = np.broadcast_to(np.asarray(lift, float), U.shape)
        return P + N * lift[:, None], N


def fluted(points, radii, K=16, flutes=8, depth=.09, twist=.5):
    """Closed tube along a path whose section ripples into `flutes` grooves that twist
    along it (feather plumes, fringes); radii per ring, the tip closes to a point."""
    radii = np.asarray(radii, float)
    P = kit.catmull(np.asarray(points, float), len(radii))
    T, N, B = kit.frames(P)
    rings = [kit.ring(P[i], N[i], B[i], r, r, K, radial=lambda t, i=i: 1 + depth * np.cos(flutes * t + twist * i))
             for i, r in enumerate(radii)]
    return kit.loft(rings, True, True, start_pole=P[0] - T[0] * radii[0] * .5,
                    end_pole=P[-1] + T[-1] * max(radii[-1] * 2, .004))


# ---------------------------------------------------------------------------
# Builds for this cast, derived from the shared ones and registered in BUILDS (in memory,
# for this run) so body(), limbs(), collar(), neck_ring() and finish_head() read them
# like the campus builds.


def derive_build(base, *, y=1.0, rx=1.0, rz=1.0, **changes):
    """A build from a shared one: torso rows stretched by y about the seat and widened by
    rx, rz (the neck follows the top row); any other key is replaced."""
    b = dict(BUILDS[base])
    b["rows"] = [(r[0] * y if r[0] > 0 else r[0], r[1] * rx, r[2] * rz, r[3]) for r in b["rows"]]
    b["neck"] = b["rows"][-1][0]
    b.update(changes)
    return b


# Tall and lean: a longer, narrower torso, high square shoulders and a long face.
BUILDS.setdefault("cast_tall", derive_build(
    "middle", y=1.1, rx=.88, rz=.9, shoulder=(.148, .408, -.01), elbow=(.262, .245, .19),
    arm=(.068, .064, .058, .051), head=(1.42, (0.0, .84, .03)), jaw=(.24, .05)))

# Wide and heavy: a broad barrel chest, shoulders set out wide for pads, thick arms and
# the head set low between the pads.
BUILDS.setdefault("cast_wide", derive_build(
    "heavy", rx=1.12, rz=1.06, shoulder=(.232, .405, -.012), elbow=(.335, .24, .175),
    arm=(.1, .094, .082, .07), hand=(.104, .098, .112), jaw=(.12, .12), head=(1.45, (0.0, .758, .028))))

# Very tall: a long torso, high narrow shoulders, long arms and big hands, long legs with
# the knees up, and the head carried high.
BUILDS.setdefault("cast_giant", derive_build(
    "heavy", y=1.2, rx=.9, rz=.92, shoulder=(.188, .478, -.012), elbow=(.318, .29, .165),
    arm=(.076, .07, .062, .055), hand=(.102, .096, .11), head=(1.42, (0.0, .875, .025)), jaw=(.22, .06),
    legs=dict(hip=.09, knee=(.11, .165, .24), foot=(.1, .03, .36), radii=(.07, .062, .054),
              shoe_radii=(.062, .056, .096), hip_y=.04)))

# Toddler: a short, round torso with a little tummy, low narrow shoulders, short chubby
# arms reaching up to the wheel, short legs and a big round head set low on the collar.
BUILDS.setdefault("cast_baby", derive_build(
    "light", y=.84, rx=1.05, rz=1.1, shoulder=(.126, .3, -.012), elbow=(.232, .178, .19),
    arm=(.072, .068, .062, .057), hand=(.09, .085, .099), head=(1.6, (0.0, .69, .045)), jaw=(.07, .03),
    legs=dict(hip=.072, knee=(.088, .1, .19), foot=(.082, .03, .31), radii=(.066, .058, .05),
              shoe_radii=(.056, .05, .08), hip_y=.035)))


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
# Major (cast/major.glb), driver 9, middleweight (tall, lean): a marching-band drum major.
# A tall navy shako with a gold base band and top cord, a glossy black peak, a gold
# sunburst plate with a music note and a white feather plume in a gold pompom; a long
# face with a proud grin and short black hair; a navy coat with four bars of gold
# frogging, a gold standing collar, gold fringed epaulettes, a gold braid chevron on the
# back and big white gauntlet gloves.

MAJOR_SKIN = "#7f4c30"
MAJOR_SKIN_LIGHT = "#9a6343"
MAJOR_BLUSH = "#b2513f"
MAJOR_HAIR = "#1c1411"
MAJOR_HAIR_LIGHT = "#43322a"
MAJOR_BROW = "#140c09"
MAJOR_NAVY = "#22337a"
MAJOR_NAVY_LOW = "#151f53"
MAJOR_GOLD = "#f0b93d"
MAJOR_GOLD_LOW = "#c58c26"
MAJOR_WHITE = "#f7f8fb"
MAJOR_WHITE_LOW = "#d3dae6"
MAJOR_BLACK = "#15171e"

MAJOR_EYE = dict(rx=.031, ry=.054, tilt=.04, power=2.1, lid=(0.0, .0105), lashes=((.5, .0045, .2),),
                 iris=(.0215, .045, -.002, .005), iris_colors=("#22110a", "#7a4a26"),
                 pupil=(.011, .021, 0.0, .001), samples=24)

# Shako crown profile (radius, height) about local +Y: a lip tucked into the head, the
# gold base band, a slight flare to the top and a rounded top edge.
MAJOR_SHAKO = ((.17, -.018), (.186, -.008), (.19, .004), (.191, .034), (.193, .07), (.196, .108),
               (.199, .14), (.2, .151), (.195, .159), (.171, .1625), (.09, .1655))
MAJOR_SHAKO_BAND = 3  # crown bands from the bottom in gold
MAJOR_SHAKO_SZ = 1.04
MAJOR_SHAKO_TILT = -.05
MAJOR_SHAKO_BASE = (0.0, .642, .046)

# Hair columns packed round the sideburns and over the ears, the only stretch of the
# hairline seen against skin.
_MAJOR_SIDE = np.array((.3, .6, .85, 1.0, 1.08, 1.14, 1.2, 1.26, 1.32, 1.4, 1.48, 1.58, 1.7, 1.9, 2.2, 2.5,
                        2.8))
MAJOR_HAIR_AZ = np.concatenate((-_MAJOR_SIDE[::-1], [0.0], _MAJOR_SIDE, [pi]))


def major_hair_rim(a):
    """Short, neat hair under the shako: hidden under the peak at the front, a sideburn
    down in front of each ear, the hairline clear above the ear, then down round the back
    to a tidy nape."""
    w = wrap_angle(a)
    base = .5 - .38 * kit.smoothstep(.4, 1.1, w) - .42 * kit.smoothstep(1.6, pi, w)
    sideburn = -.24 * np.exp(-((w - 1.2) / .07) ** 2)
    over_ear = .1 * np.exp(-((w - 1.47) / .12) ** 2)
    return float(base + sideburn + over_ear)


def shako(navy, gold, K=32):
    """Drum major's shako: a tall crown flaring a little to the top, a gold base band and
    top cord, and a glossy peak at the front only (no all-round brim, so it never reads as
    a top hat). Built around local +Y, tipped back by MAJOR_SHAKO_TILT and moved to
    MAJOR_SHAKO_BASE. Returns (parts, at, up): parts [(geo, colours, finish, levels,
    name)], at(p) maps a local point into head space and up is the crown's axis.
    """
    M = kit.Rx(MAJOR_SHAKO_TILT)
    base = np.asarray(MAJOR_SHAKO_BASE, float)
    up = M @ UP
    sz = MAJOR_SHAKO_SZ

    def at(p):
        return M @ np.asarray(p, float) + base

    def place(geo):
        return geo.turned(M).moved(base)

    prof = MAJOR_SHAKO
    hs, rs = [p[1] for p in prof], [p[0] for p in prof]
    tags = [1 if i < MAJOR_SHAKO_BAND else 0 for i in range(len(prof) - 1)]
    crown = place(kit.lathe(prof, K, sz=sz, tags=tags))
    color = shade(navy, vertical=(base[1], base[1] + .16, MAJOR_NAVY_LOW, navy))
    parts = [(crown, [color, gold], ["satin", "metal"], 1, "shako")]

    # Gold cord round the top, sunk a little into the crown wall.
    h = .147
    r = float(np.interp(h, hs, rs)) + .002
    t = 2 * pi * np.arange(40) / 40
    loop = np.column_stack((r * np.cos(t), np.full(len(t), h), r * sz * np.sin(t)))
    radial = kit.norm(np.column_stack((np.cos(t), np.zeros(len(t)), sz * np.sin(t))))
    parts.append((place(closed_tube(loop, (.0062, .0068), K=8, normals=radial)), gold, "metal", 0, "shako_cord"))

    # Peak: out from the base of the crown at the front, drooping toward its rounded edge.
    r0 = float(np.interp(.004, hs, rs))
    droop = tan(.36)

    def peak_at(a, s):
        rr = r0 + s
        return at((rr * sin(a), .002 - max(s, 0.0) * droop, rr * cos(a) * sz))

    def span(a):
        return -.014, max(.006, .062 * np.sqrt(max(0.0, 1 - (a / 1.22) ** 2)))

    peak = surface_plate(Sheet(peak_at, up), np.linspace(-1.22, 1.22, 15), span, 0.0, .009, rows=4)
    parts.append((peak, MAJOR_BLACK, "gloss", 1, "shako_peak"))
    return parts, at, up


def major():
    ch = Character("major", "Major")
    build = "cast_tall"
    C = HEAD_C
    skull = head_base(ch, MAJOR_SKIN, MAJOR_BLUSH, build, light=MAJOR_SKIN_LIGHT, radii=(.198, .22, .2))
    face(ch, skull, eye=MAJOR_EYE, el=0.0, skin=MAJOR_SKIN, brow_color=MAJOR_BROW,
         brow=((-.03, .059), (-.008, .07), (.017, .074), (.042, .066)), brow_widths=(.012, .017, .015, .008),
         nose=(.028, .024, .017), nose_el=-.17, smile=GRIN, mouth_el=-.41, smile_scale=(1.06, 1.0))
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.06, (.034, .05, .022), sink=.45, lift=.004), MAJOR_SKIN,
                 "skin", 1, "ear")

    # Short black hair, mostly under the shako.
    rim = major_hair_rim
    hair = shade(MAJOR_HAIR, spots=[((0.0, .55, -.2), .1, MAJOR_HAIR_LIGHT, .4)])
    ch.add("Head", shell(skull, rim, lambda a, s: -.005 if s < 0 else .008 + .004 * kit.smoothstep(0, .3, s),
                         samples=(-.04, 0.0, .14, .3, .46, .62, .8), az=MAJOR_HAIR_AZ), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, rim, .12))

    # Shako; the hair and skull hidden in the crown go, then the crown's base cap.
    parts, at, up = shako(MAJOR_NAVY, MAJOR_GOLD)
    for geo, colors, finish, levels, name in parts:
        smooth = ch.add("Head", geo, colors, finish, levels, name)
        if name == "shako":
            crown = kit.Surface(smooth)
    ch.cull(("hair", "skull"), crown, margin=.002)
    base = np.asarray(MAJOR_SHAKO_BASE, float)
    drop_faces(ch, "shako", lambda V: (V - base) @ up < -.012)

    # Front plate: a gold sunburst round a navy disc with a gold music note.
    forward = kit.Rx(MAJOR_SHAKO_TILT) @ np.array((0.0, 0.0, 1.0))
    frame = PlaneFrame(crown, at((0.0, .085, .21)), forward, up=up)
    badge(ch, frame, [(star_outline(.05, .037, points=12, per_edge=2), MAJOR_GOLD, .003, "metal"),
                      (ellipse_outline(.03, .03, 28), MAJOR_NAVY, .0045, "satin"),
                      (ellipse_outline(.0085, .006, 18, center=(-.005, -.011), tilt=.45), MAJOR_GOLD, .0058,
                       "metal"),
                      (rounded_polygon([(.0012, -.011), (.0046, -.011), (.0046, .019), (.0012, .019)], .0012),
                       MAJOR_GOLD, .006, "metal"),
                      (ellipse_outline(.0068, .0028, 14, center=(.0085, .0125), tilt=-.8), MAJOR_GOLD, .0062,
                       "metal")], pivot="Head", name="shako_plate")

    # Tall white feather plume rising from a gold pompom at the top front, swept back a
    # little. Six straight feather grooves, four ring vertices each so they survive as
    # grooves (a two-vertex ripple smooths away); dense rings stand in for subdivision.
    plume = shade(MAJOR_WHITE, vertical=(.84, 1.0, MAJOR_WHITE_LOW, MAJOR_WHITE))
    shape = np.array((.012, .021, .029, .035, .04, .043, .045, .045, .042, .036, .027, .015, .005))
    radii = np.interp(np.linspace(0, 1, 24), np.linspace(0, 1, len(shape)), shape)
    ch.add("Head", fluted([at((0.0, .176, .07)), at((0.0, .23, .066)), at((0.0, .282, .05)),
                           at((0.0, .322, .026)), at((0.0, .348, .002))],
                          radii, K=24, flutes=6, depth=.12, twist=.05), plume, "satin", 0, "plume")
    ch.add("Head", kit.blob(at((0.0, .174, .07)), (.025, .02, .025), n=2), MAJOR_GOLD, "metal", 1, "pompom")

    # Navy coat: four bars of gold frogging with knotted ends and a button in the middle.
    coat_shade = shade(MAJOR_NAVY, vertical=(.02, .36, MAJOR_NAVY_LOW, MAJOR_NAVY))
    coat = body(ch, build, [coat_shade])
    rows = BUILDS[build]["rows"]
    for y, w in ((.355, .082), (.31, .08), (.265, .077), (.22, .072)):
        rx, rz, cz = row_at(rows, y)
        pts = [(x, y, cz + rz * np.sqrt(max(0.0, 1 - (x / rx) ** 2)) + .02) for x in np.linspace(-w, w, 5)]
        band(ch, "Body", coat, pts, .0075, .0045, MAJOR_GOLD, finish="satin", samples=14, K=8, taper=(0.0, 0.0),
             name="frogging")
        for x in (-w, w):
            p, n = coat.seat(np.array((x, y, cz + rz)), np.array((x / rx * .7, 0.0, 1.0)))
            ch.add("Body", seat_blob(p, n, (.014, .014, .008), sink=.3, n=1), MAJOR_GOLD, "satin", 1, "frog_knot")
        p, n = coat.seat(np.array((0.0, y, cz + rz)), np.array((0.0, 0.0, 1.0)))
        ch.add("Body", seat_blob(p, n, (.012, .012, .009), sink=.2, n=1), MAJOR_GOLD, "metal", 1, "button")
    # Gold braid chevron on the back for the chase camera.
    pts = []
    for x, y in ((-.105, .42), (-.052, .35), (0.0, .295), (.052, .35), (.105, .42)):
        rx, rz, cz = row_at(rows, y)
        pts.append((x, y, cz - rz * np.sqrt(max(0.0, 1 - (x / rx) ** 2)) - .02))
    band(ch, "Body", coat, pts, .01, .0045, MAJOR_GOLD, finish="satin", samples=16, K=8, name="back_braid")
    neck_ring(ch, build, MAJOR_GOLD, drop=.022, thick=(.026, .012), finish="satin", rise=.014, name="collar")

    # Gold epaulettes over the shoulders with a fringe all round, on the arm pivots.
    S = np.asarray(BUILDS[build]["shoulder"], float)
    for side in (1.0, -1.0):
        turn = kit.Rz(-.32 * side)
        center = S * (side, 1.0, 1.0) + (side * -.006, .062, 0.0)
        ch.add(arm_pivot(side), kit.blob((0.0, 0.0, 0.0), (.062, .02, .066), n=2, turn=turn,
                                         exps=(2.6, 2.0, 2.6)).moved(center), MAJOR_GOLD, "metal", 1, "epaulette")
        fringe = kit.lathe([(.05, .004), (.058, -.006), (.066, -.032), (.06, -.038)], K=24, turn=turn,
                           radial=lambda t: 1 + .1 * np.cos(12 * t)).moved(center)
        ch.add(arm_pivot(side), fringe, shade(MAJOR_GOLD, vertical=(.4, .47, MAJOR_GOLD_LOW, MAJOR_GOLD)), "satin",
               1, "fringe")

    # White gauntlets flaring toward the elbow (gloved_arms grows cuff radii by 1.1).
    gauntlet = [(.064, 0.0), (.07, .007), (.066, .018), (.054, .05), (.046, .072)]
    limbs(ch, build, sleeve=coat_shade, glove=MAJOR_WHITE, pants=MAJOR_NAVY_LOW, shoe=MAJOR_BLACK,
          cuff_color=MAJOR_WHITE, cuff_profile=gauntlet, cuff_at=.075)
    finish_head(ch, build, MAJOR_SKIN)
    return ch


# ---------------------------------------------------------------------------
# Tank (cast/tank.glb), driver 10, heavyweight (wide): a football lineman. A retro tan
# leather helmet that hoods the head: a dark padded brow roll framing the face, ear flaps
# down to the jaw with padded ear discs, three raised ribs over the crown with white
# football laces stitched along the middle one, and a leather chin strap; a broad fair
# face with blond brows, eye black and a huge grin; a black jersey over enormous shoulder
# pads with a big old-gold 77 (white edged) on the chest and the back, gold stripes over
# the pads, a gold collar and sleeve hems, bare forearms with white wrist tape and gold
# gloves.

TANK_SKIN = "#f1bf9b"
TANK_SKIN_LIGHT = "#f8d3b5"
TANK_BLUSH = "#ec8a72"
TANK_BROW = "#9a6a2c"
TANK_EYE_BLACK = "#1c1c22"
TANK_LEATHER = "#c48a4b"
TANK_LEATHER_LIGHT = "#e2ae70"
TANK_LEATHER_LOW = "#a8723c"
TANK_RIB = "#a8693a"
TANK_PAD = "#74401f"
TANK_PAD_LOW = "#4e2a14"
TANK_SEAM = "#2e170c"
TANK_LACE = "#f7f3ea"
TANK_JERSEY = "#2a2d37"
TANK_JERSEY_LOW = "#17181e"
TANK_GOLD = "#f0b93d"
TANK_WHITE = "#f4f5f8"
TANK_PANTS = "#e0b452"
TANK_PANTS_LOW = "#b48a34"
TANK_SHOE = "#1d1e24"

TANK_EYE = dict(rx=.032, ry=.05, tilt=-.04, power=2.1, lid=(0.0, .012), lashes=((.45, .0045, .2),),
                iris=(.022, .044, -.002, .005), iris_colors=("#173a6b", "#3f7cc4"),
                pupil=(.011, .021, 0.0, .001), samples=24)

# Helmet columns packed down the flaps' front edges (the temples) and round their backs.
_TANK_SIDE = np.array((.16, .32, .44, .52, .58, .64, .7, .76, .82, .88, .94, 1.0, 1.08, 1.22, 1.42, 1.62, 1.82, 1.95,
                       2.05, 2.15, 2.27, 2.45, 2.7, 2.95))
TANK_HELMET_AZ = np.concatenate((-_TANK_SIDE[::-1], [0.0], _TANK_SIDE, [pi]))


def tank_helmet_rim(a):
    """Leather helmet edge: straight across the forehead above the brows, down each
    temple in front of the ear to the jaw, then level round the ear flaps and the nape."""
    w = wrap_angle(a)
    return float(.46 - 1.06 * kit.smoothstep(.48, 1.02, w))


def rim_path(surface_map, rim, az0, az1, lift, samples=24, dense=240):
    """Points (and normals) evenly spaced along a rim line between two azimuths, so a
    roll following it keeps its spacing down steep edges."""
    az = np.linspace(az0, az1, dense)
    P, N = surface_map.points(az, np.array([rim(a) for a in az]), lift)
    s = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))))
    t = np.linspace(0.0, s[-1], samples)
    P = np.column_stack([np.interp(t, s, P[:, k]) for k in range(3)])
    N = kit.norm(np.column_stack([np.interp(t, s, N[:, k]) for k in range(3)]))
    return P, N


def bar(p, q, half, pad=0.0, radius=.002):
    """Convex rounded stroke from p to q, `half` wide each side, grown by pad all round."""
    p, q = np.asarray(p, float), np.asarray(q, float)
    d = (q - p) / np.linalg.norm(q - p)
    n = np.array((-d[1], d[0])) * (half + pad)
    p, q = p - d * pad, q + d * pad
    return rounded_polygon([p - n, q - n, q + n, p + n], radius + pad * .5, per_corner=3)


def jersey_seven(cx, cy, h, stroke, pad=0.0):
    """A blocky jersey 7 as two convex strokes (top bar and leg) for badge layers; pad
    grows them for an edge layer underneath."""
    w = h * .64
    top_y = cy + h / 2 - stroke / 2
    return [bar((cx - w / 2, top_y), (cx + w / 2, top_y), stroke / 2, pad),
            bar((cx + w / 2 - stroke * .55, top_y), (cx - w * .16, cy - h / 2 + stroke * .55), stroke * .55, pad)]


def jersey_77(h, stroke, gap, pad):
    """Edge and fill strokes of a centred 77."""
    w = h * .64
    edge, fill = [], []
    for cx in (-(w + gap) / 2, (w + gap) / 2):
        edge += jersey_seven(cx, 0.0, h, stroke, pad)
        fill += jersey_seven(cx, 0.0, h, stroke)
    return edge, fill


def tank():
    ch = Character("tank", "Tank")
    build = "cast_wide"
    b = BUILDS[build]
    C = HEAD_C
    skull = head_base(ch, TANK_SKIN, TANK_BLUSH, build, light=TANK_SKIN_LIGHT, radii=(.214, .2, .205))
    face(ch, skull, eye=TANK_EYE, el=0.0, skin=TANK_SKIN, brow_color=TANK_BROW,
         brow=((-.03, .055), (-.008, .064), (.017, .066), (.042, .058)), brow_widths=(.015, .02, .018, .011),
         nose=(.03, .024, .016), nose_el=-.17, smile=GRIN, mouth_el=-.44, smile_scale=(1.12, 1.12))
    # Eye black on the cheekbones, tipped down to the outside.
    mirrored_add(ch, "Head", skull_blob(skull, .31, -.295, (.031, .0105, .006), spin=-.12, sink=.55), TANK_EYE_BLACK,
                 "matte", 1, "eye_black")

    # Leather helmet: a thick padded hood over the crown, temples, ears and nape.
    rim = tank_helmet_rim

    def helmet_offset(a, s):
        return -.006 if s < 0 else .026 + .012 * kit.smoothstep(0, .35, s)

    leather = shade(TANK_LEATHER, vertical=(.36, .62, TANK_LEATHER_LOW, TANK_LEATHER),
                    spots=[((0.0, .76, .12), .11, TANK_LEATHER_LIGHT, .4)])
    helmet_geo = ch.add("Head", shell(skull, rim, helmet_offset, samples=(-.05, 0.0, .07, .18, .32, .48, .64, .8),
                                      az=TANK_HELMET_AZ), leather, "gloss", 1, "helmet")
    drop_faces(ch, "skull", above_rim(C, rim, .08))
    helmet = SkullMap(helmet_geo, C)
    shell_surface = kit.Surface(helmet_geo)

    # A dark padded roll framing the face, from jaw to jaw over the brow.
    pad = shade(TANK_PAD, vertical=(.4, .7, TANK_PAD_LOW, TANK_PAD))
    P, N = rim_path(skull, lambda a: rim(a) + .03, -1.16, 1.16, .03, samples=26)
    f = np.clip(np.minimum(np.arange(26), np.arange(26)[::-1]) / 3.0, .35, 1.0)
    ch.add("Head", kit.tube(P, np.column_stack((.015 * f, .02 * f)), K=6, normals=N, dome=1), pad, "satin", 1,
           "brow_roll")

    # Three raised ribs from under the brow roll over the crown to the nape.
    t = np.linspace(.6, pi + .48, 18)
    for k, half, thick in ((0.0, .03, .011), (.4, .019, .008), (-.4, .019, .008)):
        P, _ = arc_points(helmet, [np.array((k, sin(v), cos(v))) for v in t])
        band(ch, "Head", shell_surface, P, half, thick, TANK_RIB, finish="satin", samples=18, K=8, taper=(.04, .08),
             name="helmet_rib")

    # White football laces along the middle rib: a seam and six cross stitches.
    t = np.linspace(1.0, 1.95, 12)
    P, N = arc_points(helmet, [np.array((0.0, sin(v), cos(v))) for v in t], .0205)
    ch.add("Head", kit.tube(P, np.tile((.0026, .0042), (len(P), 1)), K=6, normals=N, dome=1), TANK_LACE, "satin", 0,
           "lace")
    for v in np.linspace(1.08, 1.87, 6):
        p, n = arc_points(helmet, [np.array((0.0, sin(v), cos(v)))], .0225)
        p, n = p[0], n[0]
        x = np.array((1.0, 0.0, 0.0))
        stitch = np.array([p - x * .026 - n * .006, p - x * .013 - n * .0015, p, p + x * .013 - n * .0015,
                           p + x * .026 - n * .006])
        ch.add("Head", kit.tube(stitch, np.tile((.0042, .0042), (5, 1)), K=6, dome=1), TANK_LACE, "satin", 0, "lace")

    # Padded ear discs with a dark ear hole on the flaps, and a leather chin strap from
    # flap to flap under the chin.
    for side in (1.0, -1.0):
        p, n = helmet.point(side * 1.5, -.25)
        ch.add("Head", seat_blob(p, n, (.042, .046, .014), sink=.3, n=2), pad, "satin", 1, "ear_disc")
        ch.add("Head", seat_blob(p + n * .013, n, (.013, .013, .004), sink=.3, n=1), TANK_SEAM, "matte", 1,
               "ear_hole")
    az = np.linspace(-1.12, 1.12, 15)
    el = -.58 - .3 * np.cos(az / 1.12 * pi / 2) ** .8
    P, N = skull.points(az, el, .005)
    ch.add("Head", kit.tube(P, np.tile((.0045, .012), (len(P), 1)), K=6, normals=N), TANK_SEAM, "satin", 1,
           "chin_strap")

    # Black jersey with a gold collar and a white-edged gold 77 on the chest and back.
    jersey = shade(TANK_JERSEY, vertical=(.02, .38, TANK_JERSEY_LOW, TANK_JERSEY))
    torso = body(ch, build, [jersey])
    neck_ring(ch, build, TANK_GOLD, drop=.022, thick=(.017, .011), finish="satin", rise=.03, name="collar")
    for point, direction, h, stroke in (((0.0, .3, .3), (0.0, .12, 1.0), .085, .019),
                                        ((0.0, .29, -.3), (0.0, .1, -1.0), .115, .024)):
        frame = PlaneFrame(torso, np.array(point), np.array(direction))
        edge, fill = jersey_77(h, stroke, h * .12, .0045)
        badge(ch, frame, [(o, TANK_WHITE, .003, "satin") for o in edge]
              + [(f, TANK_GOLD, .0048, "satin") for f in fill], name="number")

    # Enormous shoulder pads under the jersey, on the arm pivots, a gold stripe over each:
    # a broad, nearly level shoulder line set out past the arms, the widest point of the
    # silhouette from behind (about 1.2x the helmet), its top kept under the helmet's edge.
    S = np.asarray(b["shoulder"], float)
    PAD = (.156, .072, .152)
    for side in (1.0, -1.0):
        turn = kit.Rz(-.17 * side)
        center = S * (side, 1.0, 1.0) + (side * .055, .078, 0.0)
        pad = kit.blob((0.0, 0.0, 0.0), PAD, n=2, turn=turn, exps=(2.6, 2.0, 2.4)).moved(center)
        pad_geo = ch.add(arm_pivot(side), pad, jersey, "matte", 1, "shoulder_pad")
        pts = [center + turn @ np.array((0.0, PAD[1] * np.sqrt(max(0.0, 1 - (z / PAD[2]) ** 2)), z))
               for z in np.linspace(-.13, .13, 7)]
        band(ch, arm_pivot(side), kit.Surface(pad_geo), pts, .015, .003, TANK_GOLD, finish="satin", samples=12, K=8,
             name="pad_stripe")

    # Gold football pants and black cleats; jersey sleeves to mid upper arm, bare
    # forearms, white wrist tape and gold gloves.
    pants = shade(TANK_PANTS, vertical=(0.0, .12, TANK_PANTS_LOW, TANK_PANTS))
    seated_legs(ch, pants, TANK_SHOE, sole=TANK_WHITE, **b["legs"])
    tape = [(.064, 0.0), (.069, .006), (.069, .04), (.064, .046)]
    _grip, wrist, _M, direction = gloved_arms(
        ch, sleeve=[jersey, TANK_SKIN], glove=TANK_GOLD, shoulder=b["shoulder"], elbow=b["elbow"], size=b["hand"],
        radii=b["arm"], cuff_profile=tape, cuff_at=.05, cuff_color=TANK_WHITE, sleeve_tags=lambda i, j: 0 if i < 1 else 1,
        sleeve_finish=["matte", "skin"])
    E = np.asarray(b["elbow"], float)
    mid = S + (E - S) * .5 + np.array((.012, 0.0, -.01))
    P = kit.catmull([S, mid, E, wrist - direction * .006], 5)
    _T, N, B = kit.frames(P)
    R = kit.resample(b["arm"], 5)
    t = 2 * pi * np.arange(12) / 12
    radial = np.cos(t)[:, None] * N[1] + np.sin(t)[:, None] * B[1]
    ch.mirror_add(arm_pivot, closed_tube(P[1] + radial * R[1] * .98, (.0065, .011), K=6, normals=radial), TANK_GOLD,
                  "satin", 1, "sleeve_hem")
    finish_head(ch, build, TANK_SKIN)
    return ch


# ---------------------------------------------------------------------------
# Stretch (cast/stretch.glb), driver 15, heavyweight (very tall): a basketball centre.
# A rounded high top of tight curls rising out of a puffy white terry headband over
# short faded sides, a long friendly face with a sly smile; a sleeveless old-gold
# jersey with black trim round the neck and armholes and down the sides and a
# white-edged black 15 on the chest and back, long bare arms with white wristbands,
# big hands, gold shorts and big white high-tops.

STRETCH_SKIN = "#9c6440"
STRETCH_SKIN_LIGHT = "#b47a52"
STRETCH_BLUSH = "#b9573f"
STRETCH_HAIR = "#1f1612"
STRETCH_HAIR_LIGHT = "#5f4130"
STRETCH_BROW = "#120b08"
STRETCH_GOLD = "#f2b631"
STRETCH_GOLD_LOW = "#c78a1c"
STRETCH_BLACK = "#1b1c22"
STRETCH_WHITE = "#f6f7fa"

STRETCH_EYE = dict(rx=.032, ry=.052, tilt=.03, power=2.1, lid=(0.0, .0125), lashes=((.45, .0045, .2),),
                   iris=(.022, .044, -.002, .005), iris_colors=("#1d0f08", "#6b3d1f"),
                   pupil=(.011, .021, 0.0, .001), samples=24)

# High top: the hair stays tight below STRETCH_PUFF_EL[0] (elevation round the authored
# head centre) and swells by STRETCH_PUFF metres above STRETCH_PUFF_EL[1], with a lump
# of tight curls round each of STRETCH_CURLS (unit directions from the head centre).
STRETCH_PUFF = .046
STRETCH_PUFF_EL = (.56, 1.02)
STRETCH_CURL_LIFT = .03
STRETCH_CURL_WIDTH = .016


def _curl_directions(n=110):
    k = np.arange(n) + .5
    y = 1 - 2 * k / n
    phi = k * pi * (3 - np.sqrt(5))
    D = np.column_stack((np.sqrt(1 - y * y) * np.sin(phi), y, np.sqrt(1 - y * y) * np.cos(phi)))
    return D[D[:, 1] > .15]


STRETCH_CURLS = _curl_directions()

# Hair columns: even round the high top for the curls, packed round the sideburns.
_STRETCH_AZ = np.concatenate((2 * pi * np.arange(56) / 56 - pi,
                              [s * a for a in (1.04, 1.12, 1.18, 1.24, 1.3, 1.36, 1.44) for s in (1.0, -1.0)]))
_STRETCH_AZ = np.sort(_STRETCH_AZ)
STRETCH_HAIR_AZ = _STRETCH_AZ[np.concatenate(([True], np.diff(_STRETCH_AZ) > .025))]


def stretch_curls(D):
    """0..1 curl lumps for unit directions D (N, 3) from the head centre: 1 on a curl,
    about two fifths in the creases between neighbours."""
    c = np.clip(np.asarray(D, float) @ STRETCH_CURLS.T, -1.0, 1.0).max(1)
    return np.exp(-(1.0 - c) / STRETCH_CURL_WIDTH)


def stretch_puff(el):
    return kit.smoothstep(STRETCH_PUFF_EL[0], STRETCH_PUFF_EL[1], el)


def stretch_hair_rim(a):
    """Short faded sides under the high top: under the headband at the front, a short
    sideburn in front of each ear, clear above the ear, then down round the back."""
    w = wrap_angle(a)
    base = .52 - .36 * kit.smoothstep(.45, 1.1, w) - .45 * kit.smoothstep(1.6, pi, w)
    sideburn = -.2 * np.exp(-((w - 1.2) / .07) ** 2)
    over_ear = .1 * np.exp(-((w - 1.47) / .12) ** 2)
    return float(base + sideburn + over_ear)


def stretch_band_el(a):
    """Headband line: across the top of the forehead above the brows, over the ears and
    a little lower round the back."""
    w = wrap_angle(a)
    return .58 - .13 * kit.smoothstep(.5, 1.6, w) - .1 * kit.smoothstep(1.6, pi, w)


# Width of each blocky jersey digit as a fraction of its height.
DIGIT_WIDTH = {"1": .36, "5": .62}


def digit_strokes(digit, cx, cy, h, s, pad=0.0):
    """Blocky jersey digit (1 or 5) as convex strokes of width s, h tall, centred on
    (cx, cy); pad grows every stroke for an edge layer underneath."""
    w = h * DIGIT_WIDTH[digit]
    top, bot = cy + h / 2 - s / 2, cy - h / 2 + s / 2
    left, right = cx - w / 2, cx + w / 2
    if digit == "1":
        x = right - s / 2
        return [bar((x, cy - h / 2), (x, cy + h / 2), s / 2, pad),
                bar((x - s * .1, cy + h / 2 - s * .35), (left + s * .4, cy + h / 2 - s * 1.25), s * .42, pad)]
    mid = cy + h * .06
    return [bar((left, top), (right, top), s / 2, pad),
            bar((left + s / 2, cy + h / 2), (left + s / 2, mid - s / 2), s / 2, pad),
            bar((left, mid), (right - s * .6, mid), s / 2, pad),
            bar((right - s / 2, mid - s * .1), (right - s / 2, bot + s * .1), s / 2, pad),
            bar((left, bot), (right - s * .6, bot), s / 2, pad)]


def jersey_number(digits, h, stroke, gap, pad):
    """Edge and fill strokes of a centred multi-digit number, each digit its own width."""
    widths = [h * DIGIT_WIDTH[d] for d in digits]
    x = -(sum(widths) + gap * (len(digits) - 1)) / 2
    edge, fill = [], []
    for d, w in zip(digits, widths):
        edge += digit_strokes(d, x + w / 2, 0.0, h, stroke, pad)
        fill += digit_strokes(d, x + w / 2, 0.0, h, stroke)
        x += w + gap
    return edge, fill


def junction_loop(arm, body_surface, start, axis, normal, samples=16, reach=.16, steps=40, lift=.003):
    """Loop where an arm tube leaves the body: for each angle round the arm axis (from
    `start` along unit `axis`), the first point along the arm whose surface point is
    outside `body_surface`. Returns (points, normals) lifted off the arm."""
    binormal = np.cross(axis, normal)
    P, N = [], []
    for t in 2 * pi * np.arange(samples) / samples:
        radial = cos(t) * normal + sin(t) * binormal
        hit = None
        for u in np.linspace(0.0, reach, steps):
            centre = start + axis * u
            p, n = arm.cast(centre + radial * .3, -radial, .3)
            if p is None:
                continue
            if not body_surface.inside(p[None, :])[0]:
                hit = (p, n)
                break
        if hit is None:
            p, n = arm.cast(start + axis * reach + radial * .3, -radial, .3)
            hit = (p, n)
        P.append(hit[0] + hit[1] * lift)
        N.append(hit[1])
    return np.array(P), np.array(N)


def stretch():
    ch = Character("stretch", "Stretch")
    build = "cast_giant"
    b = BUILDS[build]
    C = HEAD_C
    skull = head_base(ch, STRETCH_SKIN, STRETCH_BLUSH, build, light=STRETCH_SKIN_LIGHT, radii=(.2, .218, .198))
    face(ch, skull, eye=STRETCH_EYE, el=0.0, skin=STRETCH_SKIN, brow_color=STRETCH_BROW,
         brow=((-.03, .056), (-.008, .066), (.017, .068), (.042, .061)), brow_widths=(.013, .018, .016, .009),
         nose=(.03, .026, .019), nose_el=-.17, smile=SMIRK, mouth_el=-.42, smile_scale=(1.1, 1.05))
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.06, (.036, .052, .022), sink=.45, lift=.004), STRETCH_SKIN,
                 "skin", 1, "ear")

    # Short faded sides and back swelling into a rounded high top of tight curls, the
    # curl tops catching the light and the creases between them dark.
    rim = stretch_hair_rim

    def hair_offset(a, s):
        if s < 0:
            return -.005
        el = rim(a) + (pi / 2 - rim(a)) * s
        p, _n = skull.point(a, el)
        d = (p - C) / np.linalg.norm(p - C)
        puff = stretch_puff(el)
        return .006 + STRETCH_PUFF * puff + STRETCH_CURL_LIFT * stretch_curls(d[None, :])[0] * puff

    def hair(P):
        d = np.asarray(P, float) - C
        d = d / np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None]
        el = np.arcsin(np.clip(d[:, 1], -1.0, 1.0))
        t = stretch_curls(d) * stretch_puff(el)
        return kit.mix(kit.rgb(STRETCH_HAIR), kit.rgb(STRETCH_HAIR_LIGHT), .75 * t ** 1.5)

    ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .08, .16, .25, .34, .43, .52, .62, .72, .83,
                                                             .93), az=STRETCH_HAIR_AZ), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, rim, .12))

    # Puffy white terry headband round the hairline.
    az = 2 * pi * np.arange(32) / 32
    P, N = skull.points(az, [stretch_band_el(a) for a in az], .017)
    ch.add("Head", closed_tube(P, (.012, .022), K=6, normals=N), STRETCH_WHITE, "matte", 1, "headband")

    # Sleeveless gold jersey: black crew neck, black side stripes and a white-edged black
    # 15 on the chest and back.
    jersey = shade(STRETCH_GOLD, vertical=(.02, .4, STRETCH_GOLD_LOW, STRETCH_GOLD))
    torso = body(ch, build, [jersey])
    neck_ring(ch, build, STRETCH_BLACK, drop=.024, thick=(.016, .012), finish="satin", rise=.01, name="collar")
    rows = b["rows"]
    for side in (1.0, -1.0):
        pts = []
        for y in np.linspace(.47, .06, 7):
            rx, rz, cz = row_at(rows, y)
            pts.append((side * (rx + .02), y, cz))
        band(ch, "Body", torso, pts, .013, .003, STRETCH_BLACK, finish="satin", samples=14, K=8, taper=(0.0, 0.0),
             name="side_stripe")
    for point, direction, h, stroke in (((0.0, .35, .3), (0.0, .12, 1.0), .085, .018),
                                        ((0.0, .34, -.3), (0.0, .1, -1.0), .118, .024)):
        frame = PlaneFrame(torso, np.array(point), np.array(direction))
        edge, fill = jersey_number("15", h, stroke, h * .14, .0045)
        badge(ch, frame, [(o, STRETCH_WHITE, .003, "satin") for o in edge]
              + [(f, STRETCH_BLACK, .0048, "satin") for f in fill], name="number")

    # Gold shorts and big white high-tops; long bare arms, white wristbands, bare hands.
    shorts = shade(STRETCH_GOLD, vertical=(0.0, .14, STRETCH_GOLD_LOW, STRETCH_GOLD))
    seated_legs(ch, shorts, STRETCH_WHITE, sole=STRETCH_BLACK, **b["legs"])
    wristband = [(.06, 0.0), (.066, .006), (.066, .044), (.06, .05)]
    _grip, wrist, _M, direction = gloved_arms(
        ch, sleeve=STRETCH_SKIN, glove=STRETCH_SKIN, shoulder=b["shoulder"], elbow=b["elbow"], size=b["hand"],
        radii=b["arm"], cuff_profile=wristband, cuff_at=.06, cuff_color=STRETCH_WHITE, sleeve_finish="skin",
        glove_finish="skin")
    finish_head(ch, build, STRETCH_SKIN)

    # Black armhole trim where each bare arm leaves the (now lifted) jersey.
    S = np.asarray(b["shoulder"], float)
    E = np.asarray(b["elbow"], float)
    mid = S + (E - S) * .5 + np.array((.012, 0.0, -.01))
    Pa = kit.catmull([S, mid, E, wrist - direction * .006], 5)
    T, Na, _B = kit.frames(Pa)
    arm = kit.Surface(part_geo(ch, "sleeve", "CarryArm"))
    loop, normals = junction_loop(arm, kit.Surface(part_geo(ch, "torso", "Body")), S, T[0], Na[0])
    ch.mirror_add(arm_pivot, closed_tube(loop, (.0055, .009), K=8, normals=normals), STRETCH_BLACK, "satin", 1,
                  "armhole")
    return ch


# ---------------------------------------------------------------------------
# Poppy (cast/poppy.glb), driver 3, lightweight (baby): a toddler cheer kid. A big round
# head with huge hazel-green eyes, rosy cheeks and a happy open smile; a chestnut bob
# ending in soft locks, with a short scalloped fringe and two high pigtails that curl
# down beside the head, each tied with a shaggy gold-and-white cheer pom-pom; a
# sleeveless gold cheer dress with a white-edged black chevron on the chest and back and
# black trim round the neck and armholes, a pleated black skirt with gold pleats, bare
# chubby arms with gold wristbands and white sneakers.

POPPY_SKIN = "#f3c6a2"
POPPY_SKIN_LIGHT = "#fad8bd"
POPPY_BLUSH = "#f2706c"
POPPY_HAIR = "#5c301c"
POPPY_HAIR_LIGHT = "#9c5d36"
POPPY_HAIR_LOW = "#3e1f12"
POPPY_BROW = "#3b1f14"
POPPY_GOLD = "#f6bb2f"
POPPY_GOLD_LOW = "#cc8d1d"
POPPY_BLACK = "#1c1d24"
POPPY_WHITE = "#f8f8fb"

POPPY_EYE = dict(rx=.036, ry=.058, tilt=.06, power=2.1, lid=(0.0, .009), lashes=((.35, .007, .2), (.62, .0065, .18)),
                 iris=(.025, .0495, -.002, .006), iris_colors=("#21452a", "#68a650"),
                 pupil=(.0125, .0235, 0.0, .001), samples=24)

# Hair clump tips (az, depth, left width, right width): a short fringe of five soft
# scallops, and a ring of broad locks round the bob so its edge never reads as a bowl;
# grooves run up the bob between the locks.
POPPY_FRINGE = [(-.5, .036, .13, .13), (-.25, .042, .13, .13), (0.0, .046, .13, .13), (.25, .042, .13, .13),
                (.5, .036, .13, .13)]
POPPY_LOCK_AZ = (1.02, 1.42, 1.82, 2.22, 2.62, 3.02)
POPPY_BOB = ([(s * a, .075, .21, .21) for a in POPPY_LOCK_AZ for s in (1.0, -1.0)])
POPPY_GROOVE_AZ = [s * a for a in (1.22, 1.62, 2.02, 2.42, 2.82) for s in (1.0, -1.0)] + [pi]

# Pigtails: where each one leaves the bob (az, el on the hair, left side), the way it
# sticks out (out, up, back) before it curls down beside the head, the pom-pom tie's
# radius and the tail's reach.
POPPY_TAIL_AT = (1.5, .5)
POPPY_TAIL_DIR = (.9, .3, -.3)
POPPY_POMPOM_R = .056
POPPY_TAIL_LEN = .12


def poppy_hair_base(a):
    """Bob hairline without the clump tips: a fringe across the forehead above the brows,
    down past the cheeks over the ears, and round the back to the nape."""
    w = wrap_angle(a)
    return .45 - .66 * kit.smoothstep(.55, 1.15, w) - .2 * kit.smoothstep(1.5, pi, w)


def poppy_hair_rim(a):
    return poppy_hair_base(a) - tip_dips(a, POPPY_FRINGE) - tip_dips(a, POPPY_BOB)


def pompom(center, axis, R, colors, streamers=150, seed=7, accent=.25, spread=-.42):
    """Shaggy cheer pom-pom: a small core hidden in a dense mop of narrow pointed streamers
    of uneven length that fan out every way except back into the head (directions further
    than `spread` along -axis are skipped), so it reads as a fluffy ball with a ragged edge.
    Each streamer is a thin three-sided blade, cheap enough to pack densely. Meant for
    levels=0 so every streamer keeps a crisp point. Most streamers take colors[0] and about
    one in four colors[1], scattered rather than striped; all darken toward the core.
    Returns (cage, per-tag colour functions in authored space)."""
    center = np.asarray(center, float)
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    rng = np.random.default_rng(seed)
    k = np.arange(streamers) + .5
    z = 1 - 2 * k / streamers
    phi = k * pi * (3 - np.sqrt(5))
    D = np.column_stack((np.sqrt(1 - z * z) * np.cos(phi), np.sqrt(1 - z * z) * np.sin(phi), z))
    geos = [kit.blob(center, (R * .6,) * 3, n=4, tag=0)]
    for d in D:
        if d @ axis < spread:
            continue
        d = d + rng.normal(0.0, .06, 3)
        d /= np.linalg.norm(d)
        L = R * rng.uniform(.88, 1.18)
        u = np.cross(d, rng.normal(size=3))
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        w, t = R * .15, R * .065
        bend = (u * rng.uniform(-1, 1) + v * rng.uniform(-1, 1)) * R * .06
        b0 = center + d * R * .45
        m = center + d * L * .72 + bend
        r0 = np.array([b0 + u * w, b0 + v * t, b0 - u * w])
        r1 = np.array([m + u * w * .8, m + v * t * .8, m - u * w * .8])
        streamer = kit.loft([r0, r1], True, True, end_pole=center + d * L + bend * 1.6)
        geos.append(streamer.tagged(1 if rng.random() < accent else 0))

    def tone(c):
        base = kit.rgb(c)

        def color(P):
            r = np.linalg.norm(np.asarray(P, float) - center, axis=1) / R
            return base * (.6 + .4 * kit.smoothstep(.35, 1.0, r))[:, None]

        return color

    return kit.Geo.join(geos), [tone(colors[0]), tone(colors[1])]


def chevron(w, h, half, pad=0.0):
    """A V chevron as two convex strokes meeting at the bottom point, w wide and h tall."""
    return [bar((-w / 2, h / 2), (0.0, -h / 2), half, pad), bar((w / 2, h / 2), (0.0, -h / 2), half, pad)]


def poppy():
    ch = Character("poppy", "Poppy")
    build = "cast_baby"
    b = BUILDS[build]
    C = HEAD_C
    skull = head_base(ch, POPPY_SKIN, POPPY_BLUSH, build, light=POPPY_SKIN_LIGHT, radii=(.212, .202, .206),
                      blush_y=.47, blush_amount=.8)

    # Face: big low-set eyes with lashes, little arched brows, a button nose and a
    # toothless open smile.
    el = -.04
    add_eyes(ch, skull, .25, el, POPPY_EYE)
    brows(ch, skull, .25, el, ((-.024, .066), (-.006, .075), (.014, .077), (.034, .07)), (.007, .01, .009, .005),
          POPPY_BROW, height=.007, bevel=.0065)
    p, n = skull.point(0.0, -.21)
    ch.add("Head", skull_blob(skull, 0.0, -.21, (.02, .016, .011), sink=.42, n=2),
           shade(POPPY_SKIN, spots=[(p + n * .03, .025, POPPY_BLUSH, .3)]), "skin", 1, "nose")
    smile_mouth(ch, skull, -.4, SMILE, (.84, .9), teeth=False)

    # Dark-brown bob: one shell whose fringe ends in three soft scallops above the brows.
    rim = poppy_hair_rim

    def hair_offset(a, s):
        if s < 0:
            return -.006
        el_ = rim(a) + (pi / 2 - rim(a)) * s
        tips = tip_dips(a, POPPY_FRINGE) / .046 + tip_dips(a, POPPY_BOB) / .075
        hang = .016 * kit.smoothstep(.25, -.3, el_) * kit.smoothstep(-.02, .1, s)
        groove = sum(np.exp(-(np.arctan2(sin(a - g), cos(a - g)) / .085) ** 2) for g in POPPY_GROOVE_AZ)
        return (.006 + .014 * kit.smoothstep(0, .4, s) + hang + .004 * tips * (1 - s) ** 2
                - .008 * groove * kit.smoothstep(.7, .05, s))

    hair = shade(POPPY_HAIR, vertical=(.45, .66, POPPY_HAIR_LOW, POPPY_HAIR),
                 spots=[((.1, .74, .13), .085, POPPY_HAIR_LIGHT, .5), ((-.1, .74, .13), .085, POPPY_HAIR_LIGHT, .5),
                        ((0.0, .69, -.15), .1, POPPY_HAIR_LIGHT, .4)])
    hair_geo = ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .05, .13, .28, .5, .75),
                                    az=front_azimuths(72, .15)), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, poppy_hair_base, .12))
    top = SkullMap(hair_geo, C)

    # Two high pigtails springing out from the sides and curling down beside the head,
    # each tied with a shaggy gold-and-white cheer pom-pom.
    R = POPPY_POMPOM_R
    tail_hair = shade(POPPY_HAIR, spots=[((0.0, .62, 0.0), .5, POPPY_HAIR_LIGHT, .2)])
    for side in (1.0, -1.0):
        p, n = top.point(side * POPPY_TAIL_AT[0], POPPY_TAIL_AT[1])
        d = np.array(POPPY_TAIL_DIR) * (side, 1.0, 1.0)
        d = d / np.linalg.norm(d)
        down = np.array((0.0, -1.0, 0.0))
        L = POPPY_TAIL_LEN
        tail = [p - d * .012, p + d * L * .4, p + d * L * .78 + down * L * .2, p + d * L * .92 + down * L * .58,
                p + d * L * .86 + down * L * .95]
        ch.add("Head", fluted(tail, (.026, .033, .037, .038, .035, .029, .021, .012), K=15, flutes=5, depth=.16,
                              twist=.35), tail_hair, "satin", 1, "pigtail")
        cage, colors = pompom(p + d * R * .5, d, R, (POPPY_GOLD, POPPY_WHITE))
        ch.add("Head", cage, colors, "satin", 0, "pompom")

    # Sleeveless gold cheer dress: black neckline, a white-edged black chevron on the
    # chest and a bigger one on the back for the chase camera.
    dress = shade(POPPY_GOLD, vertical=(.02, .34, POPPY_GOLD_LOW, POPPY_GOLD))
    torso = body(ch, build, [dress])
    neck_ring(ch, build, POPPY_BLACK, drop=.02, thick=(.013, .01), finish="satin", rise=.01, name="collar")
    for point, direction, w, h, half in (((0.0, .25, .3), (0.0, .15, 1.0), .15, .075, .0125),
                                         ((0.0, .25, -.3), (0.0, .1, -1.0), .17, .085, .014)):
        frame = PlaneFrame(torso, np.array(point), np.array(direction))
        badge(ch, frame, [(o, POPPY_WHITE, .003, "satin") for o in chevron(w, h, half, .0045)]
              + [(f, POPPY_BLACK, .0048, "satin") for f in chevron(w, h, half)], name="chevron")

    # Pleated skirt flaring over the lap from the waist: black panels round gold pleats.
    rows = b["rows"]
    rx, rz, cz = row_at(rows, .125)
    sz = rz / rx
    top_r = rx - .006
    prof = [(top_r - .02, .128), (top_r * 1.16 - .012, .045), (top_r * 1.2, .028), (top_r * 1.16, .05),
            (top_r * 1.06, .1), (top_r, .128)]
    pleats = 14

    def skirt_color(P):
        d = np.asarray(P, float) - (0.0, 0.0, cz)
        a = np.arctan2(d[:, 0], d[:, 2] / sz)
        gold = np.cos(pleats * a) < -.35
        return np.where(gold[:, None], kit.rgb(POPPY_GOLD), kit.rgb(POPPY_BLACK))

    ch.add("Body", kit.lathe(prof, K=pleats * 3, center=(0.0, 0.0, cz), sz=sz,
                             radial=lambda t: 1 + .05 * np.cos(pleats * t)), skirt_color, "satin", 1, "skirt")

    # Bare chubby arms with gold wristbands, white sneakers with gold soles.
    seated_legs(ch, POPPY_SKIN, POPPY_WHITE, sole=POPPY_GOLD, **b["legs"])
    wristband = [(.05, 0.0), (.056, .005), (.056, .026), (.05, .031)]
    _grip, wrist, _M, direction = gloved_arms(
        ch, sleeve=POPPY_SKIN, glove=POPPY_SKIN, shoulder=b["shoulder"], elbow=b["elbow"], size=b["hand"],
        radii=b["arm"], cuff_profile=wristband, cuff_at=.045, cuff_color=POPPY_GOLD, sleeve_finish="skin",
        glove_finish="skin")
    finish_head(ch, build, POPPY_SKIN)

    # Black armhole trim where each arm leaves the (now lifted) dress.
    S = np.asarray(b["shoulder"], float)
    E = np.asarray(b["elbow"], float)
    mid = S + (E - S) * .5 + np.array((.012, 0.0, -.01))
    Pa = kit.catmull([S, mid, E, wrist - direction * .006], 5)
    T, Na, _B = kit.frames(Pa)
    arm = kit.Surface(part_geo(ch, "sleeve", "CarryArm"))
    loop, normals = junction_loop(arm, kit.Surface(part_geo(ch, "torso", "Body")), S, T[0], Na[0], samples=24)
    ch.mirror_add(arm_pivot, closed_tube(loop, (.0055, .0085), K=6, normals=normals), POPPY_BLACK, "satin", 0,
                  "armhole")
    return ch


# ---------------------------------------------------------------------------
# Tinker (cast/tinker.glb), driver 16, lightweight (baby): a toddler builder. A big round
# head with chubby cheeks swelling out beside a wide open grin, warm brown eyes and short
# dark hair flicking out in tufts under a tiny glossy yellow hard hat (low centre ridge,
# rolled rim, a short front peak and a black gear sticker); a safety-orange romper with a
# reflective silver band, a white crew neck and two white buttons, a chest pocket with a
# pencil, a black gear patch on the back; a brown tool belt with a gold buckle and two
# pouches, a chunky sky-blue toy wrench tucked in at the back for the chase camera;
# oversized tan work gloves and brown work boots. No goggles (Pip owns goggles), no
# denim, no checks.

TINKER_SKIN = "#c68a5e"
TINKER_SKIN_LIGHT = "#d9a479"
TINKER_BLUSH = "#de6f58"
TINKER_HAIR = "#2b1c16"
TINKER_HAIR_LIGHT = "#5e4232"
TINKER_BROW = "#1c120e"
TINKER_HAT = "#ffc51f"
TINKER_HAT_LOW = "#e29c0b"
TINKER_ORANGE = "#ff7a2a"
TINKER_ORANGE_LOW = "#d85514"
TINKER_REFLECT = "#e3e8ee"
TINKER_WHITE = "#f7f7fa"
TINKER_BLACK = "#1c1d22"
TINKER_BELT = "#6c3e1f"
TINKER_BELT_LOW = "#4a2913"
TINKER_GOLD = "#f2b632"
TINKER_GLOVE = "#d8ad73"
TINKER_GLOVE_LOW = "#b5874f"
TINKER_BOOT = "#8a5528"
TINKER_SOLE = "#3a281c"
TINKER_TOY = "#2f9fe0"
TINKER_PENCIL = "#ffd23a"
TINKER_ERASER = "#f08a9a"

TINKER_EYE = dict(rx=.035, ry=.055, tilt=.04, power=2.1, lid=(0.0, .011), lashes=((.45, .0045, .2),),
                  iris=(.025, .047, -.002, .006), iris_colors=("#2a170d", "#7a4b27"),
                  pupil=(.0125, .0225, 0.0, .001), samples=24)

# Round toddler cheeks swell out of the skull itself, low and wide beside the grin, so
# they blend in with no seam: (direction from the head centre, amount, width) like
# SKULL_BUMPS.
TINKER_CHEEKS = [((s * .6, -.45, .66), .075, .24) for s in (1.0, -1.0)]

# Hard hat: lathe profile (radius, height) about its own axis, the base's centre in head
# space, how far it tips back and over to the driver's right, and its depth scale.
TINKER_HAT_PROFILE = ((.156, -.022), (.163, -.006), (.164, .012), (.158, .036), (.142, .062), (.116, .085),
                      (.08, .101), (.04, .109), (0.0, .112))
TINKER_HAT_BASE = (0.0, .667, .04)
TINKER_HAT_TILT = (-.11, .05)
TINKER_HAT_SZ = 1.05

# Short tufty hair: a zigzag of small tufts across the forehead under the peak, a pointed
# sideburn in front of each ear and a row of pointed tufts of mixed lengths behind the
# ears and round the back that flick out from under the rim.
TINKER_TUFTS = ([(a, .055, .11, .11) for a in (-.44, -.22, 0.0, .22, .44)]
                + [(s * a, d, w, w) for a, d, w in ((1.2, .09, .11), (1.72, .07, .15), (2.06, .1, .16),
                                                    (2.41, .075, .16), (2.76, .1, .16)) for s in (1.0, -1.0)]
                + [(pi, .08, .16, .16)])


def tinker_skull(ch, radii=(.216, .2, .21)):
    """head_base() for the cast_baby build with TINKER_CHEEKS added to the skull's swells:
    blush on the cheeks and a light patch on the brow."""
    jt, jc = BUILDS["cast_baby"]["jaw"]
    spots = [((s * .14, .44, .2), .06, TINKER_BLUSH, .7) for s in (1.0, -1.0)]
    spots.append(((0.0, .6, .24), .08, TINKER_SKIN_LIGHT, .3))
    cage = jaw(kit.blob(HEAD_C, radii, n=5, bumps=SKULL_BUMPS + TINKER_CHEEKS), HEAD_C, taper=jt, chin=jc)
    return SkullMap(ch.add("Head", cage, shade(TINKER_SKIN, spots=spots), "skin", 1, "skull"), HEAD_C)


def tinker_hair_base(a):
    """Hairline without the tufts: across the forehead under the hat's peak, down to the
    top of each ear, over the ear and round the back to the nape."""
    w = wrap_angle(a)
    base = .42 - .28 * kit.smoothstep(.5, 1.1, w) - .32 * kit.smoothstep(1.6, pi, w)
    over_ear = .14 * np.exp(-((w - 1.47) / .14) ** 2)
    return float(base + over_ear)


def tinker_hair_rim(a):
    return tinker_hair_base(a) - tip_dips(a, TINKER_TUFTS, round_=0.0)


def gear_outline(R, r, teeth=8, per_tooth=8, center=(0.0, 0.0), spin=0.0):
    """Closed outline of a gear with `teeth` rounded teeth between radii r and R."""
    t = spin + 2 * pi * np.arange(teeth * per_tooth) / (teeth * per_tooth)
    s = np.clip((np.cos(teeth * (t - spin)) + .15) * 2.2, 0.0, 1.0)
    rr = r + (R - r) * s * s * (3 - 2 * s)
    return np.column_stack((center[0] + rr * np.cos(t), center[1] + rr * np.sin(t)))


def hard_hat(K=28):
    """Tiny glossy hard hat: a dome with a rolled rim all round and a short drooping peak
    at the front. Built round local +Y, tipped by TINKER_HAT_TILT and moved to
    TINKER_HAT_BASE. Returns (parts, at, up) like shako()."""
    M = kit.Rz(TINKER_HAT_TILT[1]) @ kit.Rx(TINKER_HAT_TILT[0])
    base = np.asarray(TINKER_HAT_BASE, float)
    up = M @ UP
    sz = TINKER_HAT_SZ

    def at(p):
        return M @ np.asarray(p, float) + base

    def place(geo):
        return geo.turned(M).moved(base)

    prof = TINKER_HAT_PROFILE
    hs, rs = [p[1] for p in prof], [p[0] for p in prof]
    color = shade(TINKER_HAT, vertical=(base[1] - .02, base[1] + .1, TINKER_HAT_LOW, TINKER_HAT),
                  spots=[(at((.05, .1, .06)), .06, "#fff1b8", .45)])
    parts = [(place(kit.lathe(prof, K, sz=sz)), color, "gloss", 1, "hard_hat")]

    # Rolled rim round the base.
    r = float(np.interp(.0, hs, rs)) + .012
    t = 2 * pi * np.arange(28) / 28
    loop = np.column_stack((r * np.sin(t), np.full(len(t), -.002), r * sz * np.cos(t)))
    radial = kit.norm(np.column_stack((np.sin(t), np.zeros(len(t)), sz * np.cos(t))))
    parts.append((place(closed_tube(loop, (.016, .0075), K=6, normals=radial)), TINKER_HAT, "gloss", 1, "hat_rim"))

    # Short peak at the front, drooping toward its rounded edge.
    r0 = r + .008
    droop = tan(.3)

    def peak_at(a, s):
        rr = r0 + s
        return at((rr * sin(a), -.002 - max(s, 0.0) * droop, rr * cos(a) * sz))

    def span(a):
        return -.016, max(.006, .05 * np.sqrt(max(0.0, 1 - (a / 1.05) ** 2)))

    peak = surface_plate(Sheet(peak_at, up), np.linspace(-1.05, 1.05, 11), span, 0.0, .008, rows=4)
    parts.append((peak, TINKER_HAT, "gloss", 1, "hat_peak"))
    return parts, at, up


def torso_loop(torso, y, lift, samples=40, tilt=0.0):
    """Closed loop on the torso surface at height y (rising by `tilt` toward the back):
    each point cast in from outside, so bands hug the body. Returns (points, normals)."""
    P, N = [], []
    for t in 2 * pi * np.arange(samples) / samples:
        d = np.array((sin(t), 0.0, cos(t)))
        h = y + tilt * (1 - cos(t)) / 2
        p, n = torso.cast(np.array((0.0, h, 0.0)) + d * .6, -d, .6)
        if p is None:
            p, n = torso.nearest(np.array((0.0, h, 0.0)) + d * .2)
        P.append(p + n * lift)
        N.append(n)
    return np.array(P), np.array(N)


def torso_point(torso, az, y):
    """Point and normal on the torso at azimuth az (0 in front, pi behind) and height y."""
    d = np.array((sin(az), 0.0, cos(az)))
    p, n = torso.cast(np.array((0.0, y, 0.0)) + d * .6, -d, .6)
    if p is None:
        p, n = torso.nearest(np.array((0.0, y, 0.0)) + d * .2)
    return p, n


def toy_wrench(bottom, direction, side_dir, length=.12, jaw=.025):
    """Chunky toy wrench from the round end of its handle at `bottom` along `direction`,
    its open jaw ring (centre-line radius `jaw`) lying in the plane of `direction` and
    `side_dir`; one cage list."""
    d = kit.norm(np.asarray(direction, float))
    s = kit.norm(np.asarray(side_dir, float) - np.dot(side_dir, d) * d)
    b = np.asarray(bottom, float)
    handle = kit.tube([b, b + d * length * .4, b + d * length * .8], (.0125, .0142, .0125), K=8)
    # Jaw: a thick ring round the top end, closed against the handle and open on the far
    # side.
    jc = b + d * (length * .8 + jaw)
    a = np.linspace(-2.35, 2.35, 9)
    arc = [jc - d * jaw * np.cos(x) + s * jaw * np.sin(x) for x in a]
    jaw_ring = kit.tube(arc, np.full(len(arc), .012), K=8)
    return [handle, jaw_ring]


def tinker():
    ch = Character("tinker", "Tinker")
    build = "cast_baby"
    b = BUILDS[build]
    C = HEAD_C
    skull = tinker_skull(ch)

    # Face: big warm eyes, short thick brows, a button nose and a wide open grin between
    # the chubby cheeks, and little ears.
    el = -.05
    add_eyes(ch, skull, .26, el, TINKER_EYE)
    brows(ch, skull, .26, el, ((-.026, .064), (-.008, .074), (.014, .076), (.034, .068)), (.011, .015, .013, .007),
          TINKER_BROW, height=.008, bevel=.007)
    p, n = skull.point(0.0, -.22)
    ch.add("Head", skull_blob(skull, 0.0, -.22, (.024, .019, .013), sink=.45, n=2),
           shade(TINKER_SKIN, spots=[(p + n * .03, .028, TINKER_BLUSH, .25)]), "skin", 1, "nose")
    smile_mouth(ch, skull, -.41, GRIN, (.9, .95), teeth=False)
    mirrored_add(ch, "Head", skull_blob(skull, 1.44, -.08, (.03, .044, .02), sink=.45, lift=.004), TINKER_SKIN,
                 "skin", 1, "ear")

    # Short dark hair: one shell whose rim breaks into pointed tufts; behind the temples
    # the tuft tips flick out from the head. Under the hat the shell settles back onto the
    # skull so the dome's base covers it.
    rim = tinker_hair_rim

    def hair_offset(a, s):
        if s < 0:
            return -.005
        tips = tip_dips(a, TINKER_TUFTS, round_=0.0) / .08
        flare = .003 + .011 * kit.smoothstep(.6, 1.2, wrap_angle(a))
        return (.007 + .006 * kit.smoothstep(0, .3, s) - .005 * kit.smoothstep(.35, .55, s)
                + flare * tips * (1 - kit.smoothstep(0, .3, s)))

    hair = shade(TINKER_HAIR, spots=[((0.0, .6, -.2), .1, TINKER_HAIR_LIGHT, .4),
                                     ((.0, .62, .19), .08, TINKER_HAIR_LIGHT, .3)])
    ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .1, .25, .45, .7), az=front_azimuths(60, .25)),
           hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, tinker_hair_base, .12))

    # Hard hat; the hair and skull inside the dome go, then the dome's hidden base.
    parts, at, up = hard_hat()
    for geo, colors, finish, levels, name in parts:
        smooth = ch.add("Head", geo, colors, finish, levels, name)
        if name == "hard_hat":
            dome = kit.Surface(smooth)
    ch.cull(("hair", "skull"), dome, margin=.002)
    base = np.asarray(TINKER_HAT_BASE, float)
    drop_faces(ch, "hard_hat", lambda V: (V - base) @ up < -.016)

    # Low centre ridge from just above the gear sticker over the crown to the back of the
    # rim, following the dome's profile so it hugs the shell.
    hs = [q[1] for q in TINKER_HAT_PROFILE]
    rs = [q[0] for q in TINKER_HAT_PROFILE]
    ridge = [at((0.0, h, float(np.interp(h, hs, rs)) * TINKER_HAT_SZ * c))
             for h, c in ((.088, 1), (.1, 1), (.108, 1), (.112, 0), (.108, -1), (.1, -1), (.088, -1), (.07, -1),
                          (.05, -1), (.03, -1), (.014, -1))]
    band(ch, "Head", dome, ridge, .016, .0055, TINKER_HAT, finish="gloss", samples=32, K=8, taper=(.3, 0.0),
         name="hat_ridge")

    # Gear sticker on the front of the dome, under the ridge's tapered end.
    forward = kit.Rz(TINKER_HAT_TILT[1]) @ kit.Rx(TINKER_HAT_TILT[0]) @ np.array((0.0, 0.0, 1.0))
    frame = PlaneFrame(dome, at((.0, .046, .16)), forward, up=up)
    badge(ch, frame, [(gear_outline(.034, .025, teeth=8), TINKER_BLACK, .003, "satin"),
                      (ellipse_outline(.0115, .0115, 20), TINKER_HAT, .0045, "gloss")], pivot="Head",
          name="hat_gear")

    # Safety-orange romper: white crew neck, two white buttons, a reflective band.
    romper = shade(TINKER_ORANGE, vertical=(.02, .34, TINKER_ORANGE_LOW, TINKER_ORANGE))
    torso = body(ch, build, [romper])
    neck_ring(ch, build, TINKER_WHITE, drop=.02, thick=(.013, .01), finish="satin", rise=.01, name="collar")
    loop, normals = torso_loop(torso, .215, .001, samples=28)
    ch.add("Body", closed_tube(loop, (.0045, .016), K=4, normals=normals), TINKER_REFLECT, "satin", 1, "reflector")
    rows = b["rows"]
    for y in (.33, .285):
        rx, rz, cz = row_at(rows, y)
        p, n = torso.seat(np.array((0.0, y, cz + rz)), np.array((0.0, .1, 1.0)))
        ch.add("Body", seat_blob(p, n, (.011, .011, .006), sink=.3, n=2), TINKER_WHITE, "satin", 1, "button")

    # Chest pocket with a stubby pencil, on the driver's left.
    frame = PlaneFrame(torso, np.array((.075, .27, .2)), np.array((.3, .1, 1.0)))
    badge(ch, frame, [(rounded_polygon([(-.026, -.024), (.026, -.024), (.026, .02), (-.026, .02)], .007),
                       TINKER_ORANGE_LOW, .003, "matte")], name="pocket")
    tip, nrm = frame((.009, .016))[0][0], frame.n
    pencil_dir = kit.norm(np.array((.15, 1.0, 0.0)) + nrm * .15)
    p0 = tip - pencil_dir * .02 - nrm * .004
    ch.add("Body", kit.tube([p0, p0 + pencil_dir * .045], (.0058, .0058), K=6), TINKER_PENCIL, "satin", 1,
           "pencil")
    ch.add("Body", kit.tube([p0 + pencil_dir * .044, p0 + pencil_dir * .056], (.006, .006), K=6), TINKER_ERASER,
           "matte", 1, "eraser")

    # Black gear patch on the back for the chase camera.
    frame = PlaneFrame(torso, np.array((0.0, .29, -.3)), np.array((0.0, .1, -1.0)))
    badge(ch, frame, [(gear_outline(.06, .046, teeth=8, per_tooth=6), TINKER_WHITE, .003, "satin"),
                      (gear_outline(.054, .041, teeth=8, per_tooth=6), TINKER_BLACK, .0045, "satin"),
                      (ellipse_outline(.019, .019, 24), TINKER_ORANGE, .006, "satin")], name="gear_patch")

    # Brown tool belt with a gold buckle and two pouches.
    belt_y = .118
    loop, normals = torso_loop(torso, belt_y, .002, samples=28)
    ch.add("Body", closed_tube(loop, (.007, .017), K=4, normals=normals), TINKER_BELT, "satin", 1, "belt")
    rx, rz, cz = row_at(rows, belt_y)
    frame = PlaneFrame(torso, np.array((0.0, belt_y, cz + rz + .02)), np.array((0.0, 0.0, 1.0)))
    badge(ch, frame, [(rounded_polygon([(-.022, -.019), (.022, -.019), (.022, .019), (-.022, .019)], .006),
                       TINKER_GOLD, .011, "metal"),
                      (rounded_polygon([(-.012, -.009), (.012, -.009), (.012, .009), (-.012, .009)], .003),
                       TINKER_BELT, .0125, "satin")], name="buckle")
    pouch = shade(TINKER_BELT, vertical=(.05, .12, TINKER_BELT_LOW, TINKER_BELT))
    for side in (1.0, -1.0):
        p, n = torso_point(torso, side * 1.05, belt_y - .028)
        ch.add("Body", seat_blob(p, n, (.036, .036, .024), sink=.2, n=2, exps=(2.6, 2.6, 2.0)), pouch, "satin", 1,
               "pouch")
        ch.add("Body", seat_blob(p + np.array((0.0, .03, 0.0)) + n * .004, n, (.038, .012, .026), sink=.2, n=2),
               TINKER_BELT_LOW, "satin", 1, "pouch_flap")

    # Sky-blue toy wrench tucked behind the belt at the back on the driver's right, leaning
    # out along the back with its open jaw up by the shoulder blade, flat to the chase
    # camera.
    lo, n_lo = torso_point(torso, 3.75, belt_y - .008)
    hi, n_hi = torso_point(torso, 3.97, belt_y + .14)
    lo, hi = lo + n_lo * .017, hi + n_hi * .022
    d = kit.norm(hi - lo)
    side = np.cross(kit.norm(n_lo + n_hi), d)
    for cage in toy_wrench(lo, d, side):
        ch.add("Body", cage, TINKER_TOY, "gloss", 1, "toy_wrench")

    # Orange legs and brown work boots; orange sleeves with oversized tan work gloves.
    seated_legs(ch, romper, TINKER_BOOT, sole=TINKER_SOLE, **b["legs"])
    gauntlet = [(.054, 0.0), (.063, .006), (.066, .03), (.062, .036)]
    gloved_arms(ch, sleeve=TINKER_ORANGE, glove=TINKER_GLOVE, shoulder=b["shoulder"], elbow=b["elbow"],
                size=tuple(np.asarray(b["hand"]) * 1.06), radii=b["arm"], cuff_profile=gauntlet, cuff_at=.04,
                cuff_color=TINKER_GLOVE_LOW, sleeve_finish="matte", glove_finish="satin")
    finish_head(ch, build, TINKER_SKIN)
    return ch


# ---------------------------------------------------------------------------

# slug: builder. Builders are added as each character lands.
DRIVERS = {
    "nova": nova,
    "major": major,
    "tank": tank,
    "stretch": stretch,
    "poppy": poppy,
    "tinker": tinker,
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
