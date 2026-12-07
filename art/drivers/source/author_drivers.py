"""Author the Campus Circuit driver GLBs (Blender 5.2+).

blender --background --python art/drivers/source/author_drivers.py -- [slug ...] [--blend]

Every driver is an original procedural character built from driver_kit cages and
driver_parts decals. Each GLB keeps the rig contract the karts expect:

  DriverRig
    Body       (0, 0, 0)            torso, legs, seat-side clothing
    Head       (0, .545, .055)      skull, face, hair and headwear
      Eyes     eye midpoint         eye decals (scale Y to blink)
    WheelArm   (-.17, .214, .020)   right shoulder, hand on the wheel
    CarryArm   (.17, .214, .020)    left shoulder, hand on the wheel
      CarrySocket (.137, .162, .456)

Slugs default to every driver. --blend also saves campus-drivers.blend with all
built characters laid out side by side.
"""
import sys
from math import pi, sin, cos, asin, exp
from pathlib import Path

SOURCE = Path(__file__).resolve().parent
if str(SOURCE) not in sys.path:
    sys.path.insert(0, str(SOURCE))

import bpy  # noqa: E402
import numpy as np  # noqa: E402

import driver_kit as kit  # noqa: E402
from driver_kit import (Character, blob, lathe, norm, rot, CARRY_SHOULDER, UP)  # noqa: E402
from driver_parts import (  # noqa: E402
    SkullMap, PlaneFrame, WHEEL_NORMAL, add_eyes, above_rim, axis_to, clip_outline, closed_spline,
    cuff, drop_faces, fist, frame_matrix, grip_point, limb, mirror_x, pillow, ribbon, shade, shell,
    skull_blob, seat_blob, torso, visor, ellipse_outline)

OUT = SOURCE.parent


def arm_pivot(side):
    return "CarryArm" if side > 0 else "WheelArm"


def seat_on(surface, point, direction, lift=0.0):
    p, n = surface.seat(np.asarray(point, float), np.asarray(direction, float))
    return p + n * lift, n


def strap_path(surface, points, lift=.003, samples=12):
    from driver_kit import catmull
    P = catmull(points, samples)
    out, normals = [], []
    for p in P:
        hit, n = surface.nearest(p)
        out.append(hit + n * lift)
        normals.append(n)
    return np.array(out), np.array(normals)


def gloved_arms(ch, *, sleeve, glove, shoulder=CARRY_SHOULDER, elbow=(.25, .13, .19), phi=1.01,
                size=(.052, .055, .0655), radii=(.062, .058, .052, .045), cuff_profile=None,
                cuff_color=None, bare=False, cuff_at=.024, sleeve_finish=None, glove_finish="satin",
                stripe=None, sleeve_tags=None, cuff_scale=1.1):
    """Both arms reaching the wheel; authored on the driver's left, mirrored to the right.

    The arm pivots move to `shoulder` (and its mirror) so the kart's arm poses turn the
    arm about the visual shoulder. The fist stays on the rim, so CarrySocket keeps its
    contract position. stripe=(colour, half width) runs a flat stripe down the outside of
    each sleeve. sleeve_tags(band, segment) picks a sleeve colour per cage face (checks,
    stripes) when `sleeve` is a list. cuff_scale grows the cuff radii so the cuff reads
    as a chunky glove gauntlet. Returns (grip, palm centre, fist frame, wrist, direction).
    """
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    G = grip_point(phi, 1.0)
    E = np.asarray(elbow, float)
    cages, palm, M = fist(G, norm(G - E), phi, 1.0, size)
    direction = norm(palm - E)
    wrist = palm - direction * (size[2] * 1.0)
    mid = S + (E - S) * .5 + np.array((.012, .0, -.01))
    if sleeve_tags is None:
        arm = limb([S, mid, E, wrist - direction * .006], radii, samples=5, K=8, dome=1)
    else:
        arm = tagged_limb([S, mid, E, wrist - direction * .006], radii, 5, 8, sleeve_tags)
    sleeve_geo, _ = ch.mirror_add(arm_pivot, arm, sleeve, sleeve_finish or ("matte" if not bare else "satin"),
                                  1, "sleeve")
    if stripe is not None:
        color, half_width = stripe
        centre = kit.catmull([S, mid, E, wrist - direction * .006], 16)
        T = norm(np.gradient(centre, axis=0))
        out = np.array((1.0, .6, -.2))
        O = norm(out - (T @ out)[:, None] * T)
        guide = centre + O * kit.resample(radii, 16)[:, None]
        path, normals = strap_path(kit.Surface(sleeve_geo), guide[1:-1], lift=.0012, samples=14)
        radii_s = np.column_stack((np.full(len(path), .0024), np.full(len(path), half_width)))
        ch.mirror_add(arm_pivot, kit.tube(path, radii_s, K=6, normals=normals), color, "matte", 0,
                      "sleeve_stripe")
    if cuff_profile is None:
        cuff_profile = [(.042, 0.0), (.053, .006), (.058, .018), (.054, .030), (.043, .036)]
    if cuff_profile:
        cuff_profile = [(r * cuff_scale, d) for r, d in cuff_profile]
        ring_cage = cuff(wrist - direction * cuff_at, direction, cuff_profile, K=8)
        ch.mirror_add(arm_pivot, ring_cage, cuff_color or glove, "satin", 1, "cuff")
    for k, cage in enumerate(cages):
        ch.mirror_add(arm_pivot, cage, glove, glove_finish, 1, f"hand{k}")
    return G, palm, M, wrist, direction


# ---------------------------------------------------------------------------
# Shared heads, caps and bodies


def tagged_limb(points, radii, samples, K, tags):
    """limb() whose cage faces take tags(band, segment), for checked or striped sleeves."""
    P = kit.catmull(points, samples)
    R = kit.resample(radii, samples)
    _T, N, B = kit.frames(P)
    rings = [kit.ring(P[i], N[i], B[i], R[i], R[i], K) for i in range(len(P))]
    return kit.loft(rings, True, True, tags)


def mirrored_add(ch, pivot, cage, colors, finish="satin", levels=1, name="part"):
    """Add a cage authored on the driver's left (+X) and its mirror, both on one pivot."""
    return ch.mirror_add(lambda side: pivot, cage, colors, finish, levels, name)


def lobes(ch, skull, specs, color, finish="matte", name="lobe", n=2):
    """Puffy blobs seated on the skull: [(az, el, (rx, ry, rz), spin, sink)].

    Specs with az == 0 sit on the centre line; the rest are mirrored to the right side.
    """
    for az, el, radii, spin, sink in specs:
        cage = skull_blob(skull, az, el, radii, spin=spin, sink=sink, n=n)
        if abs(az) < 1e-6:
            ch.add("Head", cage, color, finish, 1, name)
        else:
            mirrored_add(ch, "Head", cage, color, finish, 1, name)


def brows(ch, skull, az, el, curve, widths, color, height=.009, bevel=.008, tube=False):
    """Raised brows above both eyes; curve is authored for the driver's left eye.

    tube=True makes each brow one smooth tube tapering with `widths` (full widths along
    the curve) instead of a flat ribbon.
    """
    for side in (1.0, -1.0):
        frame = skull.anchor(side * az, el)
        if tube:
            uv = kit.catmull(np.asarray(curve, float) * (side, 1.0), 10)
            W = kit.resample(np.asarray(widths, float), len(uv)) * .5
            P, N = frame(uv, height * .3)
            R = np.column_stack((height * .6 * np.sqrt(W / W.max()), W))
            ch.add("Head", kit.tube(P, R, K=6, normals=N, dome=1), color, "matte", 0, "brow")
            continue
        geo, _ = ribbon(frame, np.asarray(curve, float) * (side, 1.0), widths, height=height,
                        bevel=bevel, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, color, "matte", "brow")


def seated_legs(ch, color, shoe, *, hip=.085, knee=(.10, .10, .25), foot=(.095, .03, .40),
                radii=(.062, .056, .048), shoe_radii=(.052, .042, .075), hip_y=0.0, sole=None,
                shoe_finish="gloss", samples=3, K=5):
    """Thighs from the seat to the pedals and a shoe on each foot (sole: colour of tag 1).

    The thighs sit inside the kart tub, so they stay light (K 5, 3 samples per span, one
    dome ring where they meet the seat and the shoe).
    """
    for side in (1.0, -1.0):
        leg = limb([(side * hip, hip_y, .02), (side * knee[0], knee[1], knee[2]),
                    (side * foot[0], foot[1], foot[2])], radii, samples=samples, K=K, dome=1)
        ch.add("Body", leg, color, "matte", 1, "leg")
        centre = np.array((side * foot[0], foot[1] - .03, foot[2] + .05))
        if sole is None:
            boot = blob(centre, shoe_radii, n=1, bumps=[((0, .5, 1), .1, .5)])
            ch.add("Body", boot, shoe, shoe_finish, 1, "shoe")
        else:
            low = centre[1] - shoe_radii[1] * .45
            boot = blob(centre, shoe_radii, n=1, bumps=[((0, .5, 1), .1, .5)])
            ch.add("Body", boot, lambda P, low=low: np.where((P[:, 1] < low)[:, None], kit.rgb(sole),
                                                           kit.rgb(shoe)), shoe_finish, 1, "shoe")


# ---------------------------------------------------------------------------
# Shared accessories for the original cast

