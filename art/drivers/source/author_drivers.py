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
from math import pi, sin, cos, asin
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


def mirror_band(right_half):
    """Closed outline from control points on the viewer's right half (x >= 0), top to bottom."""
    right = np.asarray(right_half, float)
    left = right[::-1] * (-1.0, 1.0)
    pts = np.vstack((right, left[1:-1] if np.isclose(right[0, 0], 0) and np.isclose(right[-1, 0], 0)
                     else left))
    return pts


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


def gloved_arms(ch, *, sleeve, glove, shoulder_radius=.062, elbow=(.25, .13, .19), phi=1.01,
                size=(.052, .048, .057), radii=(.062, .058, .052, .045), cuff_profile=None,
                cuff_color=None, bare=False):
    """Both arms reaching the wheel; authored on the driver's left, mirrored to the right."""
    S = CARRY_SHOULDER
    G = grip_point(phi, 1.0)
    E = np.asarray(elbow, float)
    cages, palm, M = fist(G, norm(G - E), phi, 1.0, size)
    direction = norm(palm - E)
    wrist = palm - direction * (size[2] * 1.0)
    mid = S + (E - S) * .5 + np.array((.012, .0, -.01))
    arm = limb([S, mid, E, wrist - direction * .006], radii, samples=7, K=8)
    ch.mirror_add(arm_pivot, arm, sleeve, "matte" if not bare else "satin", 1, "sleeve")
    if cuff_profile is None:
        cuff_profile = [(.042, 0.0), (.053, .006), (.058, .018), (.054, .030), (.043, .036)]
    if cuff_profile:
        ring_cage = cuff(wrist - direction * .024, direction, cuff_profile, K=10)
        ch.mirror_add(arm_pivot, ring_cage, cuff_color or glove, "satin", 1, "cuff")
    for k, cage in enumerate(cages):
        ch.mirror_add(arm_pivot, cage, glove, "satin", 1, f"hand{k}")
    return G, palm, M


# ---------------------------------------------------------------------------
# Shared heads, caps and bodies


def mirrored_add(ch, pivot, cage, colors, finish="satin", levels=1, name="part"):
    """Add a cage authored on the driver's left (+X) and its mirror, both on one pivot."""
    return ch.mirror_add(lambda side: pivot, cage, colors, finish, levels, name)


TORSO_PARTS = ("torso", "strap", "button", "trim", "sash", "brooch", "brooch_gem", "collar", "belt",
               "shell", "vest", "tie")


def chibi(ch, *, head, lift, body=(1.0, 1.0, 1.0), seat=-.07, body_lift=0.0):
    """Push a character authored at the shared rig size to its chibi kart-racer proportion.

    The head (Head and Eyes pivots) grows by `head` about the Head pivot and rises by `lift`,
    so it reads above the kart seat back from the chase camera; the Head node itself stays
    at the rig's (0, .545, .055) because the kart animates it from there. The torso and the
    clothing seated on it grow by `body` (x, y, z) about the seat and rise by `body_lift`,
    which raises the shoulders and neck. Arms, hands and legs keep their authored reach to
    the wheel and pedals.
    """
    ch.scale_pivots(head, lift=(0.0, lift, 0.0))
    ch.scale_parts(body, about=(0.0, seat, 0.0), lift=(0.0, body_lift, 0.0), pivots=("Body",),
                   names=TORSO_PARTS)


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


def brows(ch, skull, az, el, curve, widths, color, height=.009, bevel=.008):
    """Raised brow ribbons above both eyes; curve is authored for the driver's left eye."""
    for side in (1.0, -1.0):
        frame = skull.anchor(side * az, el)
        geo, _ = ribbon(frame, np.asarray(curve, float) * (side, 1.0), widths, height=height,
                        bevel=bevel, base=-.001, across=4, samples=10)
        ch.add_final("Head", geo, color, "matte", "brow")


def soft_cap(ch, skull, C, rim, color, badge, *, crown=.05, puff=.04, brim=.10, brim_az=1.3,
                badge_radius=.056):
    """Soft cap shell with a front puff, a curved brim and a plain round badge."""
    def cap_offset(a, s):
        if s < 0:
            return -.006
        front = max(cos(a), 0.0) ** 2
        return .006 + crown * kit.smoothstep(0, .45, s) + .016 * s + puff * front * sin(pi * min(s, 1) * .9)

    cap_geo = ch.add("Head", shell(skull, rim, cap_offset, K=20), color, "satin", 1, "cap")
    cap_surface = kit.Surface(cap_geo)
    peak = visor(skull, rim, brim_az,
                 lambda a: brim * max(cos(min(abs(a) / brim_az, 1) * pi / 2), 0) ** .65,
                 lambda a: .024 - .006 * (abs(a) / brim_az) ** 2, tilt=.14, lift=.004, inset=.04,
                 M=11, K=8)
    ch.add("Head", peak, color, "satin", 1, "brim")
    if badge:
        d = kit.norm(np.array((0.0, .74, .67)))
        frame = PlaneFrame(cap_surface, C + d * .3, d)
        geo, _ = pillow(frame, ellipse_outline(badge_radius, badge_radius, 36), height=.0022,
                        bevel=.0025, base=-.0012, rings=3, cluster=1.4, center=(0, 0))
        ch.add_final("Head", geo, badge, "satin", "badge")
    drop_faces(ch, "skull", above_rim(C, rim, .12))
    return cap_surface


