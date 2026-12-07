"""Shared fittings for the Campus Circuit kart bodies, built with kit.py.

Every body keeps the same footprint as the race physics: wheels at x = +/-0.79 on axles at
z = -0.81 and 0.82 (radius 0.326), the driver seated at (0, 0.65, -0.226) and the steering
wheel at (0, 0.738, 0.271). Bodywork stays clear of the steered front tires (|x| < 0.50 for
z in [0.46, 1.18] below y = 0.67), the rear tires (|x| <= 0.59 for z in [-1.14, -0.48]) and
the boost jets behind each exhaust tip.

The chrome megaphones end exactly at TIP, where kart.gd starts the boost jets and places an
ExhaustTip marker, so each body bakes its exhausts into its own mesh.

Every kart carries its race number on a cream plate at the tail; karts that share a body
share its number.
"""
from math import cos, pi, sin

from mathutils import Matrix, Vector

import kit
from kit import station as st

# Exhaust tip on the +x side in kart space. kart.gd mirrors it for the second jet.
TIP = Vector((.23, .402, -1.235))
FRONT_AXLE, REAR_AXLE, AXLE_Y, TRACK = .82, -.81, .326, .79

# Blender-space rotation for lettering that faces rearward, reading left to right from behind.
FACING_BACK = Matrix.Rotation(pi, 3, "Z") @ Matrix.Rotation(pi / 2, 3, "X")
# Bfont figures centred on their origin sit this far above it, as a fraction of their size.
FIGURE_RISE = .041


def darker(code, amount):
    """The hex colour Godot's Color.darkened(amount) gives, for the .blend preview."""
    rgb = [int(code[i:i + 2], 16) * (1.0 - amount) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(c):02x}" for c in rgb)


