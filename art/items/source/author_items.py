"""Author the Campus Circuit item props as smooth, vertex-coloured GLB meshes.

Every prop is original geometry built here from lathes, swept tubes, inflated
outlines and conforming decals. Each prop exports as a single mesh with one
colour attribute and no material, so the game draws it in one call with the
shared item finish (racing/item_finish.gdshader). Vertex alpha encodes the
finish: 1.0 gloss, 0.9 lit gloss, 0.8 satin, 0.6 matte, 0.4 metal and 0.2 glow.
The designs carry no faces or character features, apart from the Track Hound's
lamp eyes.

Geometry is written in Godot space (x right, y up, +z is the face that looks at
the player) and converted to Blender's z-up space on export.

Run from the project root with Blender 5.x:
  blender --background --factory-startup --python art/items/source/author_items.py -- [--only=a,b]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

OUT_DIR = os.path.join("art", "items")

GLOSS, LIT, SATIN, MATTE, METAL, GLOW = 1.0, 0.9, 0.8, 0.6, 0.4, 0.2


# ---------------------------------------------------------------- colour


def _linear(channel):
    return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def paint(code, finish=GLOSS):
    code = code.lstrip("#")
    r, g, b = (int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    return (_linear(r), _linear(g), _linear(b), finish)


def blend(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3])


def smooth(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------- mesh


class Mesh:
    """Polygons with per-corner colours. Faces wind counter-clockwise seen from outside."""

    def __init__(self):
        self.verts = []
        self.aux = []
        self.faces = []
        self.keys = []
        self.colors = []

    def vert(self, p, aux=0.0):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        self.aux.append(aux)
        return len(self.verts) - 1

    def face(self, idx, key=None):
        clean = []
        for i in idx:
            if i not in clean:
                clean.append(i)
        if len(clean) < 3:
            return
        self.faces.append(tuple(clean))
        self.keys.append(key)
        self.colors.append(None)

    def painted(self, spec):
        if spec is None:
            return self
        for n, (f, key) in enumerate(zip(self.faces, self.keys)):
            if callable(spec):
                self.colors[n] = tuple(spec(Vector(self.verts[i]), key, self.aux[i]) for i in f)
            else:
                self.colors[n] = tuple(spec for _ in f)
        return self

    def extend(self, *others):
        for other in others:
            offset = len(self.verts)
            self.verts.extend(other.verts)
            self.aux.extend(other.aux)
            self.faces.extend(tuple(i + offset for i in f) for f in other.faces)
            self.keys.extend(other.keys)
            self.colors.extend(other.colors)
        return self

    def transformed(self, matrix):
        out = Mesh()
        out.verts = [tuple(matrix @ Vector(v)) for v in self.verts]
        out.aux = list(self.aux)
        out.keys = list(self.keys)
        if matrix.to_3x3().determinant() < 0.0:
            out.faces = [tuple(reversed(f)) for f in self.faces]
            out.colors = [tuple(reversed(c)) if c else c for c in self.colors]
        else:
            out.faces = list(self.faces)
            out.colors = list(self.colors)
        return out

    def bvh(self):
        return BVHTree.FromPolygons([Vector(v) for v in self.verts], [list(f) for f in self.faces])

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)


def T(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation((x, y, z))


def S(x, y=None, z=None):
    y = x if y is None else y
    z = x if z is None else z
    return Matrix.Diagonal((x, y, z, 1.0))


def R(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 4, axis)


def aim(direction, up=(0.0, 1.0, 0.0)):
    """Rotation taking +Y to direction."""
    return Vector(up).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()


# ---------------------------------------------------------------- primitives


def lathe(profile, spec=None, segments=32, phase=0.0):
    """Revolve (r, y) points around +Y. Walk the profile with the outside on the right.

    Azimuth 0 faces +Z. Face keys are (profile segment, azimuth index).
    """
    m = Mesh()
    rings = []
    for r, y in profile:
        if r <= 1e-6:
            rings.append([m.vert((0.0, y, 0.0))] * segments)
            continue
        ring = []
        for j in range(segments):
            a = phase + math.tau * j / segments
            ring.append(m.vert((r * math.sin(a), y, r * math.cos(a))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(segments):
            k = (j + 1) % segments
            m.face((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]), (i, j))
    return m.painted(spec)


def superdome(radius, base, height, steps=14, pr=0.8, py=0.85, skip_first=True):
    """Profile from the equator (r=radius, y=base) to the top pole."""
    points = []
    for i in range(steps + 1):
        if skip_first and i == 0:
            continue
        t = 0.5 * math.pi * i / steps
        c = max(0.0, math.cos(t))
        s = max(0.0, math.sin(t))
        r = 0.0 if i == steps else radius * c ** pr
        points.append((r, base + height * s ** py))
    return points


def ellipsoid(center, radii, spec=None, segments=24, rings=12, rotation=None):
    profile = [(math.sin(math.pi * i / rings), -math.cos(math.pi * i / rings)) for i in range(rings + 1)]
    profile[0] = (0.0, -1.0)
    profile[-1] = (0.0, 1.0)
    m = lathe(profile, None, segments)
    matrix = T(*center) @ (rotation if rotation is not None else Matrix.Identity(4)) @ S(*radii)
    return m.transformed(matrix).painted(spec)


def catmull(ctrl, per=6, closed=False):
    pts = [Vector(p) for p in ctrl]
    n = len(pts)
    out = []
    segs = n if closed else n - 1
    for i in range(segs):
        p1, p2 = pts[i], pts[(i + 1) % n]
        p0 = pts[(i - 1) % n] if (closed or i > 0) else p1 * 2.0 - p2
        p3 = pts[(i + 2) % n] if (closed or i + 2 < n) else p2 * 2.0 - p1
        for k in range(per):
            t = k / per
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                              + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3))
    if not closed:
        out.append(pts[-1])
    return [tuple(p) for p in out]


def tube(points, radii, spec=None, sides=12, closed=False, up=(0.0, 1.0, 0.0), cap0=1.0, cap1=1.0,
         section=(1.0, 1.0), ridges=None, cap_rings=4):
    """Sweep a circle along points. radii is a list or a function of u in [0, 1].

    cap0/cap1: None leaves the end open, 0 is a flat disc, 1 a hemisphere and
    larger values stretch the cap into a point. Face keys are (u, side index);
    vertex aux is u.
    """
    pts = [Vector(p) for p in points]
    n = len(pts)
    lengths = [0.0]
    for i in range(1, n):
        lengths.append(lengths[-1] + (pts[i] - pts[i - 1]).length)
    total = lengths[-1] if lengths[-1] > 0.0 else 1.0
    us = [length / total for length in lengths]
    rad = [radii(u) for u in us] if callable(radii) else list(radii)
    tangents = []
    for i in range(n):
        if closed:
            t = pts[(i + 1) % n] - pts[(i - 1) % n]
        elif i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        tangents.append(t.normalized())
    normal = Vector(up) - tangents[0] * Vector(up).dot(tangents[0])
    if normal.length < 1e-6:
        normal = tangents[0].orthogonal()
    normals = [normal.normalized()]
    for i in range(1, n):
        q = tangents[i - 1].rotation_difference(tangents[i])
        nv = q @ normals[-1]
        nv = (nv - tangents[i] * nv.dot(tangents[i])).normalized()
        normals.append(nv)
    rings = []  # (center, radius, N, B, u)
    if not closed and cap0 is not None:
        for k in range(cap_rings, 0, -1):
            a = 0.5 * math.pi * k / cap_rings
            rings.append((pts[0] - tangents[0] * (cap0 * rad[0] * math.sin(a)), rad[0] * math.cos(a) if k < cap_rings else 0.0,
                          normals[0], tangents[0].cross(normals[0]), 0.0))
            if cap0 == 0.0:
                rings[-1] = (pts[0], 0.0, normals[0], tangents[0].cross(normals[0]), 0.0)
                break
    for i in range(n):
        rings.append((pts[i], rad[i], normals[i], tangents[i].cross(normals[i]), us[i]))
    if not closed and cap1 is not None:
        for k in range(1, cap_rings + 1):
            a = 0.5 * math.pi * k / cap_rings
            if cap1 == 0.0:
                rings.append((pts[-1], 0.0, normals[-1], tangents[-1].cross(normals[-1]), 1.0))
                break
            rings.append((pts[-1] + tangents[-1] * (cap1 * rad[-1] * math.sin(a)), rad[-1] * math.cos(a) if k < cap_rings else 0.0,
                          normals[-1], tangents[-1].cross(normals[-1]), 1.0))
    m = Mesh()
    idx = []
    for center, radius, nv, bv, u in rings:
        if radius <= 1e-7:
            idx.append(([m.vert(center, u)] * sides, u))
            continue
        ring = []
        for k in range(sides):
            th = math.tau * k / sides
            rr = radius
            if ridges:
                rr *= 1.0 + ridges[1] * math.cos(ridges[0] * th)
            off = nv * (math.cos(th) * rr * section[0]) + bv * (math.sin(th) * rr * section[1])
            ring.append(m.vert(center + off, u))
        idx.append((ring, u))
    count = len(idx)
    for i in range(count if closed else count - 1):
        a, ua = idx[i]
        b, ub = idx[(i + 1) % count]
        for k in range(sides):
            k2 = (k + 1) % sides
            m.face((a[k], a[k2], b[k2], b[k]), (0.5 * (ua + ub), k))
    return m.painted(spec)


def torus(center, major, minor, spec=None, rotation=None, segments=32, sides=12):
    """Ring around +Z (facing +Z) unless rotated."""
    pts = [(major * math.cos(math.tau * i / segments), major * math.sin(math.tau * i / segments), 0.0)
           for i in range(segments)]
    m = tube(pts, [minor] * segments, None, sides=sides, closed=True, up=(0.0, 0.0, 1.0))
    matrix = T(*center) @ (rotation if rotation is not None else Matrix.Identity(4))
    return m.transformed(matrix).painted(spec)


# ---------------------------------------------------------------- 2D outlines


def signed_area(poly):
    return 0.5 * sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1]
                     for i in range(len(poly)))


def ccw(poly):
    poly = [tuple(p[:2]) for p in poly]
    return poly if signed_area(poly) > 0.0 else list(reversed(poly))


def resample(poly, spacing):
    out = []
    n = len(poly)
    for i in range(n):
        a = Vector(poly[i])
        b = Vector(poly[(i + 1) % n])
        steps = max(1, int(math.ceil((b - a).length / spacing)))
        for j in range(steps):
            out.append(a.lerp(b, j / steps))
    return out


def inside(p, poly):
    x, y = p[0], p[1]
    hit = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i][0], poly[i][1]
        x2, y2 = poly[(i + 1) % n][0], poly[(i + 1) % n][1]
        if (y1 > y) != (y2 > y):
            if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                hit = not hit
    return hit


def edge_distance(p, poly):
    best = 1e9
    px, py = p[0], p[1]
    n = len(poly)
    for i in range(n):
        ax, ay = poly[i][0], poly[i][1]
        bx, by = poly[(i + 1) % n][0], poly[(i + 1) % n][1]
        dx, dy = bx - ax, by - ay
        ll = dx * dx + dy * dy
        t = 0.0 if ll <= 0.0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / ll))
        ex, ey = ax + dx * t - px, ay + dy * t - py
        best = min(best, ex * ex + ey * ey)
    return math.sqrt(best)


def rounded_polygon(points, radii, steps=4):
    n = len(points)
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(points[i - 1]), Vector(points[i]), Vector(points[(i + 1) % n])
        r = radii[i] if isinstance(radii, (list, tuple)) else radii
        d1, d2 = p0 - p1, p2 - p1
        if r <= 0.0 or d1.length < 1e-9 or d2.length < 1e-9:
            out.append(p1)
            continue
        l1, l2 = d1.length, d2.length
        d1.normalize()
        d2.normalize()
        ang = math.acos(max(-1.0, min(1.0, d1.dot(d2))))
        if ang < 1e-3 or ang > math.pi - 1e-2:
            out.append(p1)
            continue
        t = min(r / math.tan(ang * 0.5), l1 * 0.45, l2 * 0.45)
        r_eff = t * math.tan(ang * 0.5)
        a, b = p1 + d1 * t, p1 + d2 * t
        center = p1 + (d1 + d2).normalized() * (r_eff / math.sin(ang * 0.5))
        a0 = math.atan2(a.y - center.y, a.x - center.x)
        a1 = math.atan2(b.y - center.y, b.x - center.x)
        da = a1 - a0
        while da > math.pi:
            da -= math.tau
        while da < -math.pi:
            da += math.tau
        for k in range(steps + 1):
            aa = a0 + da * k / steps
            out.append(center + Vector((math.cos(aa), math.sin(aa))) * r_eff)
    return [(p.x, p.y) for p in out]


class _Grid:
    def __init__(self, cell):
        self.cell = cell
        self.cells = {}

    def _key(self, p):
        return int(math.floor(p[0] / self.cell)), int(math.floor(p[1] / self.cell))

    def near(self, p, radius):
        kx, ky = self._key(p)
        reach = int(math.ceil(radius / self.cell))
        for i in range(kx - reach, kx + reach + 1):
            for j in range(ky - reach, ky + reach + 1):
                for q in self.cells.get((i, j), ()):
                    if (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 < radius * radius:
                        return True
        return False

    def add(self, p):
        self.cells.setdefault(self._key(p), []).append(p)


def fill2d(outline, spacing, rows=()):
    """Triangulate a closed outline with boundary samples, offset rows and a hex grid.

    Returns (points, triangles, distances, boundary_count). Triangles are CCW.
    """
    poly = ccw(outline)
    boundary = resample(poly, spacing * 0.6)
    pts = [Vector((p.x, p.y)) for p in boundary]
    grid = _Grid(spacing)
    for p in pts:
        grid.add(p)
    count = len(pts)
    normals = []
    for i in range(count):
        a, b = pts[i - 1], pts[(i + 1) % count]
        t = (b - a)
        if t.length < 1e-9:
            normals.append(Vector((0.0, 0.0)))
            continue
        t.normalize()
        normals.append(Vector((-t.y, t.x)))
    for depth in rows:
        for i in range(count):
            q = pts[i] + normals[i] * depth
            if not inside(q, poly):
                continue
            d = edge_distance(q, poly)
            if d < depth * 0.75 or grid.near(q, spacing * 0.42):
                continue
            pts.append(q)
            grid.add(q)
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    row_h = spacing * math.sqrt(3.0) * 0.5
    floor_d = (max(rows) * 1.05) if rows else spacing * 0.45
    y = min(ys) + row_h * 0.5
    line = 0
    while y < max(ys):
        x = min(xs) + (spacing * 0.5 if line % 2 else 0.0)
        while x < max(xs):
            q = Vector((x, y))
            if inside(q, poly) and edge_distance(q, poly) > max(floor_d, spacing * 0.45) and not grid.near(q, spacing * 0.55):
                pts.append(q)
                grid.add(q)
            x += spacing
        y += row_h
        line += 1
    edges = [(i, (i + 1) % count) for i in range(count)]
    out = delaunay_2d_cdt(pts, edges, [], 1, 1e-7)
    vout, fout, orig = out[0], out[2], out[3]
    dist = []
    for i, p in enumerate(vout):
        is_boundary = any(o < count for o in orig[i])
        dist.append(0.0 if is_boundary else edge_distance(p, poly))
    tris = []
    for f in fout:
        f = list(f)
        a, b, c = (vout[i] for i in f[:3])
        if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) < 0.0:
            f.reverse()
        tris.append(f)
    return vout, tris, dist


def inflate(outline, thick, roll, spec=None, spacing=0.035, back=1.0, base=0.0, dome=0.0, warp=None):
    """Pillow solid from a closed 2D outline. Front faces +Z; vertex aux is the
    normalised distance from the edge (0 at the rim, 1 at the deepest point)."""
    rows = [roll * f for f in (0.06, 0.22, 0.45, 0.75)]
    pts, tris, dist = fill2d(outline, spacing, rows)
    used = sorted({i for f in tris for i in f})
    dmax = max(dist[i] for i in used) or 1.0

    def height(d):
        x = min(d / roll, 1.0)
        h = base + (thick - base) * math.sqrt(max(0.0, 1.0 - (1.0 - x) ** 2))
        return h + dome * (d / dmax) ** 1.5

    m = Mesh()
    front, rear = {}, {}
    for i in used:
        p = pts[i]
        h = height(dist[i])
        a = dist[i] / dmax
        position = (p.x, p.y, h)
        front[i] = m.vert(warp(*position) if warp else position, a)
        if back is None:
            continue
        if dist[i] == 0.0 and base == 0.0:
            rear[i] = front[i]
        else:
            position = (p.x, p.y, -h * back)
            rear[i] = m.vert(warp(*position) if warp else position, a)
    for f in tris:
        m.face([front[i] for i in f], "front")
        if back is not None:
            m.face([rear[i] for i in reversed(f)], "back")
    return m.painted(spec)


# ---------------------------------------------------------------- decals


def frame_for(normal, up=(0.0, 1.0, 0.0)):
    n = Vector(normal).normalized()
    u = Vector(up)
    if abs(n.dot(u.normalized())) > 0.97:
        u = Vector((0.0, 0.0, -1.0)) if n.y > 0.0 else Vector((0.0, 0.0, 1.0))
    x = u.cross(n).normalized()
    y = n.cross(x).normalized()
    return n, x, y


def disc2d(width, height, rings=3, segments=20):
    pts = [(0.0, 0.0)]
    aux = [0.0]
    faces = []
    for k in range(1, rings + 1):
        f = k / rings
        for j in range(segments):
            a = math.tau * j / segments
            pts.append((math.cos(a) * width * 0.5 * f, math.sin(a) * height * 0.5 * f))
            aux.append(f)
    for j in range(segments):
        faces.append((0, 1 + j, 1 + (j + 1) % segments))
    for k in range(1, rings):
        o0, o1 = 1 + (k - 1) * segments, 1 + k * segments
        for j in range(segments):
            j2 = (j + 1) % segments
            faces.append((o0 + j, o1 + j, o1 + j2, o0 + j2))
    return pts, faces, aux


def decal(target, center, normal, spec, size=(0.1, 0.1), outline=None, spin=0.0, offset=(0.0, 0.0),
          lift=0.004, rings=3, segments=20, up=(0.0, 1.0, 0.0), spacing=0.02, tree=None):
    """Conform a flat shape to target, projected along -normal through center."""
    n, x, y = frame_for(normal, up)
    if spin:
        q = Matrix.Rotation(spin, 3, n)
        x, y = q @ x, q @ y
    if outline is None:
        pts, faces, aux = disc2d(size[0], size[1], rings, segments)
    else:
        vout, faces, dist = fill2d(outline, spacing)
        dmax = max(dist) or 1.0
        pts = [(p.x, p.y) for p in vout]
        aux = [1.0 - d / dmax for d in dist]
    tree = tree or target.bvh()
    origin = Vector(center) + x * offset[0] + y * offset[1]
    m = Mesh()
    remap = {}
    used = sorted({i for f in faces for i in f})
    for i in used:
        u, v = pts[i]
        start = origin + x * u + y * v + n * 2.0
        loc, nor, _, _ = tree.ray_cast(start, -n, 4.0)
        if loc is None:
            loc, nor, _, _ = tree.find_nearest(start - n * 2.0)
        if nor.dot(n) < 0.0:
            nor = -nor
        remap[i] = m.vert(loc + nor * lift, aux[i])
    for f in faces:
        m.face([remap[i] for i in f], "decal")
    return m.painted(spec)


def surface_point(target, origin, direction, tree=None):
    tree = tree or target.bvh()
    d = Vector(direction).normalized()
    loc, nor, _, _ = tree.ray_cast(Vector(origin) + d * 3.0, -d, 6.0)
    if loc is None:
        loc, nor, _, _ = tree.find_nearest(Vector(origin) + d * 0.5)
    return loc, nor


# ---------------------------------------------------------------- props


def scallop(mesh, lobes, amount, start):
    """Notch the rim of a +Y lathe into rounded petals beyond radius start."""
    for i, (x, y, z) in enumerate(mesh.verts):
        r = math.hypot(x, z)
        if r <= start:
            continue
        petal = (0.5 + 0.5 * math.cos(lobes * math.atan2(x, z))) ** 0.35
        k = 1.0 - amount * smooth(start, start + 0.08, r) * (1.0 - petal)
        mesh.verts[i] = (x * k, y, z * k)
    return mesh


def mushroom(golden=False):
    if golden:
        # Deep, saturated gold, so the sky's reflection in the metal finish cannot wash it out to cream.
        cap, spot = paint("#e8a000", METAL), paint("#ffe7a0", LIT)
        under, stem = paint("#bd8010", METAL), paint("#f2b21c", METAL)
    else:
        cap, spot = paint("#e61d27", GLOSS), paint("#fdfcf7", GLOSS)
        under, stem = paint("#ecd6ab", SATIN), paint("#fcf0d8", SATIN)
    drop = -0.07
    stem_profile = [(0.0, -0.42), (0.14, -0.42), (0.20, -0.412), (0.24, -0.392), (0.265, -0.355), (0.279, -0.305),
                    (0.284, -0.245), (0.280, -0.18), (0.269, -0.115), (0.253, -0.055), (0.233, 0.0), (0.205, 0.06),
                    (0.0, 0.09)]
    stem_mesh = lathe([(r, y + drop) for r, y in stem_profile], stem, 32)
    profile = [(0.17, -0.004), (0.24, -0.02), (0.31, -0.038), (0.37, -0.052), (0.42, -0.062), (0.455, -0.065),
               (0.479, -0.057), (0.495, -0.041), (0.504, -0.018), (0.507, 0.006)]
    under_segments = 5
    profile += superdome(0.507, 0.006, 0.63, steps=16, pr=0.70, py=0.92)
    cap_mesh = lathe([(r, y + drop) for r, y in profile],
                     lambda p, key, a: under if key[0] < under_segments else cap, 40)
    tree = cap_mesh.bvh()
    m = Mesh().extend(stem_mesh, cap_mesh)
    for az, el, size in ((0.0, 30.0, 0.42), (76.0, 20.0, 0.34), (-76.0, 20.0, 0.34), (180.0, 26.0, 0.36),
                         (0.0, 90.0, 0.22)):
        a, e = math.radians(az), math.radians(el)
        direction = Vector((math.cos(e) * math.sin(a), math.sin(e), math.cos(e) * math.cos(a)))
        loc, nor = surface_point(cap_mesh, (0.0, 0.06 + drop, 0.0), direction, tree)
        m.extend(decal(cap_mesh, loc, direction, spot, (size, size), rings=3, segments=26, tree=tree))
    return m


def _plate_outlines(gap, rh, rout, fillet):
    def meet(p, d, q, e):
        den = d.x * e.y - d.y * e.x
        t = ((q.x - p.x) * e.y - (q.y - p.y) * e.x) / den
        return p + d * t

    hexv = [Vector((rh * math.cos(math.radians(30 + 60 * k)), rh * math.sin(math.radians(30 + 60 * k))))
            for k in range(6)]
    inradius = rh * math.cos(math.radians(30))
    s = (inradius - gap * 0.5) / inradius
    plates = [rounded_polygon([(v.x * s, v.y * s) for v in hexv], fillet * 1.3)]
    for k in range(6):
        a0, a1 = math.radians(30 + 60 * k), math.radians(90 + 60 * k)
        d0, d1 = Vector((math.cos(a0), math.sin(a0))), Vector((math.cos(a1), math.sin(a1)))
        p0 = Vector((-d0.y, d0.x)) * (gap * 0.5)
        p1 = -Vector((-d1.y, d1.x)) * (gap * 0.5)
        am = (a0 + a1) * 0.5
        pe = hexv[k] + Vector((math.cos(am), math.sin(am))) * (gap * 0.5)
        de = hexv[(k + 1) % 6] - hexv[k]
        c0, c1 = meet(p0, d0, pe, de), meet(p1, d1, pe, de)
        reach = math.sqrt(rout ** 2 - (gap * 0.5) ** 2)
        o0, o1 = p0 + d0 * reach, p1 + d1 * reach
        g0, g1 = math.atan2(o0.y, o0.x), math.atan2(o1.y, o1.x)
        while g1 < g0:
            g1 += math.tau
        arc = [Vector((rout * math.cos(g1 + (g0 - g1) * i / 8), rout * math.sin(g1 + (g0 - g1) * i / 8)))
               for i in range(9)]
        poly = [c0, c1] + arc
        radii = [fillet, fillet, fillet] + [0.0] * 7 + [fillet]
        plates.append(rounded_polygon([(p.x, p.y) for p in poly], radii))
    return plates


SHELL_PAINTS = {
    "green": ("#0c6428", "#22b04a", "#7be68b"),
    "red": ("#860b12", "#e1252b", "#ff9283"),
    "blue": ("#0b2b8a", "#2a5fe8", "#95b7ff"),
}
SHELL_CENTER = (0.0, -0.14, 0.0)
SHELL_A, SHELL_B, SHELL_RIM = 0.455, 0.47, math.radians(80.0)


def shell_surface(rho, phi, h=0.0, tall=1.0):
    th = rho * SHELL_RIM
    st, ct = math.sin(th), math.cos(th)
    dx, dz = math.cos(phi), -math.sin(phi)
    b = SHELL_B * tall
    d = Vector((SHELL_CENTER[0] + SHELL_A * st * dx, SHELL_CENTER[1] + b * ct, SHELL_CENTER[2] + SHELL_A * st * dz))
    n = Vector((st * dx / SHELL_A, ct / b, st * dz / SHELL_A)).normalized()
    return d + n * h, n


def shell(kind, tall=1.0):
    """A tall dome of seven raised plates over a white rim band and a cream belly."""
    base_hex, plate_hex, light_hex = SHELL_PAINTS[kind]
    groove = paint(base_hex, GLOSS)
    plate_edge = paint(plate_hex, GLOSS)
    plate_mid = blend(paint(plate_hex, GLOSS), paint(light_hex, GLOSS), 0.45)
    cream = paint("#f4e2ab", SATIN)
    rim = paint("#fbfbf4", GLOSS)
    steps = 16
    dome_profile = []
    for i in range(steps + 1):
        th = math.radians(100.0) * (1.0 - i / steps)
        dome_profile.append((SHELL_A * math.sin(th) if i < steps else 0.0,
                             SHELL_CENTER[1] + SHELL_B * tall * math.cos(th)))
    m = lathe(dome_profile, groove, 40)
    under = [(0.0, -0.30), (0.20, -0.297), (0.32, -0.288), (0.39, -0.276), (0.435, -0.262), (0.47, -0.243),
             (0.492, -0.218), (0.503, -0.19), (0.505, -0.162), (0.497, -0.137), (0.48, -0.118), (0.458, -0.106),
             (0.44, -0.10)]
    m.extend(lathe(under, lambda p, key, a: cream if key[0] < 3 else rim, 40))

    def warp(x, y, h):
        return shell_surface(math.hypot(x, y), math.atan2(y, x), h, tall)[0]

    def plate_paint(p, key, a):
        return blend(plate_edge, plate_mid, smooth(0.0, 0.85, a))

    for outline in _plate_outlines(0.075, 0.40, 1.10, 0.06):
        m.extend(inflate(outline, 0.03, 0.11, plate_paint, spacing=0.085, back=None, base=-0.010, warp=warp))
    return m


def shell_spikes(tall=1.0):
    white = paint("#fbfbf4", GLOSS)
    spike = lathe([(0.0, -0.04), (0.078, -0.04), (0.077, 0.0), (0.068, 0.045), (0.052, 0.09), (0.034, 0.128),
                   (0.017, 0.158), (0.006, 0.171), (0.0, 0.175)], white, 14)
    m = Mesh()
    spots = [(0.0, 0.0, 1.2)] + [(0.70, math.radians(60.0 * k), 0.95) for k in range(6)]
    for rho, phi, scale in spots:
        p, n = shell_surface(rho, phi, 0.026, tall)
        m.extend(spike.transformed(T(*p) @ aim(n) @ S(scale)))
    return m


def shell_wing():
    """Right wing, root at the origin, four feathers fanning out along +X in the XY plane."""
    white = paint("#fbfbf8", GLOSS)
    tip = paint("#b7cdfb", GLOSS)

    def feather(length, width):
        pts = []
        for i in range(24):
            a = math.tau * i / 24
            x = 0.5 * length * (1.0 - math.cos(a))
            taper = 0.75 + 0.25 * math.cos(a)
            pts.append((x, 0.5 * width * math.sin(a) * taper))
        return pts

    m = Mesh()
    for length, width, angle, lift in ((0.46, 0.13, 58.0, 0.04), (0.40, 0.12, 36.0, 0.02), (0.33, 0.11, 15.0, 0.0),
                                       (0.25, 0.10, -5.0, -0.015)):
        f = inflate(feather(length, width), 0.02, 0.035,
                    lambda p, key, a, size=length: blend(white, tip, smooth(0.6, 1.0, p.x / size)),
                    spacing=0.03, back=1.0)
        m.extend(f.transformed(T(0.02, lift, 0.0) @ R('Z', angle)))
    m.extend(ellipsoid((0.02, 0.02, 0.0), (0.08, 0.07, 0.05), white, 16, 8))
    return m


def blue_shell():
    m = shell("blue", 1.15)
    m.extend(shell_spikes(1.15))
    return m


def banana():
    """An empty peel: the stalk end standing up and three flaps splayed on the ground."""
    yellow = paint("#ffd52e", GLOSS)
    warm = paint("#efaa1a", GLOSS)
    inner = paint("#fff2c6", SATIN)
    brown = paint("#5a3514", SATIN)
    stalk = paint("#94712f", SATIN)
    sides = 14
    neck = catmull([(0.0, -0.03, 0.0), (0.0, 0.10, 0.0), (0.022, 0.23, 0.0), (0.065, 0.33, 0.0)], 5)
    m = tube(neck, lambda u: 0.112 - 0.056 * u ** 1.2, lambda p, key, u: blend(yellow, warm, smooth(0.55, 1.0, u)),
             sides=sides, cap0=1.0, cap1=0.0, ridges=(5, 0.06), up=(0.0, 0.0, 1.0))
    end = Vector(neck[-1])
    direction = (end - Vector(neck[-2])).normalized()
    stem_pts = [end - direction * 0.01, end + direction * 0.06, end + direction * 0.105]
    m.extend(tube(stem_pts, [0.046, 0.037, 0.034], lambda p, key, u: brown if u > 0.75 else stalk, sides=10,
                  cap0=None, cap1=0.3, up=(0.0, 0.0, 1.0)))

    def rad(u):
        return 0.095 + 0.05 * math.sin(math.pi * min(u * 1.2, 1.0)) - 0.075 * smooth(0.7, 1.0, u)

    def petal_paint(p, key, u):
        if u > 0.94:
            return brown
        outside = math.cos(math.tau * key[1] / sides) > -0.2
        return blend(warm, yellow, smooth(0.0, 0.35, u)) if outside else inner

    up = Vector((0.0, 1.0, 0.0))
    for k in range(3):
        a = math.radians(40.0 + 120.0 * k)
        out = Vector((math.sin(a), 0.0, math.cos(a)))
        ctrl = [out * 0.04 - up * 0.03, out * 0.14 + up * 0.04, out * 0.25 - up * 0.05, out * 0.34 - up * 0.19,
                out * 0.40 - up * 0.265]
        m.extend(tube(catmull(ctrl, 5), rad, petal_paint, sides=sides, cap0=1.0, cap1=1.2, section=(0.3, 1.0),
                      up=(0.0, 1.0, 0.0)))
    return m


def bob_omb():
    body_c = paint("#1d1e28", GLOSS)
    metal = paint("#b6bac6", METAL)
    fuse_c = paint("#e9d6a6", SATIN)
    spark = paint("#ffd84a", GLOW)
    key_c = paint("#f2b22e", METAL)
    m = ellipsoid((0.0, 0.0, 0.0), (0.34, 0.34, 0.34), body_c, 32, 16)
    m.extend(lathe([(0.0, 0.29), (0.095, 0.29), (0.10, 0.315), (0.096, 0.36), (0.088, 0.385), (0.07, 0.395),
                    (0.0, 0.398)], metal, 20))
    fuse = catmull([(0.0, 0.39, 0.0), (0.012, 0.45, -0.01), (0.05, 0.50, -0.02), (0.09, 0.52, -0.02)], 4)
    m.extend(tube(fuse, [0.022] * len(fuse), fuse_c, sides=8, cap0=None, cap1=0.6))
    m.extend(ellipsoid((0.10, 0.525, -0.02), (0.035, 0.035, 0.035), spark, 10, 6))
    m.extend(tube([(0.0, 0.02, -0.31), (0.0, 0.02, -0.43)], [0.026, 0.026], key_c, sides=10, cap0=None, cap1=0.0))
    for side in (-1.0, 1.0):
        m.extend(torus((side * 0.085, 0.02, -0.45), 0.068, 0.026, key_c, R('Y', 90.0), 20, 10))
    return m


def bullet_bill():
    black = paint("#1c1d25", GLOSS)
    band = paint("#868a95", METAL)
    rear = paint("#2b2c34", METAL)
    profile = [(0.0, -0.50), (0.22, -0.50), (0.29, -0.49), (0.325, -0.47), (0.335, -0.44), (0.33, -0.40),
               (0.338, -0.39), (0.345, -0.36), (0.345, -0.31), (0.338, -0.285), (0.326, -0.275),
               (0.322, -0.20), (0.322, -0.05), (0.318, 0.06)]
    profile += [(0.318 * math.cos(t) ** 0.8, 0.06 + 0.42 * math.sin(t) ** 0.95)
                for t in (math.radians(d) for d in (12, 24, 36, 48, 58, 68, 76, 83, 90))]
    profile[-1] = (0.0, profile[-1][1])

    def body_paint(p, key, a):
        i = key[0]
        if i < 5:
            return rear
        if i < 11:
            return band
        return black

    return lathe(profile, body_paint, 36).transformed(R('X', 90.0))


CANISTER_NOZZLE_TILT = 35.0


def _cloud_outline(circles, base, count=56):
    """A cloud emblem outline: the union of circles (x, y, r) seen from the origin, cut flat at y = base."""
    out = []
    for i in range(count):
        a = math.tau * i / count
        d = (math.cos(a), math.sin(a))
        reach = 0.0
        for cx, cy, r in circles:
            along = d[0] * cx + d[1] * cy
            disc = along * along - (cx * cx + cy * cy) + r * r
            if disc >= 0.0:
                reach = max(reach, along + math.sqrt(disc))
        if d[1] < -1e-6:
            reach = min(reach, base / d[1])
        out.append((d[0] * reach, d[1] * reach))
    return out


def chalk_canister():
    """The Chalk Cloud: a stubby cream chalk-dust canister with a banded cap, a nozzle and a puff of chalk.

    The nozzle leans toward +X, so the puff stands clear of the body beside the cap from the chase camera.
    A dark cloud emblem on the front says what is inside. No creature features.
    """
    cream = paint("#d9d3c5", GLOSS)
    cream_light = paint("#ece7da", GLOSS)
    band = paint("#8d8676", GLOSS)
    band_dark = paint("#6f695c", SATIN)
    chalk = paint("#fbf9f3", SATIN)
    chalk_shade = paint("#e3ded2", SATIN)
    # Body: a squat barrel on a rounded foot, with a bottom band and a cap band under a low domed top.
    profile = [(0.0, -0.33), (0.15, -0.33), (0.205, -0.325), (0.225, -0.31), (0.232, -0.29), (0.226, -0.27),
               (0.236, -0.25), (0.244, -0.18), (0.246, -0.08), (0.244, 0.02), (0.236, 0.07), (0.226, 0.09),
               (0.234, 0.105), (0.236, 0.13), (0.226, 0.15), (0.19, 0.168), (0.14, 0.18), (0.0, 0.185)]

    def body_paint(p, key, a):
        if p.y < -0.262 or (0.088 < p.y < 0.152 and math.hypot(p.x, p.z) > 0.2):
            return band
        return blend(cream, cream_light, smooth(-0.2, 0.05, p.y) * 0.6)

    body = lathe(profile, body_paint, 36)
    tree = body.bvh()
    m = Mesh().extend(body)
    cloud = _cloud_outline([(-0.068, -0.004, 0.044), (0.0, 0.022, 0.06), (0.07, -0.002, 0.042)], -0.04)
    m.extend(decal(body, (0.0, -0.10, 0.0), (0.0, 0.0, 1.0), band_dark, outline=cloud, spacing=0.02, tree=tree))
    # The nozzle: a collar on the cap, then a spout leaning toward +X with a flared mouth.
    lean = R('Z', -CANISTER_NOZZLE_TILT)
    m.extend(tube([(0.0, 0.165, 0.0), (0.0, 0.215, 0.0)], [0.07, 0.07], band, sides=20, cap0=None, cap1=0.0))
    spout = [Vector((0.0, 0.2, 0.0)) + lean @ Vector((0.0, y, 0.0)) for y in (0.0, 0.05, 0.11, 0.15)]
    m.extend(tube([tuple(p) for p in spout], [0.036, 0.034, 0.033, 0.046], band_dark, sides=14, cap0=None,
                  cap1=0.0))
    mouth = spout[-1]
    up = (lean @ Vector((0.0, 1.0, 0.0))).normalized()
    # The puff: overlapping chalk balls billowing out of the mouth, the biggest a little beyond it.
    for along, side, depth, radius in ((0.07, 0.0, 0.0, 0.085), (0.12, 0.07, 0.02, 0.07), (0.14, -0.05, 0.0, 0.075),
                                       (0.19, 0.02, -0.01, 0.08), (0.2, 0.09, 0.03, 0.055),
                                       (0.09, -0.03, 0.06, 0.05)):
        center = mouth + up * along + Vector((side, 0.0, depth))

        def puff_paint(p, key, a, c=center, r=radius):
            return blend(chalk_shade, chalk, smooth(-0.5, 0.6, (p.y - c.y) / r))

        m.extend(ellipsoid(tuple(center), (radius, radius * 0.92, radius), puff_paint, 16, 8))
    return m.transformed(T(-0.03, -0.08, 0.0))


def lightning():
    edge = paint("#ffcf1f", GLOW)
    core = paint("#fffbe0", GLOW)
    outline = [(-0.04, 0.52), (0.31, 0.52), (0.10, 0.10), (0.30, 0.10), (-0.21, -0.52), (-0.03, -0.03),
               (-0.24, -0.03)]
    outline = rounded_polygon(outline, [0.03, 0.03, 0.015, 0.03, 0.02, 0.015, 0.03])
    return inflate(outline, 0.07, 0.065, lambda p, key, a: blend(edge, core, smooth(0.0, 0.6, a)),
                   spacing=0.045, back=1.0, dome=0.01)


def star():
    edge = paint("#ffbd16", LIT)
    core = paint("#ffe34d", LIT)
    pts = []
    for k in range(10):
        a = math.radians(90.0 + 36.0 * k)
        r = 0.50 if k % 2 == 0 else 0.225
        pts.append((r * math.cos(a), r * math.sin(a)))
    outline = rounded_polygon(pts, [0.075 if k % 2 == 0 else 0.05 for k in range(10)], steps=5)
    return inflate(outline, 0.20, 0.24, lambda p, key, a: blend(edge, core, smooth(0.0, 0.6, a)), spacing=0.035,
                   back=1.0, dome=0.03)


def flower_head(outer, ring, center, back):
    profile = [(0.0, -0.10), (0.18, -0.108), (0.28, -0.092), (0.345, -0.055), (0.37, -0.01), (0.362, 0.03),
               (0.33, 0.062), (0.27, 0.088), (0.20, 0.102), (0.12, 0.110), (0.0, 0.113)]

    def head_paint(p, key, a):
        r = math.hypot(p.x, p.z)
        if p.y < -0.02:
            return back
        if r < 0.155:
            return center
        if r < 0.255:
            return ring
        return outer

    return scallop(lathe(profile, head_paint, 64), 8, 0.13, 0.25)


def leaf(length, width, green, vein=None):
    pts = []
    for i in range(20):
        a = math.tau * i / 20
        x = 0.5 * length * (1.0 - math.cos(a))
        pts.append((x, 0.5 * width * math.sin(a) * (1.0 - 0.35 * (x / length))))
    return inflate(pts, 0.02, 0.03, green, spacing=0.03, back=0.6)


def _flower(outer, ring, center, back):
    green = paint("#2fae47", GLOSS)
    m = flower_head(outer, ring, center, back).transformed(T(0.0, 0.15, 0.0) @ R('X', 90.0))
    stem_pts = catmull([(0.0, 0.05, -0.04), (0.0, -0.15, -0.02), (0.0, -0.44, 0.0)], 4)
    m.extend(tube(stem_pts, [0.045] * len(stem_pts), green, sides=10, cap0=None, cap1=0.5))
    for side in (-1.0, 1.0):
        lf = leaf(0.26, 0.13, green)
        if side < 0:
            lf = lf.transformed(S(-1.0, 1.0, 1.0))
        m.extend(lf.transformed(T(side * 0.02, -0.25, 0.0) @ R('Z', side * 28.0) @ R('Y', side * -20.0)))
    return m


def fire_flower():
    return _flower(paint("#ff4512", GLOSS), paint("#ffc419", GLOSS), paint("#fff4dc", GLOSS),
                   paint("#e8361a", GLOSS))


def boomerang_flower():
    return _flower(paint("#2a6cf0", GLOSS), paint("#fbfbf8", GLOSS), paint("#a9d7ff", GLOSS),
                   paint("#2457cc", GLOSS))


def boomerang():
    blue = paint("#2b72f2", GLOSS)
    white = paint("#fbfbf8", GLOSS)
    ctrl = [(-0.44, 0.0, -0.22), (-0.22, 0.0, -0.02), (0.0, 0.0, 0.15), (0.22, 0.0, -0.02), (0.44, 0.0, -0.22)]
    pts = catmull(ctrl, 6)

    def rad(u):
        return 0.10 - 0.018 * abs(u - 0.5) * 2.0

    return tube(pts, rad, lambda p, key, u: white if (u < 0.12 or u > 0.88) else blue, sides=16, cap0=1.0,
                cap1=1.0, section=(0.42, 1.0), up=(0.0, 1.0, 0.0))


# The Track Hound's jaw hinge in the head's space. racing/item_model.gd JAW_HINGE must match.
HOUND_HINGE = (0.0, -0.06, 0.16)


def _hound_paints():
    # A darker, bronzed brass than the gold props, so the head stands off a yellow kart.
    return {
        "brass": paint("#b8791a", METAL), "deep": paint("#805210", METAL), "light": paint("#deac4a", METAL),
        "black": paint("#1c1d24", GLOSS), "bellows": paint("#26272e", SATIN), "mouth": paint("#2a1418", SATIN),
        "tooth": paint("#f3efe2", SATIN), "tongue": paint("#e5485a", GLOSS), "lamp": paint("#59f3ff", GLOW),
    }


def _hound_tooth_spots(offset):
    """(x, z) spots 0.065 m apart along the U of the mouth, in the head's space, with one at the front centre.
    offset shifts the row by a fraction of a spacing, so the lower teeth fall between the upper ones."""
    zb, zf, w, spacing = 0.22, 0.47, 0.064, 0.065
    straight = zf - w - zb
    total = 2.0 * straight + math.pi * w
    spots = []
    for n in range(-6, 7):
        t = total * 0.5 + (n + offset) * spacing
        if t < 0.012 or t > total - 0.012:
            continue
        if t < straight:
            spots.append((-w, zb + t))
        elif t > total - straight:
            spots.append((w, zb + total - t))
        else:
            phi = (t - straight) / w
            spots.append((-w * math.cos(phi), zf - w + w * math.sin(phi)))
    return spots


def _hound_tooth(root, tip, spec):
    """A squared-off gear tooth."""
    return tube([root, tip], [0.021, 0.012], spec, sides=8, up=(0.0, 0.0, 1.0), cap0=0.0, cap1=0.0,
                ridges=(4, -0.12))


def hound():
    """The Track Hound: an original clockwork hound's head on a tall bellows neck, with lamp eyes and alert ears.

    Its pivot is the base of the neck, the lowest point of the mesh, where the head sits on the bumper. The neck
    stands the head about as high as the driver's, so it shows over the kart from the chase camera. The lower
    jaw is the separate hound_jaw prop, which the game swings open about HOUND_HINGE.
    """
    c = _hound_paints()
    flange = [(0.0, -0.71), (0.15, -0.71), (0.168, -0.704), (0.176, -0.69), (0.174, -0.675), (0.16, -0.665),
              (0.118, -0.66)]
    # Six deep folds, tapering a little towards the head, still read as folds from the chase camera.
    folds = [(0.12 - 0.007 * k / 24.0 - 0.015 * math.cos(math.tau * 6.0 * k / 24.0), -0.655 + 0.525 * k / 24.0)
             for k in range(25)]
    neck = flange + folds + [(0.10, -0.12), (0.10, 0.04), (0.0, 0.06)]
    m = lathe(neck, lambda p, key, a: c["brass"] if key[0] < len(flange) - 1 else c["bellows"], 20)
    # A glowing collar rings the top of the neck, so the hound reads from behind as well as from the front.
    m.extend(torus((0.0, -0.115, 0.0), 0.112, 0.022, c["lamp"], R('X', 90.0), 24, 8))
    segments = 28

    def crest(p, key, a):
        # A black crest runs over the top of the head from front to back.
        return c["black"] if key[1] in (segments // 2 - 1, segments // 2) and 2 <= key[0] <= 12 else c["brass"]

    cranium = ellipsoid((0.0, 0.12, 0.08), (0.21, 0.20, 0.19), crest, segments, 14, R('X', 90.0))
    m.extend(cranium)
    tree = cranium.bvh()

    def snout_paint(p, key, a):
        # A dark muzzle tip outlines the snout against a bright kart.
        if p.y < -0.032 and abs(p.z) < 0.055:
            return c["mouth"]
        return c["black"] if p.x > 0.47 else c["brass"]

    snout_shape = rounded_polygon([(0.12, 0.13), (0.30, 0.112), (0.47, 0.09), (0.535, 0.04), (0.515, -0.04),
                                   (0.30, -0.048), (0.12, -0.048)], [0.0, 0.08, 0.05, 0.04, 0.025, 0.04, 0.0])
    snout = inflate(snout_shape, 0.105, 0.06, snout_paint, spacing=0.03,
                    warp=lambda x, y, h: (x, y, h * (1.0 - 0.2 * smooth(0.25, 0.53, x))))
    m.extend(snout.transformed(R('Y', -90.0)))
    m.extend(ellipsoid((0.0, 0.075, 0.512), (0.055, 0.04, 0.036), c["black"], 16, 8))
    for side in (-1.0, 1.0):
        loc, nor = surface_point(cranium, (0.0, 0.12, 0.08), (side * 0.6, 0.36, 0.75), tree)
        look = (Vector(nor).normalized() + Vector((0.0, 0.0, 1.0))).normalized()
        m.extend(torus(tuple(loc + look * 0.004), 0.05, 0.017, c["black"], aim(look) @ R('X', -90.0), 18, 6))
        m.extend(ellipsoid(tuple(loc + look * 0.01), (0.042, 0.022, 0.042), c["lamp"], 14, 6, aim(look)))
    ear_shape = rounded_polygon([(-0.085, 0.0), (0.085, 0.0), (0.0, 0.26)], [0.025, 0.025, 0.02])
    plate_shape = rounded_polygon([(-0.05, 0.03), (0.05, 0.03), (0.0, 0.20)], [0.015, 0.015, 0.012])
    for side in (-1.0, 1.0):
        # Dark rims outline the ears from either side, around bronze faces and a deep inner plate.
        ear = inflate(ear_shape, 0.026, 0.03, lambda p, key, a: c["black"] if a < 0.3 else c["brass"], spacing=0.024)
        ear.extend(inflate(plate_shape, 0.012, 0.012, c["deep"], spacing=0.02).transformed(T(0.0, 0.0, 0.02)))
        m.extend(ear.transformed(T(side * 0.115, 0.245, 0.03) @ R('Y', side * 15.0) @ R('Z', -side * 14.0)
                                 @ R('X', -10.0)))
    hx, hy, hz = HOUND_HINGE
    for side in (-1.0, 1.0):
        # Hubs at the hinge hold the jaw, with a bright bolt in each.
        m.extend(tube([(side * 0.07, hy, hz), (side * 0.11, hy, hz)], [0.056, 0.056], c["deep"], sides=16,
                      cap0=None, cap1=0.3, cap_rings=3))
        m.extend(ellipsoid((side * 0.127, hy, hz), (0.024, 0.012, 0.024), c["light"], 10, 5, R('Z', 90.0)))
    for x, z in _hound_tooth_spots(0.0):
        bottom = -0.048 + 0.008 * smooth(0.30, 0.515, z)
        m.extend(_hound_tooth((x, bottom + 0.03, z), (x, bottom - 0.04, z), c["tooth"]))
    return m


def hound_jaw():
    """The Track Hound's lower jaw, with its origin on the hinge, interlocking teeth and a tongue."""
    c = _hound_paints()

    def top(s):
        # The jaw's upper edge, which meets the snout when it shuts.
        if s < 0.20:
            return 0.012 - 0.024 * (s + 0.02) / 0.22
        return -0.012 - 0.006 * (s - 0.20) / 0.145

    def jaw_paint(p, key, a):
        return c["mouth"] if p.y > top(p.x) - 0.014 and abs(p.z) < 0.05 else c["brass"]

    shape = rounded_polygon([(-0.02, 0.012), (0.20, -0.012), (0.345, -0.018), (0.365, -0.06), (0.33, -0.105),
                             (0.16, -0.095), (0.03, -0.055)], [0.02, 0.05, 0.025, 0.03, 0.03, 0.06, 0.03])
    jaw = inflate(shape, 0.092, 0.045, jaw_paint, spacing=0.028,
                  warp=lambda x, y, h: (x, y, h * (1.0 - 0.16 * smooth(0.1, 0.36, x))))
    m = jaw.transformed(R('Y', -90.0))
    m.extend(ellipsoid((0.0, -0.012, 0.19), (0.045, 0.02, 0.10), c["tongue"], 16, 8))
    # The knuckle turns inside the head's hubs, so no gap opens behind the jaw as it drops.
    m.extend(tube([(-0.075, 0.0, 0.0), (0.075, 0.0, 0.0)], [0.042, 0.042], c["deep"], sides=16, cap0=0.4, cap1=0.4))
    for x, z in _hound_tooth_spots(0.5):
        s = z - HOUND_HINGE[2]
        edge = top(s)
        m.extend(_hound_tooth((x, edge - 0.04, s), (x, edge + 0.034, s), c["tooth"]))
    return m


