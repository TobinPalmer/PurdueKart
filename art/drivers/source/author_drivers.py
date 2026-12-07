"""Author the Campus Circuit driver GLBs (Blender 5.2+).

blender --background --python art/drivers/source/author_drivers.py -- [slug ...] [--blend]

Every driver is an original procedural character built from driver_kit cages and
driver_parts decals. Each GLB keeps the rig contract the karts expect:

  DriverRig
    Body       (0, 0, 0)            torso, legs, seat-side clothing and the neck
    Head       top of the neck      skull, face, hair and headwear; per driver about
                                    (0, .55-.60, 0), inside the skull (see place_head)
      Eyes     eye midpoint         eye decals (scale Y to blink)
    WheelArm   right shoulder       (-x) arm and glove on the wheel, pivoting at the
                                    visual shoulder: light (.135, .35, -.012), middle
                                    (.165, .37, -.01; Jun's coat .39), heavy
                                    (.205, .395, -.012)
    CarryArm   left shoulder        (+x) mirror of WheelArm
      CarrySocket (.137, .162, .456)

The kart poses every node relative to its rest transform, so the per-driver pivots
only change where each part turns, not where it sits.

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
    cuff, drop_faces, fist, frame_matrix, grip_point, limb, mirror_x, orient_out, pillow, ribbon, shade, shell,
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
    arm about the visual shoulder. The hand (fist(): back of the hand, four finger rolls
    and a thumb) stays on the rim, so CarrySocket keeps its contract position.
    stripe=(colour, half width) runs a flat stripe down the outside of each sleeve.
    sleeve_tags(band, segment) picks a sleeve colour per cage face (checks, stripes) when
    `sleeve` is a list. cuff_scale grows the cuff radii so the cuff reads as a chunky glove
    gauntlet; the cuff starts cuff_at before the wrist. The sleeve's wrist end is left
    flat inside the cuff (no dome to poke into the hand). Returns (grip, wrist, hand frame,
    forearm direction).
    """
    S = np.asarray(shoulder, float)
    ch.pivots["CarryArm"] = S.copy()
    ch.pivots["WheelArm"] = S * (-1.0, 1.0, 1.0)
    G = grip_point(phi, 1.0)
    E = np.asarray(elbow, float)
    cages, wrist, M = fist(phi, 1.0, size)
    direction = norm(wrist - E)
    mid = S + (E - S) * .5 + np.array((.012, .0, -.01))
    if cuff_profile is None:
        cuff_profile = [(.042, 0.0), (.057, .008), (.059, .027), (.045, .036)]
    if sleeve_tags is None:
        arm = limb([S, mid, E, wrist - direction * .006], radii, samples=5, K=8, dome=1,
                   ends=(True, not cuff_profile))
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
        path, normals = strap_path(kit.Surface(sleeve_geo), guide[1:-1], lift=.0012, samples=12)
        radii_s = np.column_stack((np.full(len(path), .0024), np.full(len(path), half_width)))
        ch.mirror_add(arm_pivot, kit.tube(path, radii_s, K=8, normals=normals, ends=(False, False)), color,
                      "matte", 0, "sleeve_stripe")
    if cuff_profile:
        cuff_profile = [(r * cuff_scale, d) for r, d in cuff_profile]
        ring_cage = cuff(wrist - direction * cuff_at, direction, cuff_profile, K=8)
        ch.mirror_add(arm_pivot, ring_cage, cuff_color or glove, "satin", 1, "cuff")
    for name, cage in cages:
        ch.mirror_add(arm_pivot, cage, glove, glove_finish, 0 if name == "core" else 1, name)
    return G, wrist, M, direction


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
            uv = kit.catmull(np.asarray(curve, float) * (side, 1.0), 8)
            W = kit.resample(np.asarray(widths, float), len(uv)) * .5
            P, N = frame(uv, height * .3)
            R = np.column_stack((height * .6 * np.sqrt(W / W.max()), W))
            ch.add("Head", kit.tube(P, R, K=6, normals=N, dome=1), color, "satin", 0, "brow")
            continue
        geo, _ = ribbon(frame, np.asarray(curve, float) * (side, 1.0), widths, height=height,
                        bevel=bevel, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, color, "satin", "brow")


def seated_legs(ch, color, shoe, *, hip=.085, knee=(.10, .10, .25), foot=(.095, .03, .40),
                radii=(.062, .056, .048), shoe_radii=(.052, .042, .075), hip_y=0.0, sole=None,
                shoe_finish="gloss", samples=3, K=5):
    """Thighs from the seat to the pedals and a shoe on each foot (sole: colour of tag 1).

    The thighs sit inside the kart tub, so they stay light (K 5, 3 samples per span, flat
    ends buried in the seat and the shoe).
    """
    for side in (1.0, -1.0):
        leg = limb([(side * hip, hip_y, .02), (side * knee[0], knee[1], knee[2]),
                    (side * foot[0], foot[1], foot[2])], radii, samples=samples, K=K, dome=0)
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

NECK_PROFILE = ((0.0, .62), (.35, .95), (.75, 1.04))


def place_head(ch, C, scale, center, neck=None, neck_bottom=None, neck_radius=.07):
    """Grow the Head/Eyes parts about the authored skull centre C and move it to `center`.

    Heads are authored at a common skull size (radius ~.2) so the decal defaults fit, then
    pushed to their chibi size. neck (a skin colour) adds a neck from inside the skull down
    to neck_bottom = (y, z) inside the collar, so no view sees daylight under the head.
    neck_radius is in authored head units and grows with the head: .07 (.35 of the skull
    radius) gives a short, thick chibi neck rather than a lollipop stick. The neck tapers
    (NECK_PROFILE) where it enters the collar so it does not swallow the neckwear, and is
    an open K16 tube smoothed once: both ends are buried in the skull and the chest.

    The neck stays on Body and the Head node moves to the centre of the neck's top ring,
    inside the skull, so the kart's head turns (drift glances, look-backs, finish nods)
    swing the head about the top of the neck: the neck never leaves the collar and the
    top ring stays hidden inside the skull at any angle.
    """
    C = np.asarray(C, float)
    center = np.asarray(center, float)
    ch.scale_parts(scale, about=C, lift=center - C, pivots=("Head", "Eyes"))
    if neck is not None:
        R, r = .2 * scale, neck_radius * scale
        y0, z0 = neck_bottom
        top = center + np.array((0.0, -.45 * R, -.1 * R))
        P = np.array([(0.0, y0 + (top[1] - y0) * t, z0 + (top[2] - z0) * t) for t, _ in NECK_PROFILE])
        _T, N, B = kit.frames(P)
        rings = [kit.ring(P[i], N[i], B[i], r * f, r * f, 16) for i, (_, f) in enumerate(NECK_PROFILE)]
        ch.add("Body", kit.loft(rings, False, False), neck, "skin", 1, "neck")
        ch.pivots["Head"] = P[-1].copy()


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
    return ch.add(pivot, kit.tube(path, radii, K=K, normals=normals, ends=(False, False)), color, finish, 0,
                  name)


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
                            bevel=.0016, base=-.0008, rings=1, cluster=1.0, center=(0.0, 0.0))
            ch.add_final("Head", geo, color, "skin", "freckle")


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
                      np.tile((.0075, .0075), (3, 1)), K=8, dome=1)
    ch.add("Head", bridge, rim, rim_finish, 0, f"{name}_rim")
    if strap is not None:
        # The strap's flat ends tuck just under each rim's outer edge.
        start = az + radius * sx / max(surface_map.radius(az, el), .05) * .97
        angles = np.linspace(start, 2 * pi - start, 13)
        els = np.array([strap_el(a) if strap_el else el for a in angles])
        P, N = surface_map.points(angles, els, .0035)
        radii = np.column_stack((np.full(len(P), .0035), np.full(len(P), strap_width)))
        ch.add("Head", kit.tube(kit.catmull(P, 13), radii, K=8, normals=kit.catmull(N, 13), ends=(False, False)),
               strap, "matte", 0, f"{name}_strap")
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


def rim_piping(skull, rim, lift, radii, samples=64, K=8, az=None):
    """Closed roll following a shell's rim line (fleece edges, piping), as a cage.

    az: optional increasing azimuths over one turn (e.g. front_azimuths) instead of
    `samples` even steps.
    """
    az = 2 * pi * np.arange(samples) / samples if az is None else np.asarray(az, float)
    P, N = skull.points(az, [rim(a) for a in az], lift)
    return closed_tube(P, radii, K, normals=N)


