"""Reusable character parts for the Campus Circuit drivers (Blender 5.2+).

driver_kit.py supplies cages, subdivision and export. This module adds what every
character reuses: spherical maps over smoothed skulls, raised decals for eyes, brows,
hair and mustaches, cap shells and visors, torsos, limbs, cuffs and fists. Lengths are
metres in driver space (+X is the driver's left, +Y up, +Z forward).

Decal frames use 2D coordinates as seen from outside the surface: x to the viewer's
right, y up. Outlines are authored for the driver's left side and mirrored with
mirror_x() for the right side.
"""
from math import pi, sin, cos

import numpy as np

from driver_kit import (Geo, Surface, UP, WHEEL_CENTER, WHEEL_TILT, RIM, blob, catmull, frames, loft,
                        norm, ring, tube, lathe, rgb, smoothstep, resample)

# Steering wheel frame in driver space (kart.gd tilts a torus 0.31 pi about X).
WHEEL_TOP = np.array((0.0, sin(WHEEL_TILT), -cos(WHEEL_TILT)))
WHEEL_NORMAL = np.array((0.0, cos(WHEEL_TILT), sin(WHEEL_TILT)))


def grip_point(phi, side=1.0):
    """Rim point phi radians from the top toward the driver's left (side 1) or right (-1)."""
    return WHEEL_CENTER + RIM * (cos(phi) * WHEEL_TOP + sin(phi) * np.array((side, 0.0, 0.0)))


def rim_tangent(phi, side=1.0):
    return norm(-sin(phi) * WHEEL_TOP + cos(phi) * np.array((side, 0.0, 0.0)))


def rim_radial(phi, side=1.0):
    return norm(cos(phi) * WHEEL_TOP + sin(phi) * np.array((side, 0.0, 0.0)))


def sph(az, el):
    """Unit direction; az turns from +Z toward +X (the driver's left), el lifts toward +Y."""
    az = np.asarray(az, float)
    el = np.asarray(el, float)
    return np.stack((np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)), -1)


def axis_to(direction, ref=(0.0, 0.0, 1.0)):
    """Rotation whose local +Y follows `direction` (local +Z stays near `ref`)."""
    y = norm(direction)
    ref = np.asarray(ref, float)
    if abs(np.dot(norm(ref), y)) > .95:
        ref = np.array((1.0, 0.0, 0.0))
    x = norm(np.cross(y, ref))
    z = np.cross(x, y)
    return np.column_stack((x, y, z))


def frame_matrix(x, z):
    """Rotation with local +X along x and local +Z as close to z as possible."""
    x = norm(x)
    z = norm(np.asarray(z, float) - np.dot(z, x) * x)
    return np.column_stack((x, np.cross(z, x), z))


# ---------------------------------------------------------------------------
# 2D outlines


def signed_area(poly):
    x, y = poly[:, 0], poly[:, 1]
    return .5 * np.sum(x * np.roll(y, -1) - np.roll(x, -1) * y)


def ccw(poly):
    poly = np.asarray(poly, float)
    return poly if signed_area(poly) > 0 else poly[::-1].copy()


def mirror_x(poly):
    """Mirror an outline left/right and keep it counter-clockwise."""
    return ccw(np.asarray(poly, float) * (-1.0, 1.0))


def closed_spline(points, samples, per_segment=24):
    """Closed Catmull-Rom curve through 2D control points, resampled evenly by arc length."""
    P = np.asarray(points, float)
    n = len(P)
    dense = []
    for i in range(n):
        p0, p1, p2, p3 = P[(i - 1) % n], P[i], P[(i + 1) % n], P[(i + 2) % n]
        for t in np.linspace(0, 1, per_segment, endpoint=False):
            dense.append(.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                               + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    dense = np.array(dense)
    closed = np.vstack((dense, dense[:1]))
    s = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(closed, axis=0), axis=1))))
    targets = np.linspace(0, s[-1], samples, endpoint=False)
    return ccw(np.column_stack([np.interp(targets, s, closed[:, k]) for k in range(P.shape[1])]))