def super_horn():
    gold = paint("#f5b625", METAL)
    gold_light = paint("#ffe07a", METAL)
    gold_in = paint("#c9851a", METAL)
    red = paint("#d8232c", GLOSS)
    dark = paint("#2a2b33", SATIN)
    bell = [(0.0, -0.06), (0.085, -0.06), (0.085, 0.05), (0.115, 0.13), (0.175, 0.21), (0.26, 0.29), (0.35, 0.345),
            (0.385, 0.36), (0.395, 0.375), (0.383, 0.39), (0.345, 0.388), (0.26, 0.35), (0.17, 0.28),
            (0.11, 0.19), (0.075, 0.11), (0.0, 0.09)]

    def bell_paint(p, key, a):
        i = key[0]
        if i in (6, 7, 8):
            return gold_light
        if i >= 9:
            return gold_in
        return gold

    m = lathe(bell, bell_paint, 36).transformed(T(0.0, 0.0, 0.02) @ R('X', 90.0))
    body = [(0.0, -0.40), (0.10, -0.40), (0.14, -0.39), (0.163, -0.37), (0.17, -0.33), (0.17, -0.12),
            (0.165, -0.09), (0.15, -0.07), (0.0, -0.06)]
    m.extend(lathe(body, lambda p, key, a: red, 28).transformed(R('X', 90.0)))
    m.extend(torus((0.0, 0.0, -0.06), 0.15, 0.025, gold_light, None, 28, 8))
    m.extend(torus((0.0, 0.0, -0.36), 0.165, 0.022, gold_light, None, 28, 8))
    m.extend(tube([(0.0, -0.14, -0.22), (0.0, -0.36, -0.26)], [0.045, 0.05], dark, sides=10, cap0=None, cap1=0.6))
    return m


