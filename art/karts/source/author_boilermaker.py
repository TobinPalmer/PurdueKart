"""Build the Boilermaker Xtra Special and export its Godot bodywork.

Run from the repository root (Blender 5.2 or newer):
  blender -b --factory-startup --python art/karts/source/author_boilermaker.py [-- --parts]

An original steam-locomotive roadster modelled with kit.py and the shared fittings in
body_parts.py: a black enamel boiler hood with brass bands and handrails, a copper-capped
stack and a brass steam dome, a smokebox face with a big warm headlamp and an 01 plate, a
slatted cowcatcher, gold side tanks with XTRA SPECIAL maker plates and a gold coal tender
over brass megaphones that end at the boost jets. It exports as one mesh with nine
surfaces; --parts lists the triangle cost of each part.
"""
import random
import sys
from math import pi
from pathlib import Path

from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import kit  # noqa: E402
from body_parts import (Finish, axles, bucket_seat, floor_tub, megaphones, round_lamp,  # noqa: E402
                        valance)
from kit import station as st  # noqa: E402

ROOT = HERE.parent
NAME = "boilermaker-xtra-special"
PAINT, ACCENT = "#ba9049", "#ede3ca"
BOILER_Y, BOILER_R, SMOKEBOX_R = .49, .228, .250
# Where the cowl's loft hands over to the plain boiler barrel, under a brass band.
BARREL_START = .58

# Blender-space rotations for lettering that faces forward, backward or out of a flank.
FACING_FORWARD = Matrix.Rotation(pi / 2, 3, "X")
FACING_BACK = Matrix.Rotation(pi, 3, "Z") @ Matrix.Rotation(pi / 2, 3, "X")

