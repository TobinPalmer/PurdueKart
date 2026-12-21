"""Author artist C's original-cast driver GLBs (Blender 5.2+).

blender --background --factory-startup --python art/drivers/source/mk_cast_c.py -- [slug ...] [--parts] [--bounds]

Original Campus Circuit characters, written to art/drivers/cast/<slug>.glb. Each keeps
the rig contract of author_drivers.py:

  DriverRig
    Body        torso, legs, collar and neck
    Head        head, face and headwear; the pivot sits inside the neck so head turns
                swing the head about the top of the neck
      Eyes      eye decals (scale Y to blink)
    WheelArm    right arm and hand on the wheel, pivoting at the visual shoulder
    CarryArm    left arm, mirror of WheelArm
      CarrySocket (.137, .162, .456)

Shapes are driver_kit cages smoothed with Catmull-Clark plus driver_parts decals,
coloured per vertex and finished with the shared driver materials only.

Slugs default to every character in DRIVERS. --parts prints triangles per part and
--bounds prints the bounds of every part.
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
from driver_kit import Character, Geo, blob, lathe, norm, UP  # noqa: E402
from driver_parts import (  # noqa: E402
    SkullMap, PlaneFrame, add_eyes, axis_to, boundary_distance, closed_spline, cuff, drop_faces,
    ellipse_outline, fist, limb, pillow, ribbon, seat_blob, shade, skull_blob, sph, torso, visor)
from author_drivers import (  # noqa: E402
    BUILDS, GRIN, SMILE, arm_pivot, brows, closed_tube, collar, finish_head, goggles, limbs, mirrored_add,
    patch, print_bounds, rounded_polygon, smile_mouth, strap_path)

OUT = SOURCE.parent / "cast"

# The animal cast wears fur: "Driver fur" in the GLB, which driver_import.gd swaps for
# art/drivers/materials/driver_fur.tres. Registered here so driver_kit stays as it is.
kit.FINISHES.setdefault("fur", {"roughness": .85, "metallic": 0.0})


# ---------------------------------------------------------------------------
# Colour helpers


def gradient(t, stops):
    """Piecewise-linear ramp through [(t, colour)] stops; returns linear RGB rows."""
    keys = np.array([k for k, _ in stops], float)
    cols = np.array([kit.rgb(c) for _, c in stops])
    t = np.clip(np.asarray(t, float), keys[0], keys[-1])
    return np.column_stack([np.interp(t, keys, cols[:, k]) for k in range(3)])


def vertical(stops, spots=()):
    """Callable colour graded by height [(y, colour)] with soft spots [(centre, radius, colour, amount)]."""
    spots = [(np.asarray(c, float), r, kit.rgb(col), a) for c, r, col, a in spots]

    def color(P):
        P = np.asarray(P, float)
        out = gradient(P[:, 1], stops)
        for c, r, col, a in spots:
            w = (a * np.exp(-np.sum((P - c) ** 2, 1) / (r * r)))[:, None]
            out = out * (1 - w) + col * w
        return out

    return color


# ---------------------------------------------------------------------------
# Shape helpers


def rivet_cage(points, normals, radius, height=.62, up=UP):
    """Round-headed rivets seated on surface points, as one cage (smooth it once)."""
    return Geo.join([seat_blob(p, n, (radius, radius, radius * height), up=up, sink=.3, n=1)
                     for p, n in zip(np.atleast_2d(points), np.atleast_2d(normals))])


def surface_loop(surface, y, center, count, phase=0.0):
    """Points and normals where horizontal rays from the axis (x, z = center) at height y leave a body."""
    cx, cz = center
    P, N = [], []
    for t in phase + 2 * pi * np.arange(count) / count:
        d = np.array((cos(t), 0.0, sin(t)))
        p, n = surface.cast(np.array((cx, y, cz)) + d * 1.5, -d, 1.6)
        P.append(p)
        N.append(n)
    return np.array(P), np.array(N)


def disc_frame(normal, up=UP):
    """Unit (u, v, n) with n along `normal`, u level and v as close to `up` as possible."""
    n = norm(normal)
    ref = np.asarray(up, float) if abs(np.dot(norm(up), n)) < .95 else np.array((0.0, 0.0, 1.0))
    u = norm(np.cross(ref, n))
    return u, np.cross(n, u), n


def circle(radius, count, phase=0.0):
    t = phase + 2 * pi * np.arange(count) / count
    return np.column_stack((np.cos(t), np.sin(t))) * radius


def densify(poly, per_edge):
    """Closed 2D polygon with every edge split into per_edge steps."""
    a = np.asarray(poly, float)
    b = np.roll(a, -1, 0)
    t = np.arange(per_edge)[:, None] / per_edge
    return np.vstack([p + (q - p) * t for p, q in zip(a, b)])


def outline_span(poly, x):
    """Highest and lowest y where a closed 2D outline crosses the vertical line at x."""
    a = np.asarray(poly, float)
    b = np.roll(a, -1, 0)
    ys = []
    for p, q in zip(a, b):
        if (p[0] - x) * (q[0] - x) <= 0 and p[0] != q[0]:
            ys.append(p[1] + (x - p[0]) / (q[0] - p[0]) * (q[1] - p[1]))
    return max(ys), min(ys)


def outward_2d(poly, distance):
    """Offset a counter-clockwise 2D outline outward."""
    T = np.roll(poly, -1, 0) - np.roll(poly, 1, 0)
    n = np.column_stack((T[:, 1], -T[:, 0]))
    return poly + n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12) * distance


def even_loop(poly, count):
    """Closed 2D outline resampled to `count` points evenly spaced along its length."""
    Q = np.vstack((poly, poly[:1]))
    d = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))))
    t = np.linspace(0.0, d[-1], count, endpoint=False)
    return np.column_stack([np.interp(t, d, Q[:, k]) for k in range(2)])


def brute_head(center, radii, exps, taper=.16, jaw_wide=.12, jaw_jut=.12, bumps=(), n=6):
    """Superellipsoid head narrowing toward a flat top over a wide, forward-jutting jaw.

    taper narrows the top (x fully, z at 60%), jaw_wide widens the bottom and jaw_jut
    pushes the lower front forward, both as fractions of the radii.
    """
    rx, ry, rz = radii

    def warp(P):
        P = P.copy()
        y = P[:, 1] / ry
        up = np.clip((y + .2) / 1.2, 0, 1) ** 2
        low = np.clip(-y, 0, 1)
        P[:, 0] *= (1 - taper * up) * (1 + jaw_wide * low)
        front = np.clip(P[:, 2] / rz, 0, 1)
        P[:, 2] *= 1 - .6 * taper * up
        P[:, 2] += jaw_jut * rz * low ** 1.5 * (.25 + .75 * front)
        return P

    return blob(center, radii, n=n, exps=exps, bumps=bumps, warp=warp)


def valve_wheel(center, normal, radius, tube_r, spokes=2, hub=None, count=20, K=6, up=UP):
    """Handwheel facing `normal`: rim ring, crossed spokes and a hub, as one cage."""
    u, v, n = disc_frame(normal, up)
    t = 2 * pi * np.arange(count) / count
    radial = np.outer(np.cos(t), u) + np.outer(np.sin(t), v)
    parts = [closed_tube(center + radial * radius, (tube_r, tube_r), K=K, normals=radial)]
    for k in range(spokes):
        a = pi / 4 + pi * k / spokes
        d = cos(a) * u + sin(a) * v
        parts.append(kit.tube(np.array([center - d * radius, center, center + d * radius]), tube_r * .72,
                              K=K, ends=(False, False)))
    h = hub or tube_r * 1.8
    parts.append(blob(center + n * tube_r * .4, (h, h, h * .75), n=2, turn=np.column_stack((u, v, n))))
    return Geo.join(parts)


def tube_brows(ch, skull, az, el, curve, widths, color, finish="metal", thick=.012, K=8, samples=10,
               levels=0):
    """Rounded brow bars above both eyes; curve and widths are authored for the driver's left eye."""
    for side in (1.0, -1.0):
        frame = skull.anchor(side * az, el)
        uv = kit.catmull(np.asarray(curve, float) * (side, 1.0), samples)
        W = kit.resample(np.asarray(widths, float), samples) * .5
        P, N = frame(uv, thick * .3)
        R = np.column_stack((thick * np.sqrt(W / W.max()), W))
        ch.add("Head", kit.tube(P, R, K=K, normals=N, dome=2), color, finish, levels, "brow")


def iron_arms(ch, *, shoulder, elbow, phi, size, radii, arm_color, mitt_color, cuff_color, cuff_profile,
              cuff_at=.05, K=8):
    """Both arms reaching the wheel, pivoting at the visual shoulder (left authored, right mirrored).

    Like author_drivers.gloved_arms but with satin sleeves and a metal cuff. Returns the
    wrist, the hand frame, the forearm direction and the smoothed left hand parts by name.
    """
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    E = np.asarray(elbow, float)
    cages, wrist, M = fist(phi, 1.0, size)
    direction = norm(wrist - E)
    mid = S + (E - S) * .5 + np.array((.02, 0.0, -.012))
    arm = limb([S, mid, E, wrist - direction * .012], radii, samples=7, K=K, dome=1, ends=(True, False))
    ch.mirror_add(arm_pivot, arm, arm_color, "satin", 1, "arm")
    ch.mirror_add(arm_pivot, cuff(wrist - direction * cuff_at, direction, cuff_profile, K=10), cuff_color,
                  "metal", 1, "cuff")
    hands = {}
    for name, cage in cages:
        left, _ = ch.mirror_add(arm_pivot, cage, mitt_color, "satin", 0 if name == "core" else 1, name)
        hands[name] = left
    return wrist, M, direction, hands


def iron_legs(ch, color, boot_color, *, hip=.12, hip_y=.04, knee=(.13, .13, .22), foot=(.12, .03, .36),
              radii=(.095, .085, .07), boot=(.075, .062, .1), finish="satin"):
    """Thighs from the seat to the pedals and a boot on each foot (hidden in the kart tub)."""
    for side in (1.0, -1.0):
        leg = limb([(side * hip, hip_y, .02), (side * knee[0], knee[1], knee[2]),
                    (side * foot[0], foot[1], foot[2])], radii, samples=3, K=6, dome=0)
        ch.add("Body", leg, color, finish, 1, "leg")
        centre = np.array((side * foot[0], foot[1] - .02, foot[2] + .06))
        ch.add("Body", blob(centre, boot, n=1, bumps=[((0, .5, 1), .1, .5)]), boot_color, finish, 1, "boot")


# ---------------------------------------------------------------------------
# 8 Big Rivet: a towering cast-iron boiler golem trimmed in old gold. A blocky iron head
# with a heavy jaw, crowned by three short smokestacks that puff steam, an ember-lit
# furnace-grille grin, coal-glow eyes in brass portholes, valve-wheel ears, riveted gold
# hoops round a blackened boiler belly, a glowing firebox grate on his back and huge iron
# hands on the wheel.

RIVET_IRON_DARK = "#1b1e25"
RIVET_IRON = "#31353f"
RIVET_IRON_LIGHT = "#596071"
RIVET_IRON_EDGE = "#444b59"
RIVET_GOLD = "#e8b23a"
RIVET_GOLD_LIGHT = "#ffd970"
RIVET_SOOT = "#0d0d10"
RIVET_STEAM = "#f6f8fb"
RIVET_STEAM_LOW = "#c3cdd9"
RIVET_EMBER_DARK = "#4a0c05"
RIVET_EMBER_RED = "#c42a0c"
RIVET_EMBER_ORANGE = "#ff7a1a"
RIVET_EMBER_HOT = "#ffe066"
RIVET_EMBER_GLOW = "#9a3b16"
RIVET_GAUGE_FACE = "#f6f1e3"
RIVET_GAUGE_INK = "#2a2f3a"
RIVET_GAUGE_NEEDLE = "#e5332a"

RIVET_EYE = dict(rx=.039, ry=.053, power=2.2, lid=(.0075, .0075), lid_color=RIVET_GOLD,
                 sclera_color="#fff3cf", iris=(.028, .044, -.003, .001), iris_colors=("#e8440c", "#ffc93a"),
                 pupil=(.0125, .021, 0.0, 0.0), pupil_color="#240802", samples=28)

RIVET_MOUTH = [(-.088, .018), (-.05, .01), (0.0, .008), (.05, .01), (.088, .018),
               (.078, -.008), (.05, -.034), (0.0, -.044), (-.05, -.034), (-.078, -.008)]


def ember(uv, outline):
    """Furnace glow across a mouth decal: dark at the rim, white-hot low in the middle."""
    d = boundary_distance(uv, outline)
    depth = d / max(d.max(), 1e-9)
    y = uv[:, 1]
    low = 1 - (y - y.min()) / max(np.ptp(y), 1e-9)
    t = np.clip(.8 * depth ** .6 + .3 * low - .08, 0, 1)
    return gradient(t, [(0.0, RIVET_EMBER_DARK), (.3, RIVET_EMBER_RED), (.65, RIVET_EMBER_ORANGE),
                        (1.0, RIVET_EMBER_HOT)])