def lock(ch, surface_map, path, *, width, thickness=.011, curl=.015, color, finish="satin",
         name="hair", mirror=False, samples=9, sink=.6, tip=.06, power=1.7, K=6):
    """Tapered hair lock lying on a surface along [(az, el), ...] root to tip.

    The root starts sunk into the surface (it grows from the scalp or from under a cap)
    and curl lifts the tip off it. mirror adds the lock on the other side. tip is the
    width left at the tip (a fraction of `width`) and power how late the taper starts,
    so chunky locks stay wide and round instead of ending in shards. K 8 for locks the
    chase camera sees.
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
        geo = kit.tube(P, R, K=K, normals=N, dome=1)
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
              name="trim", K=8, dome=2):
    path, normals = strap_path(surface, points, lift=lift, samples=samples)
    r = np.tile(radius, (len(path), 1)) if np.ndim(radius) else np.full((len(path), 2), radius)
    ch.add(pivot, kit.tube(path, r, K=K, normals=normals, dome=dome), color, finish, 0, name)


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
ELLIS_HAIR = "#b84e22"
ELLIS_HAIR_LIGHT = "#e9783c"
ELLIS_HAIR_DARK = "#86351a"
ELLIS_BROW = "#7a3216"
ELLIS_LEATHER = "#8a5634"
ELLIS_LEATHER_LIGHT = "#b07a4c"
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
    """Flying-cap edge (elevation on the skull): low ear flaps and nape, and a front pushed
    back off the forehead (the flat-topped bump over |az| < .5) so the fringe shows between
    the fleece and the brows."""
    w = wrap_angle(a)
    return (-.13 + .54 * cos(w) + .12 * cos(2 * w) - .46 * exp(-((w - 1.65) / .36) ** 4)
            + .13 * exp(-(w / .5) ** 4))


# Fringe clumps under the cap (az, depth, left width, right width): a broad centre lock
# and a shorter one at each temple, meeting in notches. Round tips (tip_dips round_ 1)
# make them read as chunky locks rather than points.
ELLIS_FRINGE = [(0.0, .2, .15, .14), (.27, .075, .1, .08), (-.27, .075, .08, .1)]


def ellis_clumps(a):
    return tip_dips(a, ELLIS_FRINGE, 1.0)


def ellis_hair_base(a):
    """Hairline without the clumps: a little below the cap edge across the forehead and
    tucked up under the cap everywhere else."""
    front = 1 - kit.smoothstep(.34, .5, wrap_angle(a))
    return ellis_cap_rim(a) - .1 * front + .03 * (1 - front)


def ellis_fringe_rim(a):
    return ellis_hair_base(a) - ellis_clumps(a)


def ellis():
    ch = Character("ellis", "Ellis")
    C = np.array((0.0, .53, .05))
    skin = shade(ELLIS_SKIN, spots=[((.1, .49, .225), .055, ELLIS_BLUSH, .6),
                                    ((-.1, .49, .225), .055, ELLIS_BLUSH, .6)])
    skull_cage = jaw(blob(C, (.212, .2, .2), n=5, bumps=[((0, -.55, 1), .05, .45), ((.75, -.5, .55), .05, .4),
                                                         ((-.75, -.5, .55), .05, .4), ((0, .25, -1), .03, .6)]),
                     C, taper=.16, chin=.08)
    skull = SkullMap(ch.add("Head", skull_cage, skin, "skin", 1, "skull"), C)

    # Face: big warm eyes, short brows, a button nose, an open grin and freckles.
    add_eyes(ch, skull, .25, .03, ELLIS_EYE)
    brows(ch, skull, .25, .03, ((-.028, .058), (-.006, .066), (.018, .068), (.04, .061)),
          (.012, .016, .014, .007), ELLIS_BROW, height=.0075, tube=True)
    p, n = skull.point(0.0, -.15)
    nose = skull_blob(skull, 0.0, -.15, (.026, .02, .0145), sink=.42, n=2)
    ch.add("Head", nose, shade(ELLIS_SKIN, spots=[(p + n * .03, .025, ELLIS_BLUSH, .4)]), "skin", 1, "nose")
    grin = closed_spline([(-.05, .013), (-.025, .006), (0.0, .005), (.025, .006), (.05, .013),
                          (.041, -.009), (.022, -.027), (0.0, -.034), (-.022, -.027), (-.041, -.009)], 44)
    upper = closed_spline([(-.038, .008), (0.0, .006), (.038, .008), (.032, -.004), (0.0, -.006),
                           (-.032, -.004)], 24)
    mouth(ch, skull, -.37, grin, ellipse_outline(.021, .012, 20, center=(0.0, -.022)), teeth=upper)
    freckles(ch, skull, [(.46, -.2), (.55, -.18), (.5, -.27)], ELLIS_FRECKLE)

    # Hair: a copper fringe shell under the cap whose edge splits into three chunky locks
    # (a broad centre one and one at each temple) clear of the brows, thickest at the tips,
    # darker in the notches between them and thinning where it slides under the fleece.
    # Everything the cap hides is dropped.
    rim = ellis_cap_rim
    fringe_rim = ellis_fringe_rim

    def fringe_offset(a, s):
        if s < 0:
            return -.006
        el = fringe_rim(a) + (pi / 2 - fringe_rim(a)) * s
        puff = min(ellis_clumps(a) / .07, 1.0)
        under = kit.smoothstep(rim(a) - .1, rim(a) - .04, el)
        return (.013 + .011 * puff) * (1 - under) + .004 * under

    hair_shade = shade(ELLIS_HAIR, spots=[(skull.point(az, el, .02)[0], .04, ELLIS_HAIR_LIGHT, .6)
                                          for az, el in ((0.0, .47), (-.27, .5), (.27, .5))])
    groove = kit.rgb(ELLIS_HAIR_DARK)

    def hair(P):
        az, el, _s = rim_coords(P, C, rim)
        lobe = np.clip(np.array([ellis_clumps(a) for a in az]) / .06, 0, 1)
        shadow = kit.smoothstep(-.12, -.07, el - np.array([rim(a) for a in az]))
        t = np.clip(.5 * (1 - lobe) + .3 * shadow, 0, .65)[:, None]
        return hair_shade(P) * (1 - t) + groove * t

    columns = np.concatenate(([-2.6, -1.9, -1.25, -.88, -.66], np.linspace(-.52, .52, 23),
                              [.66, .88, 1.25, 1.9, 2.6, pi]))
    ch.add("Head", shell(skull, fringe_rim, fringe_offset, samples=(-.02, 0.0, .06, .14, .26), az=columns),
           hair, "satin", 1, "hair")

    def tucked(V):
        az, el, _s = rim_coords(V, C, rim)
        return (np.abs(az) > .6) | (el > np.array([rim(a) for a in az]) - .03)

    drop_faces(ch, "hair", tucked)

    # Flying cap: padded chocolate leather with fleece edging, ear flaps, brass snaps and
    # goggles pushed up on the crown.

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
    # The fleece roll is sampled densest across the face, where its arch over the fringe
    # is seen up close; the collar and scarf hide most of it at the back.
    ch.add("Head", rim_piping(skull, rim, .012, (.0125, .0155), az=front_azimuths(44, .45)), fleece, "matte", 0,
           "cap_fleece")
    for side in (1.0, -1.0):
        p, n = cap.point(side * 1.65, -.56)
        ch.add("Head", seat_blob(p, n, (.02, .02, .008), sink=.25, n=1), ELLIS_BRASS, "metal", 1, "snap")
    goggles(ch, cap, .5, .87, rim=ELLIS_BRASS, lens=ELLIS_LENS, strap=ELLIS_STRAP, radius=.052, depth=.024,
            tilt=.3, strap_el=lambda a: .87 - .57 * (1 - cos(a)) / 2, strap_width=.022)

    # Flight jacket: sage body with a ribbed waistband, zip, chest patch and fleece collar.
    rows = [(-.005, .1, .088, -.03), (.03, .155, .136, -.022), (.09, .176, .152, -.01), (.16, .18, .156, 0.0),
            (.235, .172, .148, -.004), (.30, .155, .13, -.012), (.355, .127, .106, -.018),
            (.395, .087, .077, -.01), (.42, .06, .055, 0.0)]
    jacket = shade(ELLIS_JACKET, vertical=(.02, .36, ELLIS_JACKET_LOW, ELLIS_JACKET))
    body_geo = ch.add("Body", torso(rows, 12, tags=lambda i, j: 1 if i <= 1 else 0), [jacket, ELLIS_RIB],
                      ["matte", "matte"], 1, "torso")
    body = kit.Surface(body_geo)
    trim_tube(ch, "Body", body, [(0.0, .04, .12), (0.0, .16, .16), (0.0, .28, .13), (0.0, .35, .09)],
              (.004, .0055), ELLIS_BRASS, finish="metal", samples=6, name="zip", K=6, dome=1)
    frame = PlaneFrame(body, np.array((.085, .26, .2)), np.array((.45, .1, 1.0)))
    geo, _ = pillow(frame, ellipse_outline(.031, .031, 24), height=.003, bevel=.003, base=-.001, rings=2,
                    cluster=1.4, center=(0.0, 0.0))
    ch.add_final("Body", geo, ELLIS_PATCH, "satin", "patch")
    geo, _ = ribbon(frame, np.array(((-.02, -.004), (-.008, .006), (0.0, .002), (.008, .006), (.02, -.004))),
                    (.006, .008, .009, .008, .006), height=.0048, bevel=.003, base=.002, across=2,
                    samples=9)
    ch.add_final("Body", geo, "#f7f4ea", "satin", "patch_wing")
    # The fleece collar and the scarf loop are closed rings of 8 control points (the
    # collar runs unbroken under the scarf), grown a little for the shrink of one smoothing
    # pass.
    def neck_ring(y, rx, rz, cz, rise, samples=8):
        az = 2 * pi * np.arange(samples) / samples
        return np.column_stack((np.sin(az) * rx, y + rise * (1 - np.cos(az)) / 2, np.cos(az) * rz + cz))

    ch.add("Body", closed_tube(neck_ring(.383, .1173, .1047, -.014, .035), (.033, .046), K=8),
           shade(ELLIS_FLEECE, vertical=(.36, .42, ELLIS_FLEECE_LOW, ELLIS_FLEECE)), "matte", 1, "collar")

    # Scarf: a loop round the neck, a knot at the front left, one tail down the chest and
    # one blown back over the left shoulder. The loop sits outside the thick neck.
    scarf = shade(ELLIS_SCARF, vertical=(.3, .46, ELLIS_SCARF_LOW, ELLIS_SCARF))
    ch.add("Body", closed_tube(neck_ring(.432, .1093, .1031, -.004, .012), (.028, .034), K=8), scarf, "matte", 1,
           "scarf")
    ch.add("Body", blob((.05, .415, .112), (.038, .033, .03), n=2), scarf, "matte", 1, "scarf")
    # Tails are smoothed ribbons tapering .055 -> .035. The front one hangs down the chest
    # facing forward; the back one drapes over the shoulder and blows out behind it,
    # twisting until its broad face points back at the chase camera.
    front = kit.catmull(np.array([(.058, .405, .126), (.066, .35, .13), (.072, .29, .134), (.078, .25, .132)]), 5)
    back = kit.catmull(np.array([(.075, .43, .092), (.13, .458, .03), (.175, .445, -.05), (.225, .41, -.1),
                                 (.285, .365, -.125)]), 5)
    u = kit.smoothstep(.25, .85, np.linspace(0, 1, len(back)))[:, None]
    for P, normals in ((front, np.tile((0.0, .15, 1.0), (len(front), 1))),
                       (back, norm((1 - u) * np.array((0.0, 1.0, .2)) + u * np.array((.15, .25, -1.0))))):
        radii = np.column_stack((np.full(len(P), .008), np.linspace(.055, .035, len(P))))
        ch.add("Body", kit.tube(P, radii, K=8, normals=normals, dome=1), scarf, "matte", 1, "scarf_tail")

    seated_legs(ch, ELLIS_PANTS, ELLIS_BOOT, hip=.075, knee=(.09, .11, .21), foot=(.085, .03, .34),
                radii=(.06, .052, .044), shoe_radii=(.05, .045, .075), hip_y=.035)
    # Lift the chest, collar and scarf with the bigger head so the torso clears the seat.
    stretch_torso(ch, .025, .42)
    gloved_arms(ch, sleeve=jacket, glove=ELLIS_GLOVE, shoulder=(.135, .35, -.012), elbow=(.255, .2, .2),
                size=(.095, .09, .104), radii=(.072, .068, .061, .054),
                cuff_profile=[(.075, 0.0), (.082, .012), (.071, .042), (.051, .062)], cuff_at=.06,
                cuff_color=ELLIS_GAUNTLET)
    place_head(ch, C, 1.45, (0.0, .731, .035), neck=ELLIS_SKIN, neck_bottom=(.405, 0.0))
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
    skull = SkullMap(ch.add("Head", skull_cage, skin, "skin", 1, "skull"), C)

    # Face: confident eyes with a flick of lashes, strong brows, a broad nose and a
    # lopsided grin.
    add_eyes(ch, skull, .25, .02, MARA_EYE)
    brows(ch, skull, .25, .02, ((-.03, .057), (-.008, .067), (.016, .071), (.04, .063)),
          (.014, .019, .017, .01), MARA_BROW, height=.008, bevel=.007)
    p, n = skull.point(0.0, -.15)
    nose = skull_blob(skull, 0.0, -.15, (.03, .019, .0135), sink=.42, n=2)
    ch.add("Head", nose, shade(MARA_SKIN, spots=[(p + n * .03, .025, MARA_SKIN_LIGHT, .45)]), "skin", 1,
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
    loop = neck_loop(.49, .104, .094, -.012, start=.62, rise=.02, samples=11)
    path = np.vstack((front, loop, [(-x, y, z) for x, y, z in front[::-1]]))
    P = kit.catmull(path, 40)
    radial = norm(np.column_stack((P[:, 0], np.zeros(len(P)), P[:, 2] + .012)))
    radii = np.column_stack((np.full(len(P), .015), np.full(len(P), .048)))
    ch.add("Body", kit.tube(P, radii, K=8, normals=radial), towel_color, "matte", 0, "towel")

    seated_legs(ch, MARA_PANTS, MARA_SHOE, sole=MARA_AQUA, hip=.08, knee=(.095, .115, .22),
                foot=(.09, .03, .35), radii=(.066, .057, .048), shoe_radii=(.052, .046, .08), hip_y=.035)
    gloved_arms(ch, sleeve=jacket, glove=MARA_SKIN, glove_finish="skin", shoulder=(.165, .37, -.01),
                elbow=(.275, .225, .19),
                size=(.086, .078, .092), radii=(.076, .071, .064, .056),
                cuff_profile=[(.058, 0.0), (.064, .008), (.065, .03), (.058, .038)], cuff_at=.04,
                cuff_color=MARA_AQUA, stripe=(MARA_AQUA, .011))
    place_head(ch, C, 1.47, (0.0, .762, .03), neck=MARA_SKIN, neck_bottom=(.425, 0.0))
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
    skull = SkullMap(ch.add("Head", skull_cage, skin, "skin", 1, "skull"), C)

    # Face: bright eyes, soft brows, a button nose, a big open smile and a band-aid.
    add_eyes(ch, skull, .25, -.015, JUN_EYE)
    brows(ch, skull, .25, -.015, ((-.027, .06), (-.006, .068), (.016, .07), (.038, .064)),
          (.01, .014, .012, .007), JUN_BROW, height=.007, bevel=.0065)
    p, n = skull.point(0.0, -.19)
    nose = skull_blob(skull, 0.0, -.19, (.024, .019, .0125), sink=.42, n=2)
    ch.add("Head", nose, shade(JUN_SKIN, spots=[(p + n * .03, .025, JUN_BLUSH, .35)]), "skin", 1, "nose")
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
                                    az=front_azimuths(42, .35)), hair, "satin", 1, "hair")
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
    th = 2 * pi * np.arange(24) / 24
    loop = p + z * .009 + np.outer(.062 * np.cos(th), x) + np.outer(.062 * np.sin(th), y)
    puff = .0185 + .0026 * np.cos(6 * th)
    ch.add("Head", closed_tube(loop, np.column_stack((puff, puff * 1.08)),
                               normals=np.tile(z, (len(loop), 1))), JUN_LIME, "satin", 0, "scrunchie")
    # Screwdriver through the bun: steel tip out one side, the handle out the other.
    B = p + n * bun_radii[2] * .68
    d = norm(np.array((.85, .42, -.32)))
    ch.add("Head", kit.tube(np.array([B - d * .145, B + d * .085]), np.tile((.0052, .0052), (2, 1)), K=8, dome=1),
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
              (.0022, .0032), JUN_COAT_LOW, finish="matte", samples=9, name="coat_line", K=6, lift=.0015, dome=1)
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
    loop = kit.catmull(np.array([(.062, .417, .084), (.105, .455, .03), (.1, .481, -.055), (0.0, .52, -.095),
                                 (-.1, .481, -.055), (-.105, .455, .03), (-.062, .417, .084)]), 10)
    thick = .017 + .019 * (1 - np.linspace(-1, 1, len(loop)) ** 2)
    ch.add("Body", kit.tube(loop, np.column_stack((thick, thick * 1.3)), K=8, dome=1), hood, "matte", 1, "hood")
    ch.add("Body", blob((0.0, .45, -.13), (.112, .07, .056), n=2, bumps=[((0, 1, -.4), .1, .5)]), hood, "matte",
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
    gloved_arms(ch, sleeve=coat, glove=JUN_SKIN, glove_finish="skin", shoulder=(.165, .39, -.01),
                elbow=(.275, .225, .19),
                size=(.085, .078, .092), radii=(.076, .072, .066, .06),
                cuff_profile=[(.064, 0.0), (.071, .009), (.072, .034), (.06, .046)], cuff_at=.044,
                cuff_color=JUN_HOODIE)
    place_head(ch, C, 1.36, (0.0, .74, .03), neck=JUN_SKIN, neck_bottom=(.425, 0.0))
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
        hand=(.09, .085, .099), head=(1.45, (0.0, .731, .035)), neck=.445, jaw=(.16, .08),
        legs=dict(hip=.075, knee=(.09, .11, .21), foot=(.085, .03, .34), radii=(.06, .052, .044),
                  shoe_radii=(.05, .045, .075), hip_y=.035)),
    "middle": dict(
        rows=[(-.005, .11, .095, -.035), (.03, .17, .145, -.025), (.10, .195, .165, -.01), (.18, .2, .17, 0.0),
              (.26, .19, .16, -.005), (.33, .17, .14, -.015), (.39, .14, .115, -.02), (.435, .095, .085, -.012),
              (.465, .065, .06, 0.0)],
        shoulder=(.165, .37, -.01), elbow=(.275, .225, .19), arm=(.076, .071, .064, .056),
        hand=(.088, .082, .095), head=(1.45, (0.0, .76, .03)), neck=.465, jaw=(.22, .14),
        legs=dict(hip=.08, knee=(.095, .115, .22), foot=(.09, .03, .35), radii=(.066, .057, .048),
                  shoe_radii=(.052, .046, .08), hip_y=.035)),
    "heavy": dict(
        rows=[(-.005, .13, .11, -.04), (.03, .205, .17, -.03), (.10, .238, .195, -.012), (.18, .25, .202, 0.0),
              (.26, .246, .195, -.006), (.335, .228, .176, -.016), (.40, .19, .146, -.022),
              (.452, .128, .104, -.014), (.49, .078, .072, 0.0)],
        shoulder=(.205, .395, -.012), elbow=(.31, .235, .175), arm=(.09, .084, .074, .064),
        hand=(.096, .09, .104), head=(1.45, (0.0, .78, .025)), neck=.49, jaw=(.22, .14),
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
    return SkullMap(ch.add("Head", cage, shade(skin, spots=spots), "skin", 1, "skull"), HEAD_C)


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
           shade(skin, spots=[(p + n * .03, .025, tint, .4)]), "skin", 1, "nose")
    smile_mouth(ch, skull, mouth_el, smile, smile_scale)


def ears(ch, skull, color, az=1.42, el=-.1, radii=(.034, .048, .022)):
    lobes(ch, skull, [(az, el, radii, 0.0, .45)], color, finish="skin", name="ear")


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


def finish_head(ch, build, skin, scale=None, center=None, lift=.025, neck_radius=.07):
    """Push the head to the build's chibi size and add the skin neck down into the collar.

    lift raises the chest and collar (stretch_torso) so the head sits on the collar the way
    the heroes' do: a short, thick neck rather than a stalk in the back view.
    """
    s, c = BUILDS[build]["head"]
    if lift:
        stretch_torso(ch, lift, BUILDS[build]["neck"])
    place_head(ch, HEAD_C, scale or s, center or c, neck=skin, neck_bottom=(BUILDS[build]["neck"] - .04, 0.0),
               neck_radius=neck_radius)


def collar(ch, build, color, *, drop=.035, thick=(.03, .042), start=.62, rise=.045, name="collar", levels=1,
           samples=11):
    """Soft rolled collar round the neck opening of a build.

    The roll stays at least half its thickness outside the tapered neck (place_head) at
    collar height, so the thick neck rises out of it instead of swallowing it. Fewer
    samples cost fewer triangles; the loop grows to keep the smoothed roll the size the
    11-sample loop has (one Catmull-Clark level pulls a coarser loop further in).
    """
    b = BUILDS[build]
    y = b["neck"] - drop
    rx, rz, cz = row_at(b["rows"], y)
    outside = .053 * b["head"][0] + .5 * thick[1]
    span = 2 * pi - 2 * start
    grow = (4 + 2 * cos(span / 10)) / (4 + 2 * cos(span / (samples - 1)))
    loop = kit.catmull(neck_loop(y, max(rx + .012, outside) * grow, max(rz + .01, outside) * grow, cz, start=start,
                                 rise=rise), samples)
    radii = np.column_stack((np.full(len(loop), thick[0]), np.full(len(loop), thick[1])))
    ch.add("Body", kit.tube(loop, radii, K=8, dome=1), color, "matte", levels, name)


def patch(ch, surface, point, direction, outline, color, finish="satin", height=.003, pivot="Body", name="patch",
          up=UP, spin=0.0):
    """Raised flat patch (badges, pockets, prints) seated on a surface."""
    frame = PlaneFrame(surface, np.asarray(point, float), np.asarray(direction, float), up=up, spin=spin)
    geo, _ = pillow(frame, outline, height=height, bevel=min(height, .003), base=-.001, rings=2, cluster=1.2,
                    center=tuple(np.asarray(outline).mean(0)))
    ch.add_final(pivot, geo, color, finish, name)
    return frame


def rounded_polygon(corners, radius, per_corner=5):
    """Closed outline through convex corners, each corner rounded by a quadratic fillet.

    pillow() needs star-shaped outlines, so build concave emblems from stacked pieces.
    """
    C = np.asarray(corners, float)
    out = []
    for i in range(len(C)):
        p0, p1, p2 = C[i - 1], C[i], C[(i + 1) % len(C)]
        a, b = p0 - p1, p2 - p1
        da = min(radius, .45 * np.linalg.norm(a))
        db = min(radius, .45 * np.linalg.norm(b))
        A = p1 + a / np.linalg.norm(a) * da
        B = p1 + b / np.linalg.norm(b) * db
        for t in np.linspace(0, 1, per_corner):
            out.append((1 - t) ** 2 * A + 2 * (1 - t) * t * p1 + t * t * B)
    return np.array(out)


def badge(ch, frame, layers, pivot="Body", name="badge"):
    """Stacked emblem on one frame: [(outline, colour, height, finish)] bottom to top.

    Each layer sits a little proud of the one below it, so convex pieces build up
    concave shapes (trees, rockets, checks) without z-fighting. Larger layers get extra
    rings packed toward the edge: a bare fan's long flat triangles cut chords under a
    curved back and sink the patch to a small spot in its middle.
    """
    base = -.001
    for outline, color, height, finish in layers:
        outline = np.asarray(outline, float)
        c = outline.mean(0)
        size = float(np.linalg.norm(outline - c, axis=1).max())
        rings = 1 + int(size > .018) + int(size > .04)
        geo, _ = pillow(frame, outline, height=height, bevel=min(height - base, .0025), base=base, rings=rings,
                        cluster=2.0 if rings > 1 else 1.0, center=tuple(c))
        ch.add_final(pivot, geo, color, finish, name)
        base = max(base, height - .0022)


def braid(ch, points, width, color, *, lobes=5, tie=None, pivot="Head", taper=.3, finish="satin",
          name="braid", tie_samples=12):
    """Plaited braid along a path: overlapping lobes tilted alternately left and right in a
    chevron, then an optional tie and a flared tuft. width is the lobe half-width."""
    P = kit.catmull(np.asarray(points, float), 48)
    s = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))))
    L = s[-1]
    T = norm(np.gradient(P, axis=0))

    def at(u):
        x = u * L
        p = np.array([np.interp(x, s, P[:, k]) for k in range(3)])
        t = norm(np.array([np.interp(x, s, T[:, k]) for k in range(3)]))
        b = norm(np.cross(t, norm(p - HEAD_C)))
        return p, t, b, np.cross(b, t)

    end = .86
    step = end * L / lobes
    for k in range(lobes):
        u = (k + .55) / lobes * end
        f = 1 - taper * u
        p, t, b, d = at(u)
        sign = 1.0 if k % 2 == 0 else -1.0
        x = b * cos(.45 * sign) + t * sin(.45 * sign)
        z = t * cos(.45 * sign) - b * sin(.45 * sign)
        ch.add(pivot, blob(p + b * (.16 * width * f * sign), (width * f, .74 * width * f, .8 * step), n=2,
                           turn=np.column_stack((x, d, z))), color, finish, 1, name)
    p, t, b, d = at(end)
    f = 1 - taper * end
    if tie is not None:
        th = 2 * pi * np.arange(tie_samples) / tie_samples
        radial = np.outer(np.cos(th), b) + np.outer(np.sin(th), d)
        loop = p + radial * width * f * .66
        ch.add(pivot, closed_tube(loop, (.0065, .0075), K=12, normals=radial), tie, "satin", 0, f"{name}_tie")
    q, t2, b2, d2 = at(.95)
    ch.add(pivot, blob(q, (width * f * .95, width * f * .7, .07 * L + .006), n=2,
                       turn=np.column_stack((b2, d2, t2)), bumps=[((0, 0, 1), .25, .6)]),
           color, finish, 1, f"{name}_tuft")


def ear_cups(ch, skull, az, el, radii, color, *, cushion, cap=None, cap_scale=.62, finish="gloss", name="cup",
             n=3):
    """Headset cups over both ears on soft cushions, with an optional cap on each outer face.

    Returns [(outer face centre, normal)] for the driver's left (+X) and right cups.
    """
    out = []
    for side in (1.0, -1.0):
        p, nrm = skull.point(side * az, el)
        ch.add("Head", seat_blob(p, nrm, (radii[0] * 1.03, radii[1] * 1.03, radii[2] * .45), sink=.15, n=2),
               cushion, "matte", 1, f"{name}_cushion")
        q = p + nrm * radii[2] * .55
        geo = ch.add("Head", seat_blob(q, nrm, radii, sink=.3, n=n, exps=(2.3, 2.3, 3.0)), color, finish, 1, name)
        face = q + nrm * radii[2] * 1.4
        if cap is not None:
            outline = ellipse_outline(radii[0] * cap_scale, radii[1] * cap_scale, 28)
            patch(ch, kit.Surface(geo), face + nrm * .03, nrm, outline, cap, "satin", height=.004, pivot="Head",
                  name=f"{name}_cap")
        out.append((face, nrm))
    return out


def head_band(ch, surface_map, color, *, theta0=.16, back=0.0, half_width=.012, thickness=.008, lift=.006,
              finish="gloss", name="headband", samples=13):
    """Headset band over the crown from one side to the other; back tips it behind the top."""
    t = np.linspace(theta0, pi - theta0, samples)
    P, N = arc_points(surface_map, [np.array((cos(v), sin(v), -back)) for v in t], lift)
    radii = np.column_stack((np.full(len(P), thickness), np.full(len(P), half_width)))
    return ch.add("Head", kit.tube(P, radii, K=6, normals=N, dome=1), color, finish, 1, name)


def boom_mic(ch, points, arm, foam, *, radius=.0045, foam_radius=.015, name="mic"):
    """Thin boom from a headset cup to a foam ball beside the mouth."""
    P = kit.catmull(np.asarray(points, float), 10)
    ch.add("Head", kit.tube(P, np.tile((radius, radius), (len(P), 1)), K=6, dome=1), arm, "metal", 0, name)
    tip = P[-1] + norm(P[-1] - P[-2]) * foam_radius * .55
    ch.add("Head", blob(tip, (foam_radius, foam_radius, foam_radius * 1.1), n=2,
                        turn=kit.basis(norm(P[-1] - P[-2]))), foam, "matte", 1, f"{name}_foam")


def radio_waves(ch, frame, color, *, scale=1.0, dot=None, height=.0045, pivot="Body", name="waves"):
    """"((o))": a dot with two arcs either side, the radio club print."""
    if dot is not None:
        geo, _ = pillow(frame, ellipse_outline(.009 * scale, .009 * scale, 16), height=height, bevel=.0018,
                        base=-.0008, rings=1, cluster=1.0, center=(0, 0))
        ch.add_final(pivot, geo, dot, "satin", name)
    for side in (1.0, -1.0):
        for R in (.022, .037):
            a = np.linspace(-.85, .85, 7)
            curve = np.column_stack((side * R * np.cos(a), R * np.sin(a))) * scale
            geo, _ = ribbon(frame, curve, np.full(7, .0065 * scale), height=height, bevel=.0018, base=-.0008,
                            across=2, samples=10)
            ch.add_final(pivot, geo, color, "satin", name)


# ---------------------------------------------------------------------------
# Inez (inez.glb), Rally, heavyweight: a broad rally driver in a white open-face helmet
# with twin crimson stripes and a short braid out the back, a crimson race suit with
# white side panels and shoulder pads, and a checker patch on the back.

INEZ_SKIN = "#d39a74"
INEZ_BLUSH = "#e07a68"
INEZ_HAIR = "#6e3a24"
INEZ_HAIR_LIGHT = "#b0663f"
INEZ_BROW = "#4a2416"
INEZ_HELMET = "#f6f7f9"
INEZ_HELMET_LOW = "#d3d8e0"
INEZ_TRIM = "#33353d"
INEZ_RED = "#d0243f"
INEZ_RED_LOW = "#a31730"
INEZ_PANEL = "#f4f5f7"
INEZ_GLOVE = "#2c2d34"
INEZ_BOOT = "#25262c"
INEZ_ZIP = "#c9d1da"

INEZ_EYE = dict(rx=.032, ry=.052, tilt=.07, power=2.1, lid=(0.0, .009), lashes=((.42, .006, .2),),
                iris=(.022, .045, -.002, .006), iris_colors=("#1f3d24", "#6a9440"),
                pupil=(.011, .021, 0.0, .001), samples=24)


def inez_helmet_rim(a):
    """Open-face helmet edge: high over the brow, down past the cheeks, a lower back."""
    w = wrap_angle(a)
    return .47 - 1.1 * kit.smoothstep(.72, 1.18, w) + .12 * kit.smoothstep(1.6, pi, w)


def inez():
    ch = Character("inez", "Inez")
    C = HEAD_C
    skull = head_base(ch, INEZ_SKIN, INEZ_BLUSH, "heavy")
    face(ch, skull, eye=INEZ_EYE, el=.02, skin=INEZ_SKIN, brow_color=INEZ_BROW,
         brow=((-.03, .056), (-.008, .065), (.016, .068), (.04, .062)), brow_widths=(.013, .018, .016, .009),
         smile=SMIRK, mouth_el=-.37)

    # Hair: a fringe and temple locks under the helmet; a braid out the back.
    hair = shade(INEZ_HAIR, spots=[((0.0, .62, .2), .1, INEZ_HAIR_LIGHT, .45)])
    lock(ch, skull, [(.52, .46), (.6, .33), (.57, .2)], width=.024, thickness=.012, curl=.012, color=hair,
         mirror=True)
    lock(ch, skull, [(-.1, .47), (-.17, .38), (-.13, .31)], width=.026, thickness=.012, curl=.012, color=hair)

    # Helmet: a thick glossy white shell with a dark padded edge round the face and twin
    # crimson stripes from the brow over the crown.
    rim = inez_helmet_rim

    def helmet_offset(a, s):
        return -.006 if s < 0 else .02 + .014 * kit.smoothstep(0, .4, s)

    helmet = shade(INEZ_HELMET, vertical=(.4, .66, INEZ_HELMET_LOW, INEZ_HELMET))
    helmet_geo = ch.add("Head", shell(skull, rim, helmet_offset, samples=(-.05, 0.0, .08, .25, .5, .75), K=28),
                        helmet, "gloss", 1, "helmet")
    drop_faces(ch, "skull", above_rim(C, rim, .08))
    shell_map = SkullMap(helmet_geo, C)
    ch.add("Head", rim_piping(skull, rim, .011, (.013, .012)), INEZ_TRIM, "satin", 0, "helmet_edge")
    t = np.linspace(.62, pi + .25, 14)
    for x in (.16, -.16):
        P, _ = arc_points(shell_map, [np.array((x, sin(v), cos(v))) for v in t])
        band(ch, "Head", kit.Surface(helmet_geo), P, .014, .0026, INEZ_RED, finish="gloss", samples=14, K=8,
             name="helmet_stripe")
    # A short plait straight down the back that ends above the collar: an 80 degree
    # look-back swings it over the shoulder pads instead of through them, and a cheer
    # (head tipped back) keeps it off the back of the suit.
    braid(ch, [(0.0, .43, -.135), (0.0, .408, -.156), (0.0, .389, -.17), (0.0, .373, -.177), (0.0, .36, -.177)],
          .03, hair, tie=INEZ_RED, lobes=3, tie_samples=8)

    # Race suit: crimson with white side panels, a silver zip, a white collar, a chest
    # roundel, white shoulder pads and a checker patch on the back.
    red = shade(INEZ_RED, vertical=(.02, .36, INEZ_RED_LOW, INEZ_RED))
    panel = shade(INEZ_PANEL, vertical=(.02, .36, INEZ_HELMET_LOW, INEZ_PANEL))
    suit = body(ch, "heavy", [red, panel], tags=lambda i, j: 1 if j in (0, 11, 5, 6) else 0)
    trim_tube(ch, "Body", suit, [(0.0, .05, .2), (0.0, .18, .21), (0.0, .3, .18), (0.0, .4, .13)],
              (.004, .006), INEZ_ZIP, finish="metal", samples=10, name="zip", K=6)
    collar(ch, "heavy", INEZ_PANEL, drop=.026, thick=(.026, .034), samples=9)
    frame = PlaneFrame(suit, np.array((.11, .31, .3)), np.array((.45, .2, 1.0)))
    badge(ch, frame, [(ellipse_outline(.03, .03, 24), INEZ_PANEL, .003, "satin"),
                      (ellipse_outline(.018, .018, 20), INEZ_RED, .0045, "gloss")], name="roundel")
    for side in (1.0, -1.0):
        S = np.array((side * .205, .395, -.012))
        pad = blob((0.0, 0.0, 0.0), (.088, .034, .094), n=2, turn=kit.Rz(-.32 * side)).moved(
            S + (side * .012, .074, 0.0))
        ch.add(arm_pivot(side), pad, panel, "satin", 1, "shoulder_pad")
    frame = PlaneFrame(suit, np.array((0.0, .345, -.3)), np.array((0.0, .15, -1.0)))
    square = rounded_polygon([(-.066, -.066), (.066, -.066), (.066, .066), (-.066, .066)], .022)
    layers = [(square, INEZ_PANEL, .003, "satin")]
    for i in range(4):
        for j in range(4):
            if (i + j) % 2 == 0:
                layers.append((ellipse_outline(.0135, .0135, 12, power=4.0, center=(-.045 + .03 * i, -.045 + .03 * j)),
                               INEZ_TRIM, .0046, "satin"))
    badge(ch, frame, layers, name="checker")

    limbs(ch, "heavy", sleeve=red, glove=INEZ_GLOVE, pants=red, shoe=INEZ_BOOT, sole=INEZ_PANEL,
          cuff_color=INEZ_PANEL, stripe=(INEZ_PANEL, .012))
    finish_head(ch, "heavy", INEZ_SKIN, scale=1.43)
    return ch


# ---------------------------------------------------------------------------
# Dev (dev.glb), Amateur Radio, middleweight: a cheerful ham-radio operator with a
# tousled chestnut mop and a cowlick, a headset with emerald caps, a whip antenna off the
# left cup and a boom mic, an open emerald cardigan over a cream tee with a "((o))" print,
# and the same radio mark large on a cream back patch.

DEV_SKIN = "#c68a5f"
DEV_BLUSH = "#d8735a"
DEV_HAIR = "#6e4a2c"
DEV_HAIR_LIGHT = "#b07c52"
DEV_BROW = "#3a261c"
DEV_HEADSET = "#3a3f47"
DEV_CUSHION = "#2a2e34"
DEV_ACCENT = "#22b07a"
DEV_CARDIGAN = "#1d8a5f"
DEV_CARDIGAN_LOW = "#156847"
DEV_TEE = "#f3eee2"
DEV_TEE_LOW = "#ddd5c4"
DEV_BUTTON = "#e9dcc0"
DEV_STEEL = "#c9d1da"
DEV_TIP = "#e8433a"
DEV_PANTS = "#3b4660"
DEV_SHOE = "#efeae0"

DEV_EYE = dict(rx=.033, ry=.054, tilt=-.03, power=2.1, lid=(0.0, .0085), lashes=((.45, .006, .2),),
               iris=(.023, .047, -.002, .006), iris_colors=("#2a170d", "#7a4a2a"),
               pupil=(.0115, .022, 0.0, .001), samples=24)

# Clump tips (az, depth, left width, right width): a ragged fringe, a tuft over each ear
# and three at the nape.
DEV_FRINGE = [(-.55, .14, .2, .22), (-.15, .18, .2, .22), (.25, .17, .22, .2), (.68, .12, .2, .2)]
DEV_TUFTS = [(1.3, .1, .2, .22), (-1.3, .1, .22, .2), (pi - .6, .1, .25, .25), (pi, .12, .25, .25),
             (.6 - pi, .1, .25, .25)]


def dev_hair_base(a):
    """Hairline without the clump tips: forehead, over the ears, the nape."""
    w = wrap_angle(a)
    return .64 - .56 * kit.smoothstep(.6, 1.25, w) - .72 * kit.smoothstep(1.55, 2.7, w)


def dev_hair_rim(a):
    return dev_hair_base(a) - tip_dips(a, DEV_FRINGE) - tip_dips(a, DEV_TUFTS)


def dev():
    ch = Character("dev", "Dev")
    C = HEAD_C
    skull = head_base(ch, DEV_SKIN, DEV_BLUSH, "middle")
    face(ch, skull, eye=DEV_EYE, el=0.0, skin=DEV_SKIN, brow_color=DEV_BROW,
         brow=((-.028, .062), (-.006, .071), (.018, .073), (.04, .066)), brow_widths=(.012, .017, .015, .008),
         nose=(.027, .021, .014), smile=GRIN, mouth_el=-.37)

    # Hair: a thick tousled mop, one shell ending in ragged clumps, with a cowlick of two
    # locks springing up at the back of the crown.
    rim = dev_hair_rim

    def hair_offset(a, s):
        if s < 0:
            return -.006
        fringe = tip_dips(a, DEV_FRINGE) / .17
        tufts = tip_dips(a, DEV_TUFTS) / .1
        return .012 + .032 * kit.smoothstep(0, .45, s) + (.012 * fringe + .01 * tufts) * (1 - s) ** 2

    hair = shade(DEV_HAIR, spots=[((0.0, .74, .12), .1, DEV_HAIR_LIGHT, .45),
                                  ((0.0, .66, -.17), .1, DEV_HAIR_LIGHT, .5)])
    hair_geo = ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .07, .17, .3, .46, .7),
                                    az=front_azimuths(32, .45)), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, dev_hair_base, .12))
    hair_map = SkullMap(hair_geo, C)
    lock(ch, hair_map, [(2.75, .95), (2.95, 1.2), (3.1, 1.38)], width=.03, curl=.05, color=hair, K=8)
    lock(ch, hair_map, [(-2.8, .9), (-2.95, 1.12), (-3.05, 1.3)], width=.026, curl=.045, color=hair, K=8)

    # Headset: dark cups with emerald caps on an emerald band and a whip antenna off the
    # left cup with a red ball tip.
    cups = ear_cups(ch, skull, 1.62, -.05, (.05, .058, .03), DEV_HEADSET, cushion=DEV_CUSHION, cap=DEV_ACCENT,
                    n=3)
    head_band(ch, hair_map, DEV_ACCENT, theta0=.18, back=.12, half_width=.012, thickness=.008, lift=.004,
              samples=9)
    face_l, n_l = cups[0]
    base = face_l - n_l * .012 + UP * .03
    d = norm(np.array((.22, 1.0, -.3)))
    s = np.linspace(0.0, .2, 6)
    P = base + np.outer(s, d) + np.outer(.6 * s * s, (0.0, 0.0, -1.0))
    ch.add("Head", blob(base + d * .008, (.011, .011, .017), n=1, turn=kit.basis(d)), DEV_HEADSET, "gloss", 1,
           "antenna_base")
    ch.add("Head", kit.tube(P, np.tile((.0045, .0045), (len(P), 1)), K=8, dome=1), DEV_STEEL, "metal", 0,
           "antenna")
    ch.add("Head", blob(P[-1] + norm(P[-1] - P[-2]) * .006, (.013, .013, .013), n=2), DEV_TIP, "gloss", 1,
           "antenna_tip")

    # Open emerald cardigan over a cream tee: knit plackets with cream buttons, a radio
    # print on the tee, a rolled collar and the radio mark on a cream back patch.
    cardigan = shade(DEV_CARDIGAN, vertical=(.02, .36, DEV_CARDIGAN_LOW, DEV_CARDIGAN))
    tee = shade(DEV_TEE, vertical=(.1, .4, DEV_TEE_LOW, DEV_TEE))
    suit = body(ch, "middle", [cardigan, tee, DEV_CARDIGAN_LOW],
                tags=lambda i, j: 1 if j in (2, 3) else (2 if i == 0 else 0))
    rows = BUILDS["middle"]["rows"]
    for side in (1.0, -1.0):
        pts = []
        for y in (.03, .12, .21, .3, .38, .42):
            rx, rz, cz = row_at(rows, y)
            pts.append((side * rx * .5, y, cz + rz * .866))
        trim_tube(ch, "Body", suit, pts, (.004, .0075), DEV_CARDIGAN_LOW, finish="matte", samples=10, lift=.002,
                  name="placket", K=6, dome=1)
    for y in (.12, .2, .28):
        rx, rz, cz = row_at(rows, y)
        p, n = seat_on(suit, (rx * .5, y, .3), (0, 0, 1), .0055)
        ch.add("Body", blob(p, (.0105, .0105, .0055), n=1, turn=frame_matrix((1, 0, 0), n)), DEV_BUTTON, "satin", 1,
               "button")
    frame = PlaneFrame(suit, np.array((0.0, .3, .2)), np.array((0.0, .25, 1.0)))
    radio_waves(ch, frame, DEV_CARDIGAN, scale=.55, dot=DEV_TIP, height=.0035, name="print")
    collar(ch, "middle", DEV_CARDIGAN_LOW, drop=.028, start=.75, samples=9)
    frame = PlaneFrame(suit, np.array((0.0, .32, -.3)), np.array((0.0, .15, -1.0)))
    badge(ch, frame, [(ellipse_outline(.064, .064, 24), DEV_TEE, .003, "satin")], name="patch")
    radio_waves(ch, frame, DEV_CARDIGAN_LOW, scale=1.35, dot=DEV_TIP, height=.0048, name="patch_waves")

    limbs(ch, "middle", sleeve=cardigan, glove=DEV_SKIN, pants=DEV_PANTS, shoe=DEV_SHOE, sole=DEV_ACCENT,
          cuff_color=DEV_CARDIGAN_LOW, glove_finish="skin")
    finish_head(ch, "middle", DEV_SKIN)
    return ch


# ---------------------------------------------------------------------------
# Rowan (rowan.glb), Trail Crew, heavyweight: a big, kindly trail builder with a russet
# beard under a pinched khaki ranger hat with a safety-orange band, an orange safety vest
# with a reflective stripe over a forest-and-navy check flannel, tan work gloves and a pine
# tree patch on the back.

ROWAN_SKIN = "#efc1a0"
ROWAN_BLUSH = "#e8826e"
ROWAN_HAIR = "#9c4a2a"
ROWAN_HAIR_LIGHT = "#cf7448"
ROWAN_BROW = "#7a3519"
ROWAN_HAT = "#cdb88f"
ROWAN_HAT_LOW = "#a8946c"
ROWAN_ORANGE = "#ff6a1a"
ROWAN_ORANGE_LOW = "#d9530f"
ROWAN_FOREST = "#2f7a4d"
ROWAN_CHECK_MID = "#2a5850"
ROWAN_NAVY = "#26365e"
ROWAN_REFLECT = "#e4e8ec"
ROWAN_GLOVE = "#c79763"
ROWAN_CUFF = "#8a5a36"
ROWAN_PANTS = "#6b5644"
ROWAN_BOOT = "#4a3324"
ROWAN_TRIM = "#3a3f47"
ROWAN_PINE = "#2f6b43"
ROWAN_PATCH = "#f1ead4"

ROWAN_EYE = dict(rx=.032, ry=.052, tilt=0.0, power=2.1, lid=(0.0, .0095), lashes=((.45, .006, .2),),
                 iris=(.022, .045, -.002, .006), iris_colors=("#1d3550", "#5a86b0"),
                 pupil=(.011, .021, 0.0, .001), samples=24)


def rowan_hair_rim(a):
    """Hair showing under the hat: sideburns down into the beard, low over the ears (they sit
    on the hair) and lower still round the back so the nape reads russet from the chase
    camera. No skin shows between the sideburns, the beard and the back hair."""
    w = wrap_angle(a)
    return (.45 - .8 * kit.smoothstep(.62, 1.05, w) - .12 * kit.smoothstep(1.05, 1.3, w)
            - .43 * kit.smoothstep(1.45, 1.75, w))


# Hair columns packed along the sideburn fronts, the only stretch of Rowan's hairline seen
# against skin, so it reads as one clean edge instead of a sawtooth across the skull facets.
# Behind them the beard and the ears cover the hair's edge.
_ROWAN_SIDE = np.array((.3, .55, .65, .75, .85, .95, 1.05, 1.2, 1.4, 1.6, 1.75, 1.95, 2.3, 2.7))
ROWAN_HAIR_AZ = np.concatenate((-_ROWAN_SIDE[::-1], [0.0], _ROWAN_SIDE, [pi]))


def ranger_hat(color, low, band_color, *, K=28, tilt=-.12, base=(0.0, .612, .045)):
    """Peaked ranger hat with a wide brim and a band: [(geo, colours, finish, levels, name)].

    Built around local +Y, tipped back by `tilt` (Rx) and moved to `base`, the brim's
    centre. Four narrow dents at the front, back and sides run up into a peak.
    """
    t = 2 * pi * np.arange(K) / K
    dent = ((1 + np.cos(4 * t)) / 2) ** 2
    rings = []
    for r, h in [(.205, 0.0), (.188, .095), (.16, .135), (.115, .17), (.06, .196)]:
        rr = r * (1 - .5 * kit.smoothstep(.04, .16, h) * dent)
        rings.append(np.column_stack((rr * np.cos(t) * 1.03, np.full(K, h), rr * np.sin(t) * .98)))
    M = kit.Rx(tilt)

    def place(geo):
        return geo.turned(M).moved(base)

    crown = place(kit.loft(rings, True, True, end_pole=(0.0, .222, 0.0)))
    brim = place(orient_out(lathe([(.19, -.006), (.275, -.003), (.275, .004), (.19, .008)], K, sx=1.03, sz=.98,
                                  cap_bottom=False, cap_top=False), np.zeros(3)))
    loop = np.column_stack((.2054 * np.cos(t) * 1.03, np.full(K, .022), .2054 * np.sin(t) * .98))
    radial = np.column_stack((np.cos(t), np.zeros(K), np.sin(t)))
    band_geo = place(closed_tube(loop, (.0045, .013), K=8, normals=radial))
    # One-level cube cage (n=1); smoothing pulls it to about 60% of these radii.
    a = -.75
    knot = place(blob((.22 * cos(a) * 1.03, .024, .22 * sin(a) * .98), (.026, .031, .018), n=1,
                      turn=kit.Ry(pi / 2 - a)))
    hat = shade(color, vertical=(base[1], base[1] + .2, low, color))
    return [(crown, hat, "matte", 1, "hat"), (brim, hat, "matte", 1, "hat_brim"),
            (band_geo, band_color, "satin", 0, "hat_band"), (knot, band_color, "satin", 1, "hat_knot")]


def jaw_shell(skull, top, offset, *, az_max=1.3, samples=(-.08, 0.0, .2, .4, .6, .8, 1.0, 1.1), M=13,
              bottom=-1.2):
    """Open sheet hugging the skull below top(az) (elevation) down toward `bottom`.

    offset(az, s) is metres off the skull, with s running from 0 on the top edge to 1 at
    the bottom. Give the outer rows and the end columns a negative offset so every edge
    tucks into the skull and a beard reads as one mass from sideburn to sideburn.
    """
    az = np.linspace(-az_max, az_max, M)
    tops = np.array([top(a) for a in az])
    rows = []
    for s in samples:
        P, N = skull.points(az, tops + (bottom - tops) * s)
        off = np.array([offset(a, s) for a in az])
        rows.append(P + N * off[:, None])
    F = [(i * M + j, i * M + j + 1, (i + 1) * M + j + 1, (i + 1) * M + j)
         for i in range(len(samples) - 1) for j in range(M - 1)]
    return orient_out(kit.Geo(np.vstack(rows), F), skull.center)


def rowan_beard_top(a):
    """Beard edge: under the lower lip, round the mouth corners and up the cheeks into the
    sideburns, then under the hair below each ear, where it meets the hair falling to the
    nape."""
    w = abs(a)
    return (-.56 + .3 * kit.smoothstep(.2, .8, w) + .5 * kit.smoothstep(.8, 1.25, w)
            - .52 * kit.smoothstep(1.25, 1.5, w))


def rowan_beard_offset(a, s):
    """Full at the chin, close-cropped up the cheeks, every edge tucked into the skull."""
    if s < 0 or s > 1:
        return -.006
    chin = exp(-(a / .75) ** 2)
    body = kit.smoothstep(0, .6, s) * (1 - .55 * kit.smoothstep(.6, 1, s))
    full = .009 + (.06 * chin + .016 * (1 - chin)) * body
    end = kit.smoothstep(1.5, 1.75, abs(a))
    return full * (1 - end) - .006 * end


def rowan():
    ch = Character("rowan", "Rowan")
    C = HEAD_C
    skull = head_base(ch, ROWAN_SKIN, ROWAN_BLUSH, "heavy")
    face(ch, skull, eye=ROWAN_EYE, el=0.0, skin=ROWAN_SKIN, brow_color=ROWAN_BROW,
         brow=((-.03, .058), (-.008, .068), (.016, .07), (.04, .062)), brow_widths=(.014, .019, .017, .01),
         nose=(.03, .023, .016), smile=SMILE, mouth_el=-.40)
    # Ears stand out of the hair, which runs low over them (rowan_hair_rim).
    mirrored_add(ch, "Head", skull_blob(skull, 1.42, -.1, (.034, .048, .022), sink=.45, lift=.013), ROWAN_SKIN,
                 "skin", 1, "ear")

    # Russet hair under the hat running into a full, rounded beard and a mustache.
    rim = rowan_hair_rim
    hair = shade(ROWAN_HAIR, spots=[((0.0, .55, -.2), .1, ROWAN_HAIR_LIGHT, .45)])
    ch.add("Head", shell(skull, rim, lambda a, s: -.005 if s < 0 else .011 + .006 * kit.smoothstep(0, .3, s),
                         samples=(-.04, 0.0, .14, .3, .46, .62, .8), az=ROWAN_HAIR_AZ), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, rim, .12))
    beard = shade(ROWAN_HAIR, spots=[((0.0, .36, .23), .08, ROWAN_HAIR_LIGHT, .4)])
    ch.add("Head", jaw_shell(skull, rowan_beard_top, rowan_beard_offset, az_max=1.75, M=13,
                             samples=(-.08, 0.0, .2, .4, .6, .8, 1.1)), beard, "satin", 1, "beard")
    for side in (1.0, -1.0):
        ch.add("Head", skull_blob(skull, side * .17, -.27, (.045, .017, .016), spin=-.4 * side, n=2), beard,
               "satin", 1, "mustache")

    # Ranger hat, tipped back to show the face; hair and skull hidden in the crown go,
    # then the crown's base cap, which sits inside the head.
    for geo, colors, finish, levels, name in ranger_hat(ROWAN_HAT, ROWAN_HAT_LOW, ROWAN_ORANGE):
        smooth = ch.add("Head", geo, colors, finish, levels, name)
        if name == "hat":
            crown = kit.Surface(smooth)
    ch.cull(("hair", "skull"), crown, margin=.002)
    hat_up = kit.Rx(-.12) @ UP
    drop_faces(ch, "hat", lambda V: (V - (0.0, .612, .045)) @ hat_up < .012)

    # Safety vest over a check flannel: open front, shoulder straps, chest pockets, a
    # reflective stripe round the back and a pine patch above it.
    orange = shade(ROWAN_ORANGE, vertical=(.02, .36, ROWAN_ORANGE_LOW, ROWAN_ORANGE))
    vest = body(ch, "heavy", [orange, ROWAN_FOREST], tags=lambda i, j: 1 if j in (2, 3) else 0)
    rows = BUILDS["heavy"]["rows"]
    for side in (1.0, -1.0):
        S = np.array((side * .205, .395, -.012))
        strap = blob((0.0, 0.0, 0.0), (.075, .036, .1), n=2, turn=kit.Rz(-.3 * side)).moved(
            S + (side * -.02, .066, 0.0))
        ch.add(arm_pivot(side), strap, orange, "matte", 1, "vest_strap")
        frame = PlaneFrame(vest, np.array((side * .165, .25, .3)), np.array((side * .55, .1, 1.0)))
        flap = rounded_polygon([(-.036, -.012), (.036, -.012), (.036, .014), (-.036, .014)], .008)
        badge(ch, frame, [(flap, ROWAN_ORANGE_LOW, .004, "matte")], name="pocket")
    t = np.linspace(2.2, 2 * pi + 1.0, 15)
    rx, rz, cz = row_at(rows, .215)
    pts = np.column_stack((rx * np.cos(t), np.full(len(t), .215), cz + rz * np.sin(t)))
    band(ch, "Body", vest, pts, .013, .0035, ROWAN_REFLECT, finish="gloss", samples=18, K=8, taper=(0.0, 0.0),
         name="reflector")
    collar(ch, "heavy", ROWAN_FOREST, drop=.032, thick=(.032, .045), samples=8)
    frame = PlaneFrame(vest, np.array((0.0, .35, -.3)), np.array((0.0, .15, -1.0)))
    badge(ch, frame, [(ellipse_outline(.064, .064, 24), ROWAN_PATCH, .003, "satin"),
                      (rounded_polygon([(-.008, -.047), (.008, -.047), (.008, -.02), (-.008, -.02)], .003),
                       ROWAN_BOOT, .0042, "satin"),
                      (rounded_polygon([(-.043, -.027), (.043, -.027), (0.0, .012)], .007), ROWAN_PINE, .0047,
                       "satin"),
                      (rounded_polygon([(-.035, -.006), (.035, -.006), (0.0, .029)], .007), ROWAN_PINE, .0052,
                       "satin"),
                      (rounded_polygon([(-.026, .014), (.026, .014), (0.0, .049)], .006), ROWAN_PINE, .0057,
                       "satin")], name="patch")

    limbs(ch, "heavy", sleeve=[ROWAN_FOREST, ROWAN_CHECK_MID, ROWAN_NAVY], glove=ROWAN_GLOVE, pants=ROWAN_PANTS,
          shoe=ROWAN_BOOT, sole=ROWAN_TRIM, cuff_color=ROWAN_CUFF, sleeve_tags=lambda i, j: i % 2 + j % 2,
          glove_finish="matte", shoe_finish="satin")
    finish_head(ch, "heavy", ROWAN_SKIN, scale=1.43)
    return ch


# ---------------------------------------------------------------------------
# Asha (asha.glb), Flight Lab, lightweight: a bright young test pilot in a white flight
# headset with cobalt caps and a boom mic, a swinging low ponytail, and a cobalt flight
# suit with a name tape, a mission badge and a rocket patch on the back.

ASHA_SKIN = "#a8673f"
ASHA_SKIN_LIGHT = "#bd7c52"
ASHA_BLUSH = "#c4574a"
ASHA_HAIR = "#60402f"
ASHA_HAIR_LIGHT = "#a2705a"
ASHA_BROW = "#2f1b12"
ASHA_SUIT = "#2457d6"
ASHA_SUIT_LOW = "#1a3f9e"
ASHA_WHITE = "#f4f6fa"
ASHA_WHITE_LOW = "#d5dbe4"
ASHA_SILVER = "#c9d1da"
ASHA_CUSHION = "#3b3f4a"
ASHA_GLOVE = "#3a4466"
ASHA_BOOT = "#eef0f4"
ASHA_SOLE = "#8a919c"
ASHA_FLAME = "#ff7a3a"

ASHA_EYE = dict(rx=.031, ry=.050, tilt=.06, power=2.1, lid=(0.0, .0095),
                lashes=((.35, .007, .2), (.62, .0065, .18)),
                iris=(.0215, .044, -.002, .006), iris_colors=("#2e1609", "#9a6230"),
                pupil=(.011, .0204, 0.0, .001), samples=24)


def asha_hair_rim(a):
    """Hairline with a side part swooping over the right brow, down behind the ears."""
    w = wrap_angle(a)
    return (.62 - .16 * exp(-((a + .35) / .35) ** 2) - .72 * kit.smoothstep(.7, 1.3, w)
            - .62 * kit.smoothstep(1.5, 2.8, w))


def asha():
    ch = Character("asha", "Asha")
    C = HEAD_C
    skull = head_base(ch, ASHA_SKIN, ASHA_BLUSH, "light", light=ASHA_SKIN_LIGHT)
    face(ch, skull, eye=ASHA_EYE, el=0.0, skin=ASHA_SKIN, brow_color=ASHA_BROW, smile=SMILE)

    # Hair: smooth, swept from a side part, gathered into a low ponytail that swings out
    # past the right shoulder, with a cobalt tie.
    rim = asha_hair_rim

    def hair_offset(a, s):
        if s < 0:
            return -.006
        return .01 + .022 * kit.smoothstep(0, .45, s) + .012 * exp(-((a + .35) / .4) ** 2) * (1 - s)

    hair = shade(ASHA_HAIR, spots=[((-.08, .72, .12), .1, ASHA_HAIR_LIGHT, .45),
                                   ((0.0, .62, -.17), .1, ASHA_HAIR_LIGHT, .5)])
    hair_geo = ch.add("Head", shell(skull, rim, hair_offset, samples=(-.04, 0.0, .09, .25, .46, .7),
                                    az=front_azimuths(28, .3)), hair, "satin", 1, "hair")
    drop_faces(ch, "skull", above_rim(C, rim, .12))
    hair_map = SkullMap(hair_geo, C)
    tail = kit.catmull(np.array([(0.0, .45, -.135), (-.03, .41, -.19), (-.07, .36, -.215), (-.11, .315, -.21),
                                 (-.135, .285, -.19)]), 9)
    r = kit.resample([.04, .05, .046, .034, .014], len(tail))
    ch.add("Head", kit.tube(tail, np.column_stack((r * .9, r)), K=8, dome=1), hair, "satin", 1, "ponytail")
    T = norm(tail[2] - tail[0])
    x = norm(np.cross(UP, T))
    y = np.cross(T, x)
    th = 2 * pi * np.arange(12) / 12
    radial = np.outer(np.cos(th), x) + np.outer(np.sin(th), y)
    ch.add("Head", closed_tube(tail[1] + radial * .046, (.009, .011), K=12, normals=radial), ASHA_SUIT, "satin", 0,
           "ponytail_tie")

    # Flight headset: big white cups with cobalt caps on cushions, a white band and a boom
    # mic off the left cup.
    ear_cups(ch, skull, 1.55, -.05, (.06, .07, .042), ASHA_WHITE, cushion=ASHA_CUSHION, cap=ASHA_SUIT, n=3)
    head_band(ch, hair_map, ASHA_WHITE, theta0=.2, back=.02, half_width=.02, thickness=.012, samples=9)
    boom_mic(ch, [(.235, .49, .09), (.2, .455, .16), (.15, .44, .215), (.095, .44, .238)], ASHA_SILVER,
             ASHA_CUSHION)

    # Cobalt flight suit: silver zip, white collar, a name tape and a mission badge on the
    # chest, and a rocket patch on the back.
    suit_shade = shade(ASHA_SUIT, vertical=(.02, .34, ASHA_SUIT_LOW, ASHA_SUIT))
    suit = body(ch, "light", [suit_shade])
    trim_tube(ch, "Body", suit, [(0.0, .05, .17), (0.0, .17, .18), (0.0, .29, .15), (0.0, .38, .1)],
              (.0035, .0055), ASHA_SILVER, finish="metal", samples=10, name="zip", K=6)
    collar(ch, "light", ASHA_WHITE, drop=.03, thick=(.024, .032))
    frame = PlaneFrame(suit, np.array((-.085, .3, .2)), np.array((-.45, .2, 1.0)))
    badge(ch, frame, [(rounded_polygon([(-.03, -.011), (.03, -.011), (.03, .011), (-.03, .011)], .005),
                       ASHA_WHITE, .003, "satin")], name="name_tape")
    frame = PlaneFrame(suit, np.array((.085, .3, .2)), np.array((.45, .2, 1.0)))
    badge(ch, frame, [(ellipse_outline(.024, .024, 24), ASHA_WHITE, .003, "satin"),
                      (ellipse_outline(.017, .017, 20), ASHA_SUIT_LOW, .0045, "satin")], name="mission")
    frame = PlaneFrame(suit, np.array((0.0, .33, -.3)), np.array((0.0, .15, -1.0)))
    rocket = closed_spline([(0.0, .044), (.012, .028), (.015, .004), (.013, -.026), (-.013, -.026),
                            (-.015, .004), (-.012, .028)], 28)
    layers = [(ellipse_outline(.064, .064, 24), ASHA_WHITE, .003, "satin"),
              (closed_spline([(0.0, -.026), (.01, -.036), (0.0, -.058), (-.01, -.036)], 20), ASHA_FLAME, .0042,
               "satin")]
    for side in (1.0, -1.0):
        layers.append((np.array([(side * .008, -.008), (side * .029, -.034), (side * .008, -.026)])[::int(side)],
                       ASHA_SUIT_LOW, .0047, "satin"))
    layers += [(rocket, ASHA_SUIT, .0052, "satin"),
               (ellipse_outline(.0075, .0075, 16, center=(0.0, .01)), ASHA_WHITE, .0057, "satin")]
    badge(ch, frame, layers, name="patch")

    limbs(ch, "light", sleeve=suit_shade, glove=ASHA_GLOVE, pants=ASHA_SUIT_LOW, shoe=ASHA_BOOT, sole=ASHA_SOLE,
          cuff_color=ASHA_WHITE)
    finish_head(ch, "light", ASHA_SKIN)
    return ch


# ---------------------------------------------------------------------------

# slug: (GLB filename, builder). Builders are added as each original character lands.
DRIVERS = {
    "ellis": ("ellis.glb", ellis),
    "mara": ("mara.glb", mara),
    "jun": ("jun.glb", jun),
    "inez": ("inez.glb", inez),
    "dev": ("dev.glb", dev),
    "rowan": ("rowan.glb", rowan),
    "asha": ("asha.glb", asha),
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