def ellipse_outline(rx, ry, samples=32, center=(0.0, 0.0), tilt=0.0, power=2.0, squash_low=1.0,
                    squash_high=1.0, phase=0.0):
    t = phase + 2 * pi * np.arange(samples) / samples
    c, s = np.cos(t), np.sin(t)
    x = np.sign(c) * np.abs(c) ** (2 / power) * rx
    y = np.sign(s) * np.abs(s) ** (2 / power) * ry
    y = np.where(s < 0, y * squash_low, y * squash_high)
    ct, st = cos(tilt), sin(tilt)
    return np.column_stack((center[0] + x * ct - y * st, center[1] + x * st + y * ct))


def boundary_distance(points, poly):
    """Distance from each 2D point to the closest edge of a closed polygon."""
    P = np.asarray(points, float)
    a = np.asarray(poly, float)
    ab = np.roll(a, -1, 0) - a
    ap = P[:, None, :] - a[None]
    t = np.clip((ap * ab[None]).sum(-1) / np.maximum((ab * ab).sum(-1), 1e-12)[None], 0, 1)
    closest = a[None] + t[..., None] * ab[None]
    return np.linalg.norm(P[:, None, :] - closest, axis=-1).min(1)


def ray_polygon(origin, directions, poly):
    """Distance from origin along each 2D direction to the nearest polygon edge."""
    a = np.asarray(poly, float)
    e = np.roll(a, -1, 0) - a
    D = np.asarray(directions, float).reshape(-1, 2)
    ao = a - np.asarray(origin, float)

    def cross(u, v):
        return u[..., 0] * v[..., 1] - u[..., 1] * v[..., 0]

    denom = cross(D[:, None, :], e[None])
    with np.errstate(divide="ignore", invalid="ignore"):
        s = cross(ao[None], e[None]) / denom
        u = cross(ao[None], D[:, None, :]) / denom
    valid = (np.abs(denom) > 1e-12) & (u >= -1e-9) & (u <= 1 + 1e-9) & (s > 1e-9)
    return np.where(valid, s, np.inf).min(1)


def clip_outline(outline, center, container, scale=1.0, container_center=(0.0, 0.0)):
    """Pull outline points (star-shaped about center) inside a scaled container polygon."""
    outline = np.asarray(outline, float)
    c = np.asarray(center, float)
    cc = np.asarray(container_center, float)
    cont = cc + (np.asarray(container, float) - cc) * scale
    d = outline - c
    r = np.linalg.norm(d, axis=1)
    dirs = d / np.maximum(r, 1e-12)[:, None]
    return c + dirs * np.minimum(r, ray_polygon(c, dirs, cont))[:, None]


def polar_grid(outline, rings=4, cluster=1.0, center=None):
    """Fan of rings from center to a counter-clockwise outline: (uv, faces, ring_fraction)."""
    outline = np.asarray(outline, float)
    S = len(outline)
    c = outline.mean(0) if center is None else np.asarray(center, float)
    steps = 1 - (1 - np.arange(1, rings + 1) / rings) ** cluster
    uv = [c]
    frac = [0.0]
    for f in steps:
        uv.extend(c + (outline - c) * f)
        frac.extend([f] * S)
    faces = [(0, 1 + j, 1 + (j + 1) % S) for j in range(S)]
    for k in range(1, rings):
        a0, a1 = 1 + (k - 1) * S, 1 + k * S
        for j in range(S):
            j1 = (j + 1) % S
            faces.append((a0 + j, a1 + j, a1 + j1, a0 + j1))
    return np.array(uv), faces, np.array(frac)


# ---------------------------------------------------------------------------
# Surface frames