def crazy_eight():
    gold = paint("#ffc42a", METAL)
    m = torus((0.0, 0.12, 0.0), 0.10, 0.046, gold, None, 28, 12)
    m.extend(torus((0.0, -0.11, 0.0), 0.12, 0.05, gold, None, 28, 12))
    return m


def coin():
    gold = paint("#ffc22c", METAL)
    rim = paint("#ffd75a", METAL)
    slot = paint("#d48a12", METAL)
    profile = [(0.0, -0.040), (0.27, -0.040), (0.29, -0.050), (0.315, -0.058), (0.34, -0.055), (0.36, -0.040),
               (0.368, -0.015), (0.368, 0.015), (0.36, 0.040), (0.34, 0.055), (0.315, 0.058), (0.29, 0.050),
               (0.27, 0.040), (0.0, 0.040)]
    body = lathe(profile, lambda p, key, a: gold if key[0] in (0, 12) else rim, 40).transformed(R('X', 90.0))
    tree = body.bvh()
    m = Mesh().extend(body)
    slot_shape = rounded_polygon([(-0.045, -0.14), (0.045, -0.14), (0.045, 0.14), (-0.045, 0.14)], 0.04)
    for sign in (1.0, -1.0):
        n = Vector((0.0, 0.0, sign))
        m.extend(decal(body, (0.0, 0.0, 0.0), n, slot, outline=slot_shape, spacing=0.03, tree=tree))
    return m


