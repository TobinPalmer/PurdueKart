"""Author Character Artist B's driver GLBs (Blender 5.2+).

"$BLENDER" --background --factory-startup --python art/drivers/source/mk_cast_b.py -- [slug ...]
    [--parts] [--bounds]

Worktree paths past 260 characters need the long-path form of the script path:
'\\\\?\\UNC\\' plus the wslpath -w path without its leading backslashes.

Every model here is an original procedural character in the chunky, glossy kart-racer
look: smooth subdivided shapes, saturated colour blocks, big eyes with highlights, and
scale by weight class. The builders reuse the driver_kit cages and driver_parts decals,
plus the shared head, body and arm helpers of author_drivers.py, without editing them.

Each GLB lands in art/drivers/cast/<slug>.glb, where racing/driver_roster.gd picks it up
for the driver ID that owns the slug, and keeps the DriverRig contract:

  DriverRig
    Body       (0, 0, 0)            torso, legs and the neck
    Head       top of the neck      skull, face, hair and headwear (see place_head)
      Eyes     eye midpoint         eye decals
    WheelArm   right shoulder       arm and glove on the wheel
    CarryArm   left shoulder        mirror of WheelArm
      CarrySocket (.137, .162, .456)

Set import_script/path="res://art/drivers/driver_import.gd" in each new .glb.import.

EXTRA_FINISHES adds finishes beyond driver_kit.FINISHES. The GLB names each one
"Driver <finish>", and driver_import.gd swaps it for art/drivers/materials/driver_<finish>.tres
(jewel: clear-coated gold and gems; ghost: a soft lavender glow with rim light and a little
subsurface scattering for Wisp's sheet).
"""
import shutil
import sys
import tempfile
from math import pi, sin, cos
from pathlib import Path

SOURCE = Path(__file__).resolve().parent
if str(SOURCE) not in sys.path:
    sys.path.insert(0, str(SOURCE))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import driver_kit as kit  # noqa: E402
from driver_kit import RIM, Character, Geo, Surface, blob, lathe, norm, Rx, Ry, Rz, UP, smoothstep as ss  # noqa: E402
from driver_parts import (  # noqa: E402
    RIM_TUBE, PlaneFrame, SkullMap, above_rim, add_eyes, boundary_distance, ccw, closed_spline, drop_faces,
    ellipse_outline, eye_layers, frame_matrix, grip_point, lift_profile, orient_like, orient_out, pillow, rim_dir,
    rim_radial, rim_section, ribbon, seat_blob, shade, shell, skull_blob)
from author_drivers import (  # noqa: E402
    BUILDS, GRIN, HEAD_C, SKULL_BUMPS, SMILE, SMIRK, arm_pivot, badge, band, body, closed_tube, collar, finish_head,
    gloved_arms, head_base, jaw, limbs, lock, mirrored_add, mouth, patch, rounded_polygon, row_at, smile_mouth,
    strap_path, trim_tube, wrap_angle)

OUT = SOURCE.parent / "cast"
# Finishes beyond driver_kit.FINISHES (registered in main before the shared materials).
EXTRA_FINISHES = {"jewel": {"roughness": .12, "metallic": .3}, "ghost": {"roughness": .36, "metallic": 0.0}}
BUDGET_TRIANGLES = 22000
BUDGET_MATERIALS = 7


def star_outline(outer, inner, points=5, spin=0.0, center=(0.0, 0.0), per_edge=1):
    """Star polygon (star-shaped about its centre, so pillow() can fill it).

    per_edge > 1 adds evenly spaced points along each edge, so a big decal follows a
    curved surface instead of cutting chords under it.
    """
    t = spin + pi / 2 + pi * np.arange(2 * points) / points
    r = np.where(np.arange(2 * points) % 2 == 0, outer, inner)
    corners = np.column_stack((center[0] + r * np.cos(t), center[1] + r * np.sin(t)))
    if per_edge <= 1:
        return corners
    f = np.arange(per_edge)[:, None] / per_edge
    return np.vstack([a * (1 - f) + b * f for a, b in zip(corners, np.roll(corners, -1, 0))])


def star_gem(center, normal, up, outer, inner, depth, back=None, rim=0.0, points=5):
    """Faceted star jewel: a pointed front, a shallow back and an optional flat girdle.

    Every facet gets its own vertices so it shades flat and catches light like a cut stone.
    up sets where the top point aims (projected off the normal).
    """
    n = norm(normal)
    up = np.asarray(up, float)
    ey = norm(up - np.dot(up, n) * n)
    ex = np.cross(ey, n)
    c = np.asarray(center, float)
    outline = star_outline(outer, inner, points)
    ring = c + np.outer(outline[:, 0], ex) + np.outer(outline[:, 1], ey)
    back = depth * .4 if back is None else back
    front, rear = ring + n * rim / 2, ring - n * rim / 2
    apex, nadir = c + n * (depth + rim / 2), c - n * (back + rim / 2)
    V, F = [], []

    def facet(*pts):
        F.append(tuple(range(len(V), len(V) + len(pts))))
        V.extend(pts)

    m = len(ring)
    for k in range(m):
        k1 = (k + 1) % m
        facet(apex, front[k], front[k1])
        facet(nadir, rear[k1], rear[k])
        if rim > 0:
            facet(front[k], rear[k], rear[k1], front[k1])
    return Geo(np.array(V), F).outward()


def slab(P, N, thickness, outer_tag=0, inner_tag=1):
    """Closed cage of a thin sheet: a grid of mid-surface points P (rows, cols, 3) pushed
    half the thickness out along N for the outer face (outer_tag) and in for the inner one
    (inner_tag), with the edge strip wound round the grid border."""
    rows, cols = P.shape[:2]
    n = rows * cols
    V = np.vstack(((P + N * thickness / 2).reshape(-1, 3), (P - N * thickness / 2).reshape(-1, 3)))

    def o(i, j):
        return i * cols + j

    def q(i, j):
        return n + i * cols + j

    F, T = [], []
    for i in range(rows - 1):
        for j in range(cols - 1):
            F.append((o(i, j), o(i, j + 1), o(i + 1, j + 1), o(i + 1, j)))
            T.append(outer_tag)
            F.append((q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)))
            T.append(inner_tag)
    loop = ([(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
            + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)])
    for k, a in enumerate(loop):
        b = loop[(k + 1) % len(loop)]
        F.append((o(*a), q(*a), q(*b), o(*b)))
        T.append(outer_tag)
    return Geo(V, F, T).outward()


# ---------------------------------------------------------------------------
# 17 presto: Presto, a stage magician (middle). A tall glossy top hat with a crimson band
# and a gold star pin, cocked toward the right; a swirling violet cape lined in crimson,
# clasped with gold stars and carrying a big star on its back; a midnight tailcoat over a
# white shirt front with gold studs and a red bow tie; white gloves, and a black wand with
# a white tip and a gold star sticking out of the right fist. Warm skin, a swoop of brown
# hair from under the brim, violet eyes, one raised brow over a sly smile.

PR_SKIN = "#dca27c"
PR_SKIN_LIGHT = "#ebb994"
PR_BLUSH = "#ec7f6c"
PR_HAIR = "#4a2618"
PR_HAIR_LIGHT = "#8a4a2c"
PR_BROW = "#3a1c12"
PR_HAT = "#2a2140"
PR_HAT_LOW = "#17121f"
PR_HAT_SHEEN = "#4b3f73"
PR_RED = "#e2203f"
PR_RED_LOW = "#a8132d"
PR_CAPE = "#6a2fd0"
PR_CAPE_LOW = "#43208f"
PR_COAT = "#28306f"
PR_COAT_LOW = "#181d47"
PR_LAPEL = "#4a3aa0"
PR_SHIRT = "#fbfaf6"
PR_GLOVE = "#fbfbf8"
PR_CUFF = "#e9e6f2"
PR_GOLD = "#ffc738"
PR_WAND = "#16141c"
PR_WAND_TIP = "#fbfaf6"
PR_PANTS = "#1f2452"
PR_SHOE = "#16182c"

PR_EYE = dict(rx=.032, ry=.053, tilt=.05, power=2.1, lid=(0.0, .009), lashes=((.4, .006, .2),),
              iris=(.0225, .046, -.002, .006), iris_colors=("#3a1a86", "#9a6cf0"),
              pupil=(.011, .021, 0.0, .001), samples=24)
# Brows authored for each eye (frame x toward the temple): the left one arched high.
PR_BROWS = (
    (1.0, ((-.03, .066), (-.008, .079), (.016, .085), (.04, .077)), (.011, .016, .015, .008)),
    (-1.0, ((-.03, .06), (-.008, .068), (.016, .07), (.04, .064)), (.011, .016, .014, .008)),
)

# Top hat, authored on the head before place_head: base centre and its cocked tilt
# (top leaning to the driver's right, brim front lifted a touch).
HAT_BASE = np.array((0.0, .675, .045))
HAT_SX = 1.03
HAT_TURN = Rz(.09) @ Rx(-.05)
HAT_CROWN = [(.186, -.03), (.19, 0.0), (.188, .03), (.182, .08), (.184, .13), (.192, .17), (.198, .19),
             (.196, .2), (.186, .205), (.125, .208)]
HAT_BRIM = [(.175, -.002), (.215, -.003), (.26, .001), (.262, .008), (.215, .011), (.175, .012)]
HAT_BAND = [(.181, .008), (.1925, .011), (.1965, .019), (.1955, .045), (.1915, .053), (.178, .056)]

# Cape control rows from the neckline down (post-stretch body space):
# (y at the back, half width, depth, centre z, wrap angle of the edge from the back).
CAPE_ROWS = [(.485, .12, .115, -.008, 2.35), (.455, .128, .128, -.012, 1.45), (.41, .16, .15, -.02, 1.12),
             (.33, .21, .175, -.035, 1.1), (.24, .26, .2, -.05, 1.12), (.15, .3, .225, -.06, 1.15),
             (.07, .33, .24, -.06, 1.2)]

# Hairline as (wrap angle from the front, elevation) keys, eased between: across the
# forehead under the brim, a short sideburn in front of each ear, up over the ear and
# down behind it to the nape. PR_SWOOP dips a side-swept fringe over the right brow.
PR_HAIRLINE = ((0.0, .48), (.5, .48), (.92, .1), (1.1, -.04), (1.24, .17), (1.42, .2), (1.62, .16),
               (2.0, -.22), (2.45, -.58), (pi, -.62))
PR_SWOOP = (-.27, .045, .2)  # azimuth, depth, half width
# Hair ring azimuths for one side (mirrored): dense over the fringe, sideburn and ear.
PR_HAIR_W = (0.0, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1.0, 1.1, 1.17, 1.24, 1.33, 1.42, 1.52, 1.62, 1.75, 1.9,
             2.1, 2.35, 2.6, 2.88)


def swoop(a):
    """0..1 weight of the side-swept fringe at azimuth a."""
    az, _, half = PR_SWOOP
    d = np.arctan2(sin(a - az), cos(a - az))
    return float(np.exp(-(d / half) ** 2))


def presto_rim(a):
    """Hairline elevation at azimuth a (PR_HAIRLINE eased key to key, less the swoop)."""
    w = wrap_angle(a)
    dip = PR_SWOOP[1] * swoop(a)
    for (w0, e0), (w1, e1) in zip(PR_HAIRLINE, PR_HAIRLINE[1:]):
        if w <= w1:
            return e0 + (e1 - e0) * ss(w0, w1, w) - dip
    return PR_HAIRLINE[-1][1] - dip


def presto_hair_offset(a, s):
    """Hair thickness off the skull: a tucked lip, then fuller under the brim and the swoop."""
    if s < 0:
        return -.005
    return .012 + .016 * ss(0.0, .35, s) + .01 * swoop(a) * (1 - ss(.3, .7, s))


def hair_azimuths(w):
    """Increasing ring azimuths over one turn from one side's wrap angles (0 first)."""
    w = np.asarray(w, float)
    return np.concatenate((w, [pi], 2 * pi - w[:0:-1]))