class SkullMap:
    """Spherical coordinates over a star-shaped smoothed surface around `center`."""

    def __init__(self, geo, center):
        self.geo = geo
        self.center = np.asarray(center, float)
        self.surface = Surface(geo)

    def hit(self, az, el):
        d = sph(az, el)
        p, n = self.surface.cast(self.center + d * 2.0, -d, 2.5)
        if p is None:
            p, n = self.surface.nearest(self.center + d * .2)
        return p, n

    def radius(self, az, el):
        return float(np.linalg.norm(self.hit(az, el)[0] - self.center))

    def points(self, az, el, lift=0.0):
        az = np.atleast_1d(np.asarray(az, float))
        el = np.broadcast_to(np.asarray(el, float), az.shape)
        lift = np.broadcast_to(np.asarray(lift, float), az.shape)
        P = np.empty((len(az), 3))
        N = np.empty((len(az), 3))
        for i in range(len(az)):
            p, n = self.hit(az[i], el[i])
            P[i] = p + n * lift[i]
            N[i] = n
        return P, N

    def point(self, az, el, lift=0.0):
        P, N = self.points([az], [el], lift)
        return P[0], N[0]

    def anchor(self, az0, el0, radius=None):
        return SkullFrame(self, az0, el0, radius)


class SkullFrame:
    """Local metric frame around an anchor on a SkullMap (x right seen from outside, y up)."""

    def __init__(self, skull, az0, el0, radius=None):
        self.skull = skull
        self.az0, self.el0 = az0, el0
        self.r = skull.radius(az0, el0) if radius is None else radius

    def angles(self, uv):
        uv = np.asarray(uv, float).reshape(-1, 2)
        el = self.el0 + uv[:, 1] / self.r
        az = self.az0 + uv[:, 0] / (self.r * np.maximum(np.cos(el), .05))
        return az, el

    def __call__(self, uv, lift=0.0):
        az, el = self.angles(uv)
        return self.skull.points(az, el, lift)


class PlaneFrame:
    """Planar decal frame on any surface: uv along (u, v), cast back along the normal."""

    def __init__(self, surface, point, direction, up=UP, spin=0.0):
        self.surface = surface
        direction = norm(direction)
        self.center, n = surface.seat(point, direction)
        self.n = norm(direction * .5 + n * .5)
        u = norm(np.cross(up, self.n))
        v = np.cross(self.n, u)
        c, s = cos(spin), sin(spin)
        self.u, self.v = u * c + v * s, v * c - u * s

    def __call__(self, uv, lift=0.0):
        uv = np.asarray(uv, float).reshape(-1, 2)
        lift = np.broadcast_to(np.asarray(lift, float), (len(uv),))
        P = np.empty((len(uv), 3))
        N = np.empty((len(uv), 3))
        for i, ((a, b), h) in enumerate(zip(uv, lift)):
            seed = self.center + self.u * a + self.v * b
            p, n = self.surface.cast(seed + self.n * .3, -self.n, .6)
            if p is None:
                p, n = self.surface.nearest(seed)
            P[i] = p + n * h
            N[i] = n
        return P, N


def orient_like(geo, normals):
    """Flip a decal so its faces point along the surface normals it was seated on."""
    return geo if (geo.normals() * normals).sum() >= 0 else geo.flipped()


def orient_out(geo, center):
    """Flip an open shell so its faces point away from center."""
    V = geo.V
    total = 0.0
    for f in geo.F:
        p = V[list(f)]
        total += np.dot(np.cross(p[1] - p[0], p[2] - p[0]), p.mean(0) - center)
    return geo if total >= 0 else geo.flipped()


# ---------------------------------------------------------------------------
# Raised decals


def lift_profile(d, height, bevel, base, profile="round"):
    t = np.clip(np.asarray(d, float) / max(bevel, 1e-9), 0, 1)
    if profile == "round":
        s = np.sqrt(1 - (1 - t) ** 2)
    elif profile == "soft":
        s = t * t * (3 - 2 * t)
    else:
        s = t
    return base + (height - base) * s


def pillow(frame, outline, height=.002, bevel=.002, base=-.001, rings=4, cluster=1.5, center=None,
           profile="round", bulge=None):
    """Raised decal filling a closed outline (frame metres). Returns (geo, uv)."""
    outline = ccw(outline)
    uv, faces, _frac = polar_grid(outline, rings, cluster, center)
    lift = lift_profile(boundary_distance(uv, outline), height, bevel, base, profile)
    if bulge is not None:
        lift = lift + bulge(uv)
    P, N = frame(uv, lift)
    return orient_like(Geo(P, faces), N), uv