def place_head(ch, C, scale, center, neck=None, neck_bottom=None, neck_radius=.042):
    """Grow the Head/Eyes parts about the authored skull centre C and move it to `center`.

    Heads are authored at a common skull size (radius ~.2) so the decal defaults fit, then
    pushed to their chibi size; the Head node stays at the rig's neck position. neck (a
    skin colour) adds a neck tube on the Head pivot from inside the skull down to
    neck_bottom = (y, z) inside the collar, so no view sees daylight under the head;
    neck_radius is in authored head units and grows with the head.
    """
    C = np.asarray(C, float)
    center = np.asarray(center, float)
    ch.scale_parts(scale, about=C, lift=center - C, pivots=("Head", "Eyes"))
    if neck is not None:
        R, r = .2 * scale, neck_radius * scale
        y0, z0 = neck_bottom
        top = center + np.array((0.0, -.45 * R, -.1 * R))
        P = np.array([(0.0, y0 + (top[1] - y0) * t, z0 + (top[2] - z0) * t) for t in (0.0, .35, .7, 1.0)])
        ch.add("Head", kit.tube(P, np.tile((r, r), (4, 1)), K=12, dome=1), neck, "satin", 0, "neck")


def stretch_torso(ch, dy, top, base=-.005, keep=("leg", "shoe")):
    """Stretch every Body part (but the legs) upward so the torso top at `top` rises by dy.

    Raises the chest, collar and neck wear with a head that moved up, keeping the seat.
    """
    names = {p.name for p in ch.parts if p.pivot == "Body"} - set(keep)
    k = (top + dy - base) / (top - base)
    ch.scale_parts((1.0, k, 1.0), about=(0.0, base, 0.0), pivots=("Body",), names=names)


def jaw(cage, C, taper=.12, depth=.35, radius=.2, chin=0.0):
    """Narrow a skull cage below its centre toward a softer, smaller chin.

    chin lifts the bottom of the skull by that fraction, shortening the lower face.
    """
    C = np.asarray(C, float)

    def warp(V):
        d = V - C
        t = np.clip(-d[:, 1] / radius, 0, 1) ** 1.6
        out = V.copy()
        out[:, 0] = C[0] + d[:, 0] * (1 - taper * t)
        out[:, 1] = C[1] + d[:, 1] * (1 - chin * t)
        out[:, 2] = C[2] + d[:, 2] * (1 - taper * depth * t)
        return out

    return cage.warped(warp)


def band(ch, pivot, surface, points, half_width, thickness, color, finish="matte", samples=16,
         lift=None, name="band", K=8, taper=(.1, .1)):
    """Flat strap lying on a surface through control points (straps, seams, waistbands).

    The band sinks half its thickness into the surface (lift defaults to .5 x thickness)
    so it hugs curves, and taper=(start, end) narrows that fraction of each end to a
    point (0 leaves the end square, e.g. where it tucks under a collar). End paths
    about .02 m short of a silhouette so nothing overshoots the outline.
    """
    lift = thickness * .5 if lift is None else lift
    path, normals = strap_path(surface, points, lift=0.0, samples=samples)
    s = np.linspace(0, 1, len(path))
    f = np.ones(len(path))
    if taper[0] > 0:
        f = np.minimum(f, np.clip(s / taper[0], 0, 1) ** .6)
    if taper[1] > 0:
        f = np.minimum(f, np.clip((1 - s) / taper[1], 0, 1) ** .6)
    f = np.maximum(f, .12)
    path = path + normals * (lift * f)[:, None]
    radii = np.column_stack((thickness * f, half_width * f))
    return ch.add(pivot, kit.tube(path, radii, K=K, normals=normals), color, finish, 0, name)


def neck_loop(y, rx, rz, cz=0.0, start=.35, rise=0.0, samples=14):
    """Control points around the neck from the front-left, behind, to the front-right.

    start is the gap half-angle at the front (az from +Z); rise lifts the back.
    """
    az = np.linspace(start, 2 * pi - start, samples)
    back = (1 - np.cos(az)) / 2
    return np.column_stack((np.sin(az) * rx, y + rise * back, np.cos(az) * rz + cz))


def freckles(ch, skull, specs, color, radius=.0055):
    """Tiny raised dots [(az, el)] on the driver's left cheek, mirrored to the right."""
    for az, el in specs:
        for side in (1.0, -1.0):
            frame = skull.anchor(side * az, el)
            geo, _ = pillow(frame, ellipse_outline(radius, radius * .85, 8), height=.0011,
                            bevel=.0016, base=-.0008, rings=2, cluster=1.2, center=(0.0, 0.0))
            ch.add_final("Head", geo, color, "matte", "freckle")


def squash(geo, origin, d, sx, sy):
    """Scale geometry across direction d about origin: sx horizontally, sy vertically."""
    u = norm(np.cross(UP, d))
    v = np.cross(d, u)

    def warp(V):
        Q = V - origin
        return origin + np.outer(Q @ u * sx, u) + np.outer(Q @ v * sy, v) + np.outer(Q @ d, d)

    return geo.warped(warp)


def goggles(ch, surface_map, az, el, *, rim, lens, strap, radius=.05, depth=.024, tilt=.25,
            strap_el=None, rim_finish="metal", strap_width=.012, name="goggle", shape=(1.0, 1.0), K=8):
    """Pair of round goggles resting on a cap or hair surface, with a strap behind.

    lens: (top colour, bottom colour). strap_el(az) gives the strap's elevation on the
    same surface map; it runs from one rim around the back to the other. shape=(sx, sy)
    stretches round lenses into ovals.
    """
    lens_top, lens_bottom = kit.rgb(lens[0]), kit.rgb(lens[1])
    sx, sy = shape
    centres = []
    for side in (1.0, -1.0):
        p, n = surface_map.point(side * az, el)
        d = norm(n + UP * tilt)
        frame = cuff(p - d * .01, d, [(radius * .8, 0.0), (radius, .006), (radius * 1.03, depth * .6),
                                      (radius * .8, depth * 1.02)], K=K)
        c = p + d * (depth * .62)
        glass = seat_blob(c, d, (radius * .8, radius * .8, radius * .32), sink=.5, n=2)
        if (sx, sy) != (1.0, 1.0):
            frame, glass = squash(frame, p, d, sx, sy), squash(glass, p, d, sx, sy)
        ch.add("Head", frame, rim, rim_finish, 1, f"{name}_rim")
        top = c[1] + radius * sy * .5
        bottom = c[1] - radius * sy * .8

        def lens_color(P, top=top, bottom=bottom):
            t = np.clip((P[:, 1] - bottom) / (top - bottom), 0, 1)[:, None]
            return lens_bottom * (1 - t) + lens_top * t

        ch.add("Head", glass, lens_color, "eye", 1, f"{name}_lens")
        centres.append((p, d))
    (pl, dl), (pr, dr) = centres
    bridge = kit.tube(np.array([pl + dl * depth * .45 - np.array((radius * sx * .9, 0, 0)),
                                (pl + pr) / 2 + (dl + dr) / 2 * depth * .7,
                                pr + dr * depth * .45 + np.array((radius * sx * .9, 0, 0))]),
                      np.tile((.0075, .0075), (3, 1)), K=6, dome=1)
    ch.add("Head", bridge, rim, rim_finish, 0, f"{name}_rim")
    if strap is not None:
        start = az + radius * sx / max(surface_map.radius(az, el), .05) * 1.05
        angles = np.linspace(start, 2 * pi - start, 13)
        els = np.array([strap_el(a) if strap_el else el for a in angles])
        P, N = surface_map.points(angles, els, .0035)
        radii = np.column_stack((np.full(len(P), .0035), np.full(len(P), strap_width)))
        ch.add("Head", kit.tube(kit.catmull(P, 15), kit.resample(radii, 15), K=6,
                                normals=kit.catmull(N, 15)), strap, "matte", 0, f"{name}_strap")
    return centres


def closed_tube(points, radii, K=12, normals=None):
    """Seamless tube around a closed loop of points; radii (M, 2) along the normal/binormal."""
    P = np.asarray(points, float)
    M = len(P)
    T = norm(np.roll(P, -1, 0) - np.roll(P, 1, 0))
    n = np.tile(UP, (M, 1)) if normals is None else np.asarray(normals, float)
    N = norm(n - (n * T).sum(1)[:, None] * T)
    B = np.cross(T, N)
    R = np.broadcast_to(np.asarray(radii, float), (M, 2))
    V = np.vstack([kit.ring(P[i], N[i], B[i], R[i, 0], R[i, 1], K) for i in range(M)])
    F = [(i * K + j, i * K + (j + 1) % K, (i + 1) % M * K + (j + 1) % K, (i + 1) % M * K + j)
         for i in range(M) for j in range(K)]
    return kit.Geo(V, F)


def rim_piping(skull, rim, lift, radii, samples=64, K=8):
    """Closed roll following a shell's rim line (fleece edges, piping), as a cage."""
    az = 2 * pi * np.arange(samples) / samples
    P, N = skull.points(az, [rim(a) for a in az], lift)
    return closed_tube(P, radii, K, normals=N)