def overalls_body(ch, rows, shirt, overalls, button, *, bib_rows=(4, 5), straps=True):
    """Seated torso: shirt above, overalls below with a front bib, straps and buttons."""
    def tag(i, j):
        if i <= 3:
            return 1
        return 1 if i in bib_rows and j in (3, 4) else 0

    body_geo = ch.add("Body", torso(rows, 16, tags=tag), [shirt, overalls], ["matte", "matte"], 1,
                      "torso")
    body = kit.Surface(body_geo)
    if straps:
        for side in (1.0, -1.0):
            path, normals = strap_path(body, [(side * .062, .25, .2), (side * .072, .30, .12),
                                              (side * .085, .335, 0.0), (side * .08, .30, -.1),
                                              (side * .062, .2, -.17)], lift=.0055, samples=11)
            strap = kit.tube(path, np.tile((.0045, .019), (len(path), 1)), K=8, normals=normals)
            ch.add("Body", strap, overalls, "matte", 0, "strap")
            p, n = seat_on(body, (side * .062, .25, .3), (0, 0, 1), .004)
            ch.add("Body", blob(p, (.019, .019, .011), n=1, turn=frame_matrix((1, 0, 0), n)), button,
                   "gloss", 1, "button")
    return body


def seated_legs(ch, color, shoe, *, hip=.085, knee=(.10, .10, .25), foot=(.095, .03, .40),
                radii=(.062, .056, .048), shoe_radii=(.052, .042, .075)):
    for side in (1.0, -1.0):
        leg = limb([(side * hip, 0.0, .02), (side * knee[0], knee[1], knee[2]),
                    (side * foot[0], foot[1], foot[2])], radii, samples=5, K=8)
        ch.add("Body", leg, color, "matte", 1, "leg")
        boot = blob((side * foot[0], foot[1] - .03, foot[2] + .05), shoe_radii, n=2,
                    bumps=[((0, .5, 1), .1, .5)])
        ch.add("Body", boot, shoe, "gloss", 1, "shoe")



MOUTH = "#5a1521"
TONGUE = "#ee6e82"


def spots_on(ch, surface, centre, specs, color, *, height=.0036, bevel=.0055, samples=32):
    """Round raised spots seated on a dome (helmets, caps, shells)."""
    for az, el, radius in specs:
        d = kit.norm(np.array((sin(az) * cos(el), sin(el), cos(az) * cos(el))))
        frame = PlaneFrame(surface, centre + d * .45, d)
        geo, _ = pillow(frame, ellipse_outline(radius, radius, samples), height=height, bevel=bevel,
                        base=-.0015, rings=3, cluster=2.4, center=(0.0, 0.0))
        ch.add_final("Head", geo, color, "satin", "spot")


def mouth(ch, skull, el, outline, tongue=None, *, color=MOUTH, tongue_color=TONGUE, az=0.0):
    """Open mouth decal (dark interior) with an optional raised tongue."""
    frame = skull.anchor(az, el)
    geo, _ = pillow(frame, outline, height=.0012, bevel=.0016, base=-.0012, rings=3, cluster=1.4,
                    center=(0.0, 0.0))
    ch.add_final("Head", geo, color, "satin", "mouth")
    if tongue is not None:
        inner = clip_outline(tongue, tongue.mean(0), outline, .9)
        geo, _ = pillow(frame, inner, height=.0026, bevel=.0022, base=.0006, rings=2, cluster=1.2,
                        center=tuple(tongue.mean(0)))
        ch.add_final("Head", geo, tongue_color, "satin", "tongue")


def trim_tube(ch, pivot, surface, points, radius, color, finish="gloss", samples=12, lift=.004,
              name="trim"):
    path, normals = strap_path(surface, points, lift=lift, samples=samples)
    r = np.tile(radius, (len(path), 1)) if np.ndim(radius) else np.full((len(path), 2), radius)
    ch.add(pivot, kit.tube(path, r, K=8, normals=normals), color, finish, 0, name)


# ---------------------------------------------------------------------------

# slug: (GLB filename, builder). Builders are added as each original character lands.
DRIVERS = {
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
