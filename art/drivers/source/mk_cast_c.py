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
    SkullMap, PlaneFrame, add_eyes, axis_to, boundary_distance, closed_spline, cuff, ellipse_outline,
    fist, limb, pillow, seat_blob, torso)
from author_drivers import arm_pivot, closed_tube, mirrored_add, print_bounds  # noqa: E402

OUT = SOURCE.parent / "cast"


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
              radii=(.095, .085, .07), boot=(.075, .062, .1)):
    """Thighs from the seat to the pedals and a boot on each foot (hidden in the kart tub)."""
    for side in (1.0, -1.0):
        leg = limb([(side * hip, hip_y, .02), (side * knee[0], knee[1], knee[2]),
                    (side * foot[0], foot[1], foot[2])], radii, samples=3, K=6, dome=0)
        ch.add("Body", leg, color, "satin", 1, "leg")
        centre = np.array((side * foot[0], foot[1] - .02, foot[2] + .06))
        ch.add("Body", blob(centre, boot, n=1, bumps=[((0, .5, 1), .1, .5)]), boot_color, "satin", 1, "boot")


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

# slug: (GLB filename, builder), added as each character lands.
DRIVERS = {
    "big_rivet": ("big_rivet.glb", big_rivet),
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