def top_hat(ch):
    """Crown, curled brim, band and star pin on the Head; returns the crown surface."""
    M = HAT_TURN

    def place(geo):
        return geo.turned(M).moved(HAT_BASE)

    felt = shade(PR_HAT, spots=[((-.09, .83, .17), .09, PR_HAT_SHEEN, .5), ((.12, .8, .15), .07, PR_HAT_SHEEN, .3)],
                 vertical=(.66, .82, PR_HAT_LOW, PR_HAT))
    crown = ch.add("Head", place(lathe(HAT_CROWN, K=28, sx=HAT_SX)), felt, "gloss", 1, "hat")

    def curl(V):
        x, z = V[:, 0] / HAT_SX, V[:, 2]
        r = np.sqrt(x * x + z * z)
        c2 = x * x / np.maximum(x * x + z * z, 1e-12)
        V[:, 1] += .035 * ss(.19, .265, r) * c2 - .006 * ss(.2, .265, r) * (1 - c2)
        return V

    brim = orient_out(lathe(HAT_BRIM, K=28, sx=HAT_SX, cap_bottom=False, cap_top=False), np.zeros(3))
    ch.add("Head", place(brim.warped(curl)), shade(PR_HAT, vertical=(.67, .71, PR_HAT_LOW, PR_HAT)), "gloss", 1,
           "hat_brim")
    band = orient_out(lathe(HAT_BAND, K=48, sx=HAT_SX, cap_bottom=False, cap_top=False), np.zeros(3))
    ch.add("Head", place(band), shade(PR_RED, vertical=(.68, .73, PR_RED_LOW, PR_RED)), "satin", 0, "hat_band")
    pin = HAT_BASE + M @ np.array((0.0, .032, .2))
    ch.add_final("Head", star_gem(pin, M @ np.array((0.0, 0.0, 1.0)), M @ UP, .024, .0105, .007, rim=.003),
                 PR_GOLD, "jewel", "hat_star")
    surface = Surface(crown)
    ch.cull(("hair", "skull"), surface, .002)
    axis = M @ UP
    drop_faces(ch, "hat", lambda V: (V - HAT_BASE) @ axis < -.022)
    return surface


def cape_grid(rows=10, cols=13):
    """Mid-surface points and outward normals of the cape (rows from the neckline down)."""
    R = kit.catmull(CAPE_ROWS, rows)
    S = np.linspace(-1.0, 1.0, cols)
    P = np.zeros((rows, cols, 3))
    for i, (y, rx, rz, cz, wrap) in enumerate(R):
        t = i / (rows - 1)
        for j, s in enumerate(S):
            phi = s * wrap
            fold = .02 * cos(3 * pi * s) * ss(.15, 1.0, t)
            wind = ss(.4, 1.0, t) * s * s
            x = sin(phi) * (rx + fold)
            z = cz - cos(phi) * (rz + fold) - .06 * wind
            yy = (y - .017 * (phi / 2.35) ** 2 * (1 - ss(0.0, .2, t)) + .03 * wind
                  + .012 * cos(2.5 * pi * s) * ss(.75, 1.0, t))
            P[i, j] = (x, yy, z)
    d_col = np.gradient(P, axis=1)
    d_row = np.gradient(P, axis=0)
    return P, norm(np.cross(d_col, d_row))


def presto():
    ch = Character("presto", "Presto")
    C = HEAD_C
    skull = head_base(ch, PR_SKIN, PR_BLUSH, "middle", light=PR_SKIN_LIGHT)

    # Face: violet eyes, one arched brow, a button nose and a sly smile.
    add_eyes(ch, skull, .25, .01, PR_EYE)
    for side, curve, widths in PR_BROWS:
        geo, _ = ribbon(skull.anchor(side * .25, .01), np.asarray(curve) * (side, 1.0), widths, height=.0075,
                        bevel=.007, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, PR_BROW, "satin", "brow")
    p, n = skull.point(0.0, -.15)
    ch.add("Head", skull_blob(skull, 0.0, -.15, (.025, .019, .013), sink=.42, n=2),
           shade(PR_SKIN, spots=[(p + n * .03, .025, PR_SKIN_LIGHT, .4)]), "skin", 1, "nose")
    smile_mouth(ch, skull, -.38, SMIRK)

    # Hair: a full brown cut puffing out under the hat, a side-swept fringe, sideburns, and
    # the ears clear of it.
    hair_shade = shade(PR_HAIR, spots=[((.15, .58, .1), .08, PR_HAIR_LIGHT, .4),
                                       ((-.15, .58, .1), .08, PR_HAIR_LIGHT, .4),
                                       ((0.0, .55, -.17), .1, PR_HAIR_LIGHT, .45)])
    ch.add("Head", shell(skull, presto_rim, presto_hair_offset, samples=(-.04, 0.0, .14, .3, .46, .62, .8),
                         az=hair_azimuths(PR_HAIR_W)), hair_shade, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, presto_rim, .12))
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.1, (.033, .047, .021), sink=.45, lift=.012), PR_SKIN, "skin",
                 1, "ear")
    top_hat(ch)

    # Tailcoat: white shirt front with gold studs between glossy lapels, gold buttons and
    # a crimson pocket square.
    coat = shade(PR_COAT, vertical=(.02, .4, PR_COAT_LOW, PR_COAT))
    suit = body(ch, "middle", coat, "matte")
    frame = PlaneFrame(suit, (0.0, .34, .2), (0.0, .35, 1.0))
    vee = closed_spline([(-.082, .09), (0.0, .096), (.082, .09), (.036, -.02), (.008, -.1), (0.0, -.108),
                         (-.008, -.1), (-.036, -.02)], 36)
    geo, _ = pillow(frame, vee, height=.0028, bevel=.003, base=-.001, rings=3, cluster=1.3, center=(0.0, .03))
    ch.add_final("Body", geo, PR_SHIRT, "satin", "shirt")
    for side in (1.0, -1.0):
        lapel = np.array(((.094, .08), (.07, .03), (.04, -.03), (.012, -.1))) * (side, 1.0)
        geo, _ = ribbon(frame, lapel, (.034, .034, .026, .012), height=.0085, bevel=.006, base=-.001, across=4,
                        samples=12)
        ch.add_final("Body", geo, PR_LAPEL, "gloss", "lapel")
    for uv, radii in [((0.0, .045), (.012, .012, .008)), ((0.0, .005), (.012, .012, .008)),
                      ((0.0, -.035), (.012, .012, .008)), ((.028, -.13), (.014, .014, .009)),
                      ((-.028, -.13), (.014, .014, .009))]:
        P, N = frame(np.array([uv]), .0028 if uv[0] == 0.0 else 0.0)
        ch.add("Body", seat_blob(P[0], N[0], radii, sink=.2, n=1), PR_GOLD, "jewel", 1, "stud")
    pocket = np.array([(-.022, -.012), (.022, -.012), (.022, .006), (.014, .02), (.007, .011), (0.0, .024),
                       (-.007, .011), (-.014, .02), (-.022, .006)])
    geo, _ = pillow(PlaneFrame(suit, (.105, .33, .2), (.45, .25, 1.0)), pocket, height=.003, bevel=.0025,
                    base=-.001, rings=2, cluster=1.2, center=(0.0, -.004))
    ch.add_final("Body", geo, PR_RED, "satin", "pocket")
    limbs(ch, "middle", sleeve=coat, glove=PR_GLOVE, pants=PR_PANTS, shoe=PR_SHOE, cuff_color=PR_CUFF)

    # Wand out of the right fist: black shaft, white tip, gold star facing back and out.
    G = grip_point(1.01, -1.0)
    d = norm((-.7, -.15, .7))
    base = G + rim_radial(1.01, -1.0) * .008
    ch.add("WheelArm", kit.tube([base - d * .03, base + d * .14], .0085, K=10, dome=1), PR_WAND, "gloss", 1,
           "wand")
    ch.add("WheelArm", kit.tube([base + d * .14, base + d * .172], .0088, K=10, dome=1), PR_WAND_TIP, "gloss", 1,
           "wand_tip")
    ch.add_final("WheelArm", star_gem(base + d * .2, norm(np.cross(d, UP)), d, .042, .019, .013, rim=.004),
                 PR_GOLD, "jewel", "wand_star")

    finish_head(ch, "middle", PR_SKIN)

    # Bow tie on the collar (after finish_head, so it sits on the stretched chest).
    knot = np.array((0.0, .445, .089))

    def flare(P):
        P[:, 1] *= .5 + .5 * ss(-.032, .032, P[:, 0])
        return P

    wing = blob((0.0, 0.0, 0.0), (.032, .021, .012), n=2, warp=flare).turned(Ry(.3) @ Rz(-.1))
    mirrored_add(ch, "Body", wing.moved(knot + (.031, 0.0, -.003)),
                 shade(PR_RED, vertical=(.43, .46, PR_RED_LOW, PR_RED)), "satin", 1, "bow_wing")
    ch.add("Body", blob(knot, (.014, .016, .012), n=2), PR_RED, "satin", 1, "bow_knot")

    # Cape: violet outside, crimson lining, gold star clasps and a star on the back.
    P, N = cape_grid()
    cape_color = shade(PR_CAPE, vertical=(.1, .45, PR_CAPE_LOW, PR_CAPE))
    cape = Surface(ch.add("Body", slab(P, N, .012), [cape_color, PR_RED], "satin", 1, "cape"))
    for j in (0, P.shape[1] - 1):
        p, n = cape.nearest(P[0, j] + N[0, j] * .006)
        facing = norm(n + np.array((0.0, .2, .9)))
        ch.add_final("Body", star_gem(p + facing * .002, facing, UP, .022, .0095, .007, rim=.003), PR_GOLD, "jewel",
                     "clasp")
    badge(ch, PlaneFrame(cape, (0.0, .34, -.25), (0.0, .2, -1.0)),
          [(star_outline(.082, .036, per_edge=4), PR_RED, .0028, "satin"),
           (star_outline(.068, .029, per_edge=4), PR_GOLD, .0042, "jewel")], name="cape_star")
    return ch


# ---------------------------------------------------------------------------
# 0 wisp: Wisp, a friendly campus ghost and "the perpetual senior" (middle). A tall
# lavender sheet that falls from the head in a soft bell with folds, stubby sleeve arms
# ending in bell cuffs, a plum mortarboard with a gold button and its tassel still on the
# right (he never graduated), round gold wire spectacles over big amber eyes, a gold
# graduation stole tipped in black, and a gentle open smile with no teeth or tongue. No
# legs: the sheet fills the seat.

WI_SHEET = "#c4b0f4"
WI_SHEET_LOW = "#9381d6"
WI_SHEET_LIGHT = "#e7ddff"
WI_SLEEVE_LOW = "#a998e4"
WI_HAND = "#d9ccfb"
WI_BLUSH = "#f48ab4"
WI_BROW = "#6f52bf"
WI_LID = "#5a3ea4"
WI_MOUTH = "#4a1d5c"
WI_CAP = "#2e2545"
WI_CAP_LOW = "#18131f"
WI_CAP_SHEEN = "#53467d"
WI_GOLD = "#ffc738"
WI_TASSEL = "#f4b833"
WI_TASSEL_LOW = "#c98a1c"
WI_WIRE = "#e9b444"
WI_STOLE = "#efc13e"
WI_STOLE_LOW = "#c99a24"
WI_TRIM = "#1d1824"

WI_EYE = dict(rx=.031, ry=.05, tilt=.04, power=2.1, lid=(0.0, .007), lid_color=WI_LID,
              iris=(.0225, .044, -.002, .005), iris_colors=("#6a2f08", "#f3ab3c"),
              pupil=(.011, .021, 0.0, .001), samples=24)
WI_EYE_AZ, WI_EYE_EL = .33, .02
# Skull radii (head units) and its lower half: no jaw taper, the sides and back eased from
# the ellipse toward a superellipse of this power so they fall almost straight from the
# widest line into the sheet, like cloth over a ball. The front keeps WI_SKULL_FRONT of the
# swell for a soft chin under the smile; WI_CHIN lifts the bottom as head_base's chin does.
WI_SKULL = (.21, .205, .2)
WI_SKULL_POWER = 6.0
WI_SKULL_FRONT = .35
WI_CHIN = .06
# Brow for the left eye (frame x toward the temple), set just above the spectacle rim.
WI_BROW_CURVE = ((-.03, .081), (-.008, .092), (.016, .095), (.038, .087))
# Spectacles: rim half axes round each eye, wire radius and lift off the face.
WI_RIM = (.056, .066)
WI_WIRE_R = .0045
WI_GLASS_LIFT = .014
# Sheet rows from the hem up (y, half width, half depth, centre z): a bell that fills the
# seat inside the tub's ~.25 half width, swells a little over the arms and rises into the
# skull's flat underside, so its sides carry on the head's outline with no neck.
WI_SHEET_ROWS = [(-.01, .2, .18, -.04), (.035, .225, .2, -.04), (.1, .232, .2, -.035), (.18, .242, .205, -.03),
                 (.26, .258, .212, -.026), (.34, .274, .222, -.022), (.41, .282, .228, -.018), (.47, .28, .227, -.014),
                 (.51, .266, .218, -.01), (.55, .242, .198, -.005), (.59, .19, .155, 0.0), (.625, .11, .09, .005)]