def ribbon(frame, curve, widths, height=.006, bevel=.004, base=-.001, across=4, samples=None,
           profile="round"):
    """Raised strip along an open 2D curve (brows, sideburns, trims). Returns (geo, uv)."""
    C = np.asarray(curve, float)
    W = np.asarray(widths, float)
    if samples:
        C = catmull(C, samples)
        W = resample(W, samples)
    T = np.gradient(C, axis=0)
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-12)
    side = np.column_stack((-T[:, 1], T[:, 0]))
    along = np.concatenate(([0.0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))))
    to_end = np.minimum(along, along[-1] - along)
    uv, dist = [], []
    for i in range(len(C)):
        for k in range(across + 1):
            f = k / across - .5
            uv.append(C[i] + side[i] * W[i] * f)
            dist.append(min((.5 - abs(f)) * W[i], to_end[i]))
    faces = []
    for i in range(len(C) - 1):
        for k in range(across):
            a = i * (across + 1) + k
            faces.append((a, a + 1, a + across + 2, a + across + 1))
    uv = np.array(uv)
    P, N = frame(uv, lift_profile(np.array(dist), height, bevel, base, profile))
    return orient_like(Geo(P, faces), N), uv


# ---------------------------------------------------------------------------
# Eyes

EYE_DEFAULTS = dict(
    rx=.034, ry=.056, tilt=0.0, power=2.0, squash_low=1.0, squash_high=1.0, samples=32,
    lid=(0.0, .009), lid_color="#24160f", lashes=(),
    sclera_color="#fbfbf7",
    iris=(.0235, .049, -.004, .006), iris_colors=("#1b4fbf", "#5fb2ff"),
    pupil=(.012, .0228, 0.0, .001), pupil_color="#090b12",
    highlights=((-.0105, .0135, .0072, .009), (.0085, -.0125, .0032, .0032)),
    highlight_color="#ffffff", bulge=.0028,
)