# The Decoy Pennant's cloth leaves its staff at PENNANT_ROOT and runs PENNANT_LENGTH toward the tail, level and
# swept PENNANT_SWEEP degrees back from +X. racing/item_ghost.gdshader waves it about the same root, axis and
# length (cloth_root, cloth_axis, cloth_length), so change them together.
PENNANT_ROOT = (-0.30, 0.0, 0.17)
PENNANT_LENGTH = 0.70
PENNANT_SWEEP = 30.0


def pennant():
    """The Decoy Pennant: a see-through lavender pennant with a pointed tail on a short gold staff.

    The cloth runs out from the staff sideways and a little back, so it shows its face from the chase camera
    both in the hand and in flight. It draws with racing/item_ghost.gdshader, where vertex alpha 1 marks the solid
    staff and any lower alpha marks the cloth, which waves and lets the backdrop through. The staff comes
    first in the mesh so the see-through cloth draws over it.
    """
    gold = paint("#f2cc5a", GLOSS)
    gold_deep = paint("#c9941e", GLOSS)
    sleeve = paint("#f1e9ff", 0.5)
    lavender = paint("#c3a9ff", 0.5)
    deep = paint("#9b7cf2", 0.5)
    m = tube([(0.0, -0.40, 0.0), (0.0, 0.41, 0.0)], [0.025, 0.025], gold, sides=10, cap0=1.8, cap1=None)
    m.extend(ellipsoid((0.0, 0.445, 0.0), (0.046, 0.046, 0.046), gold, 14, 7))
    for y in (0.40, -0.105):
        m.extend(torus((0.0, y, 0.0), 0.03, 0.012, gold_deep, R('X', 90.0), 12, 6))
    shape = rounded_polygon([(0.0, 0.40), (0.36, 0.28), (PENNANT_LENGTH, 0.10), (0.32, -0.0125), (0.0, -0.10)],
                            [0.01, 0.0, 0.012, 0.0, 0.01])

    def cloth_paint(p, key, a):
        # A pale sleeve along the staff, then lavender deepening toward the tail.
        return blend(blend(sleeve, lavender, smooth(0.07, 0.13, p.x)), deep, smooth(0.42, PENNANT_LENGTH, p.x))

    cloth = inflate(shape, 0.011, 0.02, cloth_paint, spacing=0.034)
    # The tail is too sharp for an inner row, so near its point the front and the back share whole triangles.
    # Blender rejects a face that repeats another's corners, so each repeat gets corners of its own.
    seen = set()
    for n, face in enumerate(cloth.faces):
        if frozenset(face) in seen:
            cloth.faces[n] = tuple(cloth.vert(cloth.verts[i], cloth.aux[i]) for i in face)
        else:
            seen.add(frozenset(face))
    m.extend(cloth.transformed(R('Y', PENNANT_SWEEP)))
    return m.transformed(T(*PENNANT_ROOT))