def lighter(code, amount):
    rgb = [int(code[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(c + (255 - c) * amount):02x}" for c in rgb)


class Finish:
    """The material surfaces of one body.

    KartPaint, KartAccent and KartShade are repainted by kart.gd (_mount_bodywork) with the
    garage paint, its pearl trim and its shadow tone; the colours here are previews. Their
    lacquer matches kart.gd, although Godot's glTF import keeps no clear coat.
    """

    def __init__(self, name, paint, accent=None):
        self.paint = kit.material(f"KartPaint_{name}", paint, .30, .35, coat=1.0)
        self.accent = kit.material(f"KartAccent_{name}", accent or lighter(paint, .52), .24, .26, coat=.8)
        self.shade = kit.material(f"KartShade_{name}", darker(paint, .47), .22, .33, coat=.8)
        self.dark = kit.material("Satin Black", "#24272e", .30, .45)
        # The chassis and its underside: a mid grey that still reads when a kart flips over.
        self.under = kit.material("Gunmetal", "#505660", .35, .52)
        # Steel-grey rather than a mirror: tiers without reflections light it by ambient alone.
        self.chrome = kit.material("Chrome", "#c9cdd5", .80, .25)
        self.lamp = kit.material("Headlamp Lens", "#c8edff", 0.0, .18, emission=.7)
        self.tail = kit.material("Tail Lamp Lens", "#ff4a42", 0.0, .28, emission=3.0)
        # Race number plates stay cream on every paint; their figures are in the dark finish.
        self.cream = kit.material("Plate Cream", "#fff3da", 0.0, .40)


def lean_frame(lean, origin):
    """A frame for upright parts: s rises and leans back by lean radians, b points rearward."""
    c, s = cos(lean), sin(lean)
    return kit.Frame(((1.0, 0.0, 0.0), (0.0, -s, -c), (0.0, c, -s)), origin)


def fin_frame(origin, cant=0.0):
    """A frame for an upright fin on the +x side: s rises and cants outboard by cant radians,
    a points outboard (the fin's thickness) and b points rearward (its chord)."""
    c, s = cos(cant), sin(cant)
    return kit.Frame(((c, -s, 0.0), (0.0, 0.0, -1.0), (s, c, 0.0)), origin)


def plate(kart, name, center, size, mat, radius=.005, exponent=.3, k=2):
    """A thin soft-cornered plate: an rbox whose ends are single chamfers."""
    sx, sy, sz = size
    stations = [
        st(-sz * .5 + radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
        st(sz * .5 - radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
    ]
    return kart.loft(name, stations, mat, frame=kit.rotation_frame(origin=center), rings=1, k=k,
                     caps=("round", "round"), cap_size=(radius, radius), cap_rings=1)


def axis_basis(normal):
    """A right-handed (a, b, s) basis whose s axis is normal."""
    s = Vector(normal).normalized()
    a = s.orthogonal().normalized()
    b = s.cross(a)
    return tuple(a), tuple(b), tuple(s)


def megaphones(kart, f, start=-.86, flare=.100, bore=.0745, segments=24, mat=None):
    """Flared exhausts on both sides. The lip face ends exactly on TIP.

    The bore is dark and stops 3 cm inside the lip, ahead of where the boost jet begins.
    """
    end = -TIP.z
    h0 = -start
    shell = [
        (0.0, h0 - .012), (.042, h0 - .006), (.050, h0 + .020), (.055, end - .240),
        (.066, end - .150), (.082, end - .075), (flare - .002, end - .022),
        (flare, end - .010), (flare - .005, end), (bore + .005, end), (bore, end - .010),
    ]
    centre = (TIP.x, TIP.y, 0.0)
    pipe = kart.lathe("Exhaust megaphone", shell, mat or f.chrome, centre, "-z", segments)
    inner = kart.lathe("Exhaust bore", [(bore, end - .010), (bore - .001, end - .030),
                                         (0.0, end - .030)], f.dark, centre, "-z", segments)
    return [pipe, inner, kart.mirror(pipe), kart.mirror(inner)]


def round_lamp(kart, name, centre, normal, radius, f, lens=None, housing=None, depth=.06,
               segments=16, bezel=None):
    """A round lamp: optional bullet housing, a rolled bezel and a domed lens along normal."""
    frame = axis_basis(normal)
    r = radius
    parts = []
    if housing is not None:
        parts.append(kart.lathe(f"{name} housing", [
            (0.0, -depth), (r * .62, -depth * .95), (r * 1.06, -depth * .66),
            (r * 1.24, -depth * .24), (r * 1.23, -.004),
        ], housing, centre, frame, segments))
    parts.append(kart.lathe(f"{name} bezel", [
        (r * 1.23, -.006), (r * 1.26, .004), (r * 1.13, .012), (r * .98, .004),
    ], bezel or f.chrome, centre, frame, segments))
    parts.append(kart.lathe(f"{name} lens", [
        (r * .98, .004), (r * .66, .013), (0.0, .017),
    ], lens or f.lamp, centre, frame, segments))
    return parts


def floor_tub(kart, f, front=1.28, rear=-1.18, skirt=.64, rings=10):
    """The gunmetal chassis tray under every body, with a ladder frame along its belly.

    Between the axles the tray widens into side skirts. It stays inside the rear tires
    (|x| < .59 behind z = -.44) and the steering sweep of the front tires (|x| < .50 ahead
    of z = .42), and drops below the exhaust flares at the back.
    """
    return [kart.loft("Chassis tray", [
        st(rear, .36, .175, .27, et=.35, eb=.35),
        st(-.95, .45, .165, .30, et=.35, eb=.35),
        st(-.52, .50, .16, .31, et=.35, eb=.35),
        st(-.38, skirt, .16, .31, et=.35, eb=.35),
        st(.28, skirt, .16, .31, et=.35, eb=.35),
        st(.43, .47, .16, .31, et=.35, eb=.35),
        st(.95, .37, .165, .31, et=.35, eb=.35),
        st(front, .25, .18, .30, et=.35, eb=.35),
    ], f.under, rings=rings, k=4, caps=("round", "round"), cap_size=(.03, .03), cap_rings=2)
    ] + ladder_frame(kart, f, front - .16, rear + .13)


def ladder_frame(kart, f, front, rear, x=.25, y=.158):
    """Frame rails and axle cross members half sunk into the belly, so a flipped kart
    shows a chassis instead of a flat pan."""
    rail = kart.tube("Frame rail", [(x, y, rear), (x, y, front)], .02, f.dark, sides=6,
                     caps=("round", "round"), cap_rings=2, smooth_path=False)
    parts = [rail, kart.mirror(rail)]
    for name, z, reach in (("Front cross member", FRONT_AXLE, .40), ("Rear cross member", REAR_AXLE, .44)):
        parts.append(kart.tube(name, [(-reach, y - .002, z), (reach, y - .002, z)], .022, f.dark,
                               sides=6, caps=("round", "round"), cap_rings=2, smooth_path=False))
    return parts


def axles(kart, f, front_reach=.71, rear_reach=.71, hub=None):
    """Axle beams that run into each hub (the front stubs stay inside the steering arc)."""
    parts = [
        kart.tube("Front axle", [(-front_reach, AXLE_Y, FRONT_AXLE), (front_reach, AXLE_Y, FRONT_AXLE)],
                  .024, f.dark, sides=10, caps=("round", "round"), cap_rings=2, smooth_path=False),
        kart.tube("Rear axle", [(-rear_reach, AXLE_Y, REAR_AXLE), (rear_reach, AXLE_Y, REAR_AXLE)],
                  .030, f.dark, sides=10, caps=("round", "round"), cap_rings=2, smooth_path=False),
    ]
    carrier = kart.lathe("Rear hub carrier", [
        (0.0, .52), (.048, .523), (.057, .545), (.055, .60), (0.0, .617),
    ], hub or f.chrome, (0.0, AXLE_Y, REAR_AXLE), "x", 14)
    return parts + [carrier, kart.mirror(carrier)]


def bucket_seat(kart, f, front=-.535, base=.53, lean=.19, width=.23, height=.235, shell=None,
                k=5):
    """A sculpted bucket: cushion, padded backrest and a rounded shell behind it.

    The back stays low and narrows toward the top (shell top near y = .83), so the chase
    camera sees the driver's shoulders and torso above it. The shell is in the paint and
    pearl piping outlines it, so the back reads against dark suits on any paint. The
    cushion and pad sit under and behind the driver, so they take one smoothing step less
    than the shell.
    """
    shell = shell or f.paint
    parts = [kart.loft("Seat cushion", [
        st(-.52, width * .92, .46, .578, et=.38, eb=.3),
        st(-.16, width * .95, .46, .578, et=.38, eb=.3),
        st(.04, width * .84, .47, .555, et=.38, eb=.3),
    ], f.shade, rings=3, k=3, caps=("round", "round"), cap_size=(.03, .03), cap_rings=2)]
    origin = (0.0, base, front - .045 * cos(lean))
    frame = lean_frame(lean, origin)
    parts.append(kart.loft("Seat back pad", kit.Loft([
        st(0.0, width * 1.0, -.045, .04, et=.45, eb=.62),
        st(height * .5, width * 1.0, -.05, .04, et=.45, eb=.62),
        st(height, width * .86, -.045, .04, et=.45, eb=.62),
    ], frame), f.shade, rings=3, k=k - 1, caps=("round", "dome"), cap_size=(.02, .06),
        cap_rings=3))
    back = kit.Loft([
        st(-.02, width * 1.07, -.024, .085, et=.40, eb=.42),
        st(height * .5, width * 1.08, -.028, .095, et=.40, eb=.42),
        st(height, width * .93, -.024, .085, et=.40, eb=.42),
    ], frame)
    parts.append(kart.loft("Seat shell", back, shell, rings=3, k=k, caps=("round", "dome"),
                           cap_size=(.02, .07), cap_rings=3))
    parts.append(seat_piping(kart, f, back, .07))
    parts.append(kart.rbox("Seat base", (0.0, .39, -.25), (.50, .16, .56), f.dark, k=2))
    return parts


def seat_piping(kart, f, back, dome, lift=.05, radius=.01):
    """Pearl piping, 0.02 m thick, around the seat shell's outline as seen from behind.

    It climbs both sides along the widest line of the shell from s = lift and arcs over its
    dome cap, sitting just proud of the edge so it reads as a bead.
    """
    proud = radius * .4

    def edge(s, side):
        v = back.values(s)
        return back.point(side * (v["hw"] + proud), v["y0"] + (v["y1"] - v["y0"]) * v["belt"], s)

    top = back.values(back.s1)
    centre = top["y0"] + (top["y1"] - top["y0"]) * top["belt"]
    middle = (lift + back.s1) * .5
    arc = [back.point((top["hw"] + proud) * cos(t), centre, back.s1 + (dome + proud) * sin(t))
           for t in (pi * (1.0 - i / 4.0) for i in range(5))]
    points = [edge(lift, -1.0), edge(middle, -1.0)] + arc + [edge(middle, 1.0), edge(lift, 1.0)]
    return kart.tube("Seat piping", points, radius, f.accent, sides=6, steps=2, cap_rings=2)


def valance(kart, f, front=-1.0, rear=-1.27, width=.10, top=.43):
    """A dark centre valance between the exhausts, clear of both boost jets."""
    return kart.loft("Rear valance", [
        st(front, width * .8, .19, top - .03, et=.4, eb=.3),
        st(rear + .06, width, .18, top, et=.4, eb=.3),
        st(rear, width * .96, .185, top - .01, et=.4, eb=.3),
    ], f.dark, rings=2, k=3, caps=("round", "round"), cap_size=(.02, .02), cap_rings=2)


def tail_lamp(kart, f, name, centre, size, housing=None):
    """A rounded rectangular tail lamp sitting proud of a housing, facing rearward.

    The housing frames the lens with a dark border at least 1.5 cm wide.
    """
    x, y, z = centre
    w, h, d = size
    return [plate(kart, f"{name} housing", (x, y, z + .012), (w + .03, h + .03, d + .02),
                  housing or f.dark, radius=.008),
            plate(kart, f"{name} lens", (x, y, z - .004), (w, h, d), f.tail, radius=.006)]


def number_plate(kart, f, centre, number, size=(.26, .12), depth=.012, figures=.12, k=3):
    """A cream race plate facing rearward, its number in dark figures 1 mm proud of it."""
    x, y, z = centre
    w, h = size
    # The rounded edge may take at most the plate's depth less a 4 mm flat band.
    radius = min(.008, depth * .5 - .002)
    return [plate(kart, "Number plate", centre, (w, h, depth), f.cream, radius=radius, k=k),
            kart.text("Number plate figures", number,
                      (x, y - FIGURE_RISE * figures, z - depth * .5 - .001), figures, f.dark,
                      basis=FACING_BACK, resolution=2)]


def flank_figures(kart, f, loft, s, b, number, size, lift=.0075):
    """A race number standing upright on both flanks of a side loft (default frame).

    The figures lie in the panel's tangent plane at (s, b) on the +x flank, lifted clear of
    the inlays there, and read front to back on each side; the -x copy is built rather
    than mirrored so that it does not read backwards.
    """
    def surface(s, b):
        sec = loft.section(s)
        return Vector((sec.v["x"] + sec.side_at(b), b, s))

    p = surface(s, b)
    normal = (surface(s + .002, b) - surface(s - .002, b)).cross(
        surface(s, b + .002) - surface(s, b - .002))
    if normal.x < 0.0:
        normal = -normal
    normal.normalize()
    parts = []
    for side in (1.0, -1.0):
        n = Vector((normal.x * side, normal.y, normal.z))
        up = Vector((0.0, 1.0, 0.0))
        up = (up - n * up.dot(n)).normalized()
        right = up.cross(n)
        centre = Vector((p.x * side, p.y, p.z)) + n * lift - up * (FIGURE_RISE * size)
        basis = Matrix((kit.to_blender(right), kit.to_blender(up), kit.to_blender(n))).transposed()
        parts.append(kart.text("Flank figures", number, tuple(centre), size, f.dark, basis=basis,
                               resolution=2))
    return parts


def race_roundel(kart, f, loft, s, b, number, ring=.090, disc=.064, figures=.085):
    """A shadow-toned ring round a pearl disc pressed onto both flanks of a side loft, with
    the race number standing on the disc."""
    def edges(r):
        def at(t):
            h = max(r * r - (t - s) ** 2, 0.0) ** .5
            return b - h, b + h
        return at

    parts = list(kart.pair(kart.stripe, "Roundel ring", loft, s - ring + .002, s + ring - .002,
                           edges(ring), f.shade, rings=12, columns=2, side="side", lift=.003))
    parts += kart.pair(kart.stripe, "Roundel", loft, s - disc + .001, s + disc - .001, edges(disc),
                       f.accent, rings=10, columns=2, side="side", lift=.0055)
    return parts + flank_figures(kart, f, loft, s, b, number, figures)