def eye_layers(frame, spec, mirror=False):
    """Layered eye decal; returns [(name, geo, color, finish, vertex_colors)].

    The outline, iris offset and lashes are authored for the driver's left eye and
    mirrored for the right; highlights keep the same viewer-side offset on both eyes so
    they read as one light.
    """
    s = dict(EYE_DEFAULTS, **spec)
    sx = -1.0 if mirror else 1.0

    def side(poly):
        return mirror_x(poly) if mirror else ccw(poly)

    S = s["samples"]
    sclera = ellipse_outline(s["rx"], s["ry"], S, tilt=s["tilt"], power=s["power"],
                             squash_low=s["squash_low"], squash_high=s["squash_high"])
    theta = np.arctan2(sclera[:, 1], sclera[:, 0])
    lid_side, lid_top = s["lid"]
    w = lid_side + (lid_top - lid_side) * smoothstep(-.25, .95, np.sin(theta))
    for angle, length, width in s["lashes"]:
        delta = np.angle(np.exp(1j * (theta - angle)))
        w = w + length * np.exp(-(delta / width) ** 2)
    r = np.linalg.norm(sclera, axis=1)
    lid = sclera * ((r + w) / r)[:, None]
    extent = lid if lid_top > 0 or lid_side > 0 else sclera
    RX = np.abs(extent[:, 0]).max() * 1.03
    RY = np.abs(extent[:, 1]).max() * 1.03
    b = s["bulge"]

    def bulge(uv):
        q = 1 - (uv[:, 0] / RX) ** 2 - (uv[:, 1] / RY) ** 2
        return b * np.sqrt(np.clip(q, 0, 1))

    layers = []
    if lid_top > 0 or lid_side > 0:
        g, _ = pillow(frame, side(lid), height=.0010, bevel=.0012, base=-.0012, rings=3, cluster=1.4,
                      center=(0, 0), bulge=bulge)
        layers.append(("eye_lid", g, s["lid_color"], "satin", None))
    g, _ = pillow(frame, side(sclera), height=.0019, bevel=.0004, base=.0016, rings=3, cluster=1.2,
                  center=(0, 0), bulge=bulge)
    layers.append(("eye_white", g, s["sclera_color"], "eye", None))
    iris_center = np.zeros(2)
    iris_outline = sclera
    if s["iris"] is not None:
        irx, iry, icx, icy = s["iris"]
        ic = np.array((icx, icy))
        iris_outline = clip_outline(ellipse_outline(irx, iry, S, center=ic), ic, sclera, .965)
        iris_center = ic * (sx, 1)
        g, uv = pillow(frame, side(iris_outline), height=.0027, bevel=.0003, base=.0025, rings=3,
                       cluster=1.1, center=iris_center, bulge=bulge)
        top, bottom = rgb(s["iris_colors"][0]), rgb(s["iris_colors"][1])
        v = (uv[:, 1] - icy) / iry
        t = smoothstep(-.85, .75, v)[:, None]
        colors = bottom * (1 - t) + top * t
        rr = np.sqrt(((uv[:, 0] - iris_center[0]) / irx) ** 2 + ((uv[:, 1] - icy) / iry) ** 2)
        colors = colors * (1 - .38 * smoothstep(.72, 1.0, rr))[:, None]
        layers.append(("eye_iris", g, "#ffffff", "eye", colors))
    if s["pupil"] is not None:
        prx, pry, pcx, pcy = s["pupil"]
        pc = np.array((s["iris"][2] + pcx if s["iris"] else pcx, (s["iris"][3] if s["iris"] else 0) + pcy))
        pupil = clip_outline(ellipse_outline(prx, pry, S // 2 + 4, center=pc), pc, iris_outline, .985,
                             np.array(s["iris"][2:4]) if s["iris"] else (0.0, 0.0))
        g, _ = pillow(frame, side(pupil), height=.0035, bevel=.0003, base=.0033, rings=2, cluster=1.0,
                      center=pc * (sx, 1), bulge=bulge)
        layers.append(("eye_pupil", g, s["pupil_color"], "eye", None))
    for k, (hx, hy, hrx, hry) in enumerate(s["highlights"]):
        hc = iris_center + np.array((hx, hy))
        spot = ellipse_outline(hrx, hry, 14, center=hc)
        spot = clip_outline(spot, hc, side(sclera), .94)
        g, _ = pillow(frame, spot, height=.0043, bevel=.0003, base=.0041, rings=1, cluster=1.0,
                      center=hc, bulge=bulge)
        layers.append((f"eye_glint{k}", g, s["highlight_color"], "eye", None))
    return layers


# ---------------------------------------------------------------------------
# Caps, hair shells and visors


def shell(skull, rim, offset, samples=(-.06, 0.0, .08, .22, .4, .6, .8), K=28, pole_offset=None, az=None):
    """Open cage hugging a skull above rim(az) (elevation); offset(az, s) metres off the skull.

    s runs from 0 at the rim to 1 at the crown; negative samples tuck a lip into the skull.
    az optionally gives the ring azimuths (increasing, one turn) to sample detailed rims
    more densely than K evenly spaced columns would.
    """
    az = 2 * pi * np.arange(K) / K if az is None else np.asarray(az, float)
    rims = np.array([rim(a) for a in az])
    rings = []
    for s in samples:
        el = rims + (pi / 2 - rims) * s
        P, N = skull.points(az, el)
        off = np.array([offset(a, s) for a in az])
        rings.append(P + N * off[:, None])
    top, n_top = skull.point(0.0, pi / 2)
    pole = top + n_top * (offset(0.0, 1.0) if pole_offset is None else pole_offset)
    geo = loft(rings, cap_start=False, cap_end=True, end_pole=pole, orient=False)
    return orient_out(geo, skull.center)


def visor(skull, rim, az_max, depth, thickness, tilt=.2, lift=.006, inset=.035, M=13, K=8, e=3.0,
          bend=0.0):
    """Cap brim following the rim line; depth(az) and thickness(az) in metres."""
    rings = []
    for a in np.linspace(-az_max, az_max, M):
        p, n = skull.point(a, rim(a))
        base = p + n * lift
        h = np.array((sin(a), 0.0, cos(a)))
        lateral = np.array((cos(a), 0.0, -sin(a)))
        d = max(depth(a), .004)
        tip_tilt = tilt + bend * (d / max(depth(0.0), 1e-6))
        hd = norm(h * cos(tip_tilt) - UP * sin(tip_tilt))
        v = np.cross(hd, lateral)
        center = base + hd * (d - inset) / 2
        rings.append(ring(center, hd, v, (d + inset) / 2, thickness(a) / 2, K, e))
    return loft(rings, True, True)


# ---------------------------------------------------------------------------
# Bodies and limbs


def torso(spec, K=16, e=2.0, tags=None, bottom=None, top=None):
    """Closed cage from rows (y, rx, rz, cz) bottom to top; ring angle 0 is +X, pi/2 is front."""
    rings = []
    for row in spec:
        y, rx, rz, cz = row[:4]
        cx = row[4] if len(row) > 4 else 0.0
        rings.append(ring((cx, y, cz), (1, 0, 0), (0, 0, 1), rx, rz, K, e))
    return loft(rings, True, True, tags, bottom, top)


def limb(points, radii, samples=9, K=10, ends=(True, True), dome=2, e=2.0):
    P = catmull(points, samples)
    return tube(P, resample(radii, samples), K, ends=ends, dome=dome, e=e)


def cuff(center, direction, profile, K=12):
    """Lathe [(radius, distance)] around `direction`, starting at center."""
    return lathe(profile, K, turn=axis_to(direction)).moved(center)


RIM_TUBE = .017  # Tube radius of the kart's steering-wheel torus.
K8_SHRINK = (4 + 2 * cos(pi / 4)) / 6  # Level-1 limit radius of an 8-sided ring.


def smoothed_controls(targets, first, last):
    """Cage values whose Catmull-Clark limit (C[i-1] + 4 C[i] + C[i+1]) / 6 hits `targets`.

    first and last are the fixed neighbours before and after the run (an open boundary
    ring and a cap pole). Works for points (n, 3) and for radii (n,).
    """
    T = np.asarray(targets, float)
    n = len(T)
    A = np.diag(np.full(n, 4.0)) + np.diag(np.ones(n - 1), 1) + np.diag(np.ones(n - 1), -1)
    B = 6.0 * T
    B[0] = B[0] - np.asarray(first, float)
    B[-1] = B[-1] - np.asarray(last, float)
    return np.linalg.solve(A, B)


def rim_dir(phi, alpha, side=1.0):
    """Unit direction round the rim tube at rim angle phi.

    alpha 0 is the rim's outer edge, pi/2 the face away from the driver, pi the inner
    edge and -pi/2 the face toward the driver.
    """
    return cos(alpha) * rim_radial(phi, side) + sin(alpha) * WHEEL_NORMAL


def rim_section(phi, alpha, rho, side=1.0):
    """Point rho from the rim tube centre at rim angle phi, alpha round the tube."""
    return grip_point(phi, side) + rho * rim_dir(phi, alpha, side)


def rolled_finger(centres, axes, tangents, radii, K=8):
    """Open-based, capped tube cage whose level-1 surface follows the targets.

    centres (n, 3) and radii (n,) are limit-surface targets per ring; axes are the first
    ring axes (unit, perpendicular to tangents). The base ring stays open so it can sink
    into the hand.
    """
    centres = np.asarray(centres, float)
    radii = np.asarray(radii, float) / K8_SHRINK
    cage_r = np.concatenate((radii[:1], smoothed_controls(radii[1:], radii[0], 0.0)))
    cage_r = np.clip(cage_r, radii * .85, radii * 1.45)
    pole = centres[-1] + tangents[-1] * cage_r[-1] * .95
    cage_c = np.vstack((centres[:1], smoothed_controls(centres[1:], centres[0], pole)))
    rings = [ring(c, u, np.cross(t, u), r, r, K) for c, u, t, r in zip(cage_c, axes, tangents, cage_r)]
    return loft(rings, cap_start=False, cap_end=True, end_pole=pole)


def fist(phi, side=1.0, size=(.08, .085, .099), thumb=True, finger=None):
    """Gloved hand closed on the steering rim at rim angle phi.

    Four finger rolls fan round the rim: their knuckles make a ridge along the rim's outer
    edge, they wrap over the face away from the driver and tuck their tips in at the inner
    edge. The back of the hand sits on the outer, driver-side flank and the thumb lies
    along the driver-side face toward the top of the wheel. size[0] scales the hand (.08
    is the light build); finger overrides the finger radius.

    Returns ([(name, cage)], wrist, matrix): name is "palm", "finger", "thumb" or "core"
    (add the core without smoothing), wrist
    is where the forearm meets the back of the hand, matrix the hand frame (x along the
    rim, y out of the back of the hand, z from wrist to knuckles).
    """
    k = size[0] / .08
    rf = finger or .024 * k
    pitch = 1.88 * rf
    G = grip_point(phi, side)
    t_hat = rim_tangent(phi, side)
    # Back of the hand: wrist behind the outer flank, knuckles on the outer edge.
    W = G + .088 * k * rim_dir(phi, -.8, side) - .009 * k * t_hat
    Kn = G + .045 * k * rim_dir(phi, .42, side)
    span = Kn - W
    M = frame_matrix(t_hat, span)
    length = np.linalg.norm(span)
    palm = blob(W + .52 * span, (.085 * k, .044 * k, .62 * length + .014), n=2, turn=M,
                warp=lambda P: P - np.outer(P[:, 0] ** 2 / (2 * (RIM + .05)), (0.0, 1.0, 0.0)),
                bumps=[((0, 1, .3), .08, .6)])
    # Fingers: index (j 0) toward the top of the wheel, pinky (j 3) toward the bottom. Each
    # roots in the middle of the palm (fanning out to its knuckle) so its open base stays
    # hidden.
    alphas = (-.39, .42, 1.72, 2.88)
    rho = RIM_TUBE + .84 * rf
    rhos = (.055 * k, rho + .005, rho, rho - .001)
    shape = (.85, 1.15, 1.0, .92)
    fingers = []
    for j, (scale, wrap) in enumerate(((1.0, 1.0), (1.06, 1.0), (.98, .97), (.84, .9))):
        phj = phi + (j - 1.5) * pitch / RIM
        a = [alphas[0], alphas[1], alphas[2], alphas[1] + (alphas[3] - alphas[1]) * wrap]
        C = np.array([rim_section(phj, ai, ri, side) for ai, ri in zip(a, rhos)])
        C[0] = rim_section(phi + (j - 1.5) * pitch * .42 / RIM, a[0], rhos[0], side)
        U = np.array([rim_dir(phj, ai, side) for ai in a])
        T = np.array([rim_dir(phj, ai + pi / 2, side) for ai in a])
        R = np.array(shape) * rf * scale
        fingers.append(rolled_finger(C, U, T, R))
    cages = [("palm", palm), ("finger", Geo.join(fingers))]
    if thumb:
        s = np.array((-.02, -.06, -.084)) * k
        a = (-.6, -1.28, -1.45)
        rt = (.05 * k, .041 * k, .037 * k)
        C = np.array([rim_section(phi + si / RIM, ai, ri, side) for si, ai, ri in zip(s, a, rt)])
        T, N, _ = frames(C)
        R = np.array((.9, 1.08, 1.0)) * rf * 1.06
        cages.append(("thumb", rolled_finger(C, N, T, R)))
    # Core along the rim inside the grip: hidden in the rim tube while driving, it closes
    # the fist when a pose (a cheer, a throw) lifts the hand off the wheel. Use it unsmoothed.
    reach = 2.0 * pitch / RIM
    arc = np.array([grip_point(phi + t * reach, side) for t in np.linspace(-1.0, 1.0, 5)])
    cages.append(("core", tube(arc, RIM_TUBE * .8, K=6, dome=0)))
    return cages, W, M


# ---------------------------------------------------------------------------
# Colour helpers


def shade(base, spots=(), vertical=None):
    """Callable colour: base with soft tinted spots [(center, radius, colour, amount)].

    vertical: optional (y0, y1, colour_at_y0, colour_at_y1) gradient multiplier pair.
    """
    base = rgb(base)
    spots = [(np.asarray(c, float), r, rgb(col), a) for c, r, col, a in spots]

    def color(P):
        P = np.asarray(P, float)
        out = np.tile(base, (len(P), 1))
        if vertical is not None:
            y0, y1, c0, c1 = vertical
            t = smoothstep(y0, y1, P[:, 1])[:, None]
            out = rgb(c0) * (1 - t) + rgb(c1) * t
        for c, r, col, a in spots:
            w = (a * np.exp(-np.sum((P - c) ** 2, 1) / (r * r)))[:, None]
            out = out * (1 - w) + col * w
        return out

    return color


# ---------------------------------------------------------------------------
# Character helpers


def seat_blob(point, normal, radii, up=UP, spin=0.0, sink=.35, n=2, bumps=(), exps=None, tag=0):
    """Ellipsoid resting on a surface point: local z on the normal, x across, y up.

    spin turns the blob about the normal (counter-clockwise seen from outside); sink is
    the fraction of the z radius pushed below the surface.
    """
    z = norm(normal)
    up = np.asarray(up, float)
    if abs(np.dot(norm(up), z)) > .97:
        up = np.array((0.0, 0.0, -1.0)) if z[1] > 0 else np.array((0.0, 0.0, 1.0))
    x = norm(np.cross(up, z))
    y = np.cross(z, x)
    c, s = cos(spin), sin(spin)
    x, y = x * c + y * s, y * c - x * s
    M = np.column_stack((x, y, z))
    center = np.asarray(point, float) + z * radii[2] * (1 - 2 * sink)
    return blob(center, radii, n, turn=M, bumps=bumps, exps=exps, tag=tag)


def skull_blob(skull, az, el, radii, spin=0.0, sink=.35, n=2, bumps=(), exps=None, lift=0.0, tag=0):
    """seat_blob on a SkullMap at (az, el)."""
    p, nrm = skull.point(az, el, lift)
    return seat_blob(p, nrm, radii, spin=spin, sink=sink, n=n, bumps=bumps, exps=exps, tag=tag)


def drop_faces(character, name, hidden):
    """Remove faces of a named part whose vertices are all flagged by hidden(V) -> bool array."""
    for part in character.parts:
        if part.name != name:
            continue
        flags = hidden(part.geo.V)
        keep = [i for i, f in enumerate(part.geo.F) if not all(flags[list(f)])]
        used = sorted({v for i in keep for v in part.geo.F[i]})
        remap = {v: k for k, v in enumerate(used)}
        part.geo = Geo(part.geo.V[used], [tuple(remap[v] for v in part.geo.F[i]) for i in keep],
                       part.geo.tags[keep])
        if part.vertex_colors is not None:
            part.vertex_colors = part.vertex_colors[used]


def above_rim(center, rim, margin):
    """hidden() test for drop_faces: points above rim(az) + margin seen from center."""
    center = np.asarray(center, float)

    def hidden(V):
        d = V - center
        az = np.arctan2(d[:, 0], d[:, 2])
        el = np.arcsin(np.clip(d[:, 1] / np.maximum(np.linalg.norm(d, axis=1), 1e-9), -1, 1))
        return el > np.array([rim(a) for a in az]) + margin

    return hidden


def add_eyes(character, skull, az, el, spec, radius=None):
    """Both eyes under the Eyes pivot; returns the midpoint used for the Eyes node."""
    centers = []
    for side in (1.0, -1.0):
        frame = skull.anchor(side * az, el, radius)
        for name, geo, color, finish, colors in eye_layers(frame, spec, mirror=side < 0):
            character.add_final("Eyes", geo, color, finish, name, colors)
        centers.append(skull.point(side * az, el)[0])
    mid = (centers[0] + centers[1]) / 2
    character.eyes_center = mid
    return mid