def lock(ch, surface_map, path, *, width, thickness=.011, curl=.015, color, finish="satin",
         name="hair", mirror=False, samples=9, sink=.6, tip=.06, power=1.7):
    """Tapered hair lock lying on a surface along [(az, el), ...] root to tip.

    The root starts sunk into the surface (it grows from the scalp or from under a cap)
    and curl lifts the tip off it. mirror adds the lock on the other side. tip is the
    width left at the tip (a fraction of `width`) and power how late the taper starts,
    so chunky locks stay wide and round instead of ending in shards.
    """
    path = np.asarray(path, float)
    for side in ((1.0, -1.0) if mirror else (1.0,)):
        t = np.linspace(0, 1, 7)
        ctrl = kit.resample(path, 7) if len(path) == 2 else kit.catmull(path, 7)
        lifts = -thickness * sink * (1 - t) + curl * t ** 2 + thickness * .4
        P, N = surface_map.points(side * ctrl[:, 0], ctrl[:, 1], lifts)
        P = kit.catmull(P, samples)
        N = norm(kit.resample(N, samples))
        s = np.linspace(0, 1, samples)
        R = np.column_stack((thickness * (1 - .65 * s), width * np.maximum(1 - s ** power, tip)))
        geo = kit.tube(P, R, K=6, normals=N, dome=1)
        ch.add("Head", geo, color, finish, 0, name)


MOUTH = "#5a1521"
TONGUE = "#ee6e82"


def mouth(ch, skull, el, outline, tongue=None, *, color=MOUTH, tongue_color=TONGUE, az=0.0,
          teeth=None, teeth_color="#fbfbf7", frame=None):
    """Open mouth decal (dark interior) with an optional raised tongue and upper teeth.

    frame overrides the skull anchor (a mouth set into a beard, for instance).
    """
    frame = skull.anchor(az, el) if frame is None else frame
    geo, _ = pillow(frame, outline, height=.0012, bevel=.0016, base=-.0012, rings=3, cluster=1.4,
                    center=(0.0, 0.0))
    ch.add_final("Head", geo, color, "satin", "mouth")
    if tongue is not None:
        inner = clip_outline(tongue, tongue.mean(0), outline, .9)
        geo, _ = pillow(frame, inner, height=.0026, bevel=.0022, base=.0006, rings=2, cluster=1.2,
                        center=tuple(tongue.mean(0)))
        ch.add_final("Head", geo, tongue_color, "satin", "tongue")
    if teeth is not None:
        inner = clip_outline(teeth, teeth.mean(0), outline, .93)
        geo, _ = pillow(frame, inner, height=.0021, bevel=.0012, base=.0008, rings=2, cluster=1.2,
                        center=tuple(teeth.mean(0)))
        ch.add_final("Head", geo, teeth_color, "gloss", "teeth")


def trim_tube(ch, pivot, surface, points, radius, color, finish="gloss", samples=12, lift=.004,
              name="trim", K=8):
    path, normals = strap_path(surface, points, lift=lift, samples=samples)
    r = np.tile(radius, (len(path), 1)) if np.ndim(radius) else np.full((len(path), 2), radius)
    ch.add(pivot, kit.tube(path, r, K=K, normals=normals), color, finish, 0, name)


def dir_angles(d):
    """(az, el) of a direction, matching driver_parts.sph."""
    d = norm(np.asarray(d, float))
    return float(np.arctan2(d[0], d[2])), float(np.arcsin(np.clip(d[1], -1, 1)))


def arc_points(surface_map, directions, lift=0.0):
    """Points (and normals) where each direction from the map centre meets the surface."""
    angles = [dir_angles(d) for d in directions]
    return surface_map.points([a for a, _ in angles], [e for _, e in angles], lift)


def wrap_angle(a):
    return abs(np.arctan2(sin(a), cos(a)))


def tip_dips(a, tips, round_=.5):
    """Clump tips below a hairline at azimuth a: tips [(az, depth, left width, right width)].

    Each clump is a lobe with convex sides ending in a soft point; neighbouring lobes
    meet in a notch.
    """
    total = 0.0
    for a0, depth, left, right in tips:
        d = float(np.arctan2(sin(a - a0), cos(a - a0)))
        x = abs(d) / (left if d < 0 else right)
        if x < 1:
            total += depth * (1 - x) * (1 + round_ * x)
    return total


def front_azimuths(K, focus=.45):
    """K increasing azimuths over one turn, packed toward the face (az 0) for detailed rims."""
    u = 2 * pi * np.arange(K) / K - pi
    return u - focus * np.sin(u)


def rim_coords(P, C, rim):
    """Azimuth, elevation and shell height s (0 at rim(az), 1 at the crown) of points around C."""
    d = np.asarray(P, float) - C
    az = np.arctan2(d[:, 0], d[:, 2])
    el = np.arcsin(np.clip(d[:, 1] / np.maximum(np.linalg.norm(d, axis=1), 1e-9), -1, 1))
    rims = np.array([rim(a) for a in az])
    return az, el, np.clip((el - rims) / (pi / 2 - rims), 0, 1)


# ---------------------------------------------------------------------------
# Ellis (ellis.glb), Aviation club, lightweight: a small, plucky student pilot in a
# padded leather flying cap with ear flaps, brass goggles pushed up, a red scarf and
# a sage flight jacket with a fleece collar.

ELLIS_SKIN = "#f6c6a0"
ELLIS_BLUSH = "#f28a78"
ELLIS_FRECKLE = "#c9774f"
ELLIS_HAIR = "#d3602a"
ELLIS_HAIR_LIGHT = "#ef8a4a"
ELLIS_BROW = "#a3471d"
ELLIS_LEATHER = "#8a5634"
ELLIS_LEATHER_LIGHT = "#b07a4c"
ELLIS_SEAM = "#5e3622"
ELLIS_BRASS = "#dba94a"
ELLIS_LENS = ("#a8eef5", "#2a86b0")
ELLIS_STRAP = "#d8b47a"
ELLIS_JACKET = "#7f8c47"
ELLIS_JACKET_LOW = "#64703a"
ELLIS_RIB = "#4e5829"
ELLIS_FLEECE = "#f3e6ca"
ELLIS_FLEECE_LOW = "#dcc8a2"
ELLIS_SCARF = "#e8402b"
ELLIS_SCARF_LOW = "#c22d1f"
ELLIS_GLOVE = "#a86f3d"
ELLIS_GAUNTLET = "#6d3b20"
ELLIS_PANTS = "#9b8259"
ELLIS_BOOT = "#4b2b18"
ELLIS_PATCH = "#25418f"

ELLIS_EYE = dict(rx=.031, ry=.052, tilt=-.04, power=2.1, lid=(0.0, .0078), lashes=((.5, .0055, .2),),
                 iris=(.0215, .045, -.0025, .006), iris_colors=("#5b3216", "#c78c47"),
                 pupil=(.0102, .0204, 0.0, .001), samples=24)


def ellis_cap_rim(a):
    """Flying-cap edge (elevation on the skull): above the brows, low ear flaps, low nape."""
    w = wrap_angle(a)
    return -.13 + .54 * cos(w) + .12 * cos(2 * w) - .46 * exp(-((w - 1.65) / .36) ** 4)