RIVET_FIREBOX = [(-.062, -.046), (0.0, -.05), (.062, -.046), (.068, -.005), (.056, .035), (.03, .054),
                 (0.0, .06), (-.03, .054), (-.056, .035), (-.068, -.005)]


def crown_stack(length):
    """Short smokestack profile [(radius, height)]: gold base flange, iron shaft, flared gold lip."""
    L = length
    return [(.028, -.03), (.043, -.008), (.045, .005), (.031, .02), (.029, L - .014), (.036, L - .005),
            (.044, L + .006), (.042, L + .014), (.032, L + .014), (.026, L)]


CROWN_TAGS = [1, 1, 1, 0, 1, 1, 1, 1, 2]


def furnace_grate(ch, pivot, frame, outline_points, bars, bar_r, rim_r, name):
    """Ember glow behind vertical gold bars, framed by a gold rim, on a decal frame."""
    outline = closed_spline(outline_points, 48)
    yc = (outline[:, 1].max() + outline[:, 1].min()) * .5
    glow, uv = pillow(frame, outline, height=.0008, bevel=.003, base=-.0015, rings=4, cluster=1.2,
                      center=(0.0, yc))
    ch.add_final(pivot, glow, "#ffffff", "eye", f"{name}_glow", vertex_colors=ember(uv, outline))
    P, N = frame(outward_2d(closed_spline(outline_points, 30), .002), .0015)
    ch.add(pivot, closed_tube(P, rim_r, K=6, normals=N), RIVET_GOLD, "metal", 0, f"{name}_rim")
    cages = []
    for x in bars:
        top, bottom = outline_span(outline, x)
        P, N = frame(np.column_stack((np.full(5, x), np.linspace(top + .003, bottom - .003, 5))), .002)
        cages.append(kit.tube(P, np.column_stack((np.full(5, bar_r[0]), np.full(5, bar_r[1]))), K=6,
                              normals=N, dome=1))
    ch.add(pivot, Geo.join(cages), RIVET_GOLD, "metal", 0, f"{name}_bar")


def big_rivet():
    ch = Character("big_rivet", "Big Rivet")
    C = np.array((0.0, .53, .05))
    H = np.array((0.0, .85, .03))

    # Head: a blocky boiler-plate head, flat on top and narrowing over a heavy jaw, authored
    # at the common skull size.
    dome = brute_head(C, (.214, .186, .2), exps=(3.4, 2.9, 3.0), taper=.2, jaw_wide=.12, jaw_jut=.14,
                      bumps=[((0, .3, 1), .03, .3), ((0, .1, -1), .02, .6)])
    head_color = vertical([(.36, RIVET_IRON_DARK), (.55, RIVET_IRON), (.73, RIVET_IRON_LIGHT)],
                          spots=[((.09, .48, .25), .045, RIVET_EMBER_GLOW, .3),
                                 ((-.09, .48, .25), .045, RIVET_EMBER_GLOW, .3)])
    skull = SkullMap(ch.add("Head", dome, head_color, "satin", 1, "dome"), C)

    # Coal-glow eyes in brass portholes under heavy gold brows.
    add_eyes(ch, skull, .27, .07, RIVET_EYE)
    for part in ch.parts:
        if part.name == "eye_lid":
            part.finishes = ["metal"]
    tube_brows(ch, skull, .27, .07, ((-.036, .072), (-.012, .082), (.016, .087), (.042, .08)),
               (.018, .024, .023, .015), RIVET_GOLD)

    # Furnace-grille grin: ember glow framed by a gold rim and three gold bars.
    furnace_grate(ch, "Head", skull.anchor(0.0, -.36), RIVET_MOUTH, (-.042, 0.0, .042), (.0052, .0066),
                  (.0045, .0068), "mouth")

    # Valve-wheel ears.
    p, n = skull.point(1.42, -.02)
    stem = kit.tube(np.array([p - n * .012, p + n * .03]), .016, K=8, ends=(False, False))
    mirrored_add(ch, "Head", stem, RIVET_IRON, "satin", 0, "ear_stem")
    mirrored_add(ch, "Head", valve_wheel(p + n * .036, n, .042, .0085, hub=.015, count=16), RIVET_GOLD,
                 "metal", 0, "ear_wheel")

    # A crown of three short smokestacks on the flat top, splayed a little, the middle one
    # tallest and puffing steam that trails back.
    stacks = []
    for x, length, lean in ((-.09, .05, -.22), (0.0, .074, 0.0), (.09, .05, .22)):
        p, _ = skull.surface.cast(C + np.array((x, .4, -.015)), np.array((0.0, -1.0, 0.0)), .6)
        d = norm((lean, 1.0, -.12))
        stacks.append(lathe(crown_stack(length), K=8, center=p - d * .004, turn=axis_to(d), tags=CROWN_TAGS))
        if x == 0.0:
            top = p + d * (length + .01)
    ch.add("Head", Geo.join(stacks), [RIVET_IRON, RIVET_GOLD, RIVET_SOOT], ["satin", "metal", "satin"], 1,
           "stack")
    puffs = Geo.join([
        blob(top + np.array((0.0, .025, -.01)), (.037, .029, .035), n=2, bumps=[((0, 1, 0), .08, .6)]),
        blob(top + np.array((.011, .051, -.044)), (.027, .022, .026), n=2),
        blob(top + np.array((.003, .068, -.074)), (.018, .016, .017), n=2)])
    steam = vertical([(top[1] + .005, RIVET_STEAM_LOW), (top[1] + .05, RIVET_STEAM)])
    ch.add("Head", puffs, steam, "satin", 1, "steam")

    # A riveted plate seam down the back of the head.
    P, N = zip(*[skull.point(pi, el) for el in np.linspace(1.08, -.5, 8)])
    P, N = np.array(P), np.array(N)
    ch.add("Head", kit.tube(P + N * .002, np.column_stack((np.full(8, .0065), np.full(8, .02))), K=6, normals=N,
                            dome=1), RIVET_IRON_EDGE, "satin", 1, "seam")
    seats = [skull.point(pi, el) for el in np.linspace(.92, -.32, 4)]
    ch.add("Head", rivet_cage([p + n * .008 for p, n in seats], [n for _, n in seats], .0095), RIVET_GOLD_LIGHT,
           "metal", 1, "rivet")

    # Boiler body: a riveted barrel with gold hoops, a collar flange and a neck stub.
    rows = [(-.01, .16, .13, -.03), (.03, .245, .205, -.01), (.10, .295, .25, .015), (.19, .312, .268, .025),
            (.28, .308, .262, .02), (.37, .298, .245, .005), (.45, .282, .222, -.012), (.52, .255, .195, -.022),
            (.575, .205, .16, -.025), (.615, .14, .115, -.022), (.64, .075, .065, -.02)]
    body = ch.add("Body", torso(rows, K=16, e=2.15),
                  vertical([(.02, RIVET_IRON_DARK), (.3, RIVET_IRON), (.6, RIVET_IRON_LIGHT)]), "satin", 1,
                  "torso")
    surface = kit.Surface(body)
    for y, cz in ((.13, .015), (.385, 0.0)):
        P, N = surface_loop(surface, y, (0.0, cz), 28)
        ch.add("Body", closed_tube(P + N * .004, (.012, .027), K=6, normals=N), RIVET_GOLD, "metal", 0, "band")
        P, N = surface_loop(surface, y, (0.0, cz), 6, phase=pi / 6)
        ch.add("Body", rivet_cage(P + N * .015, N, .013), RIVET_IRON_DARK, "metal", 1, "band_rivet")
    t = 2 * pi * np.arange(16) / 16
    loop = np.column_stack((np.cos(t) * .175, np.full(16, .625), np.sin(t) * .16 - .01))
    radial = norm(np.column_stack((np.cos(t) / .175, np.zeros(16), np.sin(t) / .16)))
    ch.add("Body", closed_tube(loop, (.042, .03), K=6, normals=radial), RIVET_GOLD, "metal", 1, "collar")
    ch.add("Body", lathe([(.12, .5), (.13, .56), (.13, .70), (.115, .78)], K=12, center=(0.0, 0.0, -.015)),
           RIVET_IRON_DARK, "satin", 0, "neck")

    # Pressure gauge on the upper chest.
    gframe = PlaneFrame(surface, (.1, .47, .25), (.32, .3, 1.0))
    face, _ = pillow(gframe, ellipse_outline(.046, .046, 28), height=.007, bevel=.004, base=.001, rings=2,
                     center=(0.0, 0.0))
    ch.add_final("Body", face, RIVET_GAUGE_FACE, "gloss", "gauge_face")
    P, N = gframe(circle(.049, 24), .006)
    ch.add("Body", closed_tube(P, (.0075, .008), K=6, normals=N), RIVET_GOLD, "metal", 0, "gauge_bezel")
    ticks = []
    for a in np.linspace(-.75 * pi, .75 * pi, 7):
        c = .032 * np.array((sin(a), cos(a)))
        g, _ = pillow(gframe, ellipse_outline(.0024, .0065, 8, center=c, tilt=-a), height=.0085, bevel=.0008,
                      base=.0066, rings=1, center=c)
        ticks.append(g)
    ch.add_final("Body", Geo.join(ticks), RIVET_GAUGE_INK, "gloss", "gauge_tick")
    d = np.array((sin(.3 * pi), cos(.3 * pi)))
    s = np.array((d[1], -d[0]))
    needle = densify([-.006 * d - .0032 * s, .031 * d - .0007 * s, .031 * d + .0007 * s, -.006 * d + .0032 * s], 3)
    g, _ = pillow(gframe, needle, height=.0095, bevel=.0008, base=.0076, rings=1, center=(0.0, 0.0))
    ch.add_final("Body", g, RIVET_GAUGE_NEEDLE, "gloss", "gauge_needle")
    P, N = gframe(np.zeros((1, 2)), .0085)
    ch.add("Body", seat_blob(P[0], N[0], (.0068, .0068, .0042), sink=.3, n=1), RIVET_GOLD, "metal", 1,
           "gauge_cap")

    # Firebox on the back: an arched ember-lit grate behind four gold bars, with rivets
    # round its frame, so the chase camera sees the fire inside.
    hframe = PlaneFrame(surface, (0.0, .27, -.3), (0.0, .12, -1.0))
    furnace_grate(ch, "Body", hframe, RIVET_FIREBOX, (-.039, -.013, .013, .039), (.0058, .0072), (.0075, .0095),
                  "firebox")
    P, N = hframe(outward_2d(closed_spline(RIVET_FIREBOX, 8), .016), .004)
    ch.add("Body", rivet_cage(P, N, .0085), RIVET_GOLD_LIGHT, "metal", 1, "rivet")

    # Arms: iron sleeves over heavy forearms, gold cuffs and huge iron hands on the wheel,
    # with domed shoulder caps riding on the arm pivots.
    shoulder = np.array((.29, .49, -.02))
    arm_color = vertical([(.1, RIVET_IRON), (.55, RIVET_IRON_LIGHT)])
    wrist, M, _direction, hands = iron_arms(
        ch, shoulder=shoulder, elbow=(.375, .265, .155), phi=1.01, size=(.112, .104, .124),
        radii=(.086, .084, .098, .104), arm_color=arm_color, mitt_color=RIVET_IRON_EDGE, cuff_color=RIVET_GOLD,
        cuff_profile=[(.098, 0.0), (.116, .01), (.12, .042), (.108, .056)])
    cap_centre = shoulder + np.array((.03, .032, 0.0))
    cap, _ = ch.mirror_add(arm_pivot, blob(cap_centre, (.138, .118, .128), n=3), arm_color, "satin", 1, "shoulder")
    cap_surface = kit.Surface(cap)
    seats = [cap_surface.seat(cap_centre + norm(v) * .05, norm(v))
             for v in ((.25, 1.0, .35), (.5, .85, -.15), (.75, .6, .3))]
    ch.mirror_add(arm_pivot, rivet_cage([p for p, _ in seats], [n for _, n in seats], .016), RIVET_GOLD_LIGHT,
                  "metal", 1, "rivet")
    palm = kit.Surface(hands["palm"])
    seats = [palm.seat(wrist + M[:, 0] * a + M[:, 2] * b + M[:, 1] * .1, M[:, 1])
             for a, b in ((-.04, .05), (0.0, .065), (.04, .05))]
    ch.mirror_add(arm_pivot, rivet_cage([p for p, _ in seats], [n for _, n in seats], .011), RIVET_GOLD_LIGHT,
                  "metal", 1, "rivet")

    iron_legs(ch, RIVET_IRON_DARK, RIVET_IRON)

    # Push the head to its giant size, low between the shoulders, turning inside the collar.
    ch.scale_parts(1.32, about=C, lift=H - C, pivots=("Head", "Eyes"))
    ch.pivots["Head"] = np.array((0.0, .70, .02))
    ch.ao_strength.update({"mouth_glow": .1, "firebox_glow": .1, "steam": .15, "gauge_face": .2, "stack": .3})
    ch.ao_cast_skip = ch.ao_cast_skip | {"steam"}
    return ch


