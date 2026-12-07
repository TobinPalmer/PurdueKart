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
(jewel: clear-coated gold and gems).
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
from driver_kit import Character, Geo, Surface, blob, lathe, norm, Rx, Ry, Rz, UP, smoothstep as ss  # noqa: E402
from driver_parts import (  # noqa: E402
    PlaneFrame, above_rim, add_eyes, closed_spline, drop_faces, grip_point, orient_out, pillow, rim_radial,
    ribbon, seat_blob, shade, shell, skull_blob)
from author_drivers import (  # noqa: E402
    HEAD_C, SMIRK, badge, body, finish_head, head_base, limbs, mirrored_add, smile_mouth, wrap_angle)

OUT = SOURCE.parent / "cast"
# Finishes beyond driver_kit.FINISHES (registered in main before the shared materials).
EXTRA_FINISHES = {"jewel": {"roughness": .12, "metallic": .3}}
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
    hair_shade = shade(PR_HAIR, spots=[((.15, .58, .1), .08, PR_HAIR_LIGHT, .4), ((-.15, .58, .1), .08, PR_HAIR_LIGHT, .4),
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
    mirrored_add(ch, "Body", wing.moved(knot + (.031, 0.0, -.003)), shade(PR_RED, vertical=(.43, .46, PR_RED_LOW, PR_RED)),
                 "satin", 1, "bow_wing")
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

# slug (racing/driver_roster.gd SLUGS): builder. Builders are added as each character lands.
DRIVERS = {
    "presto": presto,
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
    for obj in collection.objects:
        obj.name = f"{slug}_{obj.name}"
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