WI_FOLDS = 8
WI_FOLD_DEPTH = .07
# Mortarboard: board half size and half thickness (head units) and its jaunty tilt, down on
# the tassel side with the front edge dipped a touch.
WI_BOARD = (.25, .011)
WI_BOARD_TURN = Rz(.07) @ Rx(.05)
# Stole route on the sheet for the driver's left half, from the front tip up over the
# shoulder and down into a loop across the upper back (mirrored for the right half).
WI_STOLE_ROUTE = [(.075, .17, .3), (.095, .3, .3), (.14, .41, .26), (.215, .475, .12), (.255, .455, -.06),
                  (.16, .42, -.22), (0.0, .4, -.26)]


def ghost_skull(ch):
    """Lavender skull whose lower half fills out into the sheet; returns its SkullMap."""
    ry = WI_SKULL[1]

    def warp(P):
        t = np.clip(-P[:, 1] / ry, 0.0, 1.0)  # 0 at the widest line, 1 at the bottom
        ellipse = np.sqrt(np.clip(1 - t * t, 1e-4, 1.0))
        drop = np.clip(1 - t ** WI_SKULL_POWER, 0.0, 1.0) ** (1 / WI_SKULL_POWER)
        gain = np.minimum(drop / ellipse, 2.6) - 1
        front = ss(.3, .95, P[:, 2] / (np.hypot(P[:, 0], P[:, 2]) + 1e-9))
        k = 1 + gain * (1 - (1 - WI_SKULL_FRONT) * front)
        out = P.copy()
        out[:, 0] *= k
        out[:, 2] *= k
        out[:, 1] *= 1 - WI_CHIN * t ** 1.6
        return out

    spots = [((.1, .455, .225), .055, WI_BLUSH, .55), ((-.1, .455, .225), .055, WI_BLUSH, .55),
             ((0.0, .6, .24), .08, WI_SHEET_LIGHT, .3)]
    cage = blob(HEAD_C, WI_SKULL, n=5, bumps=SKULL_BUMPS, warp=warp)
    return SkullMap(ch.add("Head", cage, shade(WI_SHEET, spots=spots), "skin", 1, "skull"), HEAD_C)


def wisp_cap_rim(a):
    """Skullcap rim elevation: across the upper forehead, lower at the back."""
    return .45 + .15 * cos(a)


def fold_weight(y):
    """0..1 strength of the sheet's folds at height y: full at the hem, easing to about a third
    at the stole and smoothing away under the head, so the folds fall from the stole and the
    sheet meets the skull without bumps."""
    return (1 - .65 * ss(.05, .5, y)) * (1 - ss(.42, .52, y))


def spectacles(ch, skull):
    """Round gold wire spectacles: a rim round each eye, an arched bridge and temples that
    run back into the sides of the head."""
    ax, ay = WI_RIM
    lift, wire = WI_GLASS_LIFT, WI_WIRE_R
    t = 2 * pi * np.arange(36) / 36
    ellipse = np.column_stack((ax * np.cos(t), ay * np.sin(t)))
    joint = np.array((ax * cos(.2), ay * sin(.2)))  # rim point where the bridge or temple joins
    inner = []
    for side in (1.0, -1.0):
        frame = skull.anchor(side * WI_EYE_AZ, WI_EYE_EL)
        P, N = frame(ellipse, lift)
        ch.add("Head", closed_tube(P, wire, K=6, normals=N), WI_WIRE, "metal", 0, "spectacles")
        p, _ = frame(joint * (-side, 1.0), lift)
        inner.append(p[0])
        q, _ = frame(joint * (side, 1.0), lift)
        P, _ = skull.points(side * np.array((.78, .98, 1.18, 1.36, 1.5)), np.full(5, .07),
                            np.array((.012, .01, .007, .003, -.004)))
        temple = kit.catmull(np.vstack((q, P)), 14)
        ch.add("Head", kit.tube(temple, wire * .9, K=6, dome=1), WI_WIRE, "metal", 0, "spectacles")
    mid, _ = skull.point(0.0, WI_EYE_EL + .1, lift + .002)
    ch.add("Head", kit.tube(kit.catmull([inner[0], mid, inner[1]], 9), wire, K=6, dome=1), WI_WIRE, "metal", 0,
           "spectacles")


def mortarboard(ch, skull):
    """Plum skullcap and square board with a gold button, and a gold cord and tassel hanging
    off the driver's right (-X) edge."""
    b, h = WI_BOARD
    M = WI_BOARD_TURN
    cap = shade(WI_CAP, spots=[((-.07, .7, .17), .08, WI_CAP_SHEEN, .4)], vertical=(.6, .7, WI_CAP_LOW, WI_CAP))
    ch.add("Head", shell(skull, wisp_cap_rim, lambda a, s: -.004 if s < 0 else .013, samples=(-.04, 0.0, .3, .6, .85)),
           cap, "gloss", 1, "cap")
    drop_faces(ch, "skull", above_rim(HEAD_C, wisp_cap_rim, .12))
    top, _ = skull.point(0.0, pi / 2)
    centre = np.array((0.0, top[1] + .013 + h - .004, .045))
    rings = [kit.ring((0.0, y, 0.0), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0), r, r, 32, 10.0)
             for r, y in ((b - .007, -h), (b, -h + .005), (b, h - .005), (b - .007, h))]
    low, felt, sheen = kit.rgb(WI_CAP_LOW), kit.rgb(WI_CAP), kit.rgb(WI_CAP_SHEEN)

    def board_color(P):
        L = (np.asarray(P, float) - centre) @ M  # board-local: top face at +h
        t = ss(-h, h, L[:, 1])
        out = low * (1 - t)[:, None] + felt * t[:, None]
        for (cx, cz), r, a in (((-.1, .12), .12, .5), ((.12, -.06), .1, .3)):
            w = (a * t * np.exp(-((L[:, 0] - cx) ** 2 + (L[:, 2] - cz) ** 2) / (r * r)))[:, None]
            out = out * (1 - w) + sheen * w
        return out

    ch.add("Head", kit.loft(rings).turned(M).moved(centre), board_color, "gloss", 1, "board")
    ch.add("Head", blob(centre + M @ np.array((0.0, h, 0.0)), (.02, .009, .02), n=2, turn=M), WI_GOLD, "jewel", 1,
           "button")
    knots = [(0.0, h + .003, 0.0), (-.09, h + .0045, .035), (-.18, h + .0045, .055), (-.243, h + .002, .062),
             (-.258, h - .012, .064), (-.262, -.045, .066), (-.263, -.085, .066)]
    cord = kit.catmull(knots, 24) @ M.T + centre
    ch.add("Head", kit.tube(cord, .0048, K=6, dome=1), WI_TASSEL, "satin", 0, "cord")
    end = cord[-1]
    tassel = lathe([(.012, -.078), (.018, -.076), (.021, -.066), (.017, -.036), (.011, -.014), (.0085, -.008),
                    (.0125, -.003), (.0115, .006), (.006, .009)], K=16, center=end,
                   radial=lambda a: 1 + .07 * np.cos(8 * a))
    ch.add("Head", tassel, shade(WI_TASSEL, vertical=(end[1] - .08, end[1], WI_TASSEL_LOW, WI_TASSEL)), "satin", 1,
           "tassel")


def sheet_body(ch):
    """Teardrop sheet on Body with soft folds fading up from a wavy hem; returns its Surface."""
    a = 2 * pi * np.arange(32) / 32
    rings = []
    for y, rx, rz, cz in WI_SHEET_ROWS:
        f = WI_FOLD_DEPTH * fold_weight(y)
        R = kit.ring((0.0, y, cz), (1.0, 0.0, 0.0), (0.0, 0.0, 1.0), rx, rz, 32,
                     radial=lambda t, f=f: 1 + f * np.cos(WI_FOLDS * t))
        R[:, 1] -= .018 * (1 - ss(-.01, .06, y)) * np.cos(WI_FOLDS * a)
        rings.append(R)
    base = shade(WI_SHEET, spots=[((0.0, .36, .2), .14, WI_SHEET_LIGHT, .3)],
                 vertical=(.02, .44, WI_SHEET_LOW, WI_SHEET))

    def color(P):
        P = np.asarray(P, float)
        valley = .5 * (1 - np.cos(WI_FOLDS * np.arctan2(P[:, 2] + .02, P[:, 0]))) * fold_weight(P[:, 1])
        return base(P) * (1 - .12 * valley)[:, None]

    return Surface(ch.add("Body", kit.loft(rings), color, "ghost", 1, "sheet"))


def stole(ch, sheet):
    """Gold graduation stole round the back of the neck and down the front, tipped in black."""
    route = WI_STOLE_ROUTE + [(-x, y, z) for x, y, z in reversed(WI_STOLE_ROUTE[:-1])]
    path, normals = strap_path(sheet, route, lift=.0045, samples=40)
    radii = np.column_stack((np.full(len(path), .005), np.full(len(path), .036)))
    gold, low, trim = kit.rgb(WI_STOLE), kit.rgb(WI_STOLE_LOW), kit.rgb(WI_TRIM)

    def color(P):
        y = np.asarray(P, float)[:, 1]
        t = ss(.24, .5, y)[:, None]
        tip = ss(.245, .23, y)[:, None]
        return (low * (1 - t) + gold * t) * (1 - tip) + trim * tip

    ch.add("Body", kit.tube(path, radii, K=8, normals=normals, dome=1), color, "satin", 0, "stole")


def wisp():
    ch = Character("wisp", "Wisp")
    skull = ghost_skull(ch)

    # Face: amber eyes behind round gold spectacles, soft brows, a gentle open smile.
    add_eyes(ch, skull, WI_EYE_AZ, WI_EYE_EL, WI_EYE)
    for side in (1.0, -1.0):
        geo, _ = ribbon(skull.anchor(side * WI_EYE_AZ, WI_EYE_EL), np.asarray(WI_BROW_CURVE) * (side, 1.0),
                        (.009, .013, .012, .007), height=.0065, bevel=.006, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, WI_BROW, "satin", "brow")
    mouth(ch, skull, -.36, closed_spline(np.asarray(SMILE[0]) * (.95, .9), 44), color=WI_MOUTH)
    spectacles(ch, skull)
    mortarboard(ch, skull)

    # Sheet body, stole and stubby sleeve arms with bell cuffs (no legs).
    sheet = sheet_body(ch)
    stole(ch, sheet)
    b = BUILDS["middle"]
    gloved_arms(ch, sleeve=shade(WI_SHEET, vertical=(.12, .38, WI_SLEEVE_LOW, WI_SHEET)), glove=WI_HAND,
                shoulder=b["shoulder"], elbow=b["elbow"], size=b["hand"], radii=(.088, .082, .075, .069),
                cuff_profile=[(.05, 0.0), (.068, .007), (.076, .021), (.07, .033)], cuff_color=WI_SHEET,
                sleeve_finish="ghost", glove_finish="ghost")

    finish_head(ch, "middle", WI_SHEET, lift=0)
    # The shared helpers give the skull and neck skin and the cuffs satin: all sheet here.
    for p in ch.parts:
        if p.name in ("skull", "neck", "cuff", "palm", "finger", "thumb", "core"):
            p.finishes = ["ghost"] * len(p.finishes)
    return ch


# ---------------------------------------------------------------------------
# 5 gusto: Gusto, the dining-hall chef (heavy). A tall pleated toque leaning a little to the
# left, with a tomato stripe round its band; a short crop of tight black curls under it,
# scalloped round the back; big rosy cheeks, thick friendly brows, a round nose and a wide
# grin; a tomato neckerchief knotted at the throat; a white double-breasted coat with
# tomato piping and two rows of tomato buttons; quilted tomato oven mitts on the wheel;
# charcoal trousers and black clogs.

GU_SKIN = "#a86a42"
GU_SKIN_LIGHT = "#c08055"
GU_BLUSH = "#d65f4f"
GU_HAIR = "#241813"
GU_HAIR_LIGHT = "#55392b"
GU_BROW = "#1a100c"
GU_WHITE = "#fbfaf6"
GU_WHITE_LOW = "#d9dce6"
GU_TOMATO = "#e2412f"
GU_TOMATO_LOW = "#b02a1e"
GU_PANTS = "#34363e"
GU_CLOG = "#1c1c22"

GU_EYE = dict(rx=.031, ry=.05, tilt=-.03, power=2.1, lid=(0.0, .008),
              iris=(.0225, .044, -.002, .005), iris_colors=("#3a1a08", "#b8742e"),
              pupil=(.011, .021, 0.0, .001), samples=24)
GU_EYE_AZ, GU_EYE_EL = .27, .04
GU_BROW_CURVE = ((-.032, .064), (-.008, .078), (.018, .081), (.042, .07))