def feather():
    vane_c = paint("#ffd43c", GLOSS)
    base_c = paint("#ff6e1a", GLOSS)
    quill_c = paint("#fdf3dc", SATIN)
    pts = []
    for i in range(28):
        a = math.tau * i / 28
        y = 0.42 * math.cos(a)
        w = 0.15 * math.sin(a) * (0.55 + 0.45 * math.cos(a * 0.5) ** 2)
        pts.append((w, y))

    def bend(x, y, h):
        return (x + 0.10 * (y / 0.42) ** 2, y, h - 0.06 * (y / 0.42) ** 2)

    vane = inflate(pts, 0.03, 0.05, lambda p, key, a: blend(base_c, vane_c, smooth(-0.30, 0.0, p.y)),
                   spacing=0.03, back=0.6, warp=bend)
    m = Mesh().extend(vane)
    quill = [bend(0.0, y, 0.025) for y in (-0.50, -0.40, -0.25, -0.05, 0.15, 0.32)]
    m.extend(tube(quill, lambda u: 0.022 * (1.0 - u) + 0.006, quill_c, sides=8, cap0=0.5, cap1=0.5))
    return m.transformed(R('Z', -30.0))


def grip():
    rubber = paint("#24252c", MATTE)
    hub = paint("#5b8ea0", METAL)
    cap = paint("#fff0c5", SATIN)
    profile = [(0.0, -0.10), (0.22, -0.13), (0.30, -0.14), (0.37, -0.13), (0.40, -0.09), (0.405, 0.0),
               (0.40, 0.09), (0.37, 0.13), (0.30, 0.14), (0.22, 0.13), (0.0, 0.10)]

    def tire_paint(p, key, a):
        r = math.hypot(p.x, p.z)
        return hub if r < 0.215 else rubber

    m = lathe(profile, tire_paint, 32).transformed(R('X', 90.0))
    m.extend(ellipsoid((0.0, 0.0, 0.11), (0.08, 0.08, 0.04), cap, 14, 7))
    return m


def slipstream():
    glow = paint("#79c8f0", GLOW)
    m = Mesh()
    for offset in (-0.22, 0.0, 0.22):
        pts = catmull([(-0.42, offset - 0.08, 0.0), (-0.1, offset - 0.03, 0.04), (0.2, offset + 0.05, 0.02),
                       (0.40, offset + 0.10, 0.0)], 4)
        m.extend(tube(pts, lambda u: 0.012 + 0.04 * math.sin(math.pi * u) ** 0.6, glow, sides=8, cap0=1.0, cap1=1.0))
    return m


def fireball():
    core = paint("#fff1a0", GLOW)
    mid = paint("#ffae2a", GLOW)
    outer = paint("#ff4d14", GLOW)
    profile = [(0.0, -0.46), (0.05, -0.40), (0.11, -0.30), (0.17, -0.18), (0.22, -0.06), (0.25, 0.05),
               (0.255, 0.12), (0.24, 0.19), (0.20, 0.25), (0.14, 0.29), (0.07, 0.31), (0.0, 0.315)]

    def fire_paint(p, key, a):
        return blend(outer, blend(mid, core, smooth(0.10, 0.30, p.y)), smooth(-0.40, 0.05, p.y))

    m = lathe(profile, fire_paint, 24)
    for k in range(3):
        a = math.radians(120.0 * k)
        out = Vector((math.sin(a), 0.0, math.cos(a)))
        pts = [Vector((0.0, -0.05, 0.0)) + out * 0.17, Vector((0.0, -0.22, 0.0)) + out * 0.17,
               Vector((0.0, -0.38, 0.0)) + out * 0.10]
        m.extend(tube(pts, lambda u: 0.07 * (1.0 - u) + 0.01, lambda p, key, u: blend(mid, outer, u), sides=8,
                      cap0=None, cap1=1.4))
    return m.transformed(R('X', 90.0))


# ---------------------------------------------------------------- campus alternates
# Original alternates for the props that still follow a kart-racer silhouette. Each builds as a new slug beside
# the old GLB, at the same scale, pivot and +Z front, and keeps the old prop's colour code. racing/item_model.gd
# does not mount them yet.


def _split_twins(mesh):
    """Give each face that repeats another face's corners corners of its own, so Blender keeps both.

    inflate() shares rim corners between the front and the back, so at a sharp point a front triangle and a
    back triangle can use the same three corners."""
    seen = set()
    for n, face in enumerate(mesh.faces):
        if frozenset(face) in seen:
            mesh.faces[n] = tuple(mesh.vert(mesh.verts[i], mesh.aux[i]) for i in face)
        else:
            seen.add(frozenset(face))
    return mesh