# A unit icosahedron: twenty flat facets make a convincing lump of anthracite.
_PHI = (1.0 + 5.0 ** .5) * .5
ICOSAHEDRON_VERTS = [
    (-1, _PHI, 0), (1, _PHI, 0), (-1, -_PHI, 0), (1, -_PHI, 0),
    (0, -1, _PHI), (0, 1, _PHI), (0, -1, -_PHI), (0, 1, -_PHI),
    (_PHI, 0, -1), (_PHI, 0, 1), (-_PHI, 0, -1), (-_PHI, 0, 1),
]
ICOSAHEDRON_FACES = [
    (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
    (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
    (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
    (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
]


def facing_side(side):
    return Matrix(((0, 0, side), (side, 0, 0), (0, 1, 0)))


def finish():
    """Locomotive livery: black enamel and brass stand in for satin black and chrome."""
    f = Finish(NAME, PAINT, ACCENT)
    f.dark = kit.material("Black Enamel", "#242627", .25, .30, coat=.55)
    f.chrome = kit.material("Brass", "#cda866", .85, .28)
    f.copper = kit.material("Copper", "#a35d36", .80, .34)
    f.lamp = kit.material("Warm Lamp Lens", "#fbdb9f", 0.0, .18, emission=.8)
    return f


def plate(kart, name, center, size, mat, radius=.005, exponent=.3):
    """A thin soft-cornered plate: an rbox whose ends are single chamfers."""
    sx, sy, sz = size
    stations = [
        st(-sz * .5 + radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
        st(sz * .5 - radius, sx * .5, -sy * .5, sy * .5, et=exponent, eb=exponent),
    ]
    return kart.loft(name, stations, mat, frame=kit.rotation_frame(origin=center), rings=1, k=2,
                     caps=("round", "round"), cap_size=(radius, radius), cap_rings=1)


def boiler(kart, f):
    """A cowl over the driver's legs that rounds into a banded boiler and smokebox."""
    round_section = dict(et=1.0, eb=1.0, belt=.5)
    circle = (BOILER_R, BOILER_Y - BOILER_R, BOILER_Y + BOILER_R)
    kart.loft("Boiler cowl", [
        st(.00, .335, .30, .590, et=.55, eb=.40, belt=.42),
        st(.24, .305, .29, .650, et=.72, eb=.55, belt=.45),
        st(.52, *circle, **round_section),
        st(BARREL_START, *circle, **round_section),
    ], f.dark, rings=5, k=7, caps=("round", "none"), cap_size=(.045, None), cap_rings=3)
    axis = (0.0, BOILER_Y, 0.0)
    kart.lathe("Boiler barrel", [(BOILER_R, BARREL_START), (BOILER_R, 1.09)], f.dark, axis, "z", 28)
    r = SMOKEBOX_R
    # The smokebox is open at the back: its brass ring closes the step down to the barrel.
    kart.lathe("Smokebox", [(r, 1.075), (r, 1.292), (.215, 1.306), (.12, 1.325), (0.0, 1.331)],
               f.dark, axis, "z", 28)
    kart.lathe("Smokebox ring", [(.226, 1.064), (r + .007, 1.084), (r, 1.104)], f.chrome, axis,
               "z", 28)
    kart.lathe("Smokebox door rim", [(r, 1.288), (r + .002, 1.304), (.226, 1.318), (.196, 1.314)],
               f.chrome, axis, "z", 28)
    for z in (BARREL_START, .845):
        kart.lathe("Boiler band", [(BOILER_R - .002, z - .016), (BOILER_R + .006, z),
                                   (BOILER_R - .002, z + .016)], f.chrome, axis, "z", 28)

    # Headlamp can on the smokebox door with the engine number above it.
    round_lamp(kart, "Headlamp", (0.0, BOILER_Y, 1.385), (0.0, 0.0, 1.0), .085, f,
               housing=f.paint, depth=.07, segments=24)
    plate(kart, "Number plate", (0.0, .655, 1.322), (.13, .052, .014), f.chrome, radius=.006)
    kart.text("Number plate figures", "01", (0.0, .655, 1.3305), .042, f.dark,
              basis=FACING_FORWARD, resolution=3)

    # Copper-capped stack, a gold sand dome and a brass steam dome along the crown.
    stack_at = (0.0, 0.0, 1.17)
    kart.lathe("Stack", [(.072, .70), (.060, .76), (.058, .81), (.068, .868)], f.dark, stack_at,
               "y", 16)
    kart.lathe("Stack cap", [(.066, .860), (.082, .885), (.084, .908), (.072, .920), (.058, .912)],
               f.copper, stack_at, "y", 16)
    kart.lathe("Stack bore", [(.0585, .912), (.056, .890), (0.0, .880)], f.dark, stack_at, "y", 16)
    kart.lathe("Sand dome", [(.078, .69), (.074, .735), (.058, .762), (.030, .777), (0.0, .780)],
               f.paint, (0.0, 0.0, .95), "y", 16)
    kart.lathe("Steam dome", [(.092, .69), (.088, .745), (.068, .785), (.036, .804), (0.0, .808)],
               f.chrome, (0.0, 0.0, .70), "y", 16)

    # Brass handrails on stanchions along both flanks of the boiler.
    rail = kart.tube("Boiler handrail", [(.252, .62, .56), (.252, .62, 1.04)], .009, f.chrome,
                     sides=6, caps=("round", "round"), cap_rings=2, smooth_path=False)
    kart.mirror(rail)
    for z in (.62, .80, 1.00):
        post = kart.tube("Handrail stanchion", [(.17, .62, z), (.252, .62, z)], .006, f.chrome,
                         sides=6, caps=("none", "none"), smooth_path=False)
        kart.mirror(post)


def running_gear(kart, f):
    """Steam cylinders on a saddle under the smokebox, fed by copper steam pipes."""
    kart.rbox("Cylinder saddle", (0.0, .37, 1.06), (.62, .12, .19), f.dark, k=2, exponent=.3)
    at = (.36, .37, 0.0)
    cylinder = kart.lathe("Steam cylinder", [(0.0, .935), (.064, .938), (.078, .958),
                                             (.078, 1.165)], f.dark, at, "z", 16)
    cover = kart.lathe("Cylinder cover", [(.078, 1.160), (.083, 1.174), (.058, 1.195),
                                          (0.0, 1.200)], f.chrome, at, "z", 16)
    pipe = kart.tube("Steam pipe", [(.16, .66, 1.16), (.25, .64, 1.14), (.33, .56, 1.10),
                                    (.36, .44, 1.08)], .021, f.copper, sides=8, steps=2,
                     caps=("none", "none"))
    for part in (cylinder, cover, pipe):
        kart.mirror(part)


def pilot(kart, f):
    """A slatted cowcatcher under a gold buffer beam with two marker lamps."""
    wedge = kit.Loft([
        st(1.24, .42, .17, .36, et=.45, eb=.30, belt=.30),
        st(1.36, .33, .17, .30, et=.45, eb=.30, belt=.30),
        st(1.46, .19, .17, .235, et=.45, eb=.30, belt=.30),
        st(1.52, .07, .175, .205, et=.45, eb=.30, belt=.30),
    ])
    kart.loft("Cowcatcher", wedge, f.dark, rings=4, k=4, caps=("round", "dome"),
              cap_size=(.02, .03), cap_rings=2)

    def slat(u):
        return lambda s: (u * wedge.values(s)["hw"] - .016, u * wedge.values(s)["hw"] + .016)

    for u in (-.78, -.52, -.26, 0.0, .26, .52, .78):
        kart.stripe("Cowcatcher slat", wedge, 1.25, 1.50, slat(u), f.chrome, rings=4, columns=1,
                    lift=.010)
    kart.rbox("Buffer beam", (0.0, .40, 1.30), (.94, .10, .08), f.paint, k=2, exponent=.3,
              radius=.02)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Marker lamp", (side * .39, .49, 1.31), (0.0, 0.0, 1.0), .038, f,
                   housing=f.dark, depth=.06, segments=10)


def side_tanks(kart, f):
    """Gold water tanks flanking the cab, lined in cream over a black skirt."""
    tank = kit.Loft([
        st(-.40, .150, .305, .545, x=.525, et=.35, eb=.45, belt=.38),
        st(-.32, .170, .300, .580, x=.525, et=.35, eb=.45, belt=.38),
        st(.26, .170, .300, .580, x=.525, et=.35, eb=.45, belt=.38),
        st(.36, .145, .305, .550, x=.520, et=.35, eb=.45, belt=.38),
    ])
    kart.pair(kart.loft, "Side tank", tank, f.paint, rings=4, k=5, caps=("round", "round"),
              cap_size=(.04, .04), cap_rings=2)
    kart.pair(kart.stripe, "Tank skirt", tank, -.38, .34, lambda s: (.312, .392), f.dark,
              rings=8, columns=2, side="side", lift=.003)
    kart.pair(kart.stripe, "Tank lining", tank, -.36, .32, lambda s: (.402, .416), f.accent,
              rings=8, columns=1, side="side", lift=.003)
    for side in (-1.0, 1.0):
        plate(kart, "Maker plate", (side * .697, .478, -.03), (.02, .082, .40), f.dark,
              radius=.008)
        kart.text("Maker plate lettering", "XTRA SPECIAL", (side * .7095, .478, -.03), .043,
                  f.chrome, basis=facing_side(side), resolution=1)


def coal_lumps(kart, f, heap, seed=11):
    """Faceted anthracite lumps half sunk into the heap's crown."""
    rng = random.Random(seed)
    spots = [(x, z) for z in (-1.10, -1.005, -.91) for x in (-.21, -.07, .07, .21)]
    spots += [(-.0, -1.06), (.0, -.955)]
    lumps = []
    for x, z in spots:
        x += rng.uniform(-.03, .03)
        z += rng.uniform(-.02, .02)
        r = rng.uniform(.045, .064)
        scale = Vector((r * rng.uniform(.9, 1.15), r * rng.uniform(.6, .8), r * rng.uniform(.9, 1.15)))
        turn = Euler((rng.uniform(0, pi), rng.uniform(0, pi), rng.uniform(0, pi))).to_matrix()
        top = heap.section(z).top_at(x)
        centre = Vector((x, top - scale.y * .4, z))
        verts = [centre + turn @ (Vector(v).normalized() * scale) for v in ICOSAHEDRON_VERTS]
        faces = []
        for face in ICOSAHEDRON_FACES:
            a, b, c = (verts[i] for i in face)
            outward = (b - a).cross(c - a).dot((a + b + c) / 3.0 - centre) > 0.0
            faces.append(face if outward else tuple(reversed(face)))
        lumps.append(kart.add("Coal lump", [tuple(v) for v in verts], faces, f.dark, smooth=False))
    return lumps


def tender(kart, f):
    """A gold coal tender over the exhausts, with brass-bezel tail lamps and an 01 plate."""
    body = kit.Loft([
        st(-1.26, .420, .535, .745, et=.35, eb=.45, belt=.40),
        st(-1.18, .440, .530, .760, et=.35, eb=.45, belt=.40),
        st(-.86, .440, .530, .760, et=.35, eb=.45, belt=.40),
        st(-.78, .410, .535, .745, et=.35, eb=.45, belt=.40),
    ])
    kart.loft("Tender", body, f.paint, rings=4, k=5, caps=("round", "round"),
              cap_size=(.03, .035), cap_rings=2)
    kart.pair(kart.stripe, "Tender lining", body, -1.22, -.82, lambda s: (.600, .614), f.accent,
              rings=6, columns=1, side="side", lift=.003)
    heap = kit.Loft([
        st(-1.17, .31, .70, .778, et=.9, eb=.5),
        st(-1.03, .34, .70, .792, et=.9, eb=.5),
        st(-.85, .31, .70, .770, et=.9, eb=.5),
    ])
    kart.loft("Coal heap", heap, f.dark, rings=3, k=4, caps=("dome", "dome"), cap_size=(.04, .04),
              cap_rings=2)
    coal_lumps(kart, f, heap)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Tail lamp", (side * .30, .645, -1.292), (0.0, 0.0, -1.0), .05, f,
                   lens=f.tail, segments=16)
    plate(kart, "Tender plate", (0.0, .645, -1.294), (.15, .066, .014), f.chrome)
    kart.text("Tender plate figures", "01", (0.0, .645, -1.3015), .046, f.dark, basis=FACING_BACK,
              resolution=3)


def build(kart, f):
    floor_tub(kart, f)
    boiler(kart, f)
    running_gear(kart, f)
    pilot(kart, f)
    side_tanks(kart, f)
    bucket_seat(kart, f)
    tender(kart, f)
    megaphones(kart, f)
    valance(kart, f)
    axles(kart, f)


def report_parts(kart):
    """With --parts, list the triangle cost of each named part, largest first."""
    if "--parts" not in sys.argv:
        return
    costs = {}
    for part in kart.parts:
        name = part.name.split(".")[0]
        costs[name] = costs.get(name, 0) + kart.triangles([part])
    for name, count in sorted(costs.items(), key=lambda item: -item[1]):
        print(f"  {count:6d}  {name}")


def main():
    kit.reset_scene("Boilermaker Xtra Special")
    kart = kit.Kart(NAME)
    build(kart, finish())
    report_parts(kart)
    kart.export(ROOT / f"{NAME}.glb", "BoilermakerXtraSpecial")
    kit.save_blend(HERE / f"{NAME}.blend", 5.0)


if __name__ == "__main__":
    main()