# Toque, authored on the head before place_head: band base centre and its lean (top to the
# driver's left and a touch back). Crown profile (radius, height) from inside the band up
# to the puffed top; GU_PLEATS folds run up the crown and fade into the puff.
GU_TOQUE_BASE = np.array((0.0, .662, .042))
GU_TOQUE_TURN = Rz(-.06) @ Rx(-.06)
GU_TOQUE = [(.182, -.04), (.19, -.005), (.193, .04), (.197, .085), (.207, .13), (.221, .172), (.235, .208),
            (.245, .236), (.248, .256), (.241, .274), (.222, .29), (.185, .302), (.12, .31)]
GU_BAND = [(.191, -.012), (.2, -.008), (.204, .004), (.204, .062), (.2, .072), (.191, .076)]
GU_PLEATS = 12
# Hairline as (wrap angle from the front, elevation) keys: hidden under the band at the
# front, short sideburns, up over the ears and down to the nape.
GU_HAIRLINE = ((0.0, .5), (.55, .45), (.85, .12), (1.05, -.02), (1.22, .2), (1.42, .24), (1.62, .2), (2.0, -.2),
               (2.5, -.46), (pi, -.52))
# Curls round the head (one centred on the nape): a low row scallops the hairline behind
# the ears and a staggered second row fades out under the toque band.
GU_CURLS = 13
# Coat front: the double-breasted flap edge and the two button columns (frame uv).
GU_FLAP_U = -.032
GU_BUTTONS = [(u, v) for u in (-.072, .072) for v in (.085, .015, -.055)]


def gusto_curl(a, phase=0.0):
    """0..1 weight of the curl round azimuth a, mirror-symmetric, one centred on the nape."""
    return (.5 + .5 * cos(GU_CURLS * (pi - wrap_angle(a)) + phase)) ** 1.5


def gusto_rows(a, s):
    """Curl weights of the low and the staggered high row at azimuth a, rim distance s."""
    low = gusto_curl(a) * (1 - ss(.06, .16, s))
    high = gusto_curl(a, pi) * ss(.04, .14, s) * (1 - ss(.24, .38, s))
    return low, high


def gusto_rim(a):
    """Hairline elevation at azimuth a: GU_HAIRLINE eased key to key, scalloped behind the
    ears by the low row of curls."""
    w = wrap_angle(a)
    e = GU_HAIRLINE[-1][1]
    for (w0, e0), (w1, e1) in zip(GU_HAIRLINE, GU_HAIRLINE[1:]):
        if w <= w1:
            e = e0 + (e1 - e0) * ss(w0, w1, w)
            break
    return e - .12 * ss(1.2, 1.7, w) * gusto_curl(a)


def gusto_hair_offset(a, s):
    """Short curly crop: a tucked lip, then two staggered rows of round curls."""
    if s < 0:
        return -.005
    low, high = gusto_rows(a, s)
    return .014 + .006 * ss(0.0, .2, s) + .012 * low + .01 * high


def gusto_hair(sheen):
    """Hair colour: `sheen` darkened in the clefts between the curls."""
    def color(P):
        P = np.asarray(P, float)
        D = P - HEAD_C
        a = np.arctan2(D[:, 0], D[:, 2])
        el = np.arcsin(np.clip(D[:, 1] / np.maximum(np.linalg.norm(D, axis=1), 1e-9), -1.0, 1.0))
        cleft = np.zeros(len(P))
        for i, (ai, ei) in enumerate(zip(a, el)):
            rim = gusto_rim(ai)
            s = (ei - rim) / (pi / 2 - rim)
            cleft[i] = (1 - ss(.15, .6, max(gusto_rows(ai, s)))) * (1 - ss(.3, .45, s))
        return sheen(P) * (1 - .4 * cleft[:, None])
    return color


def toque(ch):
    """Pleated crown and a band with a tomato stripe on the Head; returns the crown surface."""
    M = GU_TOQUE_TURN

    def place(geo):
        return geo.turned(M).moved(GU_TOQUE_BASE)

    def pleat(V):
        y = V[:, 1]
        a = np.arctan2(V[:, 2], V[:, 0])
        amp = .05 * ss(.07, .13, y) * (1 - .75 * ss(.24, .3, y))
        f = 1 + amp * np.cos(GU_PLEATS * a)
        V[:, 0] *= f
        V[:, 2] *= f
        return V

    cloth = shade(GU_WHITE, vertical=(.62, .9, GU_WHITE_LOW, GU_WHITE))
    crown = ch.add("Head", place(lathe(GU_TOQUE, K=48).warped(pleat)), cloth, "satin", 1, "toque")
    white, red = kit.rgb(GU_WHITE), kit.rgb(GU_TOMATO)

    def band_color(P):
        L = (np.asarray(P, float) - GU_TOQUE_BASE) @ M
        t = (1 - ss(.006, .009, np.abs(L[:, 1] - .036)))[:, None]
        return white * (1 - t) + red * t

    band = orient_out(lathe(GU_BAND, K=48, cap_bottom=False, cap_top=False), np.zeros(3))
    ch.add("Head", place(band), band_color, "satin", 1, "toque_band")

    surface = Surface(crown)
    ch.cull(("hair", "skull"), surface, .002)
    axis_up = M @ UP
    drop_faces(ch, "toque", lambda V: (V - GU_TOQUE_BASE) @ axis_up < -.025)
    return surface


def mitten(phi=1.01, k=1.2, span=(-1.0, 1.0)):
    """Oven-mitt pouch closed round the steering rim at rim angle phi (driver's left): one
    padded shell where fist()'s four fingers would wrap from the knuckle ridge over the far
    face and tuck in at the inner edge. span picks the stretch of the pouch's width along
    the rim (-1 toward the top of the wheel, 1 toward the bottom), so two pouches with a gap
    between them make a cloven hoof."""
    rf = .024 * k
    half = 1.5 * 1.88 * rf + .45 * rf
    S = np.linspace(span[0], span[1], 7)
    A = np.array((-.45, .15, .75, 1.35, 1.95, 2.45, 2.85))
    base = RIM_TUBE + .84 * rf
    rho = np.interp(A, (-.45, .42, 2.85), (.055 * k, base + .005, base - .001))
    thick = 2.15 * rf
    P = np.zeros((len(A), len(S), 3))
    N = np.zeros_like(P)
    for i, a in enumerate(A):
        narrow = 1 - .2 * ss(1.6, 2.85, a)
        for j, s in enumerate(S):
            ph = phi + s * half * narrow / RIM
            P[i, j] = rim_section(ph, a, rho[i], 1.0)
            N[i, j] = rim_dir(ph, a, 1.0)
    return slab(P, N, thick)


def gusto():
    ch = Character("gusto", "Gusto")
    C = HEAD_C
    skull = head_base(ch, GU_SKIN, GU_BLUSH, "heavy", light=GU_SKIN_LIGHT, taper=.12, chin=.08,
                      radii=(.216, .205, .2), blush_y=.46, blush_amount=.6)

    # Face: warm brown eyes, thick arched brows, a round nose and a wide grin.
    add_eyes(ch, skull, GU_EYE_AZ, GU_EYE_EL, GU_EYE)
    for side in (1.0, -1.0):
        geo, _ = ribbon(skull.anchor(side * GU_EYE_AZ, GU_EYE_EL), np.asarray(GU_BROW_CURVE) * (side, 1.0),
                        (.013, .019, .017, .009), height=.008, bevel=.007, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, GU_BROW, "satin", "brow")
    p, n = skull.point(0.0, -.14)
    ch.add("Head", skull_blob(skull, 0.0, -.14, (.034, .027, .019), sink=.42, n=2),
           shade(GU_SKIN, spots=[(p + n * .035, .03, GU_BLUSH, .35)]), "skin", 1, "nose")
    smile_mouth(ch, skull, -.4, GRIN, (1.18, 1.08))

    # Hair: a short crop of tight black curls under the band, ears clear of it.
    hair = gusto_hair(shade(GU_HAIR, spots=[((.16, .56, .08), .07, GU_HAIR_LIGHT, .45),
                                            ((-.16, .56, .08), .07, GU_HAIR_LIGHT, .45),
                                            ((0.0, .52, -.17), .1, GU_HAIR_LIGHT, .4)]))
    crop = shell(skull, gusto_rim, gusto_hair_offset, samples=(-.04, 0.0, .05, .1, .16, .23, .32, .46, .72), K=64)
    ch.add("Head", crop, hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, gusto_rim, .12))
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.12, (.035, .049, .022), sink=.45, lift=.012), GU_SKIN, "skin",
                 1, "ear")
    toque(ch)

    # Coat: white double-breasted front with tomato piping down the flap edge and two rows
    # of tomato buttons.
    coat = shade(GU_WHITE, vertical=(.02, .42, GU_WHITE_LOW, GU_WHITE))
    suit = body(ch, "heavy", coat, "matte")
    frame = PlaneFrame(suit, (0.0, .3, .2), (0.0, .3, 1.0))
    edge = []
    for v in (.15, .1, .04, -.03, -.1, -.17, -.24):
        P, _ = frame(np.array([(GU_FLAP_U + .012 * ss(.05, .15, v), v)]), .006)
        edge.append(P[0])
    trim_tube(ch, "Body", suit, edge, .0062, GU_TOMATO, "satin", samples=24, lift=.003, name="piping")
    for uv in GU_BUTTONS:
        P, N = frame(np.array([uv]))
        ch.add("Body", seat_blob(P[0], N[0], (.016, .016, .01), sink=.2, n=1), GU_TOMATO, "gloss", 1, "button")
    mitt = shade(GU_TOMATO, vertical=(.06, .24, GU_TOMATO_LOW, GU_TOMATO))
    limbs(ch, "heavy", sleeve=coat, glove=mitt, pants=GU_PANTS, shoe=GU_CLOG, cuff_color=GU_WHITE,
          cuff_profile=[(.05, 0.0), (.068, .007), (.072, .027), (.057, .039)])
    # Oven mitts: one padded pouch over the rim instead of the four fingers.
    ch.parts = [q for q in ch.parts if q.name != "finger"]
    ch.mirror_add(arm_pivot, mitten(1.01, BUILDS["heavy"]["hand"][0] / .08), mitt, "satin", 1, "mitt")

    # Neckerchief: a tomato roll round the collar, knotted at the throat with two short tails
    # (before finish_head, so they rise with the stretched chest).
    collar(ch, "heavy", shade(GU_TOMATO, vertical=(.43, .48, GU_TOMATO_LOW, GU_TOMATO)), drop=.03,
           thick=(.03, .044), name="scarf")
    knot = np.array((.012, .452, .138))
    ch.add("Body", blob(knot, (.022, .02, .016), n=2), GU_TOMATO, "satin", 1, "scarf_knot")
    for spin, off in ((.35, (.022, -.03, -.004)), (-.15, (-.006, -.034, -.002))):
        tail = blob((0.0, 0.0, 0.0), (.018, .034, .008), n=2,
                    warp=lambda P: P * np.column_stack((.75 + .25 * ss(.03, -.03, P[:, 1]), np.ones(len(P)),
                                                        np.ones(len(P)))))
        ch.add("Body", tail.turned(Rz(spin) @ Rx(-.25)).moved(knot + off),
               shade(GU_TOMATO, vertical=(.38, .44, GU_TOMATO_LOW, GU_TOMATO)), "satin", 1, "scarf_tail")

    finish_head(ch, "heavy", GU_SKIN)
    return ch


# ---------------------------------------------------------------------------
# 4 bessie: Bessie, the Purdue Ag dairy cow (heavy). A big round white head with black
# Holstein patches (one round the right eye, more over the back of the head), a wide pink
# muzzle with two nostrils and an open smile, long-lashed brown eyes, stubby cream horns,
# floppy black ears with pink insides and a yellow tag in the left one, and a black forelock;
# a red polka-dot bandana knotted behind the neck, a gold-and-black prize rosette on the
# chest, a white hide with big black patches, white fetlock cuffs and glossy cloven hooves.

BE_WHITE = "#f8f5ef"
BE_WHITE_LOW = "#d9d3cf"
BE_BLACK = "#24212b"
BE_BLACK_SHEEN = "#4a4452"
BE_PINK = "#f5a6b8"
BE_PINK_LOW = "#dc7d95"
BE_PINK_LIGHT = "#ffd0da"
BE_EAR_PINK = "#f6a9bc"
BE_NOSTRIL = "#8a3550"
BE_BLUSH = "#f39aae"
BE_HORN = "#f4e4c1"
BE_HORN_TIP = "#d8bd86"
BE_HOOF = "#4a3f45"
BE_HOOF_LOW = "#2a2328"
BE_RED = "#d93a30"
BE_RED_LOW = "#a8251d"
BE_DOT = "#fff6ea"
BE_TAG = "#ffd23a"
BE_GOLD = "#ffc738"
BE_INK = "#1d1824"
BE_LID = "#3a2c36"