def _chevron(width, height, thick):
    """A ">" pointing along +x, centred on the origin."""
    w, h, t = width * 0.5, height * 0.5, thick
    return rounded_polygon([(-w, h), (-w + t, h), (w, 0.0), (-w + t, -h), (-w, -h), (w - t, 0.0)],
                           [0.006, 0.006, 0.01, 0.006, 0.006, 0.004])


def _arc_arrow(r_in, r_out, start, sweep, head=0.5, steps=20):
    """A curved arrow running sweep radians anticlockwise from start between radii r_in and r_out."""
    w = r_out - r_in
    end = start + sweep
    pts = [(r_out * math.cos(start + sweep * i / steps), r_out * math.sin(start + sweep * i / steps))
           for i in range(steps + 1)]
    pts.append(((r_out + w * 0.6) * math.cos(end), (r_out + w * 0.6) * math.sin(end)))
    tip = end + head
    pts.append((0.5 * (r_in + r_out) * math.cos(tip), 0.5 * (r_in + r_out) * math.sin(tip)))
    pts.append(((r_in - w * 0.6) * math.cos(end), (r_in - w * 0.6) * math.sin(end)))
    pts += [(r_in * math.cos(start + sweep * i / steps), r_in * math.sin(start + sweep * i / steps))
            for i in range(steps, -1, -1)]
    return pts


def puck():
    """Bank Shot: a chunky green rubber puck with a gold bumper band, flat enough to read as a slider.

    It rests where the green shell did (bottom at y = -0.30). Three cream chevrons chase each other round the
    top, so its spin shows from the chase camera, and a gold boss caps the centre.
    """
    green = paint("#1fa846", GLOSS)
    deep = paint("#0c6428", GLOSS)
    light = paint("#5fd472", GLOSS)
    gold = paint("#f5b625", METAL)
    gold_light = paint("#ffe07a", METAL)
    cream = paint("#fbf4dc", GLOSS)
    profile = [(0.0, -0.30), (0.25, -0.30), (0.34, -0.297), (0.39, -0.29), (0.42, -0.278), (0.437, -0.262),
               (0.444, -0.24), (0.446, -0.20), (0.446, -0.10), (0.444, -0.06), (0.437, -0.038), (0.42, -0.022),
               (0.39, -0.010), (0.36, -0.005), (0.335, -0.004), (0.325, -0.013), (0.312, -0.015), (0.30, -0.008),
               (0.285, 0.0), (0.24, 0.006), (0.17, 0.010), (0.12, 0.012), (0.115, 0.02), (0.108, 0.036),
               (0.094, 0.055), (0.07, 0.068), (0.04, 0.074), (0.0, 0.076)]

    def body_paint(p, key, a):
        i = key[0]
        if i < 6:
            return deep
        if i < 14:
            return green
        if i < 18:
            return deep
        if i < 21:
            return blend(green, light, smooth(0.28, 0.13, math.hypot(p.x, p.z)))
        return gold

    body = lathe(profile, body_paint, 40)
    tree = body.bvh()
    m = Mesh().extend(body)
    m.extend(torus((0.0, -0.15, 0.0), 0.446, 0.056,
                   lambda p, key, a: gold_light if abs(p.y + 0.15) > 0.045 else gold, R('X', 90.0), 40, 12))
    for k in range(3):
        a = math.radians(120.0 * k + 15.0)
        m.extend(decal(body, (0.205 * math.sin(a), 0.0, 0.205 * math.cos(a)), (0.0, 1.0, 0.0), cream,
                       outline=_chevron(0.085, 0.12, 0.04), spin=a, spacing=0.016, tree=tree))
    return m


GLIDER_DIHEDRAL = 12.0


def glider():
    """Route Finder: a red folded paper glider, nose toward +Z, with white wingtip stripes and folded-up tips.

    A keel hangs under the spine like a folded paper dart's, and an amber tail lamp marks it as it flies away.
    """
    red = paint("#e1252b", GLOSS)
    under = paint("#a5141c", GLOSS)
    white = paint("#fbfbf4", GLOSS)
    lamp = paint("#ffc93a", GLOW)
    # One wing in its own plane: x out along the span and y back along the chord, so the nose is at y = -0.50.
    wing_shape = rounded_polygon([(0.0, -0.50), (0.48, 0.27), (0.48, 0.40), (0.0, 0.45)], [0.03, 0.04, 0.03, 0.01])

    def wing_paint(p, key, a):
        if 0.32 < p.x < 0.38:
            return white
        return red if key == "front" else under

    wing = _split_twins(inflate(wing_shape, 0.018, 0.03, wing_paint, spacing=0.03))
    wing = wing.transformed(R('Z', GLIDER_DIHEDRAL) @ R('X', -90.0))
    tip = R('Z', GLIDER_DIHEDRAL) @ Vector((0.48, 0.0, 0.0))
    fin_shape = rounded_polygon([(-0.26, 0.0), (-0.41, 0.0), (-0.42, 0.12), (-0.33, 0.11)], [0.01, 0.01, 0.025, 0.03])
    fin = _split_twins(inflate(fin_shape, 0.014, 0.02, white, spacing=0.025))
    fin = fin.transformed(T(tip.x - 0.004, tip.y - 0.01, 0.0) @ R('Z', -10.0) @ R('Y', -90.0))
    m = Mesh()
    for side in (1.0, -1.0):
        mirror = S(side, 1.0, 1.0)
        m.extend(wing.transformed(mirror), fin.transformed(mirror))
    keel_shape = rounded_polygon([(0.47, 0.0), (-0.45, 0.0), (-0.43, -0.21), (-0.32, -0.23)], [0.02, 0.01, 0.03, 0.04])
    keel = _split_twins(inflate(keel_shape, 0.02, 0.03, lambda p, key, a: under if p.y < -0.17 else red,
                                spacing=0.03))
    m.extend(keel.transformed(T(0.0, 0.006, 0.0) @ R('Y', -90.0)))
    m.extend(ellipsoid((0.0, -0.035, -0.452), (0.034, 0.03, 0.026), lamp, 12, 6))
    return m


def lantern():
    """Lead Signal: a blue signal lantern, a glowing core behind bars and lenses, under a domed cap and a carry ring.

    The Lead Signal's wings (shell_blue_wing) mount on its side bosses at x = +-0.40, as they did on the blue shell.
    """
    blue = paint("#2a5fe8", GLOSS)
    deep = paint("#0b2b8a", GLOSS)
    light = paint("#95b7ff", GLOSS)
    gold = paint("#f5b625", METAL)
    gold_light = paint("#ffe07a", METAL)
    core = paint("#e8fbff", GLOW)
    core_edge = paint("#5cc8ff", GLOW)
    base = [(0.0, -0.32), (0.26, -0.32), (0.31, -0.316), (0.34, -0.302), (0.355, -0.282), (0.36, -0.255),
            (0.36, -0.205), (0.352, -0.185), (0.335, -0.172), (0.30, -0.166), (0.0, -0.166)]
    m = lathe(base, lambda p, key, a: deep if key[0] < 3 else blue, 32)
    glass = [(0.0, -0.17), (0.27, -0.17), (0.285, -0.12), (0.292, -0.01), (0.285, 0.10), (0.27, 0.152), (0.0, 0.152)]
    m.extend(lathe(glass, lambda p, key, a: blend(core, core_edge, smooth(0.06, 0.16, abs(p.y + 0.01))), 32))
    for k in range(6):
        a = math.radians(30.0 + 60.0 * k)
        x, z = 0.296 * math.sin(a), 0.296 * math.cos(a)
        m.extend(tube([(x, -0.17, z), (x, 0.155, z)], [0.028, 0.028], blue, sides=8, cap0=None, cap1=None))
    for y in (-0.166, 0.152):
        m.extend(torus((0.0, y, 0.0), 0.305, 0.026, gold, R('X', 90.0), 32, 8))
    cap = [(0.0, 0.15), (0.33, 0.15), (0.345, 0.162), (0.342, 0.178)]
    cap += superdome(0.335, 0.178, 0.135, steps=10, pr=0.8, py=0.9)
    m.extend(lathe(cap, lambda p, key, a: blend(blue, light, smooth(0.24, 0.30, p.y) * 0.5), 32))
    m.extend(lathe([(0.0, 0.29), (0.075, 0.29), (0.08, 0.31), (0.072, 0.345), (0.05, 0.36), (0.0, 0.364)], gold, 16))
    m.extend(torus((0.0, 0.445, 0.0), 0.085, 0.022, gold_light, None, 24, 8))
    for side in (-1.0, 1.0):
        m.extend(tube([(side * 0.26, 0.02, -0.06), (side * 0.37, 0.02, -0.06)], [0.045, 0.045], deep, sides=12,
                      cap0=None, cap1=0.5, cap_rings=2))
    for sign in (-1.0, 1.0):
        # A big lens front and back, so the core reads from the chase camera as well as head-on.
        m.extend(ellipsoid((0.0, -0.01, sign * 0.282), (0.115, 0.115, 0.045), core, 20, 8))
        m.extend(torus((0.0, -0.01, sign * 0.29), 0.12, 0.022, gold, None, 28, 8))
    return m


def alarm_charge():
    """Time Charge: a black twin-bell alarm clock wired to a fuse that burns down to the spark at FUSE_TIP.

    Its cream face looks at +Z with the hands at five to twelve, and a black night dial on its back shows the
    chase camera a clock too. It has no key, eyes or feet.
    """
    black = paint("#1d1e28", GLOSS)
    brass = paint("#f2b22e", METAL)
    brass_deep = paint("#b9801a", METAL)
    face_c = paint("#fbf3dc", SATIN)
    ink = paint("#2a2b33", GLOSS)
    hand = paint("#d8232c", GLOSS)
    fuse_c = paint("#e9d6a6", SATIN)
    spark = paint("#ffd84a", GLOW)
    cy = -0.02
    # The drum, profiled along its axis (y here becomes +z): the night dial, a brass bezel, the black band, a
    # second bezel and the face.
    drum = [(0.0, -0.095), (0.25, -0.095), (0.255, -0.105), (0.265, -0.116), (0.29, -0.118), (0.31, -0.11),
            (0.318, -0.095), (0.316, -0.08), (0.31, -0.07), (0.312, -0.05), (0.312, 0.05), (0.31, 0.07),
            (0.316, 0.08), (0.318, 0.095), (0.31, 0.11), (0.29, 0.118), (0.265, 0.116), (0.255, 0.105),
            (0.25, 0.095), (0.0, 0.095)]

    def drum_paint(p, key, a):
        i = key[0]
        if i == 0 or 8 <= i <= 10:
            return black
        if i < 18:
            return brass
        return face_c

    body = lathe(drum, drum_paint, 36).transformed(T(0.0, cy, 0.0) @ R('X', 90.0))
    tree = body.bvh()
    m = Mesh().extend(body)
    hour = rounded_polygon([(-0.02, -0.03), (0.02, -0.03), (0.013, 0.10), (0.0, 0.125), (-0.013, 0.10)], 0.006)
    minute = rounded_polygon([(-0.014, -0.035), (0.014, -0.035), (0.009, 0.16), (0.0, 0.18), (-0.009, 0.16)], 0.005)
    for z, ticks, minor in ((0.1, ink, ink), (-0.1, face_c, brass)):
        # Ink ticks on the cream face; cream and brass ticks on the night dial.
        normal = (0.0, 0.0, 1.0 if z > 0.0 else -1.0)
        for k in range(12):
            a = math.tau * k / 12.0
            size = 0.034 if k % 3 == 0 else 0.022
            m.extend(decal(body, (0.20 * math.sin(a), cy + 0.20 * math.cos(a), z), normal,
                           ticks if k % 3 == 0 else minor, (size, size), rings=1, segments=10, tree=tree))
        m.extend(decal(body, (0.0, cy, z), normal, hand, outline=hour, spacing=0.012, tree=tree))
        m.extend(decal(body, (0.0, cy, z), normal, hand, outline=minute, spin=math.radians(30.0), lift=0.008,
                       spacing=0.012, tree=tree))
        m.extend(ellipsoid((0.0, cy, z * 1.04), (0.026, 0.026, 0.012), brass, 12, 6))
    for side in (-1.0, 1.0):
        # Twin bells on short posts, leaning out.
        lean = R('Z', -side * 28.0)
        root = Vector((side * 0.13, cy + 0.27, -0.02))
        m.extend(tube([tuple(root - lean @ Vector((0.0, 0.03, 0.0))), tuple(root + lean @ Vector((0.0, 0.03, 0.0)))],
                      [0.018, 0.018], brass_deep, sides=8, cap0=None, cap1=None))
        bell = [(0.0, 0.0), (0.105, 0.0), (0.112, 0.012), (0.108, 0.03)] + superdome(0.105, 0.03, 0.075, steps=8)
        m.extend(lathe(bell, lambda p, key, a: brass_deep if key[0] < 1 else brass, 20)
                 .transformed(T(*(root + lean @ Vector((0.0, 0.02, 0.0)))) @ lean))
    m.extend(lathe([(0.0, 0.0), (0.05, 0.0), (0.05, 0.035), (0.035, 0.05), (0.0, 0.052)], brass, 14)
             .transformed(T(0.0, cy + 0.28, -0.02)))
    fuse = catmull([(0.0, cy + 0.32, -0.02), (0.01, 0.40, -0.02), (0.045, 0.48, -0.02), (0.09, 0.515, -0.02)], 4)
    m.extend(tube(fuse, [0.022] * len(fuse), fuse_c, sides=8, cap0=None, cap1=0.6))
    m.extend(ellipsoid((0.10, 0.525, -0.02), (0.035, 0.035, 0.035), spark, 10, 6))
    return m