def ellis():
    ch = Character("ellis", "Ellis")
    C = np.array((0.0, .53, .05))
    skin = shade(ELLIS_SKIN, spots=[((.1, .49, .225), .055, ELLIS_BLUSH, .6),
                                    ((-.1, .49, .225), .055, ELLIS_BLUSH, .6)])
    skull_cage = jaw(blob(C, (.212, .2, .2), n=5, bumps=[((0, -.55, 1), .05, .45), ((.75, -.5, .55), .05, .4),
                                                         ((-.75, -.5, .55), .05, .4), ((0, .25, -1), .03, .6)]),
                     C, taper=.16, chin=.08)
    skull = SkullMap(ch.add("Head", skull_cage, skin, "satin", 1, "skull"), C)

    # Face: big warm eyes, short brows, a button nose, an open grin and freckles.
    add_eyes(ch, skull, .25, .03, ELLIS_EYE)
    brows(ch, skull, .25, .03, ((-.028, .064), (-.006, .073), (.018, .075), (.04, .067)),
          (.012, .016, .014, .007), ELLIS_BROW, height=.0075, tube=True)
    p, n = skull.point(0.0, -.15)
    nose = skull_blob(skull, 0.0, -.15, (.026, .02, .0145), sink=.42, n=2)
    ch.add("Head", nose, shade(ELLIS_SKIN, spots=[(p + n * .03, .025, ELLIS_BLUSH, .4)]), "satin", 1, "nose")
    grin = closed_spline([(-.05, .013), (-.025, .006), (0.0, .005), (.025, .006), (.05, .013),
                          (.041, -.009), (.022, -.027), (0.0, -.034), (-.022, -.027), (-.041, -.009)], 44)
    upper = closed_spline([(-.038, .008), (0.0, .006), (.038, .008), (.032, -.004), (0.0, -.006),
                           (-.032, -.004)], 24)
    mouth(ch, skull, -.37, grin, ellipse_outline(.021, .012, 20, center=(0.0, -.022)), teeth=upper)
    freckles(ch, skull, [(.46, -.2), (.55, -.18), (.5, -.27)], ELLIS_FRECKLE)

    # Hair: three chunky copper locks swept out from under the cap and two sideburns.
    hair = shade(ELLIS_HAIR, spots=[((.05, .66, .26), .07, ELLIS_HAIR_LIGHT, .55)])
    for path, width, thickness in (([(.02, .66), (.1, .53), (.2, .45)], .05, .018),
                                   ([(-.1, .65), (-.15, .55), (-.21, .49)], .04, .016),
                                   ([(.26, .62), (.31, .53), (.355, .48)], .034, .015)):
        lock(ch, skull, path, width=width, thickness=thickness, curl=.012, color=hair, tip=.3, power=2.4,
             samples=8)
    lock(ch, skull, [(.58, .42), (.63, .29), (.67, .18)], width=.034, thickness=.014, curl=.01,
         color=hair, mirror=True, tip=.25, power=2.2, samples=8)

    # Flying cap: padded chocolate leather with fleece edging, ear flaps, flat seams,
    # brass snaps and goggles pushed up on the crown.
    rim = ellis_cap_rim

    def cap_offset(a, s):
        if s < 0:
            return -.006
        flap = exp(-((wrap_angle(a) - 1.65) / .36) ** 4)
        return .010 + .016 * kit.smoothstep(0, .35, s) + .005 * flap * (1 - min(s, 1))

    leather = shade(ELLIS_LEATHER, spots=[((0.0, .8, .12), .15, ELLIS_LEATHER_LIGHT, .5),
                                          ((.15, .7, .1), .1, ELLIS_LEATHER_LIGHT, .25),
                                          ((-.15, .7, .1), .1, ELLIS_LEATHER_LIGHT, .25)])
    cap_geo = ch.add("Head", shell(skull, rim, cap_offset, samples=(-.06, 0.0, .1, .3, .6), K=28), leather,
                     "satin", 1, "cap")
    drop_faces(ch, "skull", above_rim(C, rim, .12))
    cap = SkullMap(cap_geo, C)
    cap_surface = kit.Surface(cap_geo)
    fleece = shade(ELLIS_FLEECE, vertical=(.35, .6, ELLIS_FLEECE_LOW, ELLIS_FLEECE))
    ch.add("Head", rim_piping(skull, rim, .012, (.0125, .0155)), fleece, "matte", 0, "cap_fleece")
    t = np.linspace(.78, pi + .44, 12)
    P, _ = arc_points(cap, [np.array((0.0, sin(v), cos(v))) for v in t])
    band(ch, "Head", cap_surface, P, .0045, .0022, ELLIS_SEAM, finish="satin", samples=11, K=6, lift=.0011,
         name="seam")
    for side in (1.0, -1.0):
        p, n = cap.point(side * 1.65, -.56)
        ch.add("Head", seat_blob(p, n, (.02, .02, .008), sink=.25, n=1), ELLIS_BRASS, "metal", 1, "snap")
    goggles(ch, cap, .5, .8, rim=ELLIS_BRASS, lens=ELLIS_LENS, strap=ELLIS_STRAP, radius=.052, depth=.024,
            tilt=.3, strap_el=lambda a: .8 - .5 * (1 - cos(a)) / 2, strap_width=.022)

    # Flight jacket: sage body with a ribbed waistband, zip, chest patch and fleece collar.
    rows = [(-.005, .1, .088, -.03), (.03, .155, .136, -.022), (.09, .176, .152, -.01), (.16, .18, .156, 0.0),
            (.235, .172, .148, -.004), (.30, .155, .13, -.012), (.355, .127, .106, -.018),
            (.395, .087, .077, -.01), (.42, .06, .055, 0.0)]
    jacket = shade(ELLIS_JACKET, vertical=(.02, .36, ELLIS_JACKET_LOW, ELLIS_JACKET))
    body_geo = ch.add("Body", torso(rows, 12, tags=lambda i, j: 1 if i <= 1 else 0), [jacket, ELLIS_RIB],
                      ["matte", "matte"], 1, "torso")
    body = kit.Surface(body_geo)
    trim_tube(ch, "Body", body, [(0.0, .04, .12), (0.0, .16, .16), (0.0, .28, .13), (0.0, .35, .09)],
              (.004, .0055), ELLIS_BRASS, finish="metal", samples=8, name="zip", K=6)
    frame = PlaneFrame(body, np.array((.085, .26, .2)), np.array((.45, .1, 1.0)))
    geo, _ = pillow(frame, ellipse_outline(.031, .031, 24), height=.003, bevel=.003, base=-.001, rings=2,
                    cluster=1.4, center=(0.0, 0.0))
    ch.add_final("Body", geo, ELLIS_PATCH, "satin", "patch")
    geo, _ = ribbon(frame, np.array(((-.02, -.004), (-.008, .006), (0.0, .002), (.008, .006), (.02, -.004))),
                    (.006, .008, .009, .008, .006), height=.0048, bevel=.003, base=.002, across=2,
                    samples=9)
    ch.add_final("Body", geo, "#f7f4ea", "satin", "patch_wing")
    collar = kit.catmull(neck_loop(.383, .112, .1, -.014, start=.62, rise=.035), 10)
    radii = np.column_stack((np.full(len(collar), .033), np.full(len(collar), .046)))
    ch.add("Body", kit.tube(collar, radii, K=6), shade(ELLIS_FLEECE, vertical=(.36, .42, ELLIS_FLEECE_LOW,
                                                                             ELLIS_FLEECE)),
           "matte", 1, "collar")

    # Scarf: a loop round the neck, a knot at the front left, one tail down the chest and
    # one blown back over the left shoulder.
    scarf = shade(ELLIS_SCARF, vertical=(.3, .46, ELLIS_SCARF_LOW, ELLIS_SCARF))
    loop = kit.catmull(neck_loop(.432, .074, .07, -.004, start=-.25, rise=.012), 11)
    radii = np.column_stack((np.full(len(loop), .026), np.full(len(loop), .03)))
    ch.add("Body", kit.tube(loop, radii, K=6, dome=1), scarf, "matte", 1, "scarf")
    ch.add("Body", blob((.04, .415, .078), (.036, .032, .028), n=2), scarf, "matte", 1, "scarf")
    tails = [[(.05, .405, .085), (.062, .35, .112), (.07, .29, .124), (.078, .25, .124)],
             [(.06, .425, .06), (.125, .45, .01), (.16, .44, -.07), (.185, .4, -.15), (.22, .35, -.245)]]
    for points, width in zip(tails, (.042, .045)):
        P = kit.catmull(np.array(points, float), 10)
        normals = norm(P - np.array((0.0, .3, -.02)))
        if points[0][2] > .08:
            normals = np.tile((0.0, .15, 1.0), (len(P), 1))
        W = np.linspace(width, width * .82, len(P))
        radii = np.column_stack((np.full(len(P), .0075), W))
        ch.add("Body", kit.tube(P, radii, K=6, normals=normals, dome=1), scarf, "matte", 0, "scarf_tail")

    seated_legs(ch, ELLIS_PANTS, ELLIS_BOOT, hip=.075, knee=(.09, .11, .21), foot=(.085, .03, .34),
                radii=(.06, .052, .044), shoe_radii=(.05, .045, .075), hip_y=.035)
    # Lift the chest, collar and scarf with the bigger head so the torso clears the seat.
    stretch_torso(ch, .025, .42)
    gloved_arms(ch, sleeve=jacket, glove=ELLIS_GLOVE, shoulder=(.135, .35, -.012), elbow=(.255, .2, .2),
                size=(.085, .09, .104), radii=(.072, .068, .061, .054),
                cuff_profile=[(.075, 0.0), (.081, .01), (.073, .035), (.06, .055), (.05, .062)], cuff_at=.06,
                cuff_color=ELLIS_GAUNTLET)
    place_head(ch, C, 1.45, (0.0, .751, .035), neck=ELLIS_SKIN, neck_bottom=(.405, 0.0))
    return ch


# ---------------------------------------------------------------------------
# Mara (mara.glb), Dive Team, middleweight: a confident diver in a glossy aqua swim cap
# with a white racing stripe and a bun, pink swim goggles pushed up, a towel round her
# neck and a navy track jacket with aqua sleeve stripes.

MARA_SKIN = "#8f5638"
MARA_SKIN_LIGHT = "#a86a4a"
MARA_BLUSH = "#c45a49"
MARA_HAIR = "#3a2216"
MARA_HAIR_LIGHT = "#6b4430"
MARA_BROW = "#1e0f0a"
MARA_CAP = "#19b5c8"
MARA_CAP_LOW = "#0f8aa1"
MARA_STRIPE = "#f7fbfb"
MARA_GOGGLE = "#ff4f9a"
MARA_LENS = ("#4fdcff", "#7b4dff")
MARA_JACKET = "#26397a"
MARA_JACKET_LOW = "#1a2857"
MARA_AQUA = "#20c3d2"
MARA_TOWEL = "#faf8f2"
MARA_TOWEL_LOW = "#e2dbd0"
MARA_PANTS = "#1c254c"
MARA_SHOE = "#f6f7f8"

MARA_EYE = dict(rx=.031, ry=.050, tilt=.06, power=2.1, lid=(0.0, .0095),
                lashes=((.35, .007, .2), (.62, .0065, .18)),
                iris=(.0215, .044, -.002, .006), iris_colors=("#2b140b", "#8d522c"),
                pupil=(.011, .0204, 0.0, .001), samples=24)


def mara_cap_rim(a):
    """Swim-cap edge (elevation on the skull): across the forehead, down over the ears, low nape."""
    w = wrap_angle(a)
    return .45 - .9 * kit.smoothstep(.45, 1.45, w) - .05 * kit.smoothstep(1.6, pi, w)