BE_SKULL = (.222, .218, .2)
BE_EYE = dict(rx=.033, ry=.054, tilt=.05, power=2.1, lid=(0.0, .009), lid_color=BE_LID,
              lashes=((.35, .01, .16), (.62, .012, .16), (.88, .009, .15)),
              iris=(.0235, .046, -.003, .005), iris_colors=("#3b1d0c", "#a5642c"),
              pupil=(.0115, .022, 0.0, .001), samples=24)
BE_EYE_AZ, BE_EYE_EL = .3, .24
# The right eye sits on a hide patch, so its decals ride this much further off the skull.
BE_EYE_RAISE = .003
BE_MUZZLE_C = np.array((0.0, .425, .205))
BE_MUZZLE_R = (.15, .088, .1)
BE_MUZZLE_TURN = Rx(.12)
BE_NOSTRIL_AT = (.75, .2)  # muzzle (az, el) of the left nostril
BE_HORN_AT = (.8, .68)  # skull (az, el) of the left horn root
BE_EAR_AT = (1.38, .3)
BE_EAR = (.078, .048, .022)  # half length, half width, half thickness
# Forelock locks as skull (az, el) paths, root to tip.
BE_TUFT = ([(0.0, 1.22), (.02, 1.02), (0.0, .87)], [(.15, 1.18), (.2, 1.02), (.25, .92)],
           [(-.14, 1.18), (-.19, 1.03), (-.23, .93)])
# Hide patches: (az, el, rx, ry, phases) on the skull and (point, direction, rx, ry, phases)
# on the torso and the left sleeve; phases shape each blobby outline.
BE_HEAD_PATCHES = [(-.33, .25, .082, .094, (.5, 1.7, 2.6)), (pi - .45, .5, .13, .12, (1.1, .2, 2.8)),
                   (-2.3, -.05, .07, .06, (2.2, .9, .3))]
BE_BODY_PATCHES = [((-.06, .28, -.3), (-.15, .05, -1.0), .12, .1, (.3, 2.1, 1.2)),
                   ((.15, .4, -.2), (.5, .3, -.8), .065, .06, (1.9, .4, 2.4)),
                   ((-.1, .16, .3), (-.3, 0.0, 1.0), .075, .065, (2.7, 1.3, .6))]
BE_ARM_PATCH = ((.29, .33, .06), (1.0, .2, -.1), .05, .045, (1.4, 2.2, .8))
# Bandana: the chest triangle (frame uv), its dots and the knot behind the left of the neck.
BE_BANDANA = [(-.11, .045), (.11, .045), (0.0, -.1)]
BE_DOTS = [(-.06, .022), (0.0, .022), (.06, .022), (-.03, -.012), (.03, -.012), (0.0, -.046)]
BE_KNOT = (.062, .502, -.105)
BE_ROSETTE = ((.1, .3, .2), (.35, .05, 1.0))  # point, direction on the chest


def holstein_outline(rx, ry, phases, samples=48):
    """Blobby hide-patch outline, star-shaped about its centre so hide_fill() can fan it."""
    t = 2 * pi * np.arange(samples) / samples
    a, b, c = phases
    r = 1 + .13 * np.cos(2 * t + a) + .08 * np.cos(3 * t + b) + .05 * np.cos(5 * t + c)
    return np.column_stack((rx * r * np.cos(t), ry * r * np.sin(t)))


def hide_fill(frame, outline, height, bevel=.002, base=-.001, rings=4):
    """Raised fill for a big decal: even rings across the middle plus one ring just inside the
    outline, so the decal keeps its full height out to a narrow bevel. (pillow()'s clustered
    fan leaves long centre triangles that dip between the vertices of a coarse skull and let
    its white show through a wide patch.)"""
    outline = ccw(outline)
    S = len(outline)
    inset = 1 - 1.5 * bevel / np.linalg.norm(outline, axis=1).min()
    steps = list(inset * np.arange(1, rings + 1) / rings) + [1.0]
    uv = [np.zeros(2)] + [outline * f for f in steps]
    faces = [(0, 1 + j, 1 + (j + 1) % S) for j in range(S)]
    for k in range(1, len(steps)):
        a0, a1 = 1 + (k - 1) * S, 1 + k * S
        faces += [(a0 + j, a1 + j, a1 + (j + 1) % S, a0 + (j + 1) % S) for j in range(S)]
    uv = np.vstack(uv)
    P, N = frame(uv, lift_profile(boundary_distance(uv, outline), height, bevel, base))
    return orient_like(Geo(P, faces), N)


def hide_patch(ch, frame, rx, ry, phases, pivot="Body", height=.0022):
    """Black Holstein patch decal on a surface frame, with rings about every 2 cm."""
    geo = hide_fill(frame, holstein_outline(rx, ry, phases), height, rings=max(3, round(max(rx, ry) / .02)))
    ch.add_final(pivot, geo, BE_BLACK, "satin", "hide_patch")


class Raised:
    """Decal frame lifted `extra` further off its surface (an eye drawn over a hide patch)."""

    def __init__(self, frame, extra):
        self.frame, self.extra = frame, extra

    def __call__(self, uv, lift=0.0):
        return self.frame(uv, np.asarray(lift, float) + self.extra)


def raised_eyes(ch, skull, az, el, spec, extra):
    """add_eyes() with the (left, right) eye `extra` metres further off the skull."""
    centers = []
    for side, e in zip((1.0, -1.0), extra):
        frame = Raised(skull.anchor(side * az, el), e)
        for name, geo, color, finish, colors in eye_layers(frame, spec, mirror=side < 0):
            ch.add_final("Eyes", geo, color, finish, name, colors)
        centers.append(skull.point(side * az, el)[0])
    ch.eyes_center = (centers[0] + centers[1]) / 2


def cow_muzzle(ch):
    """Wide pink muzzle over the lower face with two nostrils and an open smile; returns its
    geometry."""
    c = BE_MUZZLE_C
    color = shade(BE_PINK, spots=[(c + (0.0, .05, .08), .06, BE_PINK_LIGHT, .4)],
                  vertical=(c[1] - .08, c[1] + .02, BE_PINK_LOW, BE_PINK))
    geo = ch.add("Head", blob(c, BE_MUZZLE_R, n=4, turn=BE_MUZZLE_TURN), color, "skin", 1, "muzzle")
    snout = SkullMap(geo, c)
    az, el = BE_NOSTRIL_AT
    for side in (1.0, -1.0):
        outline = ellipse_outline(.021, .0135, 20, tilt=side * .45)
        nostril, _ = pillow(snout.anchor(side * az, el), outline, height=.0012, bevel=.0015, base=-.001, rings=2,
                            cluster=1.2, center=(0.0, 0.0))
        ch.add_final("Head", nostril, BE_NOSTRIL, "satin", "nostril")
    smile_mouth(ch, snout, -.42, SMILE, (1.15, .8), teeth=False)
    return geo


def cow_horns(ch, skull):
    """Stubby cream horns curving out, up and a little forward, darkening to the tips."""
    p, n = skull.point(*BE_HORN_AT)
    out, fwd = np.array((1.0, 0.0, 0.0)), np.array((0.0, 0.0, 1.0))
    knots = [p - n * .016, p + n * .022 + out * .006, p + n * .05 + out * .022 + UP * .012,
             p + n * .066 + out * .04 + UP * .03 + fwd * .014]
    cage = kit.tube(kit.catmull(knots, 10), kit.resample([.031, .027, .02, .012], 10), K=10, dome=2,
                    ends=(False, True))
    cream, tip = kit.rgb(BE_HORN), kit.rgb(BE_HORN_TIP)

    def color(P):
        Q = np.abs(np.asarray(P, float)) * (1.0, 0.0, 0.0) + np.asarray(P, float) * (0.0, 1.0, 1.0)
        t = ss(.04, .095, np.linalg.norm(Q - p, axis=1))[:, None]
        return cream * (1 - t) + tip * t

    mirrored_add(ch, "Head", cage, color, "gloss", 1, "horn")


def cow_ears(ch, skull):
    """Floppy black ears with pink insides under the horns, and a yellow tag in the left ear."""
    p, _ = skull.point(*BE_EAR_AT)
    M = frame_matrix((1.0, -.3, .12), (.25, .4, 1.0))
    rx, ry, rz = BE_EAR
    c = p + M[:, 0] * .046

    def leaf(P):
        x = P[:, 0] / rx
        out = P.copy()
        out[:, 1] *= .6 + .4 * ss(-1.0, .15, x)
        out[:, 2] *= .8 + .2 * ss(-1.0, .15, x)
        out[:, 1] -= .014 * np.clip(x, 0.0, 1.0) ** 2
        return out

    ear = shade(BE_BLACK, spots=[(c + M @ np.array((.02, .02, 0.0)), .04, BE_BLACK_SHEEN, .35)])
    mirrored_add(ch, "Head", blob(c, (rx, ry, rz), n=3, turn=M, warp=leaf), ear, "satin", 1, "ear")
    pad = blob(c + M @ np.array((.012, -.002, rz * .62)), (rx * .68, ry * .5, .007), n=2, turn=M, warp=leaf)
    mirrored_add(ch, "Head", pad, BE_EAR_PINK, "skin", 1, "ear_pad")
    edge = c + M @ np.array((.016, -ry * .86, .004))
    T = frame_matrix((1.0, 0.0, -.25), (.25, 0.0, 1.0)) @ Rz(.12)
    ch.add("Head", blob(edge + T @ np.array((0.0, -.025, .002)), (.018, .024, .0045), n=2, exps=(3.2, 3.2, 2.0),
                        turn=T), BE_TAG, "gloss", 1, "ear_tag")
    ch.add("Head", blob(edge + T @ np.array((0.0, -.004, .003)), (.0075, .0075, .007), n=1, turn=T), BE_TAG,
           "gloss", 1, "ear_tag")


def bandana(ch, suit):
    """Red bandana: a band round the neck, a polka-dot triangle on the chest and a knot with two
    tails behind the left of the neck (before finish_head, so it rises with the chest)."""
    red = shade(BE_RED, vertical=(.38, .48, BE_RED_LOW, BE_RED))
    collar(ch, "heavy", red, drop=.03, thick=(.024, .016), name="bandana")
    frame = patch(ch, suit, (0.0, .41, .2), (0.0, .35, 1.0), rounded_polygon(BE_BANDANA, .02), red, "matte",
                  height=.008, name="bandana")
    for u, v in BE_DOTS:
        dot, _ = pillow(frame, ellipse_outline(.0085, .0085, 12, center=(u, v)), height=.0098, bevel=.0012,
                        base=.0072, rings=1, cluster=1.0, center=(u, v))
        ch.add_final("Body", dot, BE_DOT, "matte", "bandana_dot")
    knot = np.array(BE_KNOT)
    ch.add("Body", blob(knot, (.022, .019, .016), n=2), red, "matte", 1, "bandana")
    for spin, off in ((.4, (.016, -.032, -.006)), (-.1, (-.008, -.035, -.008))):
        tail = blob((0.0, 0.0, 0.0), (.016, .032, .007), n=2,
                    warp=lambda P: P * np.column_stack((.75 + .25 * ss(.03, -.03, P[:, 1]), np.ones(len(P)),
                                                        np.ones(len(P)))))
        ch.add("Body", tail.turned(Rz(spin) @ Rx(.25)).moved(knot + off), red, "matte", 1, "bandana")


def rosette(ch, suit):
    """Gold-and-black prize rosette with two notched tails, pinned on the left of the chest."""
    point, direction = (np.asarray(v, float) for v in BE_ROSETTE)
    tail = np.array([(-.012, 0.0), (.012, 0.0), (.012, -.06), (0.0, -.049), (-.012, -.06)])
    for spin in (.32, -.18):
        patch(ch, suit, point, direction, tail, BE_GOLD, "satin", height=.004, name="rosette", spin=spin)
    t = 2 * pi * np.arange(56) / 56
    r = .042 * (1 + .085 * np.cos(14 * t))
    pleats = np.column_stack((r * np.cos(t), r * np.sin(t)))
    badge(ch, PlaneFrame(suit, point, direction), [(pleats, BE_GOLD, .006, "satin"),
                                                   (ellipse_outline(.027, .027, 32), BE_INK, .0085, "satin"),
                                                   (ellipse_outline(.013, .013, 20), BE_GOLD, .011, "gloss")],
          name="rosette")