def spirit_torch():
    """Rally Volley: a brass torch cup on a red-wrapped handle, holding a layered flame that throws sparks."""
    brass = paint("#f5b625", METAL)
    brass_deep = paint("#c9851a", METAL)
    wood = paint("#7a4a22", SATIN)
    wrap = paint("#d8232c", GLOSS)
    outer = paint("#ff4512", GLOW)
    mid = paint("#ffae2a", GLOW)
    core = paint("#fff4c0", GLOW)
    sides = 12

    def handle_paint(p, key, u):
        if 0.12 < u < 0.86 and (u * 5.0 + key[1] / sides) % 1.0 < 0.5:
            return wrap
        return wood

    m = tube([(0.0, -0.44, 0.0), (0.0, -0.25, 0.0), (0.0, -0.06, 0.0)], [0.044, 0.048, 0.056], handle_paint,
             sides=sides, cap0=None, cap1=None)
    m.extend(ellipsoid((0.0, -0.455, 0.0), (0.066, 0.05, 0.066), brass, 14, 7))
    m.extend(torus((0.0, -0.40, 0.0), 0.05, 0.014, brass_deep, R('X', 90.0), 16, 6))
    cup = [(0.0, -0.11), (0.058, -0.11), (0.07, -0.085), (0.10, -0.035), (0.15, 0.02), (0.20, 0.07), (0.222, 0.092),
           (0.228, 0.108), (0.218, 0.12), (0.195, 0.116), (0.15, 0.10), (0.0, 0.09)]
    m.extend(lathe(cup, lambda p, key, a: brass_deep if key[0] >= 8 else brass, 28))
    m.extend(torus((0.0, -0.035, 0.0), 0.102, 0.016, brass_deep, R('X', 90.0), 24, 6))
    body = [(0.0, 0.08), (0.13, 0.09), (0.155, 0.14), (0.15, 0.21), (0.125, 0.28), (0.09, 0.35), (0.05, 0.42),
            (0.02, 0.46), (0.0, 0.475)]
    m.extend(lathe(body, lambda p, key, a: blend(core, mid, smooth(0.24, 0.44, p.y)), 20))
    for k in range(5):
        a0 = math.radians(72.0 * k + 10.0)
        top = 0.40 + 0.12 * ((k * 3) % 5) / 4.0
        ctrl = []
        for t in (0.0, 0.3, 0.6, 1.0):
            a = a0 + math.radians(55.0) * t
            r = 0.14 * (1.0 - t) ** 0.7 + 0.025 * t + 0.03 * math.sin(math.pi * t)
            ctrl.append((r * math.sin(a), 0.10 + (top - 0.10) * t, r * math.cos(a)))
        m.extend(tube(catmull(ctrl, 4), lambda u: 0.07 * (1.0 - u) ** 0.8 + 0.006,
                      lambda p, key, u: blend(mid, outer, smooth(0.3, 0.9, u)), sides=8, cap0=1.0, cap1=1.5))
    for x, y, z, r in ((0.21, 0.44, 0.05, 0.03), (-0.19, 0.52, -0.03, 0.026), (0.07, 0.6, 0.06, 0.024),
                       (-0.06, 0.37, 0.19, 0.022)):
        m.extend(ellipsoid((x, y, z), (r, r * 1.6, r), core, 4, 2))
    return m


def flying_disc():
    """Return Disc: a blue flying disc with a white ring and a gold return arrow on its crown.

    It lies flat in the XZ plane, as the boomerang did, with its crown up and a hollow under a deep blue lip.
    """
    blue = paint("#2b72f2", GLOSS)
    deep = paint("#1646a8", GLOSS)
    white = paint("#fbfbf8", GLOSS)
    gold = paint("#ffc42a", METAL)
    profile = [(0.0, -0.012), (0.20, -0.014), (0.31, -0.02), (0.355, -0.03), (0.37, -0.045), (0.375, -0.06),
               (0.385, -0.068), (0.40, -0.068), (0.415, -0.06), (0.424, -0.045), (0.428, -0.02), (0.425, 0.005),
               (0.415, 0.025), (0.395, 0.04), (0.36, 0.05), (0.33, 0.053), (0.30, 0.056), (0.265, 0.058),
               (0.20, 0.061), (0.10, 0.064), (0.0, 0.065)]

    def disc_paint(p, key, a):
        i = key[0]
        if i < 8:
            return deep
        if i in (14, 15, 16):
            return white
        return blue

    body = lathe(profile, disc_paint, 48)
    tree = body.bvh()
    m = Mesh().extend(body)
    m.extend(decal(body, (0.0, 0.1, 0.0), (0.0, 1.0, 0.0), gold, outline=_arc_arrow(0.125, 0.175, math.radians(40.0),
                                                                                       math.radians(250.0)),
                   spacing=0.02, tree=tree))
    m.extend(decal(body, (0.0, 0.1, 0.0), (0.0, 1.0, 0.0), gold, (0.09, 0.09), rings=2, segments=20, tree=tree))
    return m


def pace_car():
    """Pace Car: a black mini pace car with gold stripes, chunky wheels and a light bar over the cockpit. Nose +Z."""
    black = paint("#1c1d25", GLOSS)
    trim = paint("#2b2c34", SATIN)
    gold = paint("#f5b625", METAL)
    glass = paint("#22314f", GLOSS)
    tire = paint("#24252c", MATTE)
    hub = paint("#d9dce4", METAL)
    amber = paint("#ffb21e", GLOW)
    white = paint("#fff8e6", GLOW)
    red = paint("#ff2a2a", GLOW)
    # The side profile (z forward, y up), inflated across the car.
    side = rounded_polygon([(0.47, -0.235), (0.495, -0.15), (0.45, -0.075), (0.22, -0.03), (0.10, -0.01),
                            (-0.22, 0.0), (-0.46, 0.035), (-0.495, -0.04), (-0.475, -0.235)],
                           [0.03, 0.05, 0.06, 0.08, 0.06, 0.06, 0.03, 0.04, 0.03])
    body = inflate(side, 0.17, 0.09, black, spacing=0.034).transformed(R('Y', -90.0))
    tree = body.bvh()
    m = Mesh().extend(body)
    for x in (-0.045, 0.045):
        stripe = rounded_polygon([(-0.022, -0.5), (0.022, -0.5), (0.022, 0.5), (-0.022, 0.5)], 0.005)
        m.extend(decal(body, (x, 0.3, 0.0), (0.0, 1.0, 0.0), gold, outline=stripe, spacing=0.03, tree=tree))
    m.extend(ellipsoid((0.0, 0.03, -0.06), (0.135, 0.105, 0.2), glass, 20, 10))
    wheel = [(0.0, -0.05), (0.05, -0.052), (0.085, -0.052), (0.105, -0.048), (0.118, -0.035), (0.122, 0.0),
             (0.118, 0.035), (0.105, 0.048), (0.085, 0.052), (0.05, 0.052), (0.0, 0.05)]

    def wheel_paint(p, key, a):
        return hub if math.hypot(p.x, p.z) < 0.07 else tire

    wheel_mesh = lathe(wheel, wheel_paint, 18)
    for x in (-1.0, 1.0):
        for z in (0.29, -0.31):
            m.extend(wheel_mesh.transformed(T(x * 0.2, -0.215, z) @ R('Z', 90.0)))
    for x in (-0.1, 0.1):
        m.extend(tube([(x, 0.11, -0.07), (x, 0.2, -0.07)], [0.016, 0.016], trim, sides=8, cap0=None, cap1=None))
    bar = [(-0.17, 0.215, -0.07), (-0.06, 0.215, -0.07), (0.06, 0.215, -0.07), (0.17, 0.215, -0.07)]
    m.extend(tube(bar, [0.042] * 4, lambda p, key, u: white if abs(p.x) < 0.055 else amber, sides=12, cap0=0.8,
                  cap1=0.8, section=(0.75, 1.0), up=(0.0, 0.0, 1.0)))
    m.extend(tube([(-0.17, 0.188, -0.07), (0.17, 0.188, -0.07)], [0.03, 0.03], trim, sides=10, cap0=0.6, cap1=0.6,
                  section=(0.5, 1.2), up=(0.0, 0.0, 1.0)))
    for x in (-0.1, 0.1):
        m.extend(ellipsoid((x, -0.105, 0.465), (0.045, 0.026, 0.022), white, 12, 6))
        m.extend(ellipsoid((x, -0.035, -0.478), (0.05, 0.022, 0.02), red, 12, 6))
    wing_shape = rounded_polygon([(-0.2, -0.045), (0.2, -0.045), (0.2, 0.045), (-0.2, 0.045)], 0.02)
    wing = inflate(wing_shape, 0.012, 0.012, lambda p, key, a: gold if abs(p.y) > 0.03 else black, spacing=0.03)
    m.extend(wing.transformed(T(0.0, 0.1, -0.43) @ R('X', -90.0)))
    for x in (-0.12, 0.12):
        m.extend(tube([(x, 0.0, -0.43), (x, 0.095, -0.43)], [0.014, 0.014], trim, sides=8, cap0=None, cap1=None))
    return m


def hand_bell():
    """Bell Burst: a brass hand bell on a red handle, its mouth tipped toward +Z so the clapper shows."""
    brass = paint("#f5b625", METAL)
    brass_light = paint("#ffe07a", METAL)
    brass_in = paint("#c9851a", METAL)
    red = paint("#d8232c", GLOSS)
    dark = paint("#3a3b46", METAL)
    bell = [(0.0, 0.125), (0.06, 0.12), (0.10, 0.095), (0.14, 0.035), (0.17, -0.045), (0.20, -0.125),
            (0.245, -0.205), (0.27, -0.24), (0.285, -0.258), (0.30, -0.264), (0.316, -0.256), (0.323, -0.238),
            (0.31, -0.212), (0.288, -0.185), (0.27, -0.16), (0.235, -0.09), (0.21, -0.02), (0.19, 0.05),
            (0.165, 0.11), (0.13, 0.155), (0.08, 0.182), (0.0, 0.19)]

    def bell_paint(p, key, a):
        i = key[0]
        if i < 7:
            return brass_in
        if i < 12 or i == 13:
            return brass_light
        return brass

    m = lathe(bell, bell_paint, 36)
    m.extend(torus((0.0, 0.19, 0.0), 0.06, 0.018, brass_light, R('X', 90.0), 20, 8))
    m.extend(tube([(0.0, 0.18, 0.0), (0.0, 0.23, 0.0), (0.0, 0.29, 0.0), (0.0, 0.36, 0.0), (0.0, 0.42, 0.0)],
                  [0.036, 0.03, 0.045, 0.05, 0.04], red, sides=14, cap0=None, cap1=1.0))
    m.extend(torus((0.0, 0.225, 0.0), 0.034, 0.012, brass_light, R('X', 90.0), 16, 6))
    m.extend(tube([(0.0, 0.12, 0.0), (0.0, -0.15, 0.0)], [0.012, 0.012], dark, sides=8, cap0=None, cap1=None))
    m.extend(ellipsoid((0.0, -0.185, 0.0), (0.055, 0.055, 0.055), dark, 14, 7))
    return m.transformed(T(0.0, -0.02, 0.06) @ R('X', -40.0))