def mara():
    ch = Character("mara", "Mara")
    C = np.array((0.0, .53, .05))
    skin = shade(MARA_SKIN, spots=[((.1, .49, .225), .055, MARA_BLUSH, .45),
                                   ((-.1, .49, .225), .055, MARA_BLUSH, .45),
                                   ((0.0, .6, .24), .08, MARA_SKIN_LIGHT, .3)])
    skull_cage = jaw(blob(C, (.21, .2, .2), n=5, bumps=[((0, -.55, 1), .05, .45), ((.75, -.5, .55), .05, .4),
                                                        ((-.75, -.5, .55), .05, .4), ((0, .25, -1), .03, .6)]),
                     C, taper=.22, chin=.14)
    skull = SkullMap(ch.add("Head", skull_cage, skin, "satin", 1, "skull"), C)

    # Face: confident eyes with a flick of lashes, strong brows, a broad nose and a
    # lopsided grin.
    add_eyes(ch, skull, .25, .02, MARA_EYE)
    brows(ch, skull, .25, .02, ((-.03, .057), (-.008, .067), (.016, .071), (.04, .063)),
          (.014, .019, .017, .01), MARA_BROW, height=.008, bevel=.007)
    p, n = skull.point(0.0, -.15)
    nose = skull_blob(skull, 0.0, -.15, (.03, .019, .0135), sink=.42, n=2)
    ch.add("Head", nose, shade(MARA_SKIN, spots=[(p + n * .03, .025, MARA_SKIN_LIGHT, .45)]), "satin", 1,
           "nose")
    grin = closed_spline([(-.046, .008), (-.022, .004), (0.0, .004), (.026, .008), (.054, .021),
                          (.045, -.004), (.024, -.024), (0.0, -.03), (-.022, -.024), (-.04, -.008)], 44)
    upper = closed_spline([(-.034, .005), (0.0, .004), (.04, .01), (.034, -.003), (0.0, -.006),
                           (-.028, -.004)], 24)
    mouth(ch, skull, -.37, grin, ellipse_outline(.019, .011, 20, center=(.004, -.019)), teeth=upper)

    # Hair: one dark curl escaping the cap on the forehead.
    hair = shade(MARA_HAIR, spots=[((0.0, .62, .2), .1, MARA_HAIR_LIGHT, .4)])
    lock(ch, skull, [(-.1, .53), (-.18, .44), (-.13, .37)], width=.027, thickness=.012, curl=.013,
         color=hair)

    # Swim cap: glossy aqua with a rolled edge, a bun pushing it up at the back, a white
    # racing stripe, wave logos on the sides and pink goggles pushed up.
    rim = mara_cap_rim

    def cap_offset(a, s):
        if s < 0:
            return -.005
        w = wrap_angle(a)
        steep = kit.smoothstep(.3, .8, w) * (1 - kit.smoothstep(1.3, 1.8, w))
        return .009 + .004 * steep + .005 * kit.smoothstep(0, .3, s)

    cap_color = shade(MARA_CAP, vertical=(.42, .66, MARA_CAP_LOW, MARA_CAP))
    cap_geo = ch.add("Head", shell(skull, rim, cap_offset, samples=(-.06, 0.0, .1, .25, .45, .7), K=28),
                     cap_color, "satin", 1, "cap")
    drop_faces(ch, "skull", above_rim(C, rim, .08))
    cap = SkullMap(cap_geo, C)
    cap_surface = kit.Surface(cap_geo)
    ch.add("Head", rim_piping(skull, rim, .0095, (.0055, .0072)), cap_color, "satin", 0, "cap_edge")
    p, n = cap.point(pi, .4)
    ch.add("Head", seat_blob(p, n, (.098, .086, .068), sink=.45, n=3), cap_color, "satin", 1, "cap_bun")
    t = np.linspace(.6, pi - .95, 13)
    P, _ = arc_points(cap, [np.array((0.0, sin(v), cos(v))) for v in t])
    band(ch, "Head", cap_surface, P, .016, .0024, MARA_STRIPE, finish="gloss", samples=16, K=8, lift=.0012,
         name="cap_stripe")
    for side in (1.0, -1.0):
        frame = cap.anchor(side * 1.12, .27)
        wave = np.array(((-.03, -.003), (-.018, .007), (-.006, -.001), (.006, -.008), (.018, .0), (.03, .008)))
        geo, _ = ribbon(frame, wave * (side, 1.0), (.006, .008, .009, .009, .008, .006), height=.003,
                        bevel=.0025, base=-.0005, across=2, samples=12)
        ch.add_final("Head", geo, MARA_STRIPE, "gloss", "cap_logo")
    goggles(ch, cap, .33, .62, rim=MARA_GOGGLE, lens=MARA_LENS, strap=MARA_GOGGLE, radius=.035, depth=.017,
            tilt=.35, strap_el=lambda a: .62 - .32 * (1 - cos(a)) / 2, strap_width=.008, rim_finish="gloss",
            shape=(1.32, .8))

    # Track jacket: navy with a white zip and a wave on the back.
    rows = [(-.005, .11, .095, -.035), (.03, .17, .145, -.025), (.10, .195, .165, -.01), (.18, .2, .17, 0.0),
            (.26, .19, .16, -.005), (.33, .17, .14, -.015), (.39, .14, .115, -.02), (.435, .095, .085, -.012),
            (.465, .065, .06, 0.0)]
    jacket = shade(MARA_JACKET, vertical=(.02, .38, MARA_JACKET_LOW, MARA_JACKET))
    body_geo = ch.add("Body", torso(rows, 12, tags=lambda i, j: 1 if i <= 1 else 0), [jacket, MARA_JACKET_LOW],
                      ["matte", "matte"], 1, "torso")
    body = kit.Surface(body_geo)
    trim_tube(ch, "Body", body, [(0.0, .04, .13), (0.0, .16, .17), (0.0, .28, .15), (0.0, .37, .1)],
              (.0035, .0055), MARA_STRIPE, finish="satin", samples=10, name="zip", K=6)
    frame = PlaneFrame(body, np.array((0.0, .3, -.2)), np.array((0.0, .15, -1.0)))
    for dy in (.017, -.017):
        wave = np.array(((-.046, -.004), (-.028, .007), (-.01, -.002), (.008, -.009), (.027, .001), (.046, .008)))
        widths = np.array((.008, .011, .012, .012, .011, .008)) * 1.3
        geo, _ = ribbon(frame, wave * 1.3 + (0.0, dy), widths, height=.0032,
                        bevel=.003, base=-.0008, across=2, samples=12)
        ch.add_final("Body", geo, MARA_AQUA, "satin", "back_wave")

    # Towel: draped round the neck, the ends hanging down the chest with aqua bands.
    towel_base = shade(MARA_TOWEL, vertical=(.3, .5, MARA_TOWEL_LOW, MARA_TOWEL))

    def towel_color(P):
        P = np.asarray(P, float)
        t = kit.smoothstep(.236, .248, P[:, 1])[:, None]
        return kit.rgb(MARA_AQUA) * (1 - t) + towel_base(P) * t

    front = [(.088, .205, .165), (.091, .27, .15), (.094, .345, .114), (.097, .41, .07)]
    loop = neck_loop(.472, .1, .088, -.012, start=.62, rise=.02, samples=11)
    path = np.vstack((front, loop, [(-x, y, z) for x, y, z in front[::-1]]))
    P = kit.catmull(path, 40)
    radial = norm(np.column_stack((P[:, 0], np.zeros(len(P)), P[:, 2] + .012)))
    radii = np.column_stack((np.full(len(P), .015), np.full(len(P), .048)))
    ch.add("Body", kit.tube(P, radii, K=8, normals=radial), towel_color, "matte", 0, "towel")

    seated_legs(ch, MARA_PANTS, MARA_SHOE, sole=MARA_AQUA, hip=.08, knee=(.095, .115, .22),
                foot=(.09, .03, .35), radii=(.066, .057, .048), shoe_radii=(.052, .046, .08), hip_y=.035)
    gloved_arms(ch, sleeve=jacket, glove=MARA_SKIN, shoulder=(.165, .37, -.01), elbow=(.275, .225, .19),
                size=(.075, .078, .092), radii=(.076, .071, .064, .056),
                cuff_profile=[(.058, 0.0), (.064, .008), (.065, .03), (.058, .038)], cuff_at=.04,
                cuff_color=MARA_AQUA, stripe=(MARA_AQUA, .011))
    place_head(ch, C, 1.47, (0.0, .782, .03), neck=MARA_SKIN, neck_bottom=(.425, 0.0))
    return ch


# ---------------------------------------------------------------------------
# Jun (jun.glb), Robotics Lab, middleweight: a cheerful tinkerer with a messy top bun held
# by a screwdriver, side-swept bangs with a lavender streak, a robot hair clip, a band-aid,
# and a white lab coat over a purple hoodie.

JUN_SKIN = "#f2caa6"
JUN_BLUSH = "#f08a82"
JUN_HAIR = "#3b3878"
JUN_HAIR_LIGHT = "#7470c8"
JUN_STREAK = "#9f7cff"
JUN_BROW = "#1d1b3a"
JUN_COAT = "#f6f8fa"
JUN_COAT_LOW = "#d7dde6"
JUN_HOODIE = "#7b4bd6"
JUN_HOODIE_LOW = "#5d35ad"
JUN_LIME = "#a6e23f"
JUN_JEANS = "#2c3b62"
JUN_SOLE = "#f4f4f2"
JUN_HANDLE = "#ffc532"
JUN_HANDLE_END = "#e8433a"
JUN_STEEL = "#c9d1da"
JUN_BANDAID = "#e8a46a"
JUN_BANDAID_PAD = "#fbe3c9"