def bessie():
    ch = Character("bessie", "Bessie")
    ch.ao_strength.update(muzzle=.2, ear_pad=.2)
    spots = [((.17, .52, .15), .045, BE_BLUSH, .5), ((-.17, .52, .15), .045, BE_BLUSH, .5)]
    cage = jaw(blob(HEAD_C, BE_SKULL, n=5, bumps=SKULL_BUMPS), HEAD_C, taper=.1, chin=.05)
    skull = SkullMap(ch.add("Head", cage, shade(BE_WHITE, spots=spots), "satin", 1, "skull"), HEAD_C)

    # Face: a wide pink muzzle, long-lashed brown eyes (the right one on a black patch), black
    # patches over the back of the head, stubby horns, floppy ears and a black forelock.
    snout = cow_muzzle(ch)
    raised_eyes(ch, skull, BE_EYE_AZ, BE_EYE_EL, BE_EYE, (0.0, BE_EYE_RAISE))
    for az, el, rx, ry, phases in BE_HEAD_PATCHES:
        hide_patch(ch, skull.anchor(az, el), rx, ry, phases, pivot="Head", height=.0018)
    cow_horns(ch, skull)
    cow_ears(ch, skull)
    tuft = shade(BE_BLACK, spots=[((0.0, .74, .17), .05, BE_BLACK_SHEEN, .5)])
    for path in BE_TUFT:
        lock(ch, skull, path, width=.022, thickness=.012, curl=.018, color=tuft, name="tuft", K=8)
    ch.cull(("skull",), Surface(snout), .002)

    # Hide: a white body and sleeves with black patches, white fetlock cuffs and cloven hooves.
    hide = shade(BE_WHITE, vertical=(0.0, .36, BE_WHITE_LOW, BE_WHITE))
    suit = body(ch, "heavy", hide, "satin")
    for point, direction, rx, ry, phases in BE_BODY_PATCHES:
        hide_patch(ch, PlaneFrame(suit, np.asarray(point, float), np.asarray(direction, float)), rx, ry, phases)
    hoof = shade(BE_HOOF, vertical=(.06, .24, BE_HOOF_LOW, BE_HOOF))
    limbs(ch, "heavy", sleeve=hide, glove=hoof, pants=hide, shoe=BE_HOOF, cuff_color=BE_WHITE,
          cuff_profile=[(.05, 0.0), (.068, .007), (.074, .025), (.06, .038)], glove_finish="gloss")
    ch.parts = [q for q in ch.parts if q.name not in ("finger", "thumb")]
    k = BUILDS["heavy"]["hand"][0] / .08
    for span in ((-1.0, -.08), (.08, 1.0)):
        ch.mirror_add(arm_pivot, mitten(1.01, k, span), hoof, "gloss", 1, "hoof")
    sleeve = next(q.geo for q in ch.parts if q.name == "sleeve" and q.pivot == "CarryArm")
    point, direction, rx, ry, phases = BE_ARM_PATCH
    hide_patch(ch, PlaneFrame(Surface(sleeve), np.asarray(point, float), np.asarray(direction, float)), rx, ry,
               phases, pivot="CarryArm")

    bandana(ch, suit)
    rosette(ch, suit)
    finish_head(ch, "heavy", BE_WHITE)
    # Hide everywhere is satin (the shared helpers give the neck skin and the sleeves and
    # legs matte).
    for q in ch.parts:
        if q.name in ("neck", "sleeve", "leg"):
            q.finishes = ["satin"] * len(q.finishes)
    return ch


# ---------------------------------------------------------------------------
# 6 frosh: Frosh, the first-week freshman (light, big head). An oversized knit beanie in
# old gold with a folded black cuff and a black stripe, slouching to the back under a big
# cream pompom; chestnut tufts poking out under the cuff; wide hazel eyes under raised
# brows, rosy cheeks and a big open grin; a puffy quilted teal jacket with a stand-up
# collar, a gold zip and a lanyard with a blank ID card; gold knit mittens with black
# cuffs; charcoal joggers and white high-tops with gold soles.

FR_SKIN = "#f1c29e"
FR_SKIN_LIGHT = "#f8d6ba"
FR_BLUSH = "#f2877a"
FR_HAIR = "#6e3b21"
FR_HAIR_LIGHT = "#a8653b"
FR_BROW = "#4c2614"
FR_GOLD = "#e9b93a"
FR_GOLD_LOW = "#bb8a22"
FR_BLACK = "#24232b"
FR_POM = "#fbf4e4"
FR_POM_LOW = "#e1cfae"
FR_TEAL = "#16a6a1"
FR_TEAL_LOW = "#0c6f72"
FR_ZIP = "#f2c450"
FR_CARD = "#fbfbf7"
FR_PHOTO = "#7fc6e8"
FR_TEXT = "#9aa1ad"
FR_PANTS = "#3b3f4b"
FR_SHOE = "#f6f6f3"

FR_EYE = dict(rx=.034, ry=.056, tilt=-.03, power=2.15, lid=(0.0, .0085), lashes=((.5, .0055, .2),),
              iris=(.025, .048, -.002, .005), iris_colors=("#2e3d16", "#93b04c"),
              pupil=(.0125, .024, 0.0, .001), samples=24)
FR_EYE_AZ, FR_EYE_EL = .27, -.02
FR_BROW_CURVE = ((-.032, .066), (-.009, .078), (.016, .081), (.04, .071))
FR_HEAD = (1.55, (0.0, .748, .035))  # a bigger head than the light build's 1.45
FR_ARM = (.086, .082, .074, .066)  # puffy sleeves

# Beanie, authored on the head before place_head. Cuff line as (wrap angle from the front,
# elevation) keys: low on the forehead, above the ears and down over the nape. Shell rows
# (s from the cuff edge to the crown), the top of the folded cuff and the stripe in s.
FR_RIM = ((0.0, .44), (.6, .41), (1.1, .3), (1.45, .22), (1.9, .06), (2.5, -.1), (pi, -.16))
FR_BEANIE_S = (-.04, 0.0, .05, .12, .18, .23, .3, .38, .44, .5, .58, .7, .84, 1.0)
FR_CUFF = .205
FR_STRIPE = (.41, .53)
FR_SLOUCH = (.05, .045)  # crown height everywhere, extra toward the back
FR_POM_R = .05
# Hair tufts as skull (az, el) paths, root (under the cuff) to tip: a fringe swept to the
# driver's left, a tuft in front of each ear and three at the nape.
FR_FRINGE = ([(-.04, .56), (.03, .43), (.13, .33)], [(.15, .55), (.21, .45), (.3, .38)],
             [(-.2, .55), (-.25, .46), (-.31, .4)])
FR_SIDE = [(.94, .44), (1.02, .26), (1.1, .07)]
FR_NAPE = ([(pi, .02), (pi, -.15), (pi + .03, -.29)], [(pi - .38, .05), (pi - .43, -.1), (pi - .48, -.22)],
           [(pi + .38, .05), (pi + .43, -.1), (pi + .48, -.22)])
# Puffer: first seam height and channel pitch (torso rows land four to a channel).
FR_QUILT = (.04, .09)


def quilt(q):
    """Quilted channel profile, -1 in the stitched seams at whole q, rounding up to 1 midway."""
    f = np.asarray(q, float) % 1.0
    return 2 * np.sin(pi * f) ** .5 - 1


def frosh_rim(a):
    """Beanie cuff elevation at azimuth a, eased key to key."""
    w = wrap_angle(a)
    e = FR_RIM[-1][1]
    for (w0, e0), (w1, e1) in zip(FR_RIM, FR_RIM[1:]):
        if w <= w1:
            e = e0 + (e1 - e0) * ss(w0, w1, w)
            break
    return e


def frosh_beanie_offset(a, s):
    """A folded cuff, a small step up onto the crown, then the roomy crown slouching back."""
    if s < 0:
        return -.004
    back = .5 - .5 * cos(a)
    cuff = .016 + .016 * ss(0.0, .06, s) - .012 * ss(.17, .23, s)
    return cuff + FR_SLOUCH[0] * ss(.25, .9, s) + FR_SLOUCH[1] * back * ss(.35, 1.0, s)


def frosh_beanie_color(P):
    """Black cuff and stripe on old gold, the gold deepening just above the cuff."""
    P = np.asarray(P, float)
    D = P - HEAD_C
    a = np.arctan2(D[:, 0], D[:, 2])
    el = np.arcsin(np.clip(D[:, 1] / np.maximum(np.linalg.norm(D, axis=1), 1e-9), -1.0, 1.0))
    rim = np.array([frosh_rim(x) for x in a])
    s = (el - rim) / (pi / 2 - rim)
    gold, low = kit.rgb(FR_GOLD), kit.rgb(FR_GOLD_LOW)
    color = gold + (low - gold) * (.7 * (1 - ss(.22, .4, s)))[:, None]
    black = (s < FR_CUFF) | ((s > FR_STRIPE[0]) & (s < FR_STRIPE[1]))
    return np.where(black[:, None], kit.rgb(FR_BLACK), color)


def beanie(ch, skull):
    """Oversized knit beanie with a big fluffy pompom on the crown."""
    pole = .016 + .004 + FR_SLOUCH[0] + FR_SLOUCH[1] * .5
    cage = shell(skull, frosh_rim, frosh_beanie_offset, samples=FR_BEANIE_S, K=40, pole_offset=pole)
    ch.add("Head", cage, frosh_beanie_color, "matte", 1, "beanie")
    top, n_top = skull.point(0.0, pi / 2)
    c = top + n_top * pole + np.array((0.0, FR_POM_R * .62, -.035))
    t = np.linspace(-.85, .85, 14)
    ring = np.sqrt(1 - t ** 2)
    turn = 2.4 * np.arange(14)
    bumps = [((ring[i] * sin(turn[i]), t[i], ring[i] * cos(turn[i])), .13, .42) for i in range(14)]
    color = shade(FR_POM, vertical=(c[1] - FR_POM_R, c[1] + .02, FR_POM_LOW, FR_POM))
    ch.add("Head", blob(c, (FR_POM_R, FR_POM_R * .94, FR_POM_R), n=3, bumps=bumps), color, "matte", 1, "pompom")


def frosh_rows():
    """Light torso rows puffed into a quilted jacket that pinches in at each seam."""
    base = BUILDS["light"]["rows"]
    rows = []
    for y in np.linspace(-.005, .445, 21):
        rx, rz, cz = row_at(base, y)
        k = 1.07 + .04 * float(quilt((y - FR_QUILT[0]) / FR_QUILT[1])) * ss(0.0, .05, y) * (1 - ss(.36, .42, y))
        rows.append((float(y), rx * k, rz * k, cz))
    return rows


def frosh_jacket(P):
    """Teal, deepening toward the hem and into the stitched seams."""
    P = np.asarray(P, float)
    y = P[:, 1]
    f = ((y - FR_QUILT[0]) / FR_QUILT[1]) % 1.0
    seam = (1 - ss(0.0, .16, np.minimum(f, 1 - f))) * ss(0.0, .05, y) * (1 - ss(.36, .42, y))
    teal, low = kit.rgb(FR_TEAL), kit.rgb(FR_TEAL_LOW)
    color = teal + (low - teal) * (.55 * (1 - ss(.02, .3, y)))[:, None]
    return color + (low - color) * (.55 * seam)[:, None]


def puffer_sleeves(ch, build, colors, wrist, direction, radii, puffs=4, depth=.06, samples=21):
    """Swap the shared sleeves for quilted ones: the same path with more rings, pinched in
    between `puffs` puffs and smooth at the shoulder and the wrist."""
    b = BUILDS[build]
    S, E = np.asarray(b["shoulder"], float), np.asarray(b["elbow"], float)
    mid = S + (E - S) * .5 + np.array((.012, 0.0, -.01))
    P = kit.catmull([S, mid, E, wrist - direction * .006], samples)
    t = np.linspace(0.0, 1.0, samples)
    R = kit.resample(radii, samples) * (1 + depth * quilt(t * puffs + .5) * ss(.06, .2, t) * (1 - ss(.84, .96, t)))
    ch.parts = [q for q in ch.parts if q.name != "sleeve"]
    ch.mirror_add(arm_pivot, kit.tube(P, R, K=8, ends=(True, False), dome=1), colors, "satin", 1, "sleeve")


def lanyard(ch, suit):
    """Black lanyard from under the collar to a blank ID card (photo and two text bars)."""
    for side in (1.0, -1.0):
        band(ch, "Body", suit, [(side * .06, .43, .08), (side * .042, .385, .12), (side * .014, .35, .14)], .0052,
             .0022, FR_BLACK, "satin", samples=10, name="lanyard", taper=(0.0, 0.0))
    card = rounded_polygon([(-.026, .034), (.026, .034), (.026, -.034), (-.026, -.034)], .007)
    frame = patch(ch, suit, (0.0, .31, .2), (0.0, .2, 1.0), card, FR_CARD, "gloss", height=.005, name="id_card")
    marks = [(rounded_polygon([(-.018, .025), (-.002, .025), (-.002, .003), (-.018, .003)], .003), FR_PHOTO),
             (rounded_polygon([(.004, .02), (.019, .02), (.019, .013), (.004, .013)], .002), FR_TEXT),
             (rounded_polygon([(-.018, -.008), (.019, -.008), (.019, -.015), (-.018, -.015)], .002), FR_TEXT)]
    for outline, color in marks:
        geo, _ = pillow(frame, outline, height=.0064, bevel=.001, base=.0042, rings=1, cluster=1.0,
                        center=tuple(np.asarray(outline).mean(0)))
        ch.add_final("Body", geo, color, "gloss", "id_card")