# ---------------------------------------------------------------------------
# 13 Kernel: a sunny corn-cob racer. A tall golden cob head, straight columns of plump
# kernels round a smooth, freckled face low on the front; green husk leaves hanging from
# the crown like hair with a curl of corn silk on top; an orange buffalo-check flannel shirt
# under washed denim overalls with gold topstitching and steel buttons; tan work gloves and
# brown boots.

KERNEL_GOLD = "#ffbf1f"
KERNEL_GOLD_LIGHT = "#ffe27a"
KERNEL_GOLD_DARK = "#c46f00"
KERNEL_FACE = "#ffd75a"
KERNEL_FACE_LOW = "#f2b13a"
KERNEL_BLUSH = "#ff8f5a"
KERNEL_FRECKLE = "#c8661c"
KERNEL_HUSK = "#46a832"
KERNEL_HUSK_DARK = "#24701f"
KERNEL_HUSK_LIGHT = "#a6dc4e"
KERNEL_SILK = "#f3d98a"
KERNEL_SILK_TIP = "#b0622a"
KERNEL_BROW = "#2c6a1c"
KERNEL_STALK = "#9ccc48"
KERNEL_CHECK = ["#fbeacb", "#f08a2a", "#c4521a"]
KERNEL_DENIM = "#3d72c2"
KERNEL_DENIM_LOW = "#2a5398"
KERNEL_DENIM_DARK = "#24467f"
KERNEL_STITCH = "#f5b733"
KERNEL_STEEL = "#d5dbe3"
KERNEL_GLOVE = "#e0a35a"
KERNEL_GLOVE_CUFF = "#b8742f"
KERNEL_BOOT = "#6a3a1c"
KERNEL_SOLE = "#3a2414"

KERNEL_EYE = dict(rx=.035, ry=.056, tilt=-.03, power=2.1, lid=(0.0, .0085), lid_color="#2a4a12",
                  iris=(.024, .046, -.003, .005), iris_colors=("#14612a", "#62cf54"),
                  pupil=(.0118, .022, 0.0, .001), samples=28)

# Husk leaves hanging like hair: a broad pair parted down the back of the crown and a pair
# behind the temples, the tips curling clear, with kernels showing between them and the
# crown bare round the silk: ([(az, el, lift)] root to tip, widest half width, mirrored).
KERNEL_LEAVES = [
    ([(2.62, 1.2, -.008), (2.58, .98, .01), (2.5, .7, .018), (2.42, .42, .03), (2.36, .16, .048),
      (2.32, -.02, .075)], .06, True),
    ([(1.72, 1.16, -.008), (1.8, .92, .01), (1.86, .66, .018), (1.92, .42, .032), (1.96, .22, .06)], .05, True),
]