JUN_EYE = dict(rx=.032, ry=.052, tilt=-.02, power=2.15, lid=(0.0, .0085), lashes=((.45, .006, .2),),
               iris=(.0222, .045, -.002, .006), iris_colors=("#1c1430", "#6a4f9e"),
               pupil=(.0115, .0198, 0.0, .001), samples=24)


# Hair clump tips (az, depth, left width, right width): a fringe swept toward the driver's
# left, two clumps on each side of the bob and three at the nape.
JUN_FRINGE = [(-.6, .13, .19, .2), (-.21, .155, .19, .21), (.19, .15, .19, .22), (.6, .12, .2, .2)]
JUN_BOB = [(1.3, .1, .24, .22), (1.75, .09, .22, .26), (-1.3, .1, .22, .24), (-1.75, .09, .26, .22),
           (pi - .52, .1, .26, .26), (pi, .11, .26, .26), (.52 - pi, .1, .26, .26)]


def jun_hair_base(a):
    """Hairline without the clump tips: forehead, down in front of the ears, the nape."""
    w = wrap_angle(a)
    return .52 - .85 * kit.smoothstep(.62, 1.22, w) - .38 * kit.smoothstep(1.3, 2.6, w)


def jun_hair_rim(a):
    """A rounded bob with a side-swept fringe of pointed clumps."""
    return jun_hair_base(a) - tip_dips(a, JUN_FRINGE) - tip_dips(a, JUN_BOB)


def jun():
    ch = Character("jun", "Jun")
    C = np.array((0.0, .53, .05))
    skin = shade(JUN_SKIN, spots=[((.1, .475, .225), .055, JUN_BLUSH, .55),
                                  ((-.1, .475, .225), .055, JUN_BLUSH, .55)])
    skull_cage = jaw(blob(C, (.21, .2, .2), n=5, bumps=[((0, -.55, 1), .05, .45), ((.75, -.5, .55), .05, .4),
                                                        ((-.75, -.5, .55), .05, .4), ((0, .25, -1), .03, .6)]),
                     C, taper=.22, chin=.14)
    skull = SkullMap(ch.add("Head", skull_cage, skin, "satin", 1, "skull"), C)

    # Face: bright eyes, soft brows, a button nose, a big open smile and a band-aid.
    add_eyes(ch, skull, .25, -.015, JUN_EYE)
    brows(ch, skull, .25, -.015, ((-.027, .06), (-.006, .068), (.016, .07), (.038, .064)),
          (.01, .014, .012, .007), JUN_BROW, height=.007, bevel=.0065)
    p, n = skull.point(0.0, -.19)
    nose = skull_blob(skull, 0.0, -.19, (.024, .019, .0125), sink=.42, n=2)
    ch.add("Head", nose, shade(JUN_SKIN, spots=[(p + n * .03, .025, JUN_BLUSH, .35)]), "satin", 1, "nose")
    smile = closed_spline([(-.048, .012), (-.024, .006), (0.0, .005), (.024, .006), (.048, .012),
                           (.038, -.012), (.02, -.03), (0.0, -.036), (-.02, -.03), (-.038, -.012)], 44)
    upper = closed_spline([(-.034, .007), (0.0, .005), (.034, .007), (.029, -.003), (0.0, -.005),
                           (-.029, -.003)], 24)
    mouth(ch, skull, -.385, smile, ellipse_outline(.022, .013, 20, center=(0.0, -.024)), teeth=upper)
    frame = skull.anchor(-.6, -.26)
    patch = ellipse_outline(.03, .011, 24, power=3.2, tilt=.35)
    geo, _ = pillow(frame, patch, height=.0022, bevel=.002, base=-.001, rings=3, cluster=1.3, center=(0, 0))
    ch.add_final("Head", geo, JUN_BANDAID, "satin", "bandaid")
    geo, _ = pillow(frame, ellipse_outline(.0105, .0075, 16, power=2.6, tilt=.35), height=.0033, bevel=.0012,
                    base=.0012, rings=2, cluster=1.2, center=(0, 0))
    ch.add_final("Head", geo, JUN_BANDAID_PAD, "satin", "bandaid_pad")

    # Hair: a rounded navy bob, one chunky shell whose clumps end in a side-swept pointed
    # fringe, points on each side and at the nape; one fringe clump is dyed violet. A messy
    # half-up bun with a lime scrunchie is skewered by a screwdriver, and a little robot clip
    # sits above the left temple.
    rim = jun_hair_rim
    sweep = .3

    def hair_offset(a, s):
        if s < 0:
            return -.006
        el = rim(a) + (pi / 2 - rim(a)) * s
        fringe = tip_dips(a - sweep * s, JUN_FRINGE) / .15
        bob = tip_dips(a, JUN_BOB) / .1
        nape = kit.smoothstep(1.9, pi, wrap_angle(a))
        hang = .03 * kit.smoothstep(.25, -.42, el) * kit.smoothstep(-.02, .12, s) * (1 - .2 * nape)
        return (.012 + .03 * kit.smoothstep(0, .45, s) + .01 * max(-cos(a), 0.0) * (1 - s) + hang
                + (.013 * fringe + .009 * bob) * (1 - s) ** 2)

    hair_shade = shade(JUN_HAIR, spots=[((.1, .72, .14), .09, JUN_HAIR_LIGHT, .45),
                                        ((-.1, .72, .14), .09, JUN_HAIR_LIGHT, .45),
                                        ((0.0, .64, -.17), .1, JUN_HAIR_LIGHT, .5)])
    streak = kit.rgb(JUN_STREAK)

    def hair(P):
        out = hair_shade(P)
        az, _el, h = rim_coords(P, C, rim)
        t = np.clip(1.6 * np.exp(-((az - .19 - sweep * h) / .12) ** 4), 0, 1) * (1 - kit.smoothstep(.2, .45, h))
        t = t * (np.abs(az) < .7)
        # A second violet streak down the back of the bob, where the chase camera sees it.
        w = np.arctan2(np.sin(az - (pi - .3)), np.cos(az - (pi - .3)))
        back = np.clip(1.6 * np.exp(-(w / .065) ** 4), 0, 1) * (1 - kit.smoothstep(.35, .5, h))
        t = np.maximum(t, back)
        return out * (1 - t[:, None]) + streak * t[:, None]

    hair_geo = ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .06, .15, .3, .5, .75),
                                    az=front_azimuths(44, .35)), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, jun_hair_base, .12))
    top = SkullMap(hair_geo, C)
    p, n = top.point(pi, .85)
    bun_radii = (.068, .062, .066)
    ch.add("Head", seat_blob(p, n, bun_radii, sink=.16, n=3, bumps=[((1, .3, .2), .1, .55), ((-1, .5, .4), .08, .5),
                                                                    ((0, 1, -.3), .06, .6)]),
           hair_shade, "satin", 1, "bun")
    # Scrunchie: a puffy, gathered lime ring sitting on the hair round the base of the bun.
    z = norm(n)
    x = norm(np.cross(UP, z)) if abs(z[1]) < .97 else np.array((1.0, 0.0, 0.0))
    y = np.cross(z, x)
    th = 2 * pi * np.arange(40) / 40
    loop = p + z * .009 + np.outer(.062 * np.cos(th), x) + np.outer(.062 * np.sin(th), y)
    puff = .0185 + .0026 * np.cos(10 * th)
    ch.add("Head", closed_tube(loop, np.column_stack((puff, puff * 1.08)),
                               normals=np.tile(z, (len(loop), 1))), JUN_LIME, "satin", 0, "scrunchie")
    # Screwdriver through the bun: steel tip out one side, the handle out the other.
    B = p + n * bun_radii[2] * .68
    d = norm(np.array((.85, .42, -.32)))
    ch.add("Head", kit.tube(np.array([B - d * .145, B + d * .085]), np.tile((.0052, .0052), (2, 1)), K=6, dome=1),
           JUN_STEEL, "metal", 0, "screwdriver")
    ch.add("Head", squash(seat_blob(B - d * .147, -d, (.0068, .0068, .0065), sink=.5, n=1), B - d * .147, -d,
                          1.5, .5), JUN_STEEL, "metal", 0, "screwdriver")
    handle = np.array([B + d * s for s in (.074, .082, .092, .108, .122, .132)])
    grip = np.array((.0075, .0108, .0122, .0124, .0119, .0108))
    ch.add("Head", kit.tube(handle, np.column_stack((grip, grip)), K=8, dome=1), JUN_HANDLE, "gloss", 0,
           "screwdriver_handle")
    ch.add("Head", seat_blob(B + d * .134, d, (.0102, .0102, .006), sink=.2, n=1), JUN_HANDLE_END, "gloss", 1,
           "screwdriver_end")
    p, n = top.point(.92, .5)
    ch.add("Head", seat_blob(p, n, (.039, .033, .0165), sink=.2, n=2), JUN_LIME, "gloss", 1, "clip")
    frame = PlaneFrame(kit.Surface(ch.parts[-1].geo), p + n * .03, n)
    for dx in (-.0135, .0135):
        geo, _ = pillow(frame, ellipse_outline(.0063, .0072, 10, center=(dx, .0015)), height=.0012, bevel=.001,
                        base=-.0004, rings=1, cluster=1.0, center=(dx, .0015))
        ch.add_final("Head", geo, "#1f2a2e", "eye", "clip_eye")

    # Lab coat over a purple hoodie: V front, lapels, chest pocket with pens, a robot pin,
    # the hood bunched behind the neck and white drawstrings.
    rows = [(-.005, .11, .095, -.035), (.03, .17, .145, -.025), (.10, .195, .165, -.01), (.18, .2, .17, 0.0),
            (.26, .19, .16, -.005), (.33, .17, .14, -.015), (.39, .14, .115, -.02), (.435, .095, .085, -.012),
            (.465, .065, .06, 0.0)]
    coat = shade(JUN_COAT, vertical=(-.02, .4, JUN_COAT_LOW, JUN_COAT))
    body_geo = ch.add("Body", torso(rows, 12), coat, "matte", 1, "torso")
    body = kit.Surface(body_geo)
    frame = PlaneFrame(body, np.array((0.0, .34, .2)), np.array((0.0, .35, 1.0)))
    vee = closed_spline([(-.088, .088), (0.0, .094), (.088, .088), (.038, -.02), (.008, -.1), (0.0, -.108),
                         (-.008, -.1), (-.038, -.02)], 36)
    geo, _ = pillow(frame, vee, height=.0028, bevel=.003, base=-.001, rings=3, cluster=1.3, center=(0.0, .03))
    ch.add_final("Body", geo, JUN_HOODIE, "matte", "hoodie")
    for side in (1.0, -1.0):
        lapel = np.array(((.094, .08), (.07, .03), (.04, -.03), (.012, -.1)))
        geo, _ = ribbon(frame, lapel * (side, 1.0), (.032, .032, .025, .012), height=.0085, bevel=.006,
                        base=-.001, across=3, samples=10)
        ch.add_final("Body", geo, "#e3e8ef", "matte", "lapel")
    trim_tube(ch, "Body", body, [(0.0, .232, .17), (0.0, .15, .175), (0.0, .06, .165), (0.0, .0, .13)],
              (.0022, .0032), JUN_COAT_LOW, finish="matte", samples=9, name="coat_line", K=6, lift=.0015)
    for y in (.19, .1):
        p, n = seat_on(body, (.018, y, .3), (0, 0, 1), .003)
        ch.add("Body", blob(p, (.011, .011, .006), n=1, turn=frame_matrix((1, 0, 0), n)), "#aeb8c6", "satin", 1,
               "button")
    frame = PlaneFrame(body, np.array((.098, .25, .2)), np.array((.5, .05, 1.0)))
    geo, _ = pillow(frame, ellipse_outline(.036, .026, 24, power=3.4, center=(0.0, -.004)), height=.0035,
                    bevel=.0025, base=-.001, rings=2, cluster=1.2, center=(0.0, -.004))
    ch.add_final("Body", geo, JUN_COAT_LOW, "matte", "pocket")
    p0, n0 = frame(np.array(((-.012, .016), (.012, .016))), .004)
    for (q, nq), color in zip(zip(p0, n0), ("#2f6fe0", JUN_HANDLE_END)):
        ch.add("Body", kit.tube(np.array([q - UP * .02, q + UP * .028]), np.tile((.0065, .0065), (2, 1)),
                                K=6, dome=1), color, "gloss", 0, "pen")
    frame = PlaneFrame(body, np.array((-.088, .31, .2)), np.array((-.5, .2, 1.0)))
    geo, _ = pillow(frame, ellipse_outline(.017, .015, 20, power=3.0), height=.004, bevel=.003, base=-.001,
                    rings=2, cluster=1.2, center=(0, 0))
    ch.add_final("Body", geo, JUN_LIME, "gloss", "pin")
    for dx in (-.0065, .0065):
        geo, _ = pillow(frame, ellipse_outline(.0028, .0034, 10, center=(dx, .002)), height=.0052, bevel=.001,
                        base=.003, rings=1, cluster=1.0, center=(dx, .002))
        ch.add_final("Body", geo, "#1f2a2e", "eye", "pin_eye")
    hood = shade(JUN_HOODIE, vertical=(.38, .5, JUN_HOODIE_LOW, JUN_HOODIE))
    loop = kit.catmull(np.array([(.062, .402, .084), (.105, .44, .03), (.1, .466, -.055), (0.0, .505, -.095),
                                 (-.1, .466, -.055), (-.105, .44, .03), (-.062, .402, .084)]), 12)
    thick = .017 + .019 * (1 - np.linspace(-1, 1, len(loop)) ** 2)
    ch.add("Body", kit.tube(loop, np.column_stack((thick, thick * 1.3)), K=6), hood, "matte", 1, "hood")
    ch.add("Body", blob((0.0, .435, -.13), (.112, .07, .056), n=2, bumps=[((0, 1, -.4), .1, .5)]), hood, "matte",
           1, "hood")
    for side in (1.0, -1.0):
        cord = kit.catmull(np.array([(side * .03, .43, .074), (side * .034, .38, .104), (side * .034, .33, .128)]), 6)
        ch.add("Body", kit.tube(cord, np.tile((.0042, .0042), (len(cord), 1)), K=6, dome=1), JUN_COAT, "satin", 0,
               "cord")
        ch.add("Body", blob(cord[-1] + (0.0, -.008, .001), (.0058, .009, .0058), n=1), JUN_LIME, "gloss", 1,
               "cord_tip")

    # Robotics club patch on the back of the coat, where the chase camera sees it: a lime gear.
    frame = PlaneFrame(body, np.array((0.0, .31, -.3)), np.array((0.0, .15, -1.0)))
    th = 2 * pi * np.arange(64) / 64
    r = .06 + .012 * np.tanh(3.5 * np.sin(8 * th))
    geo, _ = pillow(frame, np.column_stack((r * np.cos(th), r * np.sin(th))), height=.0032, bevel=.0022,
                    base=-.001, rings=2, cluster=1.2, center=(0, 0))
    ch.add_final("Body", geo, JUN_LIME, "satin", "patch")
    geo, _ = pillow(frame, ellipse_outline(.022, .022, 20), height=.0046, bevel=.0012, base=.0028, rings=1,
                    cluster=1.0, center=(0, 0))
    ch.add_final("Body", geo, JUN_HOODIE, "matte", "patch_hub")

    seated_legs(ch, JUN_JEANS, JUN_LIME, sole=JUN_SOLE, hip=.08, knee=(.095, .115, .22), foot=(.09, .03, .35),
                radii=(.066, .057, .048), shoe_radii=(.053, .046, .08), hip_y=.035)
    # Lift the coat, hood and cords with the head so only a short neck shows.
    stretch_torso(ch, .03, .465)
    gloved_arms(ch, sleeve=coat, glove=JUN_SKIN, shoulder=(.165, .39, -.01), elbow=(.275, .225, .19),
                size=(.074, .078, .092), radii=(.076, .072, .066, .06),
                cuff_profile=[(.064, 0.0), (.071, .008), (.072, .03), (.066, .042), (.058, .046)], cuff_at=.044,
                cuff_color=JUN_HOODIE)
    place_head(ch, C, 1.36, (0.0, .76, .03), neck=JUN_SKIN, neck_bottom=(.425, 0.0))
    return ch