def turbo(golden=False):
    """Turbo and Turbo Relay: a tall boost canister with a valve wheel on top and a double up-chevron label."""
    if golden:
        body, light = paint("#e8a000", METAL), paint("#ffd04a", METAL)
        band, label = paint("#bd8010", METAL), paint("#fff1c8", LIT)
        arrow, valve = paint("#e08a00", METAL), paint("#fff1c8", LIT)
    else:
        body, light = paint("#14b8d6", GLOSS), paint("#7fe6f5", GLOSS)
        band, label = paint("#0b6f8a", GLOSS), paint("#fbfbf4", GLOSS)
        arrow, valve = paint("#ff6e1a", GLOSS), paint("#d8232c", GLOSS)
    metal = paint("#c4c8d2", METAL)
    profile = [(0.0, -0.48), (0.16, -0.48), (0.23, -0.468), (0.27, -0.445), (0.29, -0.41), (0.296, -0.37),
               (0.296, -0.33), (0.296, -0.31), (0.296, -0.17), (0.296, 0.07), (0.296, 0.19), (0.296, 0.21),
               (0.29, 0.26), (0.27, 0.30), (0.23, 0.335), (0.17, 0.36), (0.10, 0.372), (0.0, 0.375)]

    def body_paint(p, key, a):
        i = key[0]
        if i in (6, 10):
            return band
        if i in (8,):
            return label
        return blend(body, light, smooth(0.0, 0.3, p.y) * 0.6)

    can = lathe(profile, body_paint, 36)
    tree = can.bvh()
    m = Mesh().extend(can)
    for sign in (1.0, -1.0):
        for dy in (-0.075, 0.0):
            m.extend(decal(can, (0.0, -0.05 + dy, 0.0), (0.0, 0.0, sign), arrow, outline=_chevron(0.07, 0.17, 0.045),
                           spin=math.radians(90.0), spacing=0.014, tree=tree))
    m.extend(tube([(0.0, 0.35, 0.0), (0.0, 0.43, 0.0)], [0.07, 0.07], metal, sides=16, cap0=None, cap1=0.0))
    m.extend(tube([(0.0, 0.43, 0.0), (0.0, 0.5, 0.0)], [0.025, 0.025], metal, sides=10, cap0=None, cap1=0.5))
    m.extend(torus((0.0, 0.49, 0.0), 0.115, 0.026, valve, R('X', 90.0), 28, 8))
    for k in range(4):
        a = math.radians(45.0 + 90.0 * k)
        m.extend(tube([(0.0, 0.49, 0.0), (0.11 * math.sin(a), 0.49, 0.11 * math.cos(a))], [0.014, 0.014], valve,
                      sides=6, cap0=None, cap1=None))
    return m


def safety_flag():
    """Safety Flag: a yellow flag rippling from a short gold staff, its face toward +Z and its edge glowing."""
    yellow = paint("#ffd21f", LIT)
    deep = paint("#ffb000", LIT)
    glow = paint("#fff3a6", GLOW)
    gold = paint("#f5b625", METAL)
    gold_light = paint("#ffe07a", METAL)
    staff_x = -0.40
    m = tube([(staff_x, -0.52, 0.0), (staff_x, 0.5, 0.0)], [0.03, 0.03], gold, sides=12, cap0=1.5, cap1=None)
    m.extend(ellipsoid((staff_x, 0.54, 0.0), (0.05, 0.05, 0.05), gold_light, 14, 7))
    for y in (0.48, -0.04):
        m.extend(torus((staff_x, y, 0.0), 0.034, 0.012, gold_light, R('X', 90.0), 14, 6))
    length, top, bottom = 0.84, 0.47, -0.02
    shape = rounded_polygon([(0.0, bottom), (length, bottom + 0.03), (length, top - 0.01), (0.0, top)],
                            [0.01, 0.03, 0.03, 0.01])

    def ripple(x, y, h):
        u = x / length
        return (x, y - 0.05 * u * u, h + 0.07 * u ** 0.8 * math.sin(math.tau * (x / 0.5) - 0.6))

    def cloth_paint(p, key, a):
        if a < 0.14:
            return glow
        return blend(deep, yellow, smooth(0.14, 0.4, a))

    cloth = inflate(shape, 0.016, 0.022, cloth_paint, spacing=0.034, warp=ripple)
    m.extend(cloth.transformed(T(staff_x + 0.025, 0.0, 0.0)))
    return m


def pit_toolbox():
    """Pit Kit: a small gold pit toolbox with a black handle, latches and a red band.

    It sits inside the ring of eight items (racing/item_model.gd KIT_RING circles them at 0.36 m), so it stays
    within 0.22 m of the centre in the XY plane.
    """
    gold = paint("#ffc42a", METAL)
    gold_light = paint("#ffdf7a", METAL)
    red = paint("#d8232c", GLOSS)
    black = paint("#24252c", GLOSS)
    body_shape = rounded_polygon([(-0.17, -0.13), (0.17, -0.13), (0.17, 0.06), (-0.17, 0.06)], 0.035)
    m = inflate(body_shape, 0.09, 0.035, lambda p, key, a: red if -0.075 < p.y < -0.035 else gold, spacing=0.03)
    lid_shape = rounded_polygon([(-0.176, 0.056), (0.176, 0.056), (0.176, 0.112), (-0.176, 0.112)], 0.025)
    m.extend(inflate(lid_shape, 0.095, 0.03, gold_light, spacing=0.03))
    handle = catmull([(-0.085, 0.105, 0.0), (-0.085, 0.15, 0.0), (-0.055, 0.178, 0.0), (0.055, 0.178, 0.0),
                      (0.085, 0.15, 0.0), (0.085, 0.105, 0.0)], 4)
    m.extend(tube(handle, [0.017] * len(handle), black, sides=10, cap0=None, cap1=None))
    for x in (-0.1, 0.1):
        for z in (-1.0, 1.0):
            m.extend(ellipsoid((x, 0.058, z * 0.092), (0.028, 0.034, 0.014), black, 12, 6))
    return m


def vault_spring():
    """Vault: a springboard: an orange pad on a yellow coil spring over a dark base."""
    orange = paint("#ff6e1a", GLOSS)
    orange_light = paint("#ffa14a", GLOSS)
    yellow = paint("#ffd43c", GLOSS)
    white = paint("#fbfbf4", GLOSS)
    dark = paint("#2a2b33", SATIN)
    base = [(0.0, -0.43), (0.24, -0.43), (0.272, -0.424), (0.285, -0.405), (0.284, -0.37), (0.27, -0.352),
            (0.24, -0.345), (0.0, -0.345)]
    m = lathe(base, dark, 32)
    turns, y0, y1, r = 4.25, -0.36, 0.2, 0.2
    count = int(turns * 18)
    coil = [(r * math.sin(math.tau * turns * i / count), y0 + (y1 - y0) * i / count,
             r * math.cos(math.tau * turns * i / count)) for i in range(count + 1)]
    m.extend(tube(coil, [0.038] * len(coil), yellow, sides=10, cap0=1.0, cap1=1.0))
    pad = [(0.0, 0.18), (0.25, 0.18), (0.29, 0.186), (0.31, 0.2), (0.316, 0.225), (0.316, 0.26), (0.31, 0.285),
           (0.29, 0.3), (0.25, 0.307), (0.16, 0.31), (0.0, 0.312)]

    def pad_paint(p, key, a):
        i = key[0]
        if i in (4,):
            return white
        if i >= 8:
            return blend(orange, orange_light, smooth(0.25, 0.0, math.hypot(p.x, p.z)) * 0.6)
        return orange

    pad_mesh = lathe(pad, pad_paint, 32)
    tree = pad_mesh.bvh()
    m.extend(pad_mesh)
    m.extend(decal(pad_mesh, (0.0, 0.4, -0.02), (0.0, 1.0, 0.0), white, outline=_chevron(0.11, 0.22, 0.05),
                   spin=math.radians(-90.0), spacing=0.016, tree=tree))
    return m


def cone():
    """Marker: an orange traffic cone with two white bands on a square black base."""
    orange = paint("#ff6a14", GLOSS)
    white = paint("#fbfbf4", LIT)
    black = paint("#24252c", SATIN)
    base_shape = rounded_polygon([(-0.27, -0.27), (0.27, -0.27), (0.27, 0.27), (-0.27, 0.27)], 0.07)
    m = inflate(base_shape, 0.03, 0.02, black, spacing=0.05).transformed(T(0.0, -0.27, 0.0) @ R('X', -90.0))
    profile = [(0.0, -0.245), (0.2, -0.245), (0.228, -0.238), (0.232, -0.225), (0.2, -0.13), (0.186, -0.09),
               (0.16, -0.01), (0.146, 0.035), (0.124, 0.10), (0.11, 0.145), (0.08, 0.235), (0.058, 0.305),
               (0.046, 0.345), (0.032, 0.365), (0.016, 0.374), (0.0, 0.376)]
    m.extend(lathe(profile, lambda p, key, a: white if key[0] in (5, 9) else orange, 32))
    return m


# ---------------------------------------------------------------- export

PROPS = {
    "mushroom": lambda: mushroom(False),
    "mushroom_golden": lambda: mushroom(True),
    "shell_green": lambda: shell("green"),
    "shell_red": lambda: shell("red"),
    "shell_blue": blue_shell,
    "shell_blue_wing": shell_wing,
    "banana": banana,
    "bob_omb": bob_omb,
    "bullet_bill": bullet_bill,
    "chalk_canister": chalk_canister,
    "lightning": lightning,
    "star": star,
    "fire_flower": fire_flower,
    "boomerang_flower": boomerang_flower,
    "boomerang": boomerang,
    "hound": hound,
    "hound_jaw": hound_jaw,
    "super_horn": super_horn,
    "crazy_eight": crazy_eight,
    "coin": coin,
    "pennant": pennant,
    "feather": feather,
    "grip": grip,
    "slipstream": slipstream,
    "fireball": fireball,
    "puck": puck,
    "glider": glider,
    "lantern": lantern,
    "alarm_charge": alarm_charge,
    "spirit_torch": spirit_torch,
    "flying_disc": flying_disc,
    "pace_car": pace_car,
    "hand_bell": hand_bell,
    "turbo": lambda: turbo(False),
    "turbo_gold": lambda: turbo(True),
    "safety_flag": safety_flag,
    "pit_toolbox": pit_toolbox,
    "vault_spring": vault_spring,
    "cone": cone,
}


def export(mesh, slug):
    for n, colors in enumerate(mesh.colors):
        if colors is None:
            raise RuntimeError("%s: face %d has no paint" % (slug, n))
    data = bpy.data.meshes.new(slug)
    data.from_pydata([(x, -z, y) for (x, y, z) in mesh.verts], [], [list(f) for f in mesh.faces])
    data.update()
    if len(data.polygons) != len(mesh.faces) or len(data.loops) != sum(len(f) for f in mesh.faces):
        raise RuntimeError("%s: Blender rejected faces" % slug)
    attribute = data.color_attributes.new(name="Color", type='FLOAT_COLOR', domain='CORNER')
    attribute.data.foreach_set("color", [c for face in mesh.colors for corner in face for c in corner])
    data.color_attributes.active_color = attribute
    data.color_attributes.render_color_index = data.color_attributes.active_color_index
    data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    data.update()
    obj = bpy.data.objects.new(slug, data)
    bpy.context.scene.collection.objects.link(obj)
    for other in bpy.context.scene.objects:
        other.select_set(other == obj)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT_DIR, slug + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_vertex_color='ACTIVE',
                              export_materials='NONE', export_texcoords=False, export_normals=True,
                              export_cameras=False, export_lights=False, export_animations=False, export_yup=True,
                              export_apply=False, export_extras=False)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(data)
    print("ITEM %-18s %6d tris %6d verts %7d bytes" % (slug, mesh.triangles(), len(mesh.verts), os.path.getsize(path)))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    for arg in argv:
        if arg.startswith("--only="):
            only = set(arg.split("=", 1)[1].split(","))
    os.makedirs(OUT_DIR, exist_ok=True)
    for slug, build in PROPS.items():
        if only and slug not in only:
            continue
        export(build(), slug)


main()