def cob_head(center, radius=.162, top=.275, bottom=.17, taper=.22, fullness=.75, squash=.94, cols=20, rows=13, sub=4,
             depth=.012, face=(.95, -.03, .66), bumps=(), blush=(), seed=13):
    """Corn-cob head built at final density (add it unsmoothed): straight columns of plump
    kernels over the crown, sides and back round a smooth face oval on the front.

    The profile is `top` / `bottom` tall above and below the centre, full in the flanks
    (cos ** fullness) and narrowing to a rounded crown by `taper`, an ear of corn rather than
    a ball. Each of the cols x rows kernels spans sub x sub quads, with grooves `depth` deep.
    face = (az half width, el centre, el half height) of the oval, bumps are blob() swells
    and blush [(az, el, width, amount)] warms both cheeks. Returns the geometry (tag 0
    kernels, 1 face), its vertex colours and the smooth surface under the kernels, for
    seating leaves.
    """
    C = np.asarray(center, float)
    # Rings at equal arc length up the profile, between poles under the chin and on the crown.
    phi = np.linspace(-pi / 2, pi / 2, 2001)
    r = radius * np.cos(phi) ** fullness * (1 - taper * kit.smoothstep(-.1, 1.3, phi))
    h = np.where(phi > 0, top, bottom) * np.sin(phi)
    arc = np.concatenate(([0.0], np.cumsum(np.hypot(np.diff(r), np.diff(h)))))
    count = rows * sub + 1
    s = np.linspace(0.0, arc[-1], count + 2)[1:-1]
    ring_r, ring_h = np.interp(s, arc, r), np.interp(s, arc, h)
    n = cols * sub
    a = 2 * pi * np.arange(n) / n
    rings = [C + np.column_stack((rr * np.sin(a), np.full(n, hh), rr * squash * np.cos(a)))
             for rr, hh in zip(ring_r, ring_h)]
    egg = kit.loft(rings, start_pole=C - (0.0, bottom, 0.0), end_pole=C + (0.0, top, 0.0))
    D = norm(egg.V - C)
    swell = np.ones(len(D))
    for direction, amount, width in bumps:
        swell += amount * np.exp(-(1 - D @ norm(direction)) / (width * width))
    egg = Geo(C + (egg.V - C) * swell[:, None], egg.F, egg.tags)

    # Kernel coordinates of every ring vertex, (u, v) across its kernel, then the two poles,
    # which close the grid in a groove.
    ring_index, col = np.divmod(np.arange(count * n), n)
    row = np.minimum(ring_index // sub, rows - 1)
    v = (ring_index - row * sub) / sub - .5
    u = (col % sub) / sub - .5
    ident = np.append(row * cols + col // sub, (0, 0))
    dome = np.append(((1 - np.abs(2 * u) ** 2.5) * (1 - np.abs(2 * v) ** 2.5)) ** .7, (0.0, 0.0))
    peak = np.append(1 - np.maximum(np.abs(2 * u), np.abs(2 * v)), (0.0, 0.0))
    size = np.append(np.clip(ring_r[ring_index] / (.8 * radius), .3, 1), (.3, .3))

    # The face oval stays smooth; the kernels rise round it.
    E = egg.V - C
    az = np.arctan2(E[:, 0], E[:, 2])
    el = np.arctan2(E[:, 1], np.hypot(E[:, 0], E[:, 2]))
    fa, fe, fh = face
    mask = kit.smoothstep(1.0, 1.3, np.hypot(az / fa, (el - fe) / fh))
    V = egg.V + egg.normals() * (mask * depth * size * (dome - .75))[:, None]
    tags = [int(mask[list(f)].mean() < .5) for f in egg.F]

    jitter = np.random.default_rng(seed).uniform(-1, 1, rows * cols)
    kernels = gradient(peak, [(0.0, KERNEL_GOLD_DARK), (.5, KERNEL_GOLD), (1.0, KERNEL_GOLD_LIGHT)])
    kernels = kernels * (1 + .07 * jitter[ident])[:, None]
    skin = gradient(el, [(-.65, KERNEL_FACE_LOW), (0.0, KERNEL_FACE)])
    for baz, bel, width, amount in blush:
        for side in (1.0, -1.0):
            w = (amount * np.exp(-(1 - norm(E) @ sph(side * baz, bel)) / (width * width)))[:, None]
            skin = skin * (1 - w) + kit.rgb(KERNEL_BLUSH) * w
    return Geo(V, egg.F, tags), kit.mix(skin, kernels, mask), egg


def husk_leaf(skull, controls, width, thick=.006, samples=16, K=8):
    """Husk leaf lying on a skull through controls [(az, el, lift)] from root to tip.

    The control directions are splined, so a leaf can cross the crown. The leaf is narrow at
    the buried root, widest a third of the way along and pointed at the tip; width is its
    widest half width. Returns the geometry and vertex colours: dark at the root and light
    at the tip, with a pale midrib and darker edges.
    """
    c = np.asarray(controls, float)
    d = norm(kit.catmull(sph(c[:, 0], c[:, 1]), samples))
    P, N = skull.points(np.arctan2(d[:, 0], d[:, 2]), np.arcsin(np.clip(d[:, 1], -1, 1)),
                        kit.resample(c[:, 2], samples))
    s = np.linspace(0.0, 1.0, samples)
    w = width * np.maximum((1 - s ** 2.2) ** .8 * (.45 + .55 * kit.smoothstep(0, .32, s)), .03)
    geo = kit.tube(P, np.column_stack((thick * (1 - .55 * s), w)), K=K, normals=N, ends=(False, True), dome=1)
    # Ring vertices (path rings, then the tip dome ring), then the root and tip poles.
    along = np.concatenate((np.repeat(np.append(s, 1.0), K), (0.0, 1.0)))
    angle = np.concatenate((np.tile(2 * pi * np.arange(K) / K, samples + 1), (0.0, 0.0)))
    colors = gradient(along, [(0.0, KERNEL_HUSK_DARK), (.45, KERNEL_HUSK), (1.0, KERNEL_HUSK_LIGHT)])
    rib = (.35 * np.cos(angle) ** 2)[:, None]
    colors = colors * (1 - rib) + kit.rgb(KERNEL_HUSK_LIGHT) * rib
    return geo, colors * (1 - .18 * np.sin(angle) ** 2)[:, None]


def silk_tuft(ch, skull, el=1.5, lift=.02, height=.06, sides=(-1.0, -.35, .35, 1.0)):
    """Strands of corn silk springing from the crown and curling back."""
    root, _ = skull.point(0.0, el, lift)
    strands = []
    for side in sides:
        h = height * (1 - .15 * abs(side))
        controls = root + np.array([(0.0, -.012, 0.0), (side * .006, .4 * h, -.004), (side * .014, .8 * h, -.012),
                                    (side * .02, h, -.03), (side * .022, .9 * h, -.046)])
        strands.append(kit.tube(kit.catmull(controls, 10), np.linspace(.0062, .0022, 10), K=6, ends=(False, True),
                                dome=1))
    ch.add("Head", Geo.join(strands), vertical([(root[1], KERNEL_SILK), (root[1] + height, KERNEL_SILK_TIP)]),
           "satin", 0, "silk")


def dots(ch, skull, specs, color, radius=.0058, finish="satin", name="freckle"):
    """Tiny raised dots [(az, el)] on the driver's left cheek and the right, as one part."""
    geos = []
    for az, el in specs:
        for side in (1.0, -1.0):
            geo, _ = pillow(skull.anchor(side * az, el), ellipse_outline(radius, radius * .86, 8), height=.0011,
                            bevel=.0016, base=-.0008, rings=1, cluster=1.0, center=(0.0, 0.0))
            geos.append(geo)
    ch.add_final("Head", Geo.join(geos), color, finish, name)


def strap(ch, surface, points, half_width, thickness, color, lift, samples=20, finish="matte", name="strap"):
    """Flat Body strap on a surface through control points; lift(s) sets its height along s in [0, 1].

    Returns the strap's line on the surface, its normals and lifts (to seat buttons on it).
    """
    path, normals = strap_path(surface, points, lift=0.0, samples=samples)
    h = lift(np.linspace(0.0, 1.0, len(path)))
    radii = np.column_stack((np.full(len(path), thickness), np.full(len(path), half_width)))
    ch.add("Body", kit.tube(path + normals * h[:, None], radii, K=8, normals=normals, ends=(False, False)), color,
           finish, 0, name)
    return path, normals, h


def kernel():
    ch = Character("kernel", "Kernel")
    C = np.array((0.0, .53, .05))

    # Cob head, authored at the common skull size: tall and narrow, kernels over the crown,
    # sides and back, glossy, round a satin face oval with round cheeks and a soft chin.
    geo, colors, egg = cob_head(C, bumps=[((.55, -.35, .8), .05, .3), ((-.55, -.35, .8), .05, .3),
                                          ((0, -.55, 1), .035, .45)], blush=[(.5, -.28, .11, .55)])
    ch.add_final("Head", geo, ["#ffffff", "#ffffff"], ["gloss", "satin"], "cob", vertex_colors=colors)
    skull = SkullMap(geo, C)
    smooth = SkullMap(egg, C)

    # Face: big green eyes under leaf-green brows, a kernel for a nose, an open smile and
    # freckles on blushing cheeks.
    add_eyes(ch, skull, .29, .06, KERNEL_EYE)
    brows(ch, skull, .29, .06, ((-.03, .078), (-.008, .086), (.016, .088), (.04, .079)), (.012, .016, .014, .008),
          KERNEL_BROW, height=.0075, bevel=.007)
    p, n = skull.point(0.0, -.13)
    ch.add("Head", skull_blob(skull, 0.0, -.13, (.026, .02, .016), sink=.42, n=2),
           shade(KERNEL_GOLD, spots=[(p + n * .03, .024, KERNEL_GOLD_LIGHT, .55)]), "gloss", 1, "nose")
    smile_mouth(ch, skull, -.35, SMILE, (1.1, 1.05))
    dots(ch, skull, [(.43, -.29), (.51, -.25), (.59, -.3), (.5, -.34)], KERNEL_FRECKLE)

    # Husk leaves hanging from the crown, and a curl of corn silk on top.
    for controls, width, mirror in KERNEL_LEAVES:
        leaf, leaf_colors = husk_leaf(smooth, controls, width)
        ch.add_final("Head", leaf, "#ffffff", "satin", "leaf", vertex_colors=leaf_colors)
        if mirror:
            ch.add_final("Head", leaf.mirrored(), "#ffffff", "satin", "leaf", vertex_colors=leaf_colors)
    silk_tuft(ch, smooth, el=1.52, height=.07)

    # Body: an orange buffalo-check flannel shirt (cream, orange and rust where the stripes
    # cross) under denim overalls: a bib with a pocket, gold topstitching on both.
    torso_geo = ch.add("Body", torso(BUILDS["middle"]["rows"], 12, tags=lambda i, j: 3 if i <= 2 else i % 2 + j % 2),
                       [*KERNEL_CHECK, KERNEL_DENIM], "matte", 1, "torso")
    body = kit.Surface(torso_geo)
    denim = vertical([(.17, KERNEL_DENIM_LOW), (.36, KERNEL_DENIM)])
    outline = rounded_polygon([(-.108, -.1), (.108, -.1), (.092, .085), (-.092, .085)], .02)
    bib = patch(ch, body, (0.0, .27, .2), (0.0, .12, 1.0), outline, denim, "matte", height=.006, name="bib")
    pocket = rounded_polygon([(-.046, -.048), (.046, -.048), (.046, .018), (-.046, .018)], .012)
    geo, _ = pillow(bib, pocket, height=.0098, bevel=.003, base=.004, rings=2, cluster=1.2, center=(0.0, -.015))
    ch.add_final("Body", geo, KERNEL_DENIM_DARK, "matte", "pocket")
    stitches = []
    for loop, inset, count, lift in ((outline, .009, 48, .0068), (pocket, .006, 28, .0106)):
        P, N = bib(even_loop(outward_2d(loop, -inset), count), lift)
        stitches.append(closed_tube(P, (.0016, .0022), K=4, normals=N))
    ch.add("Body", Geo.join(stitches), KERNEL_STITCH, "matte", 0, "stitch")

    # Straps from the bib over the shoulders, crossing at the back (the right one rides over
    # the left), fastened on the bib with steel buttons.
    left = [(.07, .33, .16), (.075, .375, .13), (.092, .425, .07), (.097, .442, -.01), (.09, .425, -.085),
            (.05, .36, -.135), (-.02, .28, -.165), (-.08, .2, -.17), (-.1, .16, -.165)]

    def on_bib(s):
        return .0025 + .0072 * (1 - kit.smoothstep(.04, .12, s))

    path, normals, lifts = strap(ch, body, left, .019, .004, denim, on_bib)
    s = np.linspace(0.0, 1.0, len(path))
    cross = s[np.argmin(np.abs(path[:, 0]) + 9 * (path[:, 2] > 0))]

    def over(s):
        return on_bib(s) + .0095 * np.exp(-((s - cross) / .1) ** 2)

    right = strap(ch, body, [(-x, y, z) for x, y, z in left], .019, .004, denim, over)
    buttons = [seat_blob(P[1] + N[1] * (h[1] + .004), N[1], (.016, .016, .007), sink=.3, n=2)
               for P, N, h in ((path, normals, lifts), right)]
    ch.add("Body", Geo.join(buttons), KERNEL_STEEL, "metal", 1, "button")

    collar(ch, "middle", KERNEL_CHECK[2], drop=.03, samples=9)
    limbs(ch, "middle", sleeve=list(KERNEL_CHECK), glove=KERNEL_GLOVE, pants=KERNEL_DENIM, shoe=KERNEL_BOOT,
          sole=KERNEL_SOLE, cuff_color=KERNEL_GLOVE_CUFF, sleeve_tags=lambda i, j: i % 2 + j % 2,
          glove_finish="satin", shoe_finish="satin")

    # Grow the cob to its chibi size; the neck is a green stalk rising out of the collar.
    finish_head(ch, "middle", KERNEL_STALK, scale=1.36, center=(0.0, .71, .03))
    for part in ch.parts:
        if part.pivot == "Body" and part.name == "neck":
            part.colors = [vertical([(.45, KERNEL_HUSK), (.62, KERNEL_STALK)])]
            part.finishes = ["satin"]
    ch.ao_strength.update({"cob": .25, "leaf": .3, "silk": .2})
    return ch


# ---------------------------------------------------------------------------
# 12 Boulder: a hulking grizzly prop forward. A big round head swelling into full jowls, small
# round ears, a cream muzzle under a broad glossy black nose, warm amber eyes under heavy
# brows; a humped back filling a hooped black-and-gold rugby jersey over black shorts; a
# chunky cream knit scarf barred gold and black, one fringed tail down his chest and the
# other flung back over his shoulder; huge dark paws on the wheel. The fur wears the "fur"
# finish (driver_fur.tres).

BOULDER_FUR = "#8c5530"
BOULDER_FUR_DARK = "#5a3318"
BOULDER_FUR_LIGHT = "#b8804a"
BOULDER_MUZZLE = "#f1d6aa"
BOULDER_MUZZLE_LOW = "#d8ad78"
BOULDER_EAR = "#dca679"
BOULDER_NOSE = "#1f1512"
BOULDER_NOSE_LIGHT = "#7a6158"
BOULDER_BROW = "#3a200e"
BOULDER_BLACK = "#24242b"
BOULDER_GOLD = "#f0b52e"
BOULDER_SHORTS = "#1c1c21"
BOULDER_SCARF = "#f2e2bb"
BOULDER_SCARF_LOW = "#d3bd92"

BOULDER_EYE = dict(rx=.034, ry=.047, tilt=-.05, power=2.1, lid=(0.0, .0095), lid_color="#3a1f0c",
                   iris=(.025, .041, -.003, .002), iris_colors=("#4a260c", "#c47a26"),
                   pupil=(.0125, .02, 0.0, 0.0), samples=28)

# Jersey rows (y, rx, rz, cz): a deep chest and a hump over the shoulders. Each band between
# rows is one hoop.
BOULDER_ROWS = [(-.01, .17, .14, -.03), (.03, .25, .21, -.005), (.08, .29, .25, .015), (.14, .315, .275, .03),
                (.20, .325, .282, .032), (.26, .322, .276, .024), (.32, .315, .268, .01),
                (.38, .305, .266, -.012), (.44, .29, .27, -.038), (.50, .265, .265, -.062),
                (.56, .225, .228, -.072), (.605, .16, .162, -.062), (.64, .085, .086, -.04)]

# Scarf tails, root (under the roll) to tip: one hanging off the side of the neck down the
# driver's left chest, clear of the middle so it never reads as a tie, the other flung back
# over the right shoulder and across the hump.
BOULDER_TAILS = [
    [(.125, .62, .125), (.16, .54, .19), (.19, .46, .235), (.208, .39, .26), (.218, .33, .272)],
    [(-.12, .665, .02), (-.15, .64, -.08), (-.135, .57, -.2), (-.105, .49, -.29), (-.075, .41, -.31),
     (-.055, .34, -.3), (-.045, .28, -.29)],
]


def scarf_tail(surface, points, width, thickness, samples=18, K=6):
    """Flat knitted scarf tail lying on a surface through control points, root to tip.

    Returns the cage (tag 0 cream, with gold (1), black (2), gold bars near the tip), the
    tip point and the tip's direction, across direction and surface normal.
    """
    path, normals = strap_path(surface, points, lift=0.0, samples=samples)
    path = path + normals * (thickness + .003)
    s = np.linspace(0.0, 1.0, samples)
    mid = (s[:-1] + s[1:]) / 2
    tags = np.select([mid < .6, mid < .68, mid < .74, mid < .82], [0, 1, 2, 1], 0)
    radii = np.column_stack((np.full(samples, thickness), np.full(samples, width)))
    geo = kit.tube(path, radii, K=K, normals=normals, ends=(False, True), dome=1, tags=list(tags))
    along = norm(path[-1] - path[-2])
    return geo, path[-1], along, norm(np.cross(along, normals[-1])), normals[-1]


def fringe(tip, along, across, normal, width, length, count=5, radius=.0065, K=6):
    """Strands hanging from a scarf tip across its width (a cage, use it unsmoothed)."""
    strands = []
    for k in np.linspace(-1.0, 1.0, count):
        root = tip - along * .012 + across * k * width * .72
        P = np.array([root, root + along * length * .5 + normal * .002, root + along * length])
        strands.append(kit.tube(P, radius * np.array((1.0, .9, .65)), K=K, dome=1))
    return Geo.join(strands)


def fur_arms(ch, *, shoulder, elbow, phi, size, radii, fur, paw, sleeve, K=8):
    """Both arms on the wheel: furry forearms out of hooped jersey sleeves and big paws.

    Pivots at the visual shoulder (left authored, right mirrored). sleeve is the [black,
    gold] hoop pair; the hem is the first. Returns the wrist and the hand frame.
    """
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    E = np.asarray(elbow, float)
    cages, wrist, M = fist(phi, 1.0, size)
    direction = norm(wrist - E)
    mid = S + (E - S) * .5 + np.array((.02, 0.0, -.012))
    arm = limb([S, mid, E, wrist - direction * .012], radii, samples=7, K=K, dome=1, ends=(True, False))
    ch.mirror_add(arm_pivot, arm, fur, "fur", 1, "arm")
    a, b = S - (E - S) * .1, S + (E - S) * .58
    P = a + np.outer(np.linspace(0.0, 1.0, 5), b - a)
    cover = ch.mirror_add(arm_pivot, kit.tube(P, np.linspace(.13, .118, 5), K=8, tags=[0, 1, 0, 1], ends=(True, False)),
                          sleeve, "matte", 1, "sleeve")
    d = norm(b - a)
    ch.mirror_add(arm_pivot, cuff(b - d * .012, d, [(.108, 0.0), (.127, .004), (.127, .03), (.11, .034)], K=16),
                  sleeve[0], "matte", 0, "hem")
    # The upper arms hide inside the sleeves; drop their buried faces.
    covers = [kit.Surface(geo) for geo in cover]
    drop_faces(ch, "arm", lambda V: covers[0].inside(V, .004) | covers[1].inside(V, .004))
    for name, cage in cages:
        ch.mirror_add(arm_pivot, cage, paw, "fur", 0 if name == "core" else 1, name)
    return wrist, M


def boulder():
    ch = Character("boulder", "Boulder")
    C = np.array((0.0, .53, .05))
    H = np.array((0.0, .84, .07))
    fur = vertical([(.36, BOULDER_FUR_LIGHT), (.47, BOULDER_FUR), (.72, BOULDER_FUR_DARK)])

    # Head, authored at the common skull size: broad and round, swelling into full jowls low
    # on the sides.
    head = blob(C, (.218, .19, .2), n=8, exps=(2.2, 2.3, 2.1),
                bumps=[((.8, -.3, .5), .07, .4), ((-.8, -.3, .5), .07, .4), ((.92, -.5, .05), .08, .32),
                       ((-.92, -.5, .05), .08, .32), ((0, .3, -1), .03, .6), ((0, .25, .95), .03, .3)])
    skull = SkullMap(ch.add("Head", head, fur, "fur", 1, "skull"), C)

    # Muzzle: a cream snout with a broad glossy nose, a dark line down to an open grin.
    MC = C + np.array((0.0, -.085, .155))
    snout = blob(MC, (.102, .074, .1), n=4, bumps=[((0, -.4, 1), .05, .5)])
    cream = vertical([(MC[1] - .06, BOULDER_MUZZLE_LOW), (MC[1] + .03, BOULDER_MUZZLE)])
    muzzle = SkullMap(ch.add("Head", snout, cream, "fur", 1, "muzzle"), MC)
    # Drop the faces each hides inside the other (the maps keep the whole surfaces).
    drop_faces(ch, "muzzle", lambda V: skull.surface.inside(V, .004))
    drop_faces(ch, "skull", lambda V: muzzle.surface.inside(V, .004))
    p, n = muzzle.point(0.0, .42)
    x = norm(np.cross(UP, n))
    y = np.cross(n, x)

    def widen(P):
        P = P.copy()
        P[:, 0] *= 1 + .22 * P[:, 1] / .03
        return P

    nose = blob(p + n * .012, (.045, .03, .03), n=3, turn=np.column_stack((x, y, n)), warp=widen)
    ch.add("Head", nose, shade(BOULDER_NOSE, spots=[(p + n * .03 + y * .016, .022, BOULDER_NOSE_LIGHT, .6)]), "gloss",
           1, "nose")
    P, N = muzzle.points(np.zeros(6), np.linspace(.26, -.24, 6), .001)
    ch.add("Head", kit.tube(P, .0045, K=6, normals=N, dome=1), BOULDER_NOSE, "satin", 0, "philtrum")
    smile_mouth(ch, muzzle, -.32, GRIN, (1.2, 1.0))

    # Warm amber eyes under heavy brows.
    add_eyes(ch, skull, .34, .17, BOULDER_EYE)
    tube_brows(ch, skull, .34, .17, ((-.036, .07), (-.012, .08), (.014, .084), (.04, .077)),
               (.022, .028, .026, .018), BOULDER_BROW, finish="fur", thick=.013)

    # Small round ears with pale insides.
    p, n = skull.point(.98, .74)
    F = norm(.5 * n + .5 * norm((.3, .1, 1.0)))
    ear_c = p + n * .028
    ear, _ = mirrored_add(ch, "Head", seat_blob(ear_c, F, (.064, .06, .03), sink=.5, n=3), fur, "fur", 1, "ear")
    frame = PlaneFrame(kit.Surface(ear), ear_c + F * .03, F)
    inner, _ = pillow(frame, ellipse_outline(.04, .036, 24, center=(0.0, -.006)), height=.0025, bevel=.006,
                      base=-.001, rings=3, center=(0.0, -.006))
    ch.add_final("Head", inner, BOULDER_EAR, "fur", "ear_inner")
    ch.add_final("Head", inner.mirrored(), BOULDER_EAR, "fur", "ear_inner")

    # Body: a hooped black-and-gold rugby jersey over a hump, black shorts below and a
    # furry neck stub inside the scarf.
    jersey = ch.add("Body", torso(BOULDER_ROWS, K=20, tags=lambda i, j: 2 if i < 2 else (i + 1) % 2),
                    [BOULDER_BLACK, BOULDER_GOLD, BOULDER_SHORTS], "matte", 1, "torso")
    body = kit.Surface(jersey)
    ch.add("Body", lathe([(.13, .54), (.14, .6), (.14, .72), (.12, .79)], K=12, center=(0.0, 0.0, -.005)),
           BOULDER_FUR_DARK, "fur", 0, "neck")

    # Chunky cream knit scarf: a thick roll round the neck, dipping in front, and two tails
    # barred gold-black-gold with gold fringes.
    t = 2 * pi * np.arange(18) / 18
    loop = np.column_stack((np.cos(t) * .195, .615 - .02 * np.sin(t), np.sin(t) * .195 - .012))
    radial = np.column_stack((np.cos(t), np.zeros(18), np.sin(t)))
    ch.add("Body", closed_tube(loop, (.052, .056), K=8, normals=radial),
           vertical([(.56, BOULDER_SCARF_LOW), (.66, BOULDER_SCARF)]), "matte", 1, "scarf")
    for points in BOULDER_TAILS:
        geo, tip, along, across, normal = scarf_tail(body, points, .05, .012)
        ch.add("Body", geo, [BOULDER_SCARF, BOULDER_GOLD, BOULDER_BLACK], "matte", 1, "scarf_tail")
        ch.add("Body", fringe(tip, along, across, normal, .05, .045), BOULDER_GOLD, "matte", 0, "fringe")

    # Arms: furry forearms out of hooped sleeves and huge dark paws.
    fur_arms(ch, shoulder=(.285, .5, -.035), elbow=(.37, .27, .15), phi=1.01, size=(.118, .108, .13),
             radii=(.09, .088, .1, .108), fur=vertical([(.2, BOULDER_FUR_DARK), (.42, BOULDER_FUR)]),
             paw=BOULDER_FUR_DARK, sleeve=[BOULDER_BLACK, BOULDER_GOLD])

    def legs(P):
        t = kit.smoothstep(.1, .13, np.asarray(P, float)[:, 2])[:, None]
        return kit.rgb(BOULDER_SHORTS) * (1 - t) + kit.rgb(BOULDER_FUR) * t

    iron_legs(ch, legs, BOULDER_FUR_DARK, finish="fur")

    # Push the head to its giant size, low between the shoulders, turning inside the scarf.
    ch.scale_parts(1.3, about=C, lift=H - C, pivots=("Head", "Eyes"))
    ch.pivots["Head"] = np.array((0.0, .71, .03))
    ch.ao_strength.update({"scarf": .3, "scarf_tail": .3, "fringe": .2, "muzzle": .15})
    return ch


# ---------------------------------------------------------------------------
# 14 Pip: a tiny owlet engineering student in soft slate-blue plumage. A big, broad head
# with feathery ear tufts; a cream two-lobed facial disc rimmed in dark slate round huge
# amber eyes and a little hooked beak; oversized brass goggles with sky-blue lenses pushed
# up on the brow, a leather strap with a brass buckle round the back of the head over rows
# of pale feather scallops; a yellow pencil tucked through the left ear tuft; a plump body
# with a cream belly barred in slate chevrons, wing arms with dark feather tips and orange
# feet. The plumage wears the "fur" finish (driver_fur.tres).

PIP_SLATE = "#6c82ae"
PIP_SLATE_DARK = "#3f4e78"
PIP_SLATE_LIGHT = "#93a4c7"
PIP_FEATHER_EDGE = "#bfd0f2"
PIP_CREAM = "#fdf3dc"
PIP_CREAM_LOW = "#ead6ad"
PIP_RIM = "#353f66"
PIP_BAR = "#6277a6"
PIP_BEAK = "#ffb52a"
PIP_BEAK_TIP = "#d8701a"
PIP_BRASS = "#e3ad46"
PIP_LENS = ("#e2fbff", "#3d9fe0")
PIP_STRAP = "#6e3c22"
PIP_PENCIL = ["#ff8aa5", "#d6dbe2", "#ffc81e", "#f2cd94", "#34343c"]
PIP_FEET = "#ffa726"

PIP_EYE = dict(rx=.053, ry=.056, power=2.0, lid=(.0042, .0052), lid_color="#2c3448", sclera_color="#fff1bd",
               iris=(.043, .046, 0.0, .001), iris_colors=("#e9800f", "#ffcf3a"), pupil=(.025, .027, 0.0, .001),
               highlights=((-.016, .018, .0095, .011), (.013, -.016, .0045, .0045)), samples=36)

# Body rows (y, rx, rz, cz): a plump egg, fullest low in front, with round shoulders the
# head settles into.
PIP_ROWS = [(-.005, .11, .1, -.025), (.03, .168, .152, -.012), (.09, .198, .18, .004), (.16, .208, .19, .014),
            (.235, .202, .184, .012), (.305, .186, .166, .002), (.365, .16, .142, -.008), (.41, .13, .116, -.006),
            (.45, .085, .076, 0.0)]

# Facial disc lobes (cx, cy, rx, ry) in metres round the eye line: one round each eye and
# one under the beak.
PIP_DISC = [(.072, .01, .1, .1), (-.072, .01, .1, .1), (0.0, -.056, .092, .074)]

# Belly chevrons (x, y) on the cream front.
PIP_BARS = [(-.045, .305), (.045, .305), (-.088, .24), (0.0, .245), (.088, .24), (-.05, .18), (.05, .18),
            (0.0, .12)]

# Ear tuft feathers: (fan angle toward the outside, length, half width, half thickness).
PIP_TUFT = [(.58, .055, .021, .013), (.04, .076, .025, .015), (-.44, .048, .019, .012)]

# Feather scallops on the back of the head below the strap: (elevation, count) per row.
PIP_SCALLOP_ROWS = [(.3, 5), (.12, 6), (-.06, 5)]
PIP_SCALLOP = [(-.021, .007), (-.013, -.002), (0.0, -.007), (.013, -.002), (.021, .007)]


def lobed_outline(lobes, count=72, sharp=10.0):
    """Closed 2D outline round a union of ellipses [(cx, cy, rx, ry)] that all contain the
    origin; the notches between lobes are softened (a p-norm of the exit distances)."""
    t = 2 * pi * np.arange(count) / count
    d = np.column_stack((np.cos(t), np.sin(t)))
    R = []
    for cx, cy, rx, ry in lobes:
        q = d / (rx, ry)
        c = np.array((cx / rx, cy / ry))
        a = (q * q).sum(1)
        b = q @ c
        R.append((b + np.sqrt(b * b - a * (c @ c - 1))) / a)
    r = (np.array(R) ** sharp).sum(0) ** (1 / sharp)
    return d * r[:, None]


def pencil(eraser, point, radius, K=6):
    """Hexagonal pencil cage from the eraser end to the point; add it unsmoothed. Tags:
    eraser 0, ferrule 1, paint 2, bare wood 3, lead 4."""
    A, B = np.asarray(eraser, float), np.asarray(point, float)
    s = np.array((0.0, .07, .078, .15, .158, .8, .955, 1.0))
    r = np.array((.86, .86, 1.07, 1.07, 1.0, 1.0, .3, .05)) * radius
    return kit.tube(A + np.outer(s, B - A), r, K=K, tags=[0, 1, 1, 2, 2, 3, 4], dome=1)


def feather_tuft(skull, az, el, feathers, lean, color, tip_color, sink=.012):
    """Owl ear tuft: a small fan of soft tapered feathers rising from a skull at (az, el),
    flat faces forward, tips curling outward. feathers = [(fan angle toward the outside,
    length, half width, half thickness)]; lean = (out, up, back) added to the surface normal
    for the fan's middle. Returns the cages and a vertex colour callable."""
    side = 1.0 if az > 0 else -1.0
    p, n = skull.point(az, el)
    d0 = norm(n + np.array((side * lean[0], lean[1], -lean[2])))
    f = norm(np.array((0.0, 0.0, 1.0)) - d0 * d0[2])
    out = np.cross(d0, f) * side
    cages = []
    for angle, length, w, th in feathers:
        d = norm(cos(angle) * d0 + sin(angle) * out)
        x = np.cross(d, f)

        def taper(P, length=length, w=w):
            P = P.copy()
            t = np.clip(P[:, 1] / length, 0, 1)
            P[:, 0] = P[:, 0] * (1 - .68 * t ** 1.3) + side * .5 * w * t * t
            P[:, 2] *= 1 - .5 * t
            return P

        cages.append(blob(p - n * sink + d * length * .45, (w, length, th), n=3, turn=np.column_stack((x, d, f)),
                          warp=taper))
    reach = max(length for _, length, _, _ in feathers) * 1.4

    def colors(P):
        t = np.clip((np.asarray(P, float) - p) @ d0 / reach, 0, 1)
        return gradient(t, [(.38, color), (1.0, tip_color)])

    return cages, colors


def wing_arms(ch, *, shoulder, elbow, phi, size, radii, feather, tip, K=8):
    """Both wing arms on the wheel: a feathered limb fading to dark tips and a feathered
    mitt, pivoting at the visual shoulder (left authored, right mirrored)."""
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    E = np.asarray(elbow, float)
    cages, wrist, M = fist(phi, 1.0, size)
    direction = norm(wrist - E)
    mid = S + (E - S) * .5 + np.array((.022, 0.0, -.014))
    arm = limb([S, mid, E, wrist - direction * .01], radii, samples=7, K=K, dome=1, ends=(True, False))
    ch.mirror_add(arm_pivot, arm, feather, "fur", 1, "arm")
    for name, cage in cages:
        ch.mirror_add(arm_pivot, cage, tip, "fur", 0 if name == "core" else 1, name)
    return wrist, M


def pip():
    ch = Character("pip", "Pip")
    C = np.array((0.0, .53, .05))
    H = np.array((0.0, .715, .03))

    # Head, authored at the common skull size: broad and a little boxy, flat in the face,
    # darker over the crown and the back, paler round the cheeks.
    head = blob(C, (.226, .2, .204), n=8, exps=(2.3, 2.3, 2.15),
                bumps=[((0, -.05, 1), -.035, .55), ((.75, -.45, .35), .03, .4), ((-.75, -.45, .35), .03, .4)])

    def plume(P):
        P = np.asarray(P, float)
        out = gradient(P[:, 1], [(.4, PIP_SLATE_LIGHT), (.56, PIP_SLATE), (.72, PIP_SLATE_DARK)])
        w = kit.smoothstep(.1, .2, P[:, 2] - C[2])[:, None] * .45
        return out * (1 - w) + kit.rgb(PIP_SLATE_LIGHT) * w

    skull = SkullMap(ch.add("Head", head, plume, "fur", 1, "skull"), C)

    # Facial disc: a cream two-lobed mask round the eyes, rimmed by a dark feather edge.
    frame = skull.anchor(0.0, -.02)
    outline = lobed_outline(PIP_DISC)
    disc, uv = pillow(frame, outline, height=.0022, bevel=.003, base=-.0008, rings=6, cluster=2.2,
                      center=(0.0, -.01))
    ch.add_final("Head", disc, "#ffffff", "fur", "disc",
                 vertex_colors=gradient(uv[:, 1], [(-.11, PIP_CREAM_LOW), (.02, PIP_CREAM)]))
    P, N = frame(even_loop(outward_2d(outline, .0015), 64), .0018)
    ch.add("Head", closed_tube(P, (.0042, .0062), K=6, normals=N), PIP_RIM, "fur", 0, "disc_rim")

    # Huge amber eyes and a little hooked beak.
    add_eyes(ch, skull, .32, -.02, PIP_EYE)
    p, n = skull.point(0.0, -.2)
    x = np.array((1.0, 0.0, 0.0))
    y = norm(np.cross(n, x))

    def hook(P):
        P = P.copy()
        t = np.clip(-P[:, 1] / .036, 0, 1)
        P[:, 0] *= 1 - .55 * t
        P[:, 2] -= .012 * t * t
        return P

    beak = blob(p + n * .006, (.022, .036, .026), n=3, turn=np.column_stack((x, y, n)), warp=hook,
                bumps=[((0, -.3, 1), .12, .5)])
    ch.add("Head", beak, vertical([(p[1] - .035, PIP_BEAK_TIP), (p[1] + .01, PIP_BEAK)]), "gloss", 1, "beak")

    # Feathery ear tufts on the top corners of the head, dark at the tips.
    for side in (1.0, -1.0):
        cages, colors = feather_tuft(skull, side * 1.0, .74, PIP_TUFT, (.35, .75, .1), PIP_SLATE, PIP_SLATE_DARK)
        for cage in cages:
            ch.add("Head", cage, colors, "fur", 1, "tuft")

    # Oversized brass goggles pushed up on the brow, the strap round the back of the head.
    goggles(ch, skull, .34, .68, rim=PIP_BRASS, lens=PIP_LENS, strap=PIP_STRAP, radius=.06, depth=.03, tilt=.3,
            strap_el=lambda a: .68 - .2 * (1 - cos(a)) / 2, strap_width=.016, K=12)

    # A brass buckle on the strap at the back of the head, and rows of pale feather
    # scallops below it so the head reads as plumage from the chase camera.
    frame = skull.anchor(pi, .48)
    loop = even_loop(rounded_polygon([(-.017, -.013), (.017, -.013), (.017, .013), (-.017, .013)], .005, 4), 28)
    P, N = frame(loop, .0085)
    ch.add("Head", closed_tube(P, (.0024, .0026), K=6, normals=N), PIP_BRASS, "metal", 0, "buckle")
    scallops = []
    for el, count in PIP_SCALLOP_ROWS:
        step = .05 / (skull.radius(pi, el) * cos(el))
        for k in range(count):
            geo, _ = ribbon(skull.anchor(pi + (k - (count - 1) / 2) * step, el), PIP_SCALLOP,
                            [.003, .0045, .005, .0045, .003], height=.0018, bevel=.0014, base=-.0008, across=2,
                            samples=9)
            scallops.append(geo)
    ch.add_final("Head", Geo.join(scallops), PIP_FEATHER_EDGE, "fur", "scallops")

    # A pencil tucked through the left ear tuft above the strap: the point forward beside
    # the goggles, the eraser end standing off the head behind the tuft.
    az, el = 1.15, .74
    M, n = skull.point(az, el, .0135)
    e_az = np.array((cos(az), 0.0, -sin(az)))
    e_el = np.array((-sin(az) * sin(el), cos(el), -cos(az) * sin(el)))
    axis = norm(-cos(.12) * e_az - sin(.12) * e_el - .1 * n)
    ch.add("Head", pencil(M - axis * .07, M + axis * .07, .011), PIP_PENCIL,
           ["satin", "metal", "gloss", "satin", "satin"], 0, "pencil")

    # Body: a plump slate egg with a cream belly barred in small chevrons.
    def plumage(P):
        P = np.asarray(P, float)
        out = gradient(P[:, 1], [(.04, PIP_SLATE_DARK), (.18, PIP_SLATE), (.42, PIP_SLATE_LIGHT)])
        w = np.exp(-(P[:, 0] / .12) ** 2 - ((P[:, 1] - .21) / .17) ** 2) * kit.smoothstep(.04, .15, P[:, 2])
        cream = gradient(P[:, 1], [(.06, PIP_CREAM_LOW), (.3, PIP_CREAM)])
        return out * (1 - w[:, None]) + cream * w[:, None]

    body = kit.Surface(ch.add("Body", torso(PIP_ROWS, K=16), plumage, "fur", 1, "torso"))
    bars = []
    for bx, by in PIP_BARS:
        frame = PlaneFrame(body, np.array((bx, by, .1)), np.array((bx * 2.5, 0.0, 1.0)))
        geo, _ = ribbon(frame, [(-.015, .007), (-.007, .0005), (0.0, -.003), (.007, .0005), (.015, .007)],
                        [.0035, .0048, .0052, .0048, .0035], height=.0016, bevel=.0014, base=-.0008, across=2,
                        samples=9)
        bars.append(geo)
    ch.add_final("Body", Geo.join(bars), PIP_BAR, "fur", "bars")
    ch.add("Body", lathe([(.1, .36), (.13, .42), (.13, .52), (.1, .58)], K=12, center=(0.0, 0.0, 0.0)),
           PIP_SLATE_LIGHT, "fur", 0, "neck")

    # Wing arms with dark feather-tip mitts on the wheel.
    wing_arms(ch, shoulder=(.15, .345, -.01), elbow=(.262, .2, .19), phi=1.01, size=(.094, .088, .1),
              radii=(.078, .07, .06, .052), feather=vertical([(.18, PIP_SLATE_DARK), (.36, PIP_SLATE)]),
              tip=PIP_SLATE_DARK)
    iron_legs(ch, PIP_SLATE, PIP_FEET, hip=.075, hip_y=.035, knee=(.09, .11, .21), foot=(.085, .03, .34),
              radii=(.064, .056, .046), boot=(.056, .04, .078), finish="fur")

    # Push the head to its big owlet size, settled into the shoulders.
    ch.scale_parts(1.5, about=C, lift=H - C, pivots=("Head", "Eyes"))
    ch.pivots["Head"] = np.array((0.0, .6, .01))
    ch.ao_strength.update({"disc": .15, "tuft": .25, "bars": .1, "pencil": .2, "scallops": .1, "buckle": .2})
    return ch


# ---------------------------------------------------------------------------
# 2 Sprocket: a little tin wind-up robot in cherry-red lithographed tin. A drum head lying
# on its side, its round navy screen ringed in chrome showing cyan pixel eyes, a pixel grin
# and pink pixel cheeks; chrome dial ears, a springy antenna with a yellow ball and a chrome
# back plate with speaker slots. A small tin barrel body with a cream chest plate carrying a
# brass gear badge and three indicator lights, a chrome waist band, ribbed chrome hose arms
# under red shoulder caps with cream mitts, and a brass wind-up key between the shoulder
# blades whose bow is a toothed gear ring.

SPROCKET_RED = "#e8352e"
SPROCKET_RED_DARK = "#a81f1f"
SPROCKET_RED_LIGHT = "#ff6a5a"
SPROCKET_CREAM = "#f6ead0"
SPROCKET_CREAM_LOW = "#dccba6"
SPROCKET_CHROME = "#cfd6df"
SPROCKET_CHROME_DARK = "#8a94a3"
SPROCKET_BRASS = "#e3ad46"
SPROCKET_SCREEN = "#1d2d4f"
SPROCKET_SCREEN_EDGE = "#0b1222"
SPROCKET_SHEEN = "#4d6aa8"
SPROCKET_PIXEL = "#7ff6ff"
SPROCKET_PIXEL_LOW = "#3fcfe8"
SPROCKET_GLINT = "#ffffff"
SPROCKET_BLUSH = "#ff6aa8"
SPROCKET_BALL = "#ffd23a"
SPROCKET_SLOT = "#262c3a"
SPROCKET_LIGHTS = ("#ff5a3c", "#ffd23a", "#4fe07a")

# Head drum profile [(radius, depth)] from the back face to the front face, revolved round
# the forward axis.
SPROCKET_DRUM = [(.1, -.128), (.148, -.124), (.172, -.116), (.186, -.104), (.192, -.089), (.194, -.05),
                 (.194, .05), (.192, .089), (.186, .104), (.172, .116), (.148, .124), (.1, .128)]

# Screen radius and pixel art on a .017 m grid, top row first: each eye (G is the white
# glint), the grin and a cheek.
SPROCKET_SCREEN_R = .128
SPROCKET_PITCH = .017
SPROCKET_EYE = [".XX.", "XGXX", "XXXX", "XXXX", ".XX."]
SPROCKET_GRIN = ["X....X", ".XXXX."]
SPROCKET_CHEEK = ["XX"]

# Chrome dial ear [(radius, height)] with the red knob on top (tags 0 dial, 1 knob).
SPROCKET_DIAL = [(.05, -.014), (.056, -.002), (.056, .01), (.05, .016), (.03, .019), (.03, .033), (.024, .041),
                 (.01, .043)]
SPROCKET_DIAL_TAGS = [0, 0, 0, 0, 1, 1, 1]

# Body rows (y, rx, rz, cz): a little tin barrel, straight-sided with rounded ends.
SPROCKET_ROWS = [(-.005, .1, .09, -.025), (.03, .148, .132, -.015), (.075, .166, .148, -.006),
                 (.15, .172, .154, 0.0), (.24, .172, .154, 0.0), (.31, .166, .147, -.004),
                 (.365, .145, .128, -.01), (.405, .108, .095, -.01), (.435, .065, .058, 0.0)]


class BulgedFrame:
    """A decal frame whose lift rises by bulge(uv): decals on a domed screen glass."""

    def __init__(self, frame, bulge):
        self.frame = frame
        self.bulge = bulge

    def __call__(self, uv, lift=0.0):
        uv = np.asarray(uv, float).reshape(-1, 2)
        return self.frame(uv, np.broadcast_to(np.asarray(lift, float), (len(uv),)) + self.bulge(uv))


def gear_outline(root, tip, teeth, per_tooth=6):
    """Closed 2D gear outline with flat-topped teeth, a root gap on the +x axis."""
    t = 2 * pi * np.arange(teeth * per_tooth) / (teeth * per_tooth)
    w = np.clip(1.8 * np.cos(teeth * (t - pi / teeth)) + .45, 0.0, 1.0)
    r = root + (tip - root) * w
    return np.column_stack((np.cos(t) * r, np.sin(t) * r))


def gear_ring(center, normal, axis, inner, root, tip, teeth, thick, per_tooth=5):
    """Flat toothed ring facing `normal` (a key bow) as a closed cage; `axis` lies in its
    plane and points at a root gap."""
    n = norm(normal)
    a = norm(np.asarray(axis, float) - np.dot(axis, n) * n)
    b = np.cross(n, a)
    outline = gear_outline(root, tip, teeth, per_tooth)
    t = np.arctan2(outline[:, 1], outline[:, 0])
    hole = np.column_stack((np.cos(t), np.sin(t))) * inner
    M = len(outline)

    def place(Q, h):
        return center + np.outer(Q[:, 0], a) + np.outer(Q[:, 1], b) + n * h

    V = np.vstack([place(outline, thick / 2), place(outline, -thick / 2), place(hole, -thick / 2),
                   place(hole, thick / 2)])
    F = [(k * M + i, (k + 1) % 4 * M + i, (k + 1) % 4 * M + (i + 1) % M, k * M + (i + 1) % M)
         for k in range(4) for i in range(M)]
    return Geo(V, F).outward()


def pixel_cells(rows, center, pitch):
    """Pixel art rows (top first) as [(u, v, char)] cell centres round `center`."""
    h, w = len(rows), max(len(r) for r in rows)
    return [(center[0] + (i - (w - 1) / 2) * pitch, center[1] + ((h - 1) / 2 - j) * pitch, c)
            for j, row in enumerate(rows) for i, c in enumerate(row) if c != "."]


def pixels(frame, cells, size, height=.0034, base=.0012, corner=.0034):
    """Raised square pixels with rounded corners at cell centres, as one decal."""
    half = size / 2
    geos = []
    for u, v, _ in cells:
        outline = rounded_polygon([(u - half, v - half), (u + half, v - half), (u + half, v + half),
                                   (u - half, v + half)], corner, 2)
        geo, _ = pillow(frame, outline, height=height, bevel=.0011, base=base, rings=2, cluster=3.0,
                        center=(u, v))
        geos.append(geo)
    return Geo.join(geos)


def axial_loop(surface, center, depth, count):
    """Points and normals round a forward-facing drum at `depth` in front of its centre."""
    P, N = [], []
    for t in 2 * pi * np.arange(count) / count:
        d = np.array((sin(t), cos(t), 0.0))
        p, n = surface.cast(center + np.array((0.0, 0.0, depth)) + d * .5, -d, .6)
        P.append(p)
        N.append(n)
    return np.array(P), np.array(N)


def hose_arms(ch, *, shoulder, elbow, phi, size, radii, ribs, hose, mitt, cuff_color, cap, K=6):
    """Both arms on the wheel: a ribbed chrome hose under a round tin shoulder cap, a chrome
    cuff and a mitt, pivoting at the visual shoulder (left authored, right mirrored)."""
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    E = np.asarray(elbow, float)
    cages, wrist, M = fist(phi, 1.0, size)
    direction = norm(wrist - E)
    mid = S + (E - S) * .5 + np.array((.02, 0.0, -.012))
    count = 2 * ribs + 1
    P = kit.catmull(np.array([S, mid, E, wrist - direction * .02]), count)
    R = np.linspace(radii[0], radii[1], count) * np.where(np.arange(count) % 2 == 0, 1.0, .82)
    ch.mirror_add(arm_pivot, kit.tube(P, R, K=K, dome=1), hose, "metal", 1, "arm")
    ch.mirror_add(arm_pivot, cuff(wrist - direction * .046, direction,
                                  [(.046, 0.0), (.054, .007), (.055, .028), (.047, .036)], K=8),
                  cuff_color, "metal", 1, "cuff")
    for name, cage in cages:
        ch.mirror_add(arm_pivot, cage, mitt, "satin", 0 if name == "core" else 1, name)
    ch.mirror_add(arm_pivot, blob(S + np.array((.014, .018, 0.0)), (.07, .064, .068), n=2), cap, "gloss", 1,
                  "shoulder")
    return wrist, M


def sprocket():
    ch = Character("sprocket", "Sprocket")
    C = np.array((0.0, .53, .05))
    H = np.array((0.0, .72, .03))

    # Head: a red tin drum lying on its side, authored at the common skull size, a touch
    # wider than tall and lighter on top.
    drum = lathe(SPROCKET_DRUM, K=24, center=C, sz=1.04, turn=axis_to((0.0, 0.0, 1.0)))
    tin_head = vertical([(C[1] - .19, SPROCKET_RED_DARK), (C[1] - .02, SPROCKET_RED),
                         (C[1] + .17, SPROCKET_RED_LIGHT)])
    skull = SkullMap(ch.add("Head", drum, tin_head, "gloss", 1, "skull"), C)

    # Chrome trim round both lids of the drum.
    for depth in (.11, -.11):
        P, N = axial_loop(skull.surface, C, depth, 36)
        ch.add("Head", closed_tube(P + N * .003, (.0062, .0085), K=6, normals=N), SPROCKET_CHROME, "metal", 0,
               "trim")

    # The screen: domed navy glass in a chrome bezel, with a soft sheen at the top left.
    sf = PlaneFrame(skull.surface, C + np.array((0.0, 0.0, .3)), np.array((0.0, 0.0, 1.0)))
    R = SPROCKET_SCREEN_R

    def dome(uv):
        return .0075 * np.clip(1 - (np.linalg.norm(uv, axis=1) / R) ** 2, 0.0, 1.0)

    glass = BulgedFrame(sf, dome)
    screen, uv = pillow(glass, circle(R, 64), height=.002, bevel=.006, base=-.001, rings=6, cluster=2.0,
                        center=(0.0, 0.0))
    ch.add_final("Head", screen, "#ffffff", "eye", "screen",
                 vertex_colors=gradient(np.linalg.norm(uv, axis=1), [(.06, SPROCKET_SCREEN),
                                                                     (R, SPROCKET_SCREEN_EDGE)]))
    sheen, _ = ribbon(glass, [(-.094, .03), (-.083, .058), (-.062, .083), (-.036, .097)],
                      [.0025, .0065, .0065, .0025], height=.0032, bevel=.0015, base=.0012, across=2, samples=12)
    ch.add_final("Head", sheen, SPROCKET_SHEEN, "eye", "sheen")
    P, N = sf(circle(R + .0035, 48), .0022)
    ch.add("Head", closed_tube(P, (.0072, .0105), K=6, normals=N), SPROCKET_CHROME, "metal", 0, "bezel")

    # Pixel face: cyan eyes with a white glint (on the Eyes pivot so they blink), a pixel
    # grin and pink cheeks.
    size = SPROCKET_PITCH * .8
    eye_cells = (pixel_cells(SPROCKET_EYE, (.052, .022), SPROCKET_PITCH)
                 + pixel_cells(SPROCKET_EYE, (-.052, .022), SPROCKET_PITCH))
    lit = [c for c in eye_cells if c[2] == "X"]
    ch.add_final("Eyes", pixels(glass, lit, size), vertical([(C[1] - .03, SPROCKET_PIXEL_LOW),
                                                              (C[1] + .02, SPROCKET_PIXEL)]), "eye", "pixel")
    ch.add_final("Eyes", pixels(glass, [c for c in eye_cells if c[2] == "G"], size, height=.0038), SPROCKET_GLINT,
                 "eye", "glint")
    P, _ = sf(np.array([(0.0, .022)]), dome(np.array([(0.0, .022)])) + .003)
    ch.eyes_center = P[0]
    ch.add_final("Head", pixels(glass, pixel_cells(SPROCKET_GRIN, (0.0, -.056), SPROCKET_PITCH), size),
                 SPROCKET_PIXEL, "eye", "grin")
    cheeks = (pixel_cells(SPROCKET_CHEEK, (.098, -.03), SPROCKET_PITCH)
              + pixel_cells(SPROCKET_CHEEK, (-.098, -.03), SPROCKET_PITCH))
    ch.add_final("Head", pixels(glass, cheeks, size), SPROCKET_BLUSH, "eye", "cheek")

    # Chrome dial ears with red knobs.
    p, n = skull.point(pi / 2, 0.0)
    mirrored_add(ch, "Head", lathe(SPROCKET_DIAL, K=12, center=p - n * .004, turn=axis_to(n),
                                   tags=SPROCKET_DIAL_TAGS, radial=lambda t: 1 + .035 * np.cos(8 * t)),
                 [SPROCKET_CHROME, SPROCKET_RED], ["metal", "gloss"], 1, "ear")

    # A springy antenna off the top, leaning out to the driver's left, with a yellow ball.
    top, _ = skull.surface.cast(C + np.array((.06, .4, -.03)), np.array((0.0, -1.0, 0.0)), .6)
    up = norm((.2, 1.0, -.14))
    side = norm(np.cross(up, (0.0, 0.0, 1.0)))
    fore = np.cross(side, up)
    ch.add("Head", lathe([(.02, -.008), (.022, .004), (.017, .012), (.008, .014)], K=10, center=top,
                         turn=axis_to(up)), SPROCKET_CHROME, "metal", 1, "antenna_base")
    t = np.linspace(0.0, 1.0, 43)
    coil = (top + np.outer(.012 + .03 * t, up) + .0105 * (np.outer(np.cos(7 * pi * t), side)
                                                          + np.outer(np.sin(7 * pi * t), fore)))
    ch.add("Head", kit.tube(coil, .0032, K=6, dome=1), SPROCKET_CHROME, "metal", 0, "spring")
    s0 = top + up * .04
    rod = kit.catmull(np.array([s0, s0 + up * .035 + side * .004, s0 + up * .07 + side * .002 - fore * .004,
                                s0 + up * .088]), 8)
    ch.add("Head", kit.tube(rod, .0045, K=6, dome=1), SPROCKET_CHROME, "metal", 1, "antenna")
    ch.add("Head", blob(s0 + up * .108, (.022, .022, .022), n=2), SPROCKET_BALL, "gloss", 1, "ball")

    # Back plate: a chrome disc with three speaker slots and four brass screws.
    bf = PlaneFrame(skull.surface, C + np.array((0.0, 0.0, -.3)), np.array((0.0, 0.0, -1.0)))
    plate, uv = pillow(bf, circle(.086, 48), height=.003, bevel=.003, base=-.001, rings=3, cluster=2.0,
                       center=(0.0, 0.0))
    ch.add_final("Head", plate, "#ffffff", "metal", "back_plate",
                 vertex_colors=gradient(uv[:, 1], [(-.086, SPROCKET_CHROME_DARK), (.086, SPROCKET_CHROME)]))
    slots = []
    for y in (.026, 0.0, -.026):
        geo, _ = ribbon(bf, [(-.05, y), (-.025, y), (0.0, y), (.025, y), (.05, y)], [.004, .0085, .0085, .0085, .004],
                        height=.0044, bevel=.002, base=.0018, across=2, samples=11)
        slots.append(geo)
    ch.add_final("Head", Geo.join(slots), SPROCKET_SLOT, "satin", "slot")
    P, N = bf(circle(.068, 4, pi / 4), .003)
    ch.add("Head", rivet_cage(P, N, .0085), SPROCKET_BRASS, "metal", 1, "screw")

    # Body: a red tin barrel with a cream chest plate, a brass gear badge, three lights and a
    # chrome waist band.
    body = kit.Surface(ch.add("Body", torso(SPROCKET_ROWS, K=16, e=2.2),
                              vertical([(.02, SPROCKET_RED_DARK), (.2, SPROCKET_RED), (.4, SPROCKET_RED_LIGHT)]),
                              "gloss", 1, "torso"))
    pf = PlaneFrame(body, (0.0, .245, .2), (0.0, .08, 1.0))
    outline = rounded_polygon([(-.072, -.058), (.072, -.058), (.072, .058), (-.072, .058)], .022, 5)
    geo, uv = pillow(pf, outline, height=.0032, bevel=.003, base=-.001, rings=4, cluster=2.2, center=(0.0, 0.0))
    ch.add_final("Body", geo, "#ffffff", "satin", "chest_plate",
                 vertex_colors=gradient(uv[:, 1], [(-.058, SPROCKET_CREAM_LOW), (.03, SPROCKET_CREAM)]))
    geo, _ = pillow(pf, gear_outline(.024, .032, 10) + (0.0, .014), height=.0066, bevel=.002, base=.002, rings=3,
                    cluster=2.0, center=(0.0, .014))
    ch.add_final("Body", geo, SPROCKET_BRASS, "metal", "badge")
    geo, _ = pillow(pf, circle(.0095, 16) + (0.0, .014), height=.0078, bevel=.0015, base=.0052, rings=2, cluster=2.0,
                    center=(0.0, .014))
    ch.add_final("Body", geo, SPROCKET_RED, "gloss", "badge_hub")
    for x, color in zip((-.032, 0.0, .032), SPROCKET_LIGHTS):
        geo, _ = pillow(pf, circle(.0075, 16) + (x, -.035), height=.0058, bevel=.002, base=.002, rings=2,
                        cluster=2.0, center=(x, -.035))
        ch.add_final("Body", geo, color, "eye", "light")
    P, N = pf(np.array([(-.058, .044), (.058, .044), (-.058, -.044), (.058, -.044)]), .003)
    ch.add("Body", rivet_cage(P, N, .0058), SPROCKET_CHROME, "metal", 1, "rivet")
    P, N = surface_loop(body, .09, (0.0, -.004), 28)
    ch.add("Body", closed_tube(P + N * .004, (.0085, .016), K=6, normals=N), SPROCKET_CHROME, "metal", 0, "band")
    ch.add("Body", lathe([(.058, .37), (.068, .395), (.058, .415), (.068, .435), (.058, .455), (.068, .475),
                          (.06, .5)], K=10, center=(0.0, 0.0, -.005)), SPROCKET_CHROME, "metal", 1, "neck")

    # The wind-up key between the shoulder blades: a brass gear plate, a shaft and collar,
    # and a bow shaped like a toothed gear ring. A key straight out of the back shows the
    # chase camera only its edge, so this one points up and back at a jaunty 40 degrees with
    # its bow rolled nearly flat: the chase camera sees the ring face, the side views its teeth.
    kf = PlaneFrame(body, (0.0, .3, -.2), (0.0, .12, -1.0))
    geo, _ = pillow(kf, gear_outline(.038, .048, 10), height=.0045, bevel=.0025, base=-.001, rings=3, cluster=2.0,
                    center=(0.0, 0.0))
    ch.add_final("Body", geo, SPROCKET_BRASS, "metal", "key_plate")
    P, _ = kf(np.zeros((1, 2)), .0045)
    d = norm((0.0, .84, -1.0))
    shaft = kit.tube(np.array([P[0] - d * .012, P[0] + d * .056]), .012, K=8, ends=(False, True), dome=1)
    collar = lathe([(.018, -.007), (.024, -.0045), (.025, 0.0), (.024, .0045), (.018, .007)], K=10,
                   center=P[0] + d * .046, turn=axis_to(d))
    roll = 1.25
    face = np.array((1.0, 0.0, 0.0)) * cos(roll) + np.array((0.0, d[2], -d[1])) * sin(roll)
    bow = gear_ring(P[0] + d * .11, face, -d, .033, .059, .075, 8, .018, per_tooth=4)
    ch.add("Body", Geo.join([shaft, collar, bow]), SPROCKET_BRASS, "metal", 1, "key")

    # Ribbed chrome hose arms under red shoulder caps, cream mitts on the wheel, chrome legs
    # and red boots.
    hose_arms(ch, shoulder=(.145, .345, -.01), elbow=(.258, .2, .19), phi=1.01, size=(.09, .085, .099),
              radii=(.056, .046), ribs=9, hose=vertical([(.15, SPROCKET_CHROME_DARK), (.36, SPROCKET_CHROME)]),
              mitt=SPROCKET_CREAM, cuff_color=SPROCKET_CHROME, cap=SPROCKET_RED)
    iron_legs(ch, SPROCKET_CHROME, SPROCKET_RED, hip=.075, hip_y=.035, knee=(.09, .11, .21), foot=(.085, .03, .34),
              radii=(.058, .052, .044), boot=(.056, .042, .078), finish="metal")
    for part in ch.parts:
        if part.name == "boot":
            part.finishes = ["gloss"]

    # Push the head to its big size, settled onto the neck.
    ch.scale_parts(1.38, about=C, lift=H - C, pivots=("Head", "Eyes"))
    ch.pivots["Head"] = np.array((0.0, .6, .015))
    ch.ao_strength.update({"screen": .1, "pixel": .05, "glint": .05, "grin": .05, "cheek": .05, "sheen": .05,
                           "chest_plate": .15, "badge": .2, "light": .1, "back_plate": .2, "slot": .1,
                           "trim": .2, "bezel": .2, "key": .25})
    return ch


# ---------------------------------------------------------------------------
# 1 Lottie: a bubbly pink axolotl racer. A broad, glossy pink head with a wide smile, big
# plum eyes, blushing cheeks and soft freckles over the crown; three feathery magenta gill
# fronds fanning from each side of the head, fringed along their upper edges; a teal sun
# visor piped in white with a white strap tab at the back; a teal racing jacket with a
# magenta chest stripe, a chrome zip, a white collar and a white number roundel on the
# back; pink hands, dark teal trousers and white trainers with magenta soles.

LOTTIE_PINK = "#ff9ec4"
LOTTIE_PINK_LIGHT = "#ffd3e3"
LOTTIE_PINK_DEEP = "#f27bab"
LOTTIE_BLUSH = "#ff6f9c"
LOTTIE_GILL = "#d81b84"
LOTTIE_GILL_TIP = "#ff5cbf"
LOTTIE_GILL_FRINGE = "#ff8fd9"
LOTTIE_SPECKLE = "#e8689c"
LOTTIE_TEAL = "#16b5b0"
LOTTIE_TEAL_LOW = "#0f8f8c"
LOTTIE_TEAL_DARK = "#0b5f62"
LOTTIE_WHITE = "#f7fbfb"
LOTTIE_MAGENTA = "#e0228f"
LOTTIE_CHROME = "#d5dbe3"

LOTTIE_EYE = dict(rx=.04, ry=.05, tilt=-.04, power=2.1, lid=(.002, .0085), lid_color="#5a1d4a",
                  lashes=((.3, .009, .2), (.65, .007, .17)), iris=(.03, .041, -.002, .004),
                  iris_colors=("#4b1f7a", "#b068e0"), pupil=(.0145, .021, 0.0, .001), samples=28)

# Gill fronds on the driver's left (mirrored): (azimuth, elevation, fan angle up from level,
# length, half width), top to bottom.
LOTTIE_GILLS = [(1.5, .3, .8, .16, .036), (1.62, .1, .15, .15, .036), (1.68, -.1, -.5, .12, .032)]

# A wide, shallow axolotl smile whose corners tuck up into the cheeks (outline, unused upper
# teeth, tongue ellipse), in the SMILE preset layout.
LOTTIE_SMILE = ([(-.084, .016), (-.058, .006), (-.03, .002), (0.0, .0015), (.03, .002), (.058, .006), (.084, .016),
                 (.07, -.002), (.046, -.017), (.022, -.026), (0.0, -.029), (-.022, -.026), (-.046, -.017),
                 (-.07, -.002)],
                SMILE[1], (.03, .012, 0.0, -.021))

# Soft deeper-pink freckles on the crown and the back of the head, as directions from the
# head centre (with the radius of each).
LOTTIE_SPECKLES = [((.12, .8, -.58), .02), ((-.3, .62, -.72), .022), ((.46, .45, -.76), .019),
                   ((-.08, .28, -.96), .021), ((.27, .12, -.96), .017), ((-.5, .18, -.85), .019),
                   ((.55, .78, -.28), .017), ((-.42, .86, -.2), .018)]


def lottie_rim(a):
    """Sun visor line on the skull: just above the eyes at the front, a little higher behind."""
    return .52 + .06 * (1 - cos(a)) / 2


def gill_frond(skull, az, el, angle, length, width, samples=21, K=4):
    """Feathery gill frond from a skull point: a flat, tapering stalk fanning out and back
    from the side of the head with its tip curling up, flat faces front and back, and a
    fringe of five rounded lobes along its upper edge (one every fourth sample, so smoothing
    keeps them). Returns the cage and the stalk's centre line."""
    p, n = skull.point(az, el)
    out = norm(np.array((n[0], 0.0, n[2])))
    d = norm(out * cos(angle) + UP * sin(angle) + np.array((0.0, 0.0, -.45)))
    curl = norm(UP + np.array((0.0, 0.0, -.6)))
    t = np.linspace(0.0, 1.0, samples)
    P = p - n * .012 + np.outer(t * length, d) + np.outer(t * t * length * .3, curl)
    T = norm(np.gradient(P, axis=0))
    f = np.tile((0.0, 0.0, 1.0), (samples, 1))
    N = norm(f - (f * T).sum(1)[:, None] * T)
    B = np.cross(T, N)
    # Sections stay square to the stalk while their centres ride up by half the fringe, so the
    # lower edge runs straight and only the upper edge swells into lobes.
    lobe = np.array((0.0, .7, 1.0, .7))[np.arange(samples) % 4]
    fringe = width * (1 - .55 * t) * 1.25 * lobe
    centre = P - B * (fringe / 2)[:, None]
    thick = (.011 - .005 * t) * (.82 + .18 * lobe)
    half = width * (1 - .5 * t) * .5 + fringe / 2
    rings = [kit.ring(centre[i], N[i], B[i], thick[i], half[i], K) for i in range(samples)]
    rings.append(kit.ring(centre[-1] + T[-1] * half[-1] * .64, N[-1], B[-1], thick[-1] * .71, half[-1] * .71, K))
    cage = kit.loft(rings, True, True, start_pole=P[0] - T[0] * thick[0], end_pole=centre[-1] + T[-1] * half[-1] * .9)
    return cage, P


def lottie():
    ch = Character("lottie", "Lottie")
    C = np.array((0.0, .53, .05))

    # Head, authored at the common skull size: broad and soft with a wide muzzle, glossy
    # pink, paler low on the face and deeper on the crown, with blushing cheeks and a few
    # soft freckles over the crown and the back.
    radii = np.array((.236, .19, .205))
    freckles = [(C + norm(np.asarray(d, float)) / np.linalg.norm(norm(np.asarray(d, float)) / radii), r,
                 LOTTIE_SPECKLE, .42) for d, r in LOTTIE_SPECKLES]
    head = blob(C, tuple(radii), n=8, exps=(2.25, 2.35, 2.1),
                bumps=[((0, -.5, 1), .03, .5), ((.8, -.35, .45), .035, .4), ((-.8, -.35, .45), .035, .4),
                       ((0, .3, -1), .02, .5)])
    skin = vertical([(.4, LOTTIE_PINK_LIGHT), (.55, LOTTIE_PINK), (.7, LOTTIE_PINK_DEEP)],
                    spots=[((.105, .47, .225), .045, LOTTIE_BLUSH, .55), ((-.105, .47, .225), .045, LOTTIE_BLUSH, .55)]
                    + freckles)
    skull = SkullMap(ch.add("Head", head, skin, "gloss", 1, "skull"), C)

    # Face: big plum eyes set wide and a wide, happy smile.
    add_eyes(ch, skull, .36, .06, LOTTIE_EYE)
    smile_mouth(ch, skull, -.36, LOTTIE_SMILE, teeth=False)

    # Gill fronds fanning from both sides of the head: deep magenta at the root brightening
    # to hot pink tips, the fringe lobes paling to orchid away from the stalk.
    fronds = [gill_frond(skull, *spec) for spec in LOTTIE_GILLS]
    stalks = np.vstack([line for _, line in fronds])
    stalks = np.vstack((stalks, stalks * (-1.0, 1.0, 1.0)))

    def gill_color(P):
        P = np.asarray(P, float)
        out = gradient(np.linalg.norm(P - C, axis=1), [(.25, LOTTIE_GILL), (.38, LOTTIE_GILL_TIP)])
        reach = np.sqrt(((P[:, None, :] - stalks[None, :, :]) ** 2).sum(2)).min(1)
        w = (np.clip((reach - .02) / .025, 0.0, 1.0) * .65)[:, None]
        return out * (1 - w) + kit.rgb(LOTTIE_GILL_FRINGE) * w

    for cage, _ in fronds:
        mirrored_add(ch, "Head", cage, gill_color, "satin", 1, "gill")

    # Teal sun visor: a band round the head with a white strap tab at the back, and a brim
    # over the brow piped in white.
    az = 2 * pi * np.arange(26) / 26
    P, N = skull.points(az, [lottie_rim(a) for a in az], .004)
    ch.add("Head", closed_tube(P, (.0065, .02), K=6, normals=N), LOTTIE_TEAL, "satin", 1, "visor_band")
    tab = rounded_polygon([(-.022, -.013), (.022, -.013), (.022, .013), (-.022, .013)], .0058)
    geo, _ = pillow(skull.anchor(pi, lottie_rim(pi)), tab, height=.0065, bevel=.003, base=.009, rings=2,
                    cluster=1.3, center=(0.0, 0.0))
    ch.add_final("Head", geo, LOTTIE_WHITE, "satin", "visor_tab")

    def depth(a):
        return .02 + .07 * max(cos(a / 1.15 * pi / 2), 0.0) ** .7

    ch.add("Head", visor(skull, lottie_rim, 1.15, depth, lambda a: .011, tilt=.14, lift=.006, inset=.03, M=13, K=8),
           LOTTIE_TEAL, "satin", 1, "visor")
    edge = []
    for a in np.linspace(-1.15, 1.15, 25):
        p, n = skull.point(a, lottie_rim(a))
        h = np.array((sin(a), 0.0, cos(a)))
        edge.append(p + n * .006 + norm(h * cos(.14) - UP * sin(.14)) * (depth(a) - .002))
    ch.add("Head", kit.tube(np.array(edge), .0058, K=6, dome=1), LOTTIE_WHITE, "satin", 0, "visor_piping")

    # Racing jacket: teal with a magenta chest stripe and a dark ribbed hem, a chrome zip, a
    # white collar and a white number roundel on the back.
    jacket = vertical([(.02, LOTTIE_TEAL_LOW), (.3, LOTTIE_TEAL)])
    body = kit.Surface(ch.add("Body", torso(BUILDS["middle"]["rows"], 12,
                                            tags=lambda i, j: 2 if i <= 1 else (1 if i == 4 else 0)),
                              [jacket, LOTTIE_MAGENTA, LOTTIE_TEAL_DARK], "matte", 1, "torso"))
    strap(ch, body, [(0.0, .03, .14), (0.0, .12, .175), (0.0, .22, .175), (0.0, .32, .15), (0.0, .41, .09)], .0045,
          .003, LOTTIE_CHROME, lambda s: np.full(len(s), .0035), samples=14, finish="metal", name="zip")
    back = PlaneFrame(body, (0.0, .17, -.2), (0.0, .05, -1.0))
    geo, _ = pillow(back, circle(.052, 40), height=.003, bevel=.003, base=-.001, rings=3, cluster=1.6,
                    center=(0.0, 0.0))
    ch.add_final("Body", geo, LOTTIE_WHITE, "matte", "roundel")
    digit = [rounded_polygon([(-.0085, -.032), (.0085, -.032), (.0085, .034), (-.0085, .034)], .004),
             rounded_polygon([(-.0085, .016), (-.0085, .034), (-.026, .02), (-.026, .006)], .003)]
    geos = []
    for outline in digit:
        geo, _ = pillow(back, outline, height=.0055, bevel=.002, base=.002, rings=2, cluster=1.4,
                        center=tuple(np.asarray(outline).mean(0)))
        geos.append(geo)
    ch.add_final("Body", Geo.join(geos), LOTTIE_MAGENTA, "satin", "number")

    collar(ch, "middle", LOTTIE_WHITE, drop=.03, samples=9)
    limbs(ch, "middle", sleeve=jacket, glove=LOTTIE_PINK, pants=LOTTIE_TEAL_DARK, shoe=LOTTIE_WHITE,
          sole=LOTTIE_MAGENTA, cuff_color=LOTTIE_WHITE, stripe=(LOTTIE_WHITE, .012), glove_finish="gloss",
          shoe_finish="satin")

    # Grow the head to its chibi size on a glossy pink neck.
    finish_head(ch, "middle", LOTTIE_PINK, scale=1.36, center=(0.0, .71, .03))
    for part in ch.parts:
        if part.pivot == "Body" and part.name == "neck":
            part.finishes = ["gloss"]
    ch.ao_strength.update({"gill": .25, "visor": .2, "visor_band": .2, "visor_tab": .15, "roundel": .15})
    return ch


# ---------------------------------------------------------------------------

# slug: (GLB filename, builder), added as each character lands.
DRIVERS = {
    "big_rivet": ("big_rivet.glb", big_rivet),
    "kernel": ("kernel.glb", kernel),
    "boulder": ("boulder.glb", boulder),
    "pip": ("pip.glb", pip),
    "sprocket": ("sprocket.glb", sprocket),
    "lottie": ("lottie.glb", lottie),
}


def build_and_export(slug, materials, parts=False, bounds=False):
    filename, builder = DRIVERS[slug]
    ch = builder()
    collection = bpy.data.collections.new(slug)
    bpy.context.scene.collection.children.link(collection)
    ao = kit.bake_occlusion(ch)
    root = ch.build(collection, materials, ao)
    OUT.mkdir(parents=True, exist_ok=True)
    kit.export_glb(collection, root, OUT / filename)
    groups, finishes = ch.report()
    total = sum(groups.values())
    detail = ", ".join(f"{k} {v}" for k, v in groups.items())
    print(f"[cast-c] {slug:12s} {filename:18s} {total:6d} tris  ({detail})  finishes: {', '.join(finishes)}")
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