# ---------------------------------------------------------------------------
# Shared builds for the rest of the cast. Heads are authored at the common skull size
# around HEAD_C and pushed to their chibi size by place_head; bodies come in three
# weight classes whose torso rows, shoulders and reach match the heroes (light = Ellis,
# middle = Mara and Jun) plus a broad heavy build about 1.25x Mara's shoulder width.

HEAD_C = np.array((0.0, .53, .05))
SKULL_BUMPS = [((0, -.55, 1), .05, .45), ((.75, -.5, .55), .05, .4), ((-.75, -.5, .55), .05, .4),
               ((0, .25, -1), .03, .6)]

BUILDS = {
    "light": dict(
        rows=[(-.005, .1, .088, -.03), (.032, .155, .136, -.022), (.0956, .176, .152, -.01),
              (.1697, .18, .156, 0.0), (.2491, .172, .148, -.004), (.3179, .155, .13, -.012),
              (.3762, .127, .106, -.018), (.4185, .087, .077, -.01), (.445, .06, .055, 0.0)],
        shoulder=(.135, .35, -.012), elbow=(.255, .2, .2), arm=(.072, .068, .061, .054),
        hand=(.08, .085, .099), head=(1.45, (0.0, .751, .035)), neck=.445, jaw=(.16, .08),
        legs=dict(hip=.075, knee=(.09, .11, .21), foot=(.085, .03, .34), radii=(.06, .052, .044),
                  shoe_radii=(.05, .045, .075), hip_y=.035)),
    "middle": dict(
        rows=[(-.005, .11, .095, -.035), (.03, .17, .145, -.025), (.10, .195, .165, -.01), (.18, .2, .17, 0.0),
              (.26, .19, .16, -.005), (.33, .17, .14, -.015), (.39, .14, .115, -.02), (.435, .095, .085, -.012),
              (.465, .065, .06, 0.0)],
        shoulder=(.165, .37, -.01), elbow=(.275, .225, .19), arm=(.076, .071, .064, .056),
        hand=(.078, .082, .095), head=(1.45, (0.0, .78, .03)), neck=.465, jaw=(.22, .14),
        legs=dict(hip=.08, knee=(.095, .115, .22), foot=(.09, .03, .35), radii=(.066, .057, .048),
                  shoe_radii=(.052, .046, .08), hip_y=.035)),
    "heavy": dict(
        rows=[(-.005, .13, .11, -.04), (.03, .205, .17, -.03), (.10, .238, .195, -.012), (.18, .25, .202, 0.0),
              (.26, .246, .195, -.006), (.335, .228, .176, -.016), (.40, .19, .146, -.022),
              (.452, .128, .104, -.014), (.49, .078, .072, 0.0)],
        shoulder=(.205, .395, -.012), elbow=(.31, .235, .175), arm=(.09, .084, .074, .064),
        hand=(.086, .09, .104), head=(1.45, (0.0, .80, .025)), neck=.49, jaw=(.22, .14),
        legs=dict(hip=.09, knee=(.105, .12, .22), foot=(.1, .03, .35), radii=(.075, .065, .055),
                  shoe_radii=(.058, .05, .085), hip_y=.04)),
}