def frosh():
    ch = Character("frosh", "Frosh")
    skull = head_base(ch, FR_SKIN, FR_BLUSH, "light", light=FR_SKIN_LIGHT, blush_y=.455, blush_amount=.62)

    # Face: wide hazel eyes, raised brows peeking under the cuff, a button nose, a big grin.
    add_eyes(ch, skull, FR_EYE_AZ, FR_EYE_EL, FR_EYE)
    for side in (1.0, -1.0):
        geo, _ = ribbon(skull.anchor(side * FR_EYE_AZ, FR_EYE_EL), np.asarray(FR_BROW_CURVE) * (side, 1.0),
                        (.01, .014, .013, .007), height=.0075, bevel=.007, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, FR_BROW, "satin", "brow")
    p, n = skull.point(0.0, -.17)
    ch.add("Head", skull_blob(skull, 0.0, -.17, (.026, .02, .0145), sink=.42, n=2),
           shade(FR_SKIN, spots=[(p + n * .028, .022, FR_BLUSH, .35)]), "skin", 1, "nose")
    smile_mouth(ch, skull, -.39, GRIN, (1.08, 1.05))
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.12, (.034, .047, .021), sink=.45, lift=.012), FR_SKIN, "skin",
                 1, "ear")

    # Hair tufts under the cuff, then the beanie over the top of the skull.
    hair = shade(FR_HAIR, spots=[((0.0, .64, .2), .07, FR_HAIR_LIGHT, .45)])
    for path in FR_FRINGE:
        lock(ch, skull, path, width=.024, thickness=.012, curl=.016, color=hair, name="hair", K=8)
    lock(ch, skull, FR_SIDE, width=.02, thickness=.011, curl=.012, color=hair, name="hair", mirror=True)
    for path in FR_NAPE:
        lock(ch, skull, path, width=.022, thickness=.011, curl=.014, color=hair, name="hair")
    beanie(ch, skull)
    drop_faces(ch, "skull", above_rim(HEAD_C, frosh_rim, .12))

    # Puffer jacket: quilted torso and sleeves, a stand-up collar, a gold zip and the lanyard.
    suit = body(ch, "light", frosh_jacket, "satin", rows=frosh_rows())
    frame = PlaneFrame(suit, (0.0, .25, .2), (0.0, .15, 1.0))
    line = [frame(np.array([(0.0, v)]), .004)[0][0] for v in (.17, .12, .06, 0.0, -.06, -.12, -.18)]
    trim_tube(ch, "Body", suit, line, .0042, FR_ZIP, "gloss", samples=24, lift=.003, name="zip")
    P, N = frame(np.array([(0.0, .155)]))
    ch.add("Body", seat_blob(P[0], N[0], (.008, .013, .005), sink=.15, n=1), FR_ZIP, "gloss", 1, "zip")
    mitt = shade(FR_GOLD, vertical=(.06, .24, FR_GOLD_LOW, FR_GOLD))
    _, wrist, _, direction = limbs(ch, "light", sleeve=frosh_jacket, glove=mitt, pants=FR_PANTS, shoe=FR_SHOE,
                                   sole=FR_GOLD, cuff_color=FR_BLACK,
                                   cuff_profile=[(.05, 0.0), (.068, .007), (.074, .025), (.062, .036)],
                                   glove_finish="matte")
    puffer_sleeves(ch, "light", shade(FR_TEAL, vertical=(.1, .36, FR_TEAL_LOW, FR_TEAL)), wrist, direction, FR_ARM)
    # Knit mittens: one padded pouch over the rim instead of the four fingers.
    ch.parts = [q for q in ch.parts if q.name != "finger"]
    ch.mirror_add(arm_pivot, mitten(1.01, BUILDS["light"]["hand"][0] / .08), mitt, "matte", 1, "mitt")
    collar(ch, "light", shade(FR_TEAL, vertical=(.42, .47, FR_TEAL_LOW, FR_TEAL)), drop=.012, thick=(.036, .03),
           start=.2, rise=.02, name="collar")
    lanyard(ch, suit)

    finish_head(ch, "light", FR_SKIN, scale=FR_HEAD[0], center=FR_HEAD[1])
    for q in ch.parts:
        if q.name == "collar":
            q.finishes = ["satin"] * len(q.finishes)
        elif q.name == "cuff":
            q.finishes = ["matte"] * len(q.finishes)
    return ch


# ---------------------------------------------------------------------------
# 11 nutmeg: Nutmeg, the campus fox squirrel (light, small). Cinnamon fur with a cream face,
# chin, belly and eye rings; big dark glossy eyes; a short cream snout with a dark button
# nose and a buck-tooth grin; round ears poking up through a scaly acorn-cap helmet with a
# stubby stem; a tiny green knit scarf with cream-striped tails; dark brown paws and feet;
# and a huge bushy tail that rises behind the left shoulder and curls back over at the top,
# frosted pale along its edges.

NU_FUR = "#cd6a2f"
NU_FUR_LOW = "#9a4520"
NU_CREAM = "#f8e2bb"
NU_CREAM_LOW = "#e6c48f"
NU_CREAM_LIGHT = "#fff3dc"
NU_BLUSH = "#f39a8a"
NU_LID = "#6a3218"
NU_NOSE = "#3a221c"
NU_NOSE_SHEEN = "#8a5c50"
NU_TOOTH = "#fffaf0"
NU_EAR_IN = "#f2a78e"
NU_CAP_DARK = "#4f2c14"
NU_CAP_LIGHT = "#bd8649"
NU_CAP_LIP = "#c79459"
NU_CAP_LIP_LOW = "#8c5a2b"
NU_STEM = "#6a4322"
NU_PAW = "#5a321f"
NU_PAW_LOW = "#3d2015"
NU_SCARF = "#2e9a54"
NU_SCARF_LOW = "#1e6e3a"
NU_STRIPE = "#f6eedb"
NU_TAIL = "#c8662d"
NU_TAIL_LOW = "#93431e"
NU_FROST = "#f4d29e"

NU_SKULL = (.214, .2, .198)
NU_EYE = dict(rx=.036, ry=.054, tilt=.05, power=2.1, lid=(0.0, .008), lid_color=NU_LID, lashes=((.5, .006, .18),),
              iris=(.0305, .05, -.001, .003), iris_colors=("#1b100b", "#6b4228"),
              pupil=(.016, .029, 0.0, .001), samples=24)
NU_EYE_AZ, NU_EYE_EL = .3, .06
NU_RING = (.049, .068)  # cream eye ring half axes round each eye
NU_EYE_RAISE = .0024  # the eyes ride over the rings
NU_SNOUT_C = np.array((0.0, .44, .222))
NU_SNOUT_R = (.072, .046, .058)
NU_SNOUT_TURN = Rx(.14)
NU_NOSE_AT = (0.0, .42)  # snout (az, el)
NU_MOUTH_EL = -.3
# Buck teeth (snout frame metres): the left tooth, mirrored for the right.
NU_TOOTH_BOX = [(.0012, .006), (.0122, .006), (.0122, -.017), (.0012, -.017)]
NU_EAR_AT = (1.0, .7)  # skull (az, el) of the left ear root, under the cap
NU_EAR = (.032, .046, .014)  # half width, half height, half thickness
# Acorn cap: rim keys (wrap angle from the front, elevation), shell rows, and the scale grid
# (rows from the lip to the crown, scales round each row).
NU_RIM = ((0.0, .5), (.7, .47), (1.3, .36), (1.9, .23), (2.5, .13), (pi, .09))
NU_CAP_S = (-.04, 0.0, .035, .07, .12, .19, .27, .35, .44, .53, .63, .74, .86, 1.0)
NU_CAP_ROWS = 6
NU_CAP_COLS = 16
NU_HEAD = (1.4, (0.0, .722, .035))  # a touch smaller than the light build's 1.45
# Scarf: the knot over the front gap of the loop and its two striped tails.
NU_KNOT = (.012, .437, .094)
NU_SCARF_TAILS = ([(.02, .425, .1), (.042, .37, .095), (.058, .31, .105)],
                  [(.004, .425, .1), (-.014, .372, .095), (-.022, .33, .1)])
NU_BELLY = ((0.0, .2, .2), (0.0, .12, 1.0), (.085, .118))  # point, direction, half axes
# Tail spine in driver space (added after finish_head, so it is not stretched): out of the
# small of the back, up between the back and the seat, rising behind the left shoulder and
# curling back over at the top, its plume flaring out past the head so it reads from the front
# and from the chase camera, and standing far enough back that the head stays clear of it when
# the finish cheer throws it back. Radii along the spine (the section is NU_TAIL_WIDE wider
# across than it is deep, widening up the plume).
NU_TAIL_PATH = [(.02, .07, -.1), (.05, .085, -.2), (.09, .16, -.262), (.13, .3, -.29), (.165, .47, -.315),
                (.235, .645, -.405), (.268, .81, -.435), (.282, .95, -.485), (.282, 1.04, -.565), (.276, 1.045, -.657),
                (.27, .97, -.717), (.266, .88, -.71), (.266, .845, -.653)]
NU_TAIL_R = (.03, .04, .055, .075, .096, .114, .124, .122, .112, .098, .078, .06, .042)
NU_TAIL_WIDE = (.9, 1.15, 1.3)  # depth, then width at the root and from the middle up
NU_TUFTS = (5, .17)  # tufts round the tail and how far they swell


def nutmeg_rim(a):
    """Acorn cap rim elevation at azimuth a, eased key to key."""
    w = wrap_angle(a)
    e = NU_RIM[-1][1]
    for (w0, e0), (w1, e1) in zip(NU_RIM, NU_RIM[1:]):
        if w <= w1:
            e = e0 + (e1 - e0) * ss(w0, w1, w)
            break
    return e


def nutmeg_cap_offset(a, s):
    """A thick rolled lip, then the scaly bowl stepping out a little at each row of scales."""
    if s < 0:
        return -.004
    lip = .03 * ss(0.0, .04, s) - .008 * ss(.06, .12, s)
    f = max(s - .1, 0.0) / .9 * NU_CAP_ROWS
    return lip + .004 * ss(.2, .7, s) + .004 * (1 - f % 1.0) * ss(.1, .14, s)


def nutmeg_cap_color(P):
    """Light lip, then overlapping scales: each lit at its lower tip and shaded up under the
    next row, darker in the seams between scales; the rows stagger by half a scale."""
    P = np.asarray(P, float)
    D = P - HEAD_C
    a = np.arctan2(D[:, 0], D[:, 2])
    el = np.arcsin(np.clip(D[:, 1] / np.maximum(np.linalg.norm(D, axis=1), 1e-9), -1.0, 1.0))
    rim = np.array([nutmeg_rim(x) for x in a])
    s = (el - rim) / (pi / 2 - rim)
    f = np.clip(s - .1, 0.0, None) / .9 * NU_CAP_ROWS
    row, fv = np.floor(f), f % 1.0
    fu = (a / (2 * pi) * NU_CAP_COLS + .5 * row) % 1.0
    across = 1 - ((fu - .5) / .5) ** 2
    tone = (.25 + .75 * across) * (1 - .75 * fv)
    dark, light = kit.rgb(NU_CAP_DARK), kit.rgb(NU_CAP_LIGHT)
    scales = dark + (light - dark) * tone[:, None]
    low, lip = kit.rgb(NU_CAP_LIP_LOW), kit.rgb(NU_CAP_LIP)
    rim_color = low + (lip - low) * ss(-.02, .04, s)[:, None]
    return np.where((s < .1)[:, None], rim_color, scales)


def acorn_cap(ch, skull):
    """Scaly acorn-cap helmet over the top of the head with a stubby bent stem."""
    cage = shell(skull, nutmeg_rim, nutmeg_cap_offset, samples=NU_CAP_S, K=36)
    ch.add("Head", cage, nutmeg_cap_color, "satin", 1, "cap")
    top, n = skull.point(0.0, pi / 2)
    base = top + n * .026
    knots = [base - n * .012, base + n * .022, base + n * .045 + np.array((.004, 0.0, -.01)),
             base + n * .06 + np.array((.012, 0.0, -.024))]
    cage = kit.tube(kit.catmull(knots, 8), kit.resample([.014, .012, .01, .0085], 8), K=8, dome=1,
                    ends=(False, True))
    ch.add("Head", cage, shade(NU_STEM, vertical=(base[1], base[1] + .07, NU_STEM, NU_CAP_DARK)), "satin", 1,
           "stem")


