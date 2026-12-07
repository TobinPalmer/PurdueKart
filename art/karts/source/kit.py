"""Modeling kit shared by the Campus Circuit kart authoring scripts (Blender 5.2+).

Helpers take kart-space coordinates as Godot reads them: x across the kart, y up and z
toward the nose. Blender stores the point (x, -z, y) and the glTF exporter converts it back.
Each helper adds one named object with one material, so the .blend stays editable.
`Kart.export` joins a copy of every part into one mesh with one surface per material.

Smooth volumes come from lofts of superellipse sections. Sections are interpolated with
monotone cubics, so a profile never bulges past its stations, and every ring spends more
vertices on tight corners than on flat panels. Ends close with domes or small fillets.
"""
from math import atan2, cos, pi, sin, sqrt
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

TAU = 2 * pi
HERE = Path(__file__).resolve().parent


def to_blender(point):
    x, y, z = point
    return Vector((x, -z, y))


def linear_color(code):
    rgb = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)


def material(name, code, metallic=0.0, roughness=0.5, coat=0.0, emission=0.0):
    """Reuse a material by name so every part of a kart shares one surface per finish."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    color = (*linear_color(code), 1.0)
    mat.diffuse_color = color
    mat.metallic = metallic
    mat.roughness = roughness
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = coat
    # The same glossy clear coat that kart.gd lacquers onto the garage paint.
    shader.inputs["Coat Roughness"].default_value = .05
    if emission > 0.0:
        shader.inputs["Emission Color"].default_value = color
        shader.inputs["Emission Strength"].default_value = emission
    return mat


class Smooth:
    """Monotone cubic interpolation (Fritsch-Carlson), so profiles never overshoot."""

    def __init__(self, xs, ys):
        self.xs = list(xs)
        self.ys = list(ys)
        n = len(self.xs)
        if n == 1:
            self.m = [0.0]
            return
        h = [self.xs[i + 1] - self.xs[i] for i in range(n - 1)]
        d = [(self.ys[i + 1] - self.ys[i]) / h[i] for i in range(n - 1)]
        m = [0.0] * n
        if n == 2:
            m = [d[0], d[0]]
        else:
            for i in range(1, n - 1):
                if d[i - 1] * d[i] <= 0.0:
                    m[i] = 0.0
                else:
                    w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
                    m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
            m[0] = self._end(h[0], h[1], d[0], d[1])
            m[-1] = self._end(h[-1], h[-2], d[-1], d[-2])
        self.m = m

    @staticmethod
    def _end(h0, h1, d0, d1):
        slope = ((2 * h0 + h1) * d0 - h0 * d1) / (h0 + h1)
        if slope * d0 <= 0.0:
            return 0.0
        if d0 * d1 <= 0.0 and abs(slope) > abs(3 * d0):
            return 3 * d0
        return slope

    def __call__(self, x):
        xs, ys, m = self.xs, self.ys, self.m
        if len(xs) == 1 or x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        lo, hi = 0, len(xs) - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if xs[mid] <= x:
                lo = mid
            else:
                hi = mid
        h = xs[hi] - xs[lo]
        t = (x - xs[lo]) / h
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[lo] + (t3 - 2 * t2 + t) * h * m[lo]
                + (-2 * t3 + 3 * t2) * ys[hi] + (t3 - t2) * h * m[hi])


# Station fields. hw: half width at the belt. y0/y1: bottom and top. et/eb: superellipse
# exponents of the top and bottom halves (1 is elliptical, small values are boxy).
# belt: height of the widest line as a fraction from bottom to top. x: lateral centre.
# taper/btaper: how much the top and bottom pull in toward their flat faces.
FIELDS = ("hw", "y0", "y1", "et", "eb", "belt", "x", "taper", "btaper")
DEFAULTS = {"et": .55, "eb": .55, "belt": .5, "x": 0.0, "taper": 0.0, "btaper": 0.0}


def station(s, hw, y0, y1, **extra):
    """One loft station at coordinate s along the loft axis."""
    values = dict(DEFAULTS)
    values.update(hw=hw, y0=y0, y1=y1)
    values.update(extra)
    return (s, values)


def _cluster(u, power=3.0):
    a, b = u ** power, (1.0 - u) ** power
    return a / (a + b)


class Section:
    """A closed superellipse section. Points run counter-clockwise from the right belt."""

    DENSE = 160

    def __init__(self, values):
        self.v = values
        hw = max(values["hw"], 1e-5)
        y0, y1 = values["y0"], values["y1"]
        self.yb = y0 + (y1 - y0) * values["belt"]
        top = self._quadrant(hw, max(y1 - self.yb, 1e-5), values["et"], values["taper"])
        bottom = self._quadrant(hw, max(self.yb - y0, 1e-5), values["eb"], values["btaper"])
        self.top = top          # (a, b) from the belt (t = 0) to the crown (t = pi / 2)
        self.bottom = [(a, -b) for a, b in bottom]

    @staticmethod
    def _quadrant(hw, height, exponent, taper):
        points = []
        for j in range(Section.DENSE + 1):
            t = _cluster(j / Section.DENSE) * pi * .5
            c, s = max(cos(t), 0.0), max(sin(t), 0.0)
            rise = s ** exponent
            points.append((hw * c ** exponent * (1.0 - taper * rise), height * rise))
        points[-1] = (0.0, height)
        points[0] = (hw, 0.0)
        return points

    @staticmethod
    def _resample(points, count, corner):
        """Spread count segments along the quadrant, favouring sharply turning stretches."""
        weights = [0.0]
        for j in range(1, len(points)):
            ax, ay = points[j - 1]
            bx, by = points[j]
            length = sqrt((bx - ax) ** 2 + (by - ay) ** 2)
            turn = 0.0
            if 1 < j:
                px, py = points[j - 2]
                turn = abs(atan2((ax - px) * (by - ay) - (ay - py) * (bx - ax),
                                 (ax - px) * (bx - ax) + (ay - py) * (by - ay)))
            weights.append(weights[-1] + length + corner * turn)
        total = weights[-1]
        result = []
        j = 1
        for i in range(count + 1):
            target = total * i / count
            while j < len(weights) - 1 and weights[j] < target:
                j += 1
            w0, w1 = weights[j - 1], weights[j]
            f = 0.0 if w1 <= w0 else min(max((target - w0) / (w1 - w0), 0.0), 1.0)
            (ax, ay), (bx, by) = points[j - 1], points[j]
            result.append((ax + (bx - ax) * f, ay + (by - ay) * f))
        result[0], result[-1] = points[0], points[-1]
        return result

    def ring(self, k, corner=None):
        """4k points around the section, in loft-local (a, b) coordinates."""
        size = (self.v["hw"] + (self.v["y1"] - self.v["y0"]) * .5) * .5
        corner = size * .32 if corner is None else corner
        q1 = self._resample(self.top, k, corner)
        q4 = self._resample(self.bottom, k, corner)
        cx, yb = self.v["x"], self.yb
        ring = [(cx + a, yb + b) for a, b in q1[:-1]]
        ring += [(cx - a, yb + b) for a, b in reversed(q1[1:])]
        ring += [(cx - a, yb + b) for a, b in q4[:-1]]
        ring += [(cx + a, yb + b) for a, b in reversed(q4[1:])]
        return ring

    def top_at(self, a):
        """Height of the upper surface at lateral offset a from the section centre."""
        a = abs(a)
        pts = self.top
        if a >= pts[0][0]:
            return self.yb
        for j in range(1, len(pts)):
            if pts[j][0] <= a:
                (ax, ay), (bx, by) = pts[j - 1], pts[j]
                f = (a - ax) / (bx - ax) if bx != ax else 0.0
                return self.yb + ay + (by - ay) * f
        return self.yb + pts[-1][1]

    def side_at(self, b):
        """Lateral half width of the section at height b (absolute)."""
        rel = b - self.yb
        pts = self.top if rel >= 0.0 else self.bottom
        rel_abs = abs(rel)
        if rel_abs >= abs(pts[-1][1]):
            return 0.0
        for j in range(1, len(pts)):
            if abs(pts[j][1]) >= rel_abs:
                (ax, ay), (bx, by) = pts[j - 1], pts[j]
                ay, by = abs(ay), abs(by)
                f = (rel_abs - ay) / (by - ay) if by != ay else 0.0
                return ax + (bx - ax) * f
        return 0.0


class Loft:
    """Interpolated stations along one axis of a frame. Builds rings and caps."""

    def __init__(self, stations, frame=None):
        self.stations = sorted(stations, key=lambda item: item[0])
        ss = [s for s, _ in self.stations]
        self.s0, self.s1 = ss[0], ss[-1]
        self.curves = {f: Smooth(ss, [v[f] for _, v in self.stations]) for f in FIELDS}
        self.frame = frame or Frame()

    def values(self, s):
        return {f: curve(s) for f, curve in self.curves.items()}

    def section(self, s):
        return Section(self.values(s))

    def point(self, a, b, s):
        return self.frame.point(a, b, s)


class Frame:
    """Maps loft-local (a, b, s) to kart space. The axes must form a right-handed set."""

    AXES = {
        "z": ((1, 0, 0), (0, 1, 0), (0, 0, 1)),
        "-z": ((-1, 0, 0), (0, 1, 0), (0, 0, -1)),
        "x": ((0, 0, -1), (0, 1, 0), (1, 0, 0)),
        "y": ((1, 0, 0), (0, 0, -1), (0, 1, 0)),
    }

    def __init__(self, axis="z", origin=(0.0, 0.0, 0.0)):
        if isinstance(axis, str):
            axis = self.AXES[axis]
        self.a, self.b, self.s = (Vector(v) for v in axis)
        if self.a.cross(self.b).dot(self.s) < 0.0:
            raise ValueError("loft frame must be right-handed")
        self.origin = Vector(origin)

    def point(self, a, b, s):
        return self.origin + self.a * a + self.b * b + self.s * s


def rotation_frame(yaw=0.0, pitch=0.0, roll=0.0, origin=(0.0, 0.0, 0.0)):
    """A loft frame turned by yaw about y, then pitch about x and roll about z."""
    basis = (Matrix.Rotation(yaw, 3, "Y") @ Matrix.Rotation(pitch, 3, "X")
             @ Matrix.Rotation(roll, 3, "Z"))
    return Frame((tuple(basis.col[0]), tuple(basis.col[1]), tuple(basis.col[2])), origin)


class Kart:
    """Collects named parts for one kart and exports them as a single GLB mesh."""

    def __init__(self, name, collection_name=None):
        self.name = name
        self.parts = []
        self.collection = bpy.data.collections.new(collection_name or name)
        bpy.context.scene.collection.children.link(self.collection)

    # Mesh plumbing -----------------------------------------------------------------
    def add(self, name, verts, faces, mat, smooth=True, sharp=(), flat_faces=()):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([to_blender(v) for v in verts], [], faces)
        mesh.validate(clean_customdata=False)
        mesh.materials.append(mat)
        flat = set(flat_faces)
        for index, polygon in enumerate(mesh.polygons):
            polygon.use_smooth = smooth and index not in flat
        if sharp:
            wanted = {tuple(sorted(edge)) for edge in sharp}
            for edge in mesh.edges:
                if tuple(sorted(edge.vertices)) in wanted:
                    edge.use_edge_sharp = True
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        self.collection.objects.link(obj)
        self.parts.append(obj)
        return obj

    def adopt(self, obj, name, mat=None, smooth=True):
        """Take ownership of an object made with bpy operators."""
        obj.name = name
        if mat is not None:
            obj.data.materials.clear()
            obj.data.materials.append(mat)
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        self.collection.objects.link(obj)
        if smooth and obj.type == "MESH":
            for polygon in obj.data.polygons:
                polygon.use_smooth = True
        self.parts.append(obj)
        return obj

    def mirror(self, obj, name=None):
        """Copy a part to the other side of the kart (x negated, winding restored)."""
        mesh = obj.data.copy()
        bm = bmesh.new()
        bm.from_mesh(mesh)
        for vert in bm.verts:
            vert.co.x = -vert.co.x
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        copy = bpy.data.objects.new(name or obj.name, mesh)
        copy.location = obj.location.copy()
        copy.location.x = -copy.location.x
        self.collection.objects.link(copy)
        self.parts.append(copy)
        return copy

    def pair(self, build, *args, **kwargs):
        """Build a part on the +x side and mirror it."""
        obj = build(*args, **kwargs)
        return obj, self.mirror(obj)

    # Primitives --------------------------------------------------------------------
    def loft(self, name, stations, mat, frame=None, rings=24, k=8, caps=("dome", "dome"),
             cap_size=(None, None), cap_rings=5, cap_center=(.5, .5), corner=None,
             grooves=(), smooth=True):
        """Loft superellipse stations. caps: dome, round, flat or none at each end.

        cap_size is the dome length or fillet radius. grooves lists (s, depth, width)
        shut lines pressed into the surface across the loft.
        """
        loft = stations if isinstance(stations, Loft) else Loft(stations, frame)
        s0, s1 = loft.s0, loft.s1
        samples = [s0 + (s1 - s0) * i / rings for i in range(rings + 1)]
        for s, depth, width in grooves:
            for offset in (-width * .5, -width * .18, width * .18, width * .5):
                samples.append(s + offset)
        samples = sorted(set(round(v, 6) for v in samples if s0 - 1e-6 <= v <= s1 + 1e-6))

        def inset(values, amount):
            v = dict(values)
            v["hw"] = max(v["hw"] - amount, 1e-4)
            v["y0"] += amount
            v["y1"] -= amount
            if v["y1"] <= v["y0"]:
                mid = (v["y0"] + v["y1"]) * .5
                v["y0"], v["y1"] = mid - 5e-5, mid + 5e-5
            return v

        rings_ab = []
        for s in samples:
            values = loft.values(s)
            depth = 0.0
            for gs, gd, gw in grooves:
                if abs(s - gs) <= gw * .5 + 1e-7:
                    depth = max(depth, gd * (1.0 if abs(s - gs) <= gw * .18 + 1e-7 else 0.0))
            if depth > 0.0:
                values = inset(values, depth)
            rings_ab.append((s, Section(values).ring(k, corner)))

        def cap_rings_for(end):
            s_end = s0 if end == 0 else s1
            direction = -1.0 if end == 0 else 1.0
            kind = caps[end]
            values = loft.values(s_end)
            size = cap_size[end]
            out = []
            if kind == "dome":
                size = size if size is not None else min(values["hw"], (values["y1"] - values["y0"]) * .5)
                centre_y = values["y0"] + (values["y1"] - values["y0"]) * cap_center[end]
                base = Section(values).ring(k, corner)
                for i in range(1, cap_rings):
                    phi = (pi * .5) * i / cap_rings
                    scale = cos(phi)
                    ring = [(values["x"] + (a - values["x"]) * scale, centre_y + (b - centre_y) * scale)
                            for a, b in base]
                    out.append((s_end + direction * size * sin(phi), ring))
                return out, (values["x"], centre_y, s_end + direction * size)
            if kind == "round":
                size = size if size is not None else .012
                for i in range(1, cap_rings + 1):
                    phi = (pi * .5) * i / cap_rings
                    ring = Section(inset(values, size * (1.0 - cos(phi)))).ring(k, corner)
                    out.append((s_end + direction * size * sin(phi), ring))
                return out, None
            return out, None

        verts, faces, sharp = [], [], []
        ring_size = 4 * k
        start_rings, start_pole = cap_rings_for(0) if caps[0] != "none" else ([], None)
        end_rings, end_pole = cap_rings_for(1) if caps[1] != "none" else ([], None)
        sequence = list(reversed(start_rings)) + rings_ab + end_rings
        for s, ring in sequence:
            for a, b in ring:
                verts.append(loft.point(a, b, s))
        count = len(sequence)
        for r in range(count - 1):
            for j in range(ring_size):
                a0 = r * ring_size + j
                a1 = r * ring_size + (j + 1) % ring_size
                faces.append((a0, a1, a1 + ring_size, a0 + ring_size))
        flat = []

        def close(end, pole):
            first = 0 if end == 0 else (count - 1) * ring_size
            ring_ids = [first + j for j in range(ring_size)]
            if pole is not None:
                verts.append(loft.point(*pole))
                centre = len(verts) - 1
                for j in range(ring_size):
                    a, b = ring_ids[j], ring_ids[(j + 1) % ring_size]
                    faces.append((b, a, centre) if end == 0 else (a, b, centre))
                return
            if caps[end] == "none":
                return
            # Flat or filleted end: a fan around the section centre keeps the face planar.
            s_cap = sequence[0][0] if end == 0 else sequence[-1][0]
            ring = sequence[0][1] if end == 0 else sequence[-1][1]
            ca = sum(a for a, _ in ring) / len(ring)
            cb = sum(b for _, b in ring) / len(ring)
            verts.append(loft.point(ca, cb, s_cap))
            centre = len(verts) - 1
            for j in range(ring_size):
                a, b = ring_ids[j], ring_ids[(j + 1) % ring_size]
                faces.append((b, a, centre) if end == 0 else (a, b, centre))
                if caps[end] == "flat":
                    flat.append(len(faces) - 1)
                    sharp.append((a, b))

        close(0, start_pole)
        close(1, end_pole)
        return self.add(name, verts, faces, mat, smooth=smooth, sharp=sharp, flat_faces=flat)

    def rbox(self, name, center, size, mat, exponent=.22, radius=None, frame=None, k=4, rings=1,
             yaw=0.0, pitch=0.0, roll=0.0):
        """A soft-cornered box: superellipse sides and small fillets on both ends."""
        cx, cy, cz = center
        sx, sy, sz = size
        radius = min(sx, sy, sz) * .18 if radius is None else radius
        frame = frame or rotation_frame(yaw, pitch, roll, (cx, cy, cz))
        stations = [
            station(-sz * .5 + radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
            station(sz * .5 - radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
        ]
        return self.loft(name, stations, mat, frame=frame, rings=rings, k=k, caps=("round", "round"),
                         cap_size=(radius, radius), cap_rings=3)

    def lathe(self, name, profile, mat, center=(0.0, 0.0, 0.0), axis="z", segments=32,
              sharp_rows=(), smooth=True, phase=0.0):
        """Revolve (radius, height) pairs around an axis through center.

        Walk the profile so the surface lies on its right: outward normals point along
        (dh, -dr). Rows with zero radius become poles.
        """
        frame = Frame(axis, center) if isinstance(axis, str) else Frame(axis, center)
        verts, faces, index = [], [], []
        for r, h in profile:
            if r <= 1e-7:
                verts.append(frame.point(0.0, 0.0, h))
                index.append([len(verts) - 1] * segments)
                continue
            row = []
            for j in range(segments):
                theta = phase + TAU * j / segments
                verts.append(frame.point(r * cos(theta), r * sin(theta), h))
                row.append(len(verts) - 1)
            index.append(row)
        sharp = []
        for i in range(len(profile) - 1):
            a_row, b_row = index[i], index[i + 1]
            for j in range(segments):
                jn = (j + 1) % segments
                quad = [a_row[j], a_row[jn], b_row[jn], b_row[j]]
                unique = []
                for v in quad:
                    if v not in unique:
                        unique.append(v)
                if len(unique) >= 3:
                    faces.append(tuple(unique))
        for i in sharp_rows:
            row = index[i]
            for j in range(segments):
                sharp.append((row[j], row[(j + 1) % segments]))
        return self.add(name, verts, faces, mat, smooth=smooth, sharp=sharp)

    def tube(self, name, points, radius, mat, sides=16, steps=6, caps=("round", "round"),
             radius_at=None, cap_rings=3, smooth_path=True):
        """A pipe along a centripetal Catmull-Rom path through kart-space points."""
        path = catmull_rom([Vector(p) for p in points], steps) if smooth_path and len(points) > 2 \
            else [Vector(p) for p in points]
        lengths = [0.0]
        for i in range(1, len(path)):
            lengths.append(lengths[-1] + (path[i] - path[i - 1]).length)
        total = lengths[-1] or 1.0
        tangents = []
        for i in range(len(path)):
            a = path[max(i - 1, 0)]
            b = path[min(i + 1, len(path) - 1)]
            tangents.append((b - a).normalized())
        normal = tangents[0].orthogonal().normalized()
        frames = [normal]
        for i in range(1, len(path)):
            # Double reflection keeps the section from twisting along the path.
            v1 = path[i] - path[i - 1]
            c1 = v1.dot(v1) or 1e-12
            r_l = frames[-1] - (2.0 / c1) * v1.dot(frames[-1]) * v1
            t_l = tangents[i - 1] - (2.0 / c1) * v1.dot(tangents[i - 1]) * v1
            v2 = tangents[i] - t_l
            c2 = v2.dot(v2) or 1e-12
            frames.append((r_l - (2.0 / c2) * v2.dot(r_l) * v2).normalized())

        def radius_for(u):
            return radius_at(u) if radius_at else radius

        rows = []
        for i, centre in enumerate(path):
            t, n = tangents[i], frames[i]
            bvec = t.cross(n)
            rows.append((centre, n, bvec, radius_for(lengths[i] / total), t))
        verts, faces = [], []

        def ring(centre, n, bvec, r):
            start = len(verts)
            for j in range(sides):
                theta = TAU * j / sides
                verts.append(centre + (n * cos(theta) + bvec * sin(theta)) * r)
            return start

        def cap(row, direction, kind):
            centre, n, bvec, r, t = row
            starts = []
            if kind == "round":
                for i in range(1, cap_rings):
                    phi = (pi * .5) * i / cap_rings
                    starts.append(ring(centre + t * direction * r * sin(phi), n, bvec, r * cos(phi)))
                verts.append(centre + t * direction * r)
            else:
                verts.append(centre.copy())
            return starts, len(verts) - 1

        body = [ring(c, n, b, r) for c, n, b, r, _ in rows]
        sequence = list(body)
        start_caps, start_pole = ([], None)
        end_caps, end_pole = ([], None)
        if caps[0] != "none":
            start_caps, start_pole = cap(rows[0], -1.0, caps[0])
        if caps[1] != "none":
            end_caps, end_pole = cap(rows[-1], 1.0, caps[1])
        sequence = list(reversed(start_caps)) + body + end_caps

        for i in range(len(sequence) - 1):
            a0, b0 = sequence[i], sequence[i + 1]
            for j in range(sides):
                jn = (j + 1) % sides
                faces.append((a0 + j, a0 + jn, b0 + jn, b0 + j))
        flat = []
        sharp = []
        if start_pole is not None:
            first = sequence[0]
            for j in range(sides):
                faces.append((first + (j + 1) % sides, first + j, start_pole))
                if caps[0] == "flat":
                    flat.append(len(faces) - 1)
                    sharp.append((first + j, first + (j + 1) % sides))
        if end_pole is not None:
            last = sequence[-1]
            for j in range(sides):
                faces.append((last + j, last + (j + 1) % sides, end_pole))
                if caps[1] == "flat":
                    flat.append(len(faces) - 1)
                    sharp.append((last + j, last + (j + 1) % sides))
        return self.add(name, verts, faces, mat, sharp=sharp, flat_faces=flat)

    def sweep(self, name, samples, mat, k=2, exponent=.6, caps=("none", "none"), smooth=True):
        """Sweep a superellipse section along explicit samples.

        samples lists (centre, across, forward, half_across, half_up) in kart space. across
        is the section's first axis; the second axis is forward x across, so the section
        always turns the same way around its path. caps: none, flat or round.
        """
        verts, faces, sharp, flat = [], [], [], []
        rows = []
        frames = []
        for centre, across, forward, ha, hb in samples:
            centre, forward = Vector(centre), Vector(forward).normalized()
            across = Vector(across)
            across = (across - forward * across.dot(forward)).normalized()
            up = forward.cross(across).normalized()
            values = dict(DEFAULTS)
            values.update(hw=ha, y0=-hb, y1=hb, et=exponent, eb=exponent)
            ring = Section(values).ring(k, corner=0.0)
            start = len(verts)
            for a, b in ring:
                verts.append(centre + across * a + up * b)
            rows.append(start)
            frames.append((centre, forward, ha, hb))
        size = 4 * k
        for r in range(len(rows) - 1):
            a0, b0 = rows[r], rows[r + 1]
            for j in range(size):
                jn = (j + 1) % size
                faces.append((a0 + j, a0 + jn, b0 + jn, b0 + j))
        for end, kind in enumerate(caps):
            if kind == "none":
                continue
            first = rows[0] if end == 0 else rows[-1]
            centre, forward, ha, hb = frames[0] if end == 0 else frames[-1]
            direction = -1.0 if end == 0 else 1.0
            tip = centre + forward * direction * (min(ha, hb) * .6 if kind == "round" else 0.0)
            verts.append(tip)
            pole = len(verts) - 1
            for j in range(size):
                jn = (j + 1) % size
                faces.append((first + jn, first + j, pole) if end == 0 else (first + j, first + jn, pole))
                if kind == "flat":
                    flat.append(len(faces) - 1)
                    sharp.append((first + j, first + jn))
        return self.add(name, verts, faces, mat, smooth=smooth, sharp=sharp, flat_faces=flat)

    def stripe(self, name, loft, s0, s1, edges, mat, lift=.003, rings=18, columns=8, side="top",
               depth=.004):
        """A raised inlay that follows a loft surface.

        edges(s) returns the (low, high) bounds across the panel: lateral offsets for a
        top stripe, heights for a side panel on the +a flank.
        """
        if not isinstance(loft, Loft):
            loft = Loft(loft)
        verts, faces, sharp = [], [], []

        def surface(s, u):
            sec = loft.section(s)
            lo, hi = edges(s)
            if side == "top":
                a = lo + (hi - lo) * u
                return Vector((sec.v["x"] + a, sec.top_at(a), s))
            b = lo + (hi - lo) * u
            return Vector((sec.v["x"] + sec.side_at(b), b, s))

        def lifted(s, u, amount):
            p = surface(s, u)
            ds = (s1 - s0) * 1e-3
            du = 1e-3
            ps = surface(min(s + ds, s1), u) - surface(max(s - ds, s0), u)
            pu = surface(s, min(u + du, 1.0)) - surface(s, max(u - du, 0.0))
            n = pu.cross(ps) if side == "top" else ps.cross(pu)
            if n.length < 1e-9:
                n = Vector((0.0, 1.0, 0.0)) if side == "top" else Vector((1.0, 0.0, 0.0))
            n.normalize()
            if side == "top" and n.y < 0:
                n = -n
            if side != "top" and n.x < 0:
                n = -n
            q = p + n * amount
            return loft.point(q.x, q.y, q.z)

        grid = []
        for i in range(rings + 1):
            s = s0 + (s1 - s0) * i / rings
            row = []
            for j in range(columns + 1):
                verts.append(lifted(s, j / columns, lift))
                row.append(len(verts) - 1)
            grid.append(row)
        base = []
        for i in range(rings + 1):
            s = s0 + (s1 - s0) * i / rings
            row = []
            for j in (0, columns):
                verts.append(lifted(s, j / columns, -depth))
                row.append(len(verts) - 1)
            base.append(row)
        for i in range(rings):
            for j in range(columns):
                faces.append((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
            # Side walls back into the parent surface.
            faces.append((grid[i][0], grid[i + 1][0], base[i + 1][0], base[i][0]))
            faces.append((grid[i][columns], base[i][1], base[i + 1][1], grid[i + 1][columns]))
            sharp.append((grid[i][0], grid[i + 1][0]))
            sharp.append((grid[i][columns], grid[i + 1][columns]))
        end_rows = []
        for i, row in ((0, grid[0]), (rings, grid[rings])):
            ids = []
            for j in range(columns + 1):
                s = s0 + (s1 - s0) * i / rings
                verts.append(lifted(s, j / columns, -depth))
                ids.append(len(verts) - 1)
            end_rows.append(ids)
            for j in range(columns):
                if i == 0:
                    faces.append((row[j + 1], row[j], ids[j], ids[j + 1]))
                else:
                    faces.append((row[j], row[j + 1], ids[j + 1], ids[j]))
                sharp.append((row[j], row[j + 1]))
        # The grid winds consistently; turn it outward by checking one face against the lift.
        mid = s0 + (s1 - s0) * .5
        outward = lifted(mid, .5, .01) - lifted(mid, .5, 0.0)
        i, j = rings // 2, columns // 2
        p0, p1, p3 = (Vector(verts[v]) for v in (grid[i][j], grid[i][j + 1], grid[i + 1][j]))
        if (p1 - p0).cross(p3 - p0).dot(outward) < 0.0:
            faces = [tuple(reversed(face)) for face in faces]
        return self.add(name, verts, faces, mat, sharp=sharp)

    def text(self, name, label, center, size, mat, basis=None, depth=.0, spacing=1.08,
             resolution=3):
        """Filled lettering; basis is a Blender-space rotation matrix for the text plane.

        Small lettering reads fine at resolution 1 or 2 for a fraction of the triangles.
        """
        curve = bpy.data.curves.new(name, "FONT")
        curve.body = label
        curve.size = size
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.space_character = spacing
        curve.resolution_u = resolution
        curve.extrude = depth
        obj = bpy.data.objects.new(name, curve)
        self.collection.objects.link(obj)
        obj.location = to_blender(center)
        if basis is not None:
            obj.rotation_euler = basis.to_euler()
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        result = bpy.context.object
        return self.adopt(result, name, mat, smooth=False)

    # Export ------------------------------------------------------------------------
    def triangles(self, objects=None):
        total = 0
        for obj in objects or self.parts:
            if obj.type != "MESH":
                continue
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
        return total

    def join(self, object_name=None):
        """A joined copy of every part, with its origin at kart zero."""
        return join_copies(self.parts, object_name or self.name)

    def export(self, path, object_name=None, offset=None):
        """Join a copy of every part, export it as a GLB and report the triangle count."""
        obj = self.join(object_name)
        triangles = export_objects(path, [obj])[0]
        if offset is not None:
            for part in self.parts:
                part.location += Vector(offset)
        return triangles


def join_copies(parts, name):
    """Join duplicates of parts into one object named name; drop unused material slots."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.duplicate()
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    for material_index in reversed(range(len(obj.data.materials))):
        if not any(face.material_index == material_index for face in obj.data.polygons):
            obj.data.materials.pop(index=material_index)
    return obj