def row_at(rows, y):
    """Interpolated (rx, rz, cz) of a torso at height y."""
    ys = [r[0] for r in rows]
    return tuple(float(np.interp(y, ys, [r[k] for r in rows])) for k in (1, 2, 3))


def head_base(ch, skin, blush, build="middle", *, light=None, taper=None, chin=None, radii=(.21, .2, .2),
              blush_y=.49, blush_amount=.5):
    """Skin skull with soft blush (and an optional light patch); returns its SkullMap.

    The jaw follows the build: light faces keep round cheeks, middle and heavy taper more.
    """
    jt, jc = BUILDS[build]["jaw"]
    spots = [((.1, blush_y, .225), .055, blush, blush_amount), ((-.1, blush_y, .225), .055, blush, blush_amount)]
    if light is not None:
        spots.append(((0.0, .6, .24), .08, light, .3))
    cage = jaw(blob(HEAD_C, radii, n=5, bumps=SKULL_BUMPS), HEAD_C, taper=jt if taper is None else taper,
               chin=jc if chin is None else chin)
    return SkullMap(ch.add("Head", cage, shade(skin, spots=spots), "satin", 1, "skull"), HEAD_C)


GRIN = ([(-.05, .013), (-.025, .006), (0.0, .005), (.025, .006), (.05, .013), (.041, -.009), (.022, -.027),
         (0.0, -.034), (-.022, -.027), (-.041, -.009)],
        [(-.038, .008), (0.0, .006), (.038, .008), (.032, -.004), (0.0, -.006), (-.032, -.004)],
        (.021, .012, 0.0, -.022))
SMILE = ([(-.048, .012), (-.024, .006), (0.0, .005), (.024, .006), (.048, .012), (.038, -.012), (.02, -.03),
          (0.0, -.036), (-.02, -.03), (-.038, -.012)],
         [(-.034, .007), (0.0, .005), (.034, .007), (.029, -.003), (0.0, -.005), (-.029, -.003)],
         (.022, .013, 0.0, -.024))
SMIRK = ([(-.046, .008), (-.022, .004), (0.0, .004), (.026, .008), (.054, .021), (.045, -.004), (.024, -.024),
          (0.0, -.03), (-.022, -.024), (-.04, -.008)],
         [(-.034, .005), (0.0, .004), (.04, .01), (.034, -.003), (0.0, -.006), (-.028, -.004)],
         (.019, .011, .004, -.019))


def smile_mouth(ch, skull, el, preset, scale=(1.0, 1.0), frame=None, teeth=True):
    """Open smiling mouth from a preset (outline, upper teeth, tongue ellipse)."""
    outline, upper, (trx, try_, tcx, tcy) = preset
    sx, sy = scale
    shape = closed_spline(np.asarray(outline) * (sx, sy), 44)
    tongue = ellipse_outline(trx * sx, try_ * sy, 20, center=(tcx * sx, tcy * sy))
    mouth(ch, skull, el, shape, tongue, teeth=closed_spline(np.asarray(upper) * (sx, sy), 24) if teeth else None,
          frame=frame)


def face(ch, skull, *, eye, el, skin, brow_color, brow=None, brow_widths=(.011, .015, .013, .007),
         nose=(.026, .02, .0135), nose_el=-.15, nose_tint=None, smile=GRIN, mouth_el=-.37, smile_scale=(1, 1)):
    """Eyes, brows, a button nose and an open smile on a skull."""
    add_eyes(ch, skull, .25, el, eye)
    brow = brow or ((-.028, .061), (-.006, .07), (.018, .072), (.04, .064))
    brows(ch, skull, .25, el, brow, brow_widths, brow_color, height=.0075, bevel=.007)
    p, n = skull.point(0.0, nose_el)
    tint = nose_tint or skin
    ch.add("Head", skull_blob(skull, 0.0, nose_el, nose, sink=.42, n=2),
           shade(skin, spots=[(p + n * .03, .025, tint, .4)]), "satin", 1, "nose")
    smile_mouth(ch, skull, mouth_el, smile, smile_scale)


def ears(ch, skull, color, az=1.42, el=-.1, radii=(.034, .048, .022)):
    lobes(ch, skull, [(az, el, radii, 0.0, .45)], color, finish="satin", name="ear")


def body(ch, build, colors, finishes="matte", tags=None, rows=None):
    """Seated torso cage for a build; returns its Surface."""
    rows = rows or BUILDS[build]["rows"]
    geo = ch.add("Body", torso(rows, 12, tags=tags), colors, finishes, 1, "torso")
    return kit.Surface(geo)


def limbs(ch, build, *, sleeve, glove, pants, shoe, sole=None, cuff_color=None, cuff_profile=None, cuff_at=.04,
          hand=None, stripe=None, sleeve_tags=None, glove_finish="satin", shoe_finish="gloss"):
    """Seated legs and both arms on the wheel for a build."""
    b = BUILDS[build]
    seated_legs(ch, pants, shoe, sole=sole, shoe_finish=shoe_finish, **b["legs"])
    return gloved_arms(ch, sleeve=sleeve, glove=glove, shoulder=b["shoulder"], elbow=b["elbow"],
                       size=hand or b["hand"], radii=b["arm"], cuff_profile=cuff_profile, cuff_at=cuff_at,
                       cuff_color=cuff_color, stripe=stripe, sleeve_tags=sleeve_tags, glove_finish=glove_finish)


def finish_head(ch, build, skin, scale=None, center=None):
    """Push the head to the build's chibi size and add the skin neck down into the collar."""
    s, c = BUILDS[build]["head"]
    place_head(ch, HEAD_C, scale or s, center or c, neck=skin, neck_bottom=(BUILDS[build]["neck"] - .04, 0.0))


def collar(ch, build, color, *, drop=.035, thick=(.03, .042), start=.62, rise=.03, name="collar", levels=1):
    """Soft rolled collar round the neck opening of a build."""
    b = BUILDS[build]
    y = b["neck"] - drop
    rx, rz, cz = row_at(b["rows"], y)
    loop = kit.catmull(neck_loop(y, rx + .012, rz + .01, cz, start=start, rise=rise), 12)
    radii = np.column_stack((np.full(len(loop), thick[0]), np.full(len(loop), thick[1])))
    ch.add("Body", kit.tube(loop, radii, K=6), color, "matte", levels, name)


def patch(ch, surface, point, direction, outline, color, finish="satin", height=.003, pivot="Body", name="patch",
          up=UP, spin=0.0):
    """Raised flat patch (badges, pockets, prints) seated on a surface."""
    frame = PlaneFrame(surface, np.asarray(point, float), np.asarray(direction, float), up=up, spin=spin)
    geo, _ = pillow(frame, outline, height=height, bevel=min(height, .003), base=-.001, rings=2, cluster=1.2,
                    center=tuple(np.asarray(outline).mean(0)))
    ch.add_final(pivot, geo, color, finish, name)
    return frame


# ---------------------------------------------------------------------------

# slug: (GLB filename, builder). Builders are added as each original character lands.
DRIVERS = {
    "ellis": ("ellis.glb", ellis),
    "mara": ("mara.glb", mara),
    "jun": ("jun.glb", jun),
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
    filename, builder = DRIVERS[slug]
    ch = builder()
    collection = bpy.data.collections.new(slug)
    bpy.context.scene.collection.children.link(collection)
    ao = kit.bake_occlusion(ch)
    root = ch.build(collection, materials, ao)
    kit.export_glb(collection, root, OUT / filename)
    groups, finishes = ch.report()
    total = sum(groups.values())
    detail = ", ".join(f"{k} {v}" for k, v in groups.items())
    print(f"[drivers] {slug:12s} {filename:18s} {total:6d} tris  ({detail})  finishes: {', '.join(finishes)}")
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
        root.location.y = (layout_index // 5) * .9
    return total


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    save_blend = "--blend" in argv
    parts = "--parts" in argv
    bounds = "--bounds" in argv
    slugs = [a for a in argv if not a.startswith("--")] or list(DRIVERS)
    kit.reset_scene()
    materials = kit.shared_materials()
    for index, slug in enumerate(slugs):
        build_and_export(slug, materials, index, parts, bounds)
    if save_blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "campus-drivers.blend"), compress=True)


if __name__ == "__main__":
    main()