def nutmeg_snout(ch):
    """Short cream snout with soft whisker pads, a dark button nose, an open grin and two buck
    teeth; returns its SkullMap."""
    c = NU_SNOUT_C
    color = shade(NU_CREAM, spots=[(c + (0.0, .03, .05), .05, NU_CREAM_LIGHT, .45)],
                  vertical=(c[1] - .06, c[1] + .02, NU_CREAM_LOW, NU_CREAM))
    pads = [((.6, -.25, .75), .12, .5), ((-.6, -.25, .75), .12, .5)]
    geo = ch.add("Head", blob(c, NU_SNOUT_R, n=4, turn=NU_SNOUT_TURN, bumps=pads), color, "satin", 1, "snout")
    snout = SkullMap(geo, c)
    p, n = snout.point(*NU_NOSE_AT)
    M = frame_matrix((1.0, 0.0, 0.0), n)

    def wedge(Q):
        return Q * np.column_stack((.72 + .28 * ss(-.015, .015, Q[:, 1]), np.ones(len(Q)), np.ones(len(Q))))

    nose = blob(p + n * .004, (.022, .015, .013), n=2, turn=M, warp=wedge)
    ch.add("Head", nose, shade(NU_NOSE, spots=[(p + n * .014 + UP * .007, .011, NU_NOSE_SHEEN, .55)]), "gloss", 1,
           "nose")
    smile_mouth(ch, snout, NU_MOUTH_EL, SMILE, (.9, .8), teeth=False)
    frame = snout.anchor(0.0, NU_MOUTH_EL)
    for side in (1.0, -1.0):
        outline = rounded_polygon(np.asarray(NU_TOOTH_BOX) * (side, 1.0), .0035)
        geo, _ = pillow(frame, outline, height=.0058, bevel=.0016, base=.0028, rings=2, cluster=1.2,
                        center=tuple(np.asarray(outline).mean(0)))
        ch.add_final("Head", geo, NU_TOOTH, "gloss", "teeth")
    return snout


def squirrel_ears(ch, skull):
    """Round upright ears tipped a little out, rising through the cap, with pink-tan insides."""
    p, _ = skull.point(*NU_EAR_AT)
    d = norm(np.array((.45, 1.0, -.1)))
    f = np.array((.3, 0.0, 1.0))
    f = norm(f - np.dot(f, d) * d)
    M = frame_matrix(np.cross(d, f), f)
    rx, ry, rz = NU_EAR
    c = p + d * .05

    def point(Q):
        out = Q.copy()
        out[:, 0] *= 1 - .38 * ss(-.1, 1.0, Q[:, 1] / ry)
        return out

    mirrored_add(ch, "Head", blob(c, NU_EAR, n=3, turn=M, warp=point), NU_FUR, "satin", 1, "ear")
    pad = blob(c + M @ np.array((0.0, -.002, rz * .62)), (rx * .6, ry * .62, .005), n=2, turn=M, warp=point)
    mirrored_add(ch, "Head", pad, NU_EAR_IN, "satin", 1, "ear_pad")


def nutmeg_scarf(ch, suit):
    """Tiny green knit scarf: a loop round the neck, a knot over its front gap and two short
    tails striped in cream (before finish_head, so it rises with the chest)."""
    green = shade(NU_SCARF, vertical=(.4, .47, NU_SCARF_LOW, NU_SCARF))
    collar(ch, "light", green, drop=.01, thick=(.028, .024), start=.25, rise=.02, name="scarf")
    ch.add("Body", blob(NU_KNOT, (.026, .022, .02), n=2), green, "matte", 1, "scarf")
    stripe, base, low = kit.rgb(NU_STRIPE), kit.rgb(NU_SCARF), kit.rgb(NU_SCARF_LOW)

    def striped(P):
        P = np.asarray(P, float)
        cream = ((P[:, 1] - .3) / .026) % 1.0 < .42
        green = base + (low - base) * (.4 * (1 - ss(.3, .42, P[:, 1])))[:, None]
        return np.where(cream[:, None], stripe, green)

    for path in NU_SCARF_TAILS:
        band(ch, "Body", suit, path, .019, .006, striped, "matte", samples=10, lift=.008, name="scarf_tail",
             taper=(0.0, 0.0))


def tuft_ring(phase, amount, lobes):
    """Radial swell for one tail ring: `lobes` soft tufts, turned by phase."""
    def radial(t):
        return 1 + amount * (np.maximum(np.cos(lobes * t + phase), 0.0) ** 2 - .3)
    return radial


def bushy_tail(ch, samples=38, K=14):
    """Huge bushy tail on Body: a swept section swelling into staggered tufts, wider across than
    deep, cinnamon darkening to the root and frosted pale along its edges and tip."""
    P = kit.catmull(NU_TAIL_PATH, samples)
    R = kit.resample(NU_TAIL_R, samples)
    T, N, B = kit.frames(P)
    u = np.linspace(0.0, 1.0, samples)
    deep, root, plume = NU_TAIL_WIDE
    wide = root + (plume - root) * ss(.3, .5, u)
    lobes, swell = NU_TUFTS
    rings = []
    for i in range(samples):
        amount = swell * ss(.08, .25, u[i]) * (1 - .5 * ss(.9, 1.0, u[i]))
        rings.append(kit.ring(P[i], N[i], B[i], R[i] * deep, R[i] * wide[i], K,
                              radial=tuft_ring(2.1 * i, amount, lobes)))
    for k in (1, 2):
        a = k / 3 * pi / 2
        rings.append(kit.ring(P[-1] + T[-1] * R[-1] * sin(a) * .9, N[-1], B[-1], R[-1] * deep * cos(a),
                              R[-1] * wide[-1] * cos(a), K))
    cage = kit.loft(rings, True, True, end_pole=P[-1] + T[-1] * R[-1] * .9)
    low, mid, frost = kit.rgb(NU_TAIL_LOW), kit.rgb(NU_TAIL), kit.rgb(NU_FROST)

    def color(V):
        V = np.asarray(V, float)
        i = ((V[:, None, :] - P[None, :, :]) ** 2).sum(2).argmin(1)
        D = V - P[i]
        across = np.abs((D * B[i]).sum(1)) / (R[i] * wide[i])
        q = np.hypot((D * N[i]).sum(1) / (R[i] * deep), across)
        base = low + (mid - low) * ss(.05, .3, u[i])[:, None]
        f = np.clip(.9 * ss(.55, .95, across) + .5 * ss(.95, 1.08, q) + .6 * ss(.84, 1.0, u[i]), 0.0, 1.0)
        return base + (frost - base) * f[:, None]

    ch.add("Body", cage, color, "satin", 1, "tail")


def nutmeg():
    ch = Character("nutmeg", "Nutmeg")
    ch.ao_strength.update(snout=.2, ear_pad=.2)
    spots = [((.1, .45, .2), .085, NU_CREAM, .92), ((-.1, .45, .2), .085, NU_CREAM, .92),
             ((0.0, .38, .19), .08, NU_CREAM, .92), ((.125, .47, .19), .032, NU_BLUSH, .45),
             ((-.125, .47, .19), .032, NU_BLUSH, .45)]
    cage = jaw(blob(HEAD_C, NU_SKULL, n=5, bumps=SKULL_BUMPS), HEAD_C, taper=.14, chin=.06)
    skull = SkullMap(ch.add("Head", cage, shade(NU_FUR, spots=spots), "satin", 1, "skull"), HEAD_C)

    # Face: a cream snout, cream eye rings under big dark eyes, ears and the acorn cap.
    snout = nutmeg_snout(ch)
    for side in (1.0, -1.0):
        ring_geo, _ = pillow(skull.anchor(side * NU_EYE_AZ, NU_EYE_EL), ellipse_outline(*NU_RING, 36, tilt=side * .05),
                             height=.0012, bevel=.002, base=-.001, rings=3, cluster=1.3, center=(0.0, 0.0))
        ch.add_final("Head", ring_geo, NU_CREAM, "satin", "eye_ring")
    raised_eyes(ch, skull, NU_EYE_AZ, NU_EYE_EL, NU_EYE, (NU_EYE_RAISE, NU_EYE_RAISE))
    squirrel_ears(ch, skull)
    acorn_cap(ch, skull)
    drop_faces(ch, "skull", above_rim(HEAD_C, nutmeg_rim, .12))
    ch.cull(("skull",), Surface(snout.geo), .002)

    # Body: cinnamon fur with a cream belly, dark paws and feet, and the scarf.
    fur = shade(NU_FUR, vertical=(0.0, .36, NU_FUR_LOW, NU_FUR))
    suit = body(ch, "light", fur, "satin")
    point, direction, (rx, ry) = NU_BELLY
    patch(ch, suit, point, direction, ellipse_outline(rx, ry, 40), NU_CREAM, "satin", height=.004, name="belly")
    paw = shade(NU_PAW, vertical=(.06, .24, NU_PAW_LOW, NU_PAW))
    limbs(ch, "light", sleeve=fur, glove=paw, pants=fur, shoe=NU_PAW, cuff_color=NU_PAW,
          cuff_profile=[(.05, 0.0), (.06, .006), (.062, .02), (.054, .03)], glove_finish="satin", shoe_finish="satin")
    nutmeg_scarf(ch, suit)
    finish_head(ch, "light", NU_CREAM, scale=NU_HEAD[0], center=NU_HEAD[1])
    for q in ch.parts:
        if q.name in ("neck", "sleeve", "leg"):
            q.finishes = ["satin"] * len(q.finishes)
    bushy_tail(ch)
    return ch


# ---------------------------------------------------------------------------

# slug (racing/driver_roster.gd SLUGS): builder. Builders are added as each character lands.
DRIVERS = {
    "presto": presto,
    "wisp": wisp,
    "gusto": gusto,
    "bessie": bessie,
    "frosh": frosh,
    "nutmeg": nutmeg,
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


def build_and_export(slug, materials, layout_index=None, parts=False, bounds=False):
    ch = DRIVERS[slug]()
    collection = bpy.data.collections.new(slug)
    bpy.context.scene.collection.children.link(collection)
    ao = kit.bake_occlusion(ch)
    root = ch.build(collection, materials, ao)
    OUT.mkdir(parents=True, exist_ok=True)
    # Stage the export in a short temporary path: Windows Blender reaches a deep WSL worktree
    # only through a \\?\ long path, which the glTF exporter's directory handling rejects.
    with tempfile.TemporaryDirectory() as tmp:
        staged = Path(tmp) / f"{slug}.glb"
        kit.export_glb(collection, root, staged)
        shutil.copyfile(staged, OUT / f"{slug}.glb")
    groups, finishes = ch.report()
    total = sum(groups.values())
    detail = ", ".join(f"{k} {v}" for k, v in groups.items())
    over = []
    if total > BUDGET_TRIANGLES:
        over.append(f"over {BUDGET_TRIANGLES} triangles")
    if len(finishes) > BUDGET_MATERIALS:
        over.append(f"over {BUDGET_MATERIALS} materials")
    print(f"[mk_cast_b] {slug:10s} {ch.title:12s} {total:6d} tris ({detail})  {len(finishes)} materials: "
          f"{', '.join(finishes)}" + (f"  !! {'; '.join(over)}" if over else ""))
    if parts:
        named = {}
        for p in ch.parts:
            key = f"{p.pivot}/{p.name}"
            named[key] = named.get(key, 0) + p.geo.triangles()
        print("  " + ", ".join(f"{k} {v}" for k, v in sorted(named.items(), key=lambda kv: -kv[1])))
    if bounds:
        print_bounds(ch)
    # Rename the exported objects and their meshes so the next driver built in this session
    # gets the same unsuffixed names ("BodyGeometry", not "BodyGeometry.001") in its GLB.
    for obj in collection.objects:
        obj.name = f"{slug}_{obj.name}"
        if obj.data is not None:
            obj.data.name = f"{slug}_{obj.data.name}"
    if layout_index is not None:
        root.location.x = (layout_index % 5 - 2) * .9
    return total


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parts = "--parts" in argv
    bounds = "--bounds" in argv
    slugs = [a for a in argv if not a.startswith("--")] or list(DRIVERS)
    kit.reset_scene()
    for name, spec in EXTRA_FINISHES.items():
        kit.FINISHES.setdefault(name, spec)
    materials = kit.shared_materials()
    for index, slug in enumerate(slugs):
        build_and_export(slug, materials, index, parts, bounds)


if __name__ == "__main__":
    main()