def export_objects(path, objects):
    """Export joined objects to one GLB, print their budgets and delete them."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_apply=True)
    counts = []
    for obj in objects:
        obj.data.calc_loop_triangles()
        triangles = len(obj.data.loop_triangles)
        names = [m.name for m in obj.data.materials]
        print(f"{obj.name}: {triangles} triangles, {len(names)} materials: {', '.join(names)}")
        counts.append(triangles)
        bpy.data.objects.remove(obj, do_unlink=True)
    return counts


def catmull_rom(points, steps):
    """Centripetal Catmull-Rom through every point, steps samples per span."""
    if len(points) < 3:
        return points
    ext = [points[0] * 2 - points[1]] + points + [points[-1] * 2 - points[-2]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        t0 = 0.0
        t1 = t0 + max((p1 - p0).length ** .5, 1e-6)
        t2 = t1 + max((p2 - p1).length ** .5, 1e-6)
        t3 = t2 + max((p3 - p2).length ** .5, 1e-6)
        for j in range(steps):
            t = t1 + (t2 - t1) * j / steps
            a1 = p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
            a2 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
            a3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
            b1 = a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
            b2 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
            out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
    out.append(points[-1])
    return out


def fix_winding(obj, outward_hint=None):
    """Flip a closed part whose faces point inward (negative signed volume)."""
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    volume = 0.0
    for face in bm.faces:
        verts = [v.co for v in face.verts]
        for i in range(1, len(verts) - 1):
            volume += verts[0].dot(verts[i].cross(verts[i + 1]))
    if volume < 0.0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        mesh.update()
    bm.free()


def reset_scene(name):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.context.scene.name = name


def save_blend(path, view_distance=6.0):
    bpy.data.orphans_purge(do_recursive=True)
    for area in bpy.context.screen.areas if bpy.context.screen else []:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_distance = view_distance
            area.spaces.active.shading.color_type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)
