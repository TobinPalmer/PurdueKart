"""Build the Campus Circuit kart bodies and export one Godot-ready GLB per body.

Run from the repository root (Blender 5.2 or newer):
  blender -b --factory-startup --python art/karts/source/author_bodies.py [-- --only=gold-rush]

Bodies in BUILDERS are modelled with kit.py and the shared fittings in body_parts.py:
smooth lofted panels, a sculpted bucket seat, chrome megaphones that end at the boost jets,
lamps with rolled bezels and a gunmetal chassis tray with a ladder frame. Each exports as one
mesh with at most eight surfaces. Designs not yet in BUILDERS still come from the legacy Body
class below until they are rebuilt.
`--only` rebuilds and exports the listed bodies without saving kart-bodies.blend.
"""
import sys
from math import copysign, cos, pi, sin
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import kit  # noqa: E402
from body_parts import (Finish, axles, bucket_seat, fin_frame, floor_tub, megaphones,  # noqa: E402
                        plate, round_lamp, tail_lamp, valance)
from kit import station as st  # noqa: E402

ROOT = HERE.parent
ORDER = ("gold-rush", "riptide", "redline", "afterglow", "limewire", "silver-arrow")


def build_gold_rush(kart, f):
    """Gold Rush: a hot-rod roadster with a striped wedge nose, bug-eye lamps on a tube
    bumper, sponson pods, an exposed chrome-dressed engine, a split ducktail and megaphones."""
    floor_tub(kart, f)
    cowl = kit.Loft([
        st(.02, .40, .27, .640, et=.46, eb=.30, belt=.40),
        st(.22, .44, .27, .705, et=.46, eb=.30, belt=.40),
        st(.45, .45, .27, .700, et=.47, eb=.30, belt=.40),
        st(.70, .41, .27, .640, et=.49, eb=.30, belt=.41),
        st(.95, .35, .27, .555, et=.52, eb=.30, belt=.42),
        st(1.18, .28, .265, .480, et=.56, eb=.30, belt=.44),
        st(1.36, .21, .26, .420, et=.60, eb=.30, belt=.46),
        st(1.47, .15, .26, .385, et=.64, eb=.30, belt=.48),
    ])
    kart.loft("Nose cowl", cowl, f.paint, rings=12, k=6, caps=("round", "dome"),
              cap_size=(.035, .055), cap_rings=3)
    kart.stripe("Nose stripe", cowl, .08, 1.44,
                lambda s: (-(.10 - .055 * (s - .08) / 1.36), .10 - .055 * (s - .08) / 1.36),
                f.accent, rings=14, columns=3, lift=.004)

    # Chrome tube bumper sweeping back to a pair of bug-eye lamps; its middle runs into the nose.
    across = kit.Frame("x")
    kart.loft("Front bumper", kit.Loft([
        st(-.50, .054, .207, .313, x=-1.290),
        st(-.36, .060, .199, .315, x=-1.350),
        st(0.0, .064, .192, .312, x=-1.430),
        st(.36, .060, .199, .315, x=-1.350),
        st(.50, .054, .207, .313, x=-1.290),
    ], across), f.chrome, rings=10, k=4, caps=("round", "round"), cap_size=(.03, .03), cap_rings=2)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Headlamp", (side * .465, .356, 1.335), (side * .10, .06, 1.0), .064, f,
                   housing=f.paint, depth=.15)

    pod = kit.Loft([
        st(-.42, .11, .25, .470, x=.545, et=.40, eb=.35, belt=.40),
        st(-.32, .150, .235, .530, x=.545, et=.40, eb=.35, belt=.40),
        st(-.02, .165, .230, .545, x=.540, et=.40, eb=.35, belt=.40),
        st(.24, .150, .235, .530, x=.535, et=.40, eb=.35, belt=.40),
        st(.38, .115, .250, .490, x=.530, et=.40, eb=.35, belt=.40),
    ])
    kart.pair(kart.loft, "Side pod", pod, f.paint, rings=7, k=4, caps=("dome", "round"),
              cap_size=(.06, .025), cap_rings=3)
    kart.pair(kart.stripe, "Pod flank", pod, -.36, .34, lambda s: (.290, .405), f.accent,
              rings=8, columns=2, side="side", lift=.003)
    intake = kart.rbox("Pod intake", (.530, .372, .405), (.165, .150, .03), f.dark, k=2,
                       exponent=.3, radius=.012)
    kart.mirror(intake)

    bucket_seat(kart, f)

    # Exposed engine: a dark block under a chrome supercharger and a paint scoop, kept low
    # enough that the chase camera still sees the driver over the seat.
    kart.rbox("Engine block", (0.0, .46, -.80), (.34, .20, .36), f.dark, k=3)
    kart.rbox("Blower case", (0.0, .615, -.86), (.22, .11, .26), f.chrome, k=2, exponent=.35)
    kart.rbox("Blower scoop", (0.0, .705, -.865), (.15, .085, .21), f.paint, k=2, exponent=.3,
              pitch=-.10)
    kart.rbox("Scoop mouth", (0.0, .706, -.755), (.115, .052, .02), f.dark, k=2, exponent=.25,
              pitch=-.10)
    header = kart.tube("Exhaust header", [(.15, .47, -.70), (.205, .445, -.77), (.23, .405, -.875)],
                       .03, f.chrome, sides=8, steps=3, caps=("round", "none"), cap_rings=2)
    kart.mirror(header)

    # Split ducktail: two paint quarters kick up over the exhausts, tied by a lamp bridge.
    quarter = kit.Loft([
        st(-.50, .075, .50, .580, x=.40, et=.45, eb=.35, belt=.35),
        st(-.62, .110, .50, .620, x=.40, et=.45, eb=.35, belt=.35),
        st(-.85, .135, .51, .655, x=.40, et=.45, eb=.35, belt=.35),
        st(-1.05, .145, .52, .700, x=.40, et=.45, eb=.35, belt=.35),
        st(-1.20, .140, .53, .730, x=.40, et=.45, eb=.35, belt=.35),
    ])
    kart.pair(kart.loft, "Ducktail quarter", quarter, f.paint, rings=6, k=4,
              caps=("round", "dome"), cap_size=(.02, .06), cap_rings=3)
    kart.pair(kart.stripe, "Ducktail flash", quarter, -1.18, -.60,
              lambda s: (-.035, .035), f.accent, rings=8, columns=2, lift=.003)
    kart.loft("Tail bridge", kit.Loft([
        st(-.54, .065, .550, .655, x=1.200, et=.45, eb=.40),
        st(-.30, .075, .545, .675, x=1.195, et=.45, eb=.40),
        st(0.0, .075, .545, .680, x=1.195, et=.45, eb=.40),
        st(.30, .075, .545, .675, x=1.195, et=.45, eb=.40),
        st(.54, .065, .550, .655, x=1.200, et=.45, eb=.40),
    ], across), f.dark, rings=8, k=4, caps=("round", "round"), cap_size=(.03, .03), cap_rings=2)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Tail lamp", (side * .40, .612, -1.27), (0.0, 0.0, -1.0), .052, f,
                   lens=f.tail, housing=f.chrome, depth=.07)
    megaphones(kart, f, flare=.108)
    valance(kart, f)
    axles(kart, f)


def build_riptide(kart, f):
    """Riptide: a jet-boat roadster. A paint deck overhangs a deep-toned V hull that lifts
    into the bow, sponsons ride between the wheels, swept twin fins rise from a louvred
    engine hatch, a jet nozzle sits between the megaphones and a hydrofoil spans the nose."""
    floor_tub(kart, f)
    deck = kit.Loft([
        st(.00, .40, .50, .645, et=.42, eb=.30, belt=.25),
        st(.25, .44, .50, .700, et=.42, eb=.30, belt=.25),
        st(.50, .455, .49, .700, et=.44, eb=.30, belt=.25),
        st(.80, .43, .47, .655, et=.46, eb=.30, belt=.25),
        st(1.05, .38, .45, .605, et=.48, eb=.30, belt=.25),
        st(1.28, .29, .43, .555, et=.52, eb=.30, belt=.25),
        st(1.44, .18, .415, .515, et=.56, eb=.30, belt=.25),
        st(1.53, .08, .41, .480, et=.60, eb=.30, belt=.25),
    ])
    kart.loft("Bow deck", deck, f.paint, rings=12, k=6, caps=("round", "dome"),
              cap_size=(.03, .03), cap_rings=3)
    # The hull sits just inside the deck's lip, so the two tones break on a shadow line.
    kart.loft("Bow hull", [
        st(.00, .385, .25, .53, et=.40, eb=1.30, belt=.86),
        st(.50, .44, .25, .52, et=.40, eb=1.30, belt=.86),
        st(.80, .415, .26, .50, et=.40, eb=1.30, belt=.86),
        st(1.05, .365, .28, .48, et=.40, eb=1.30, belt=.86),
        st(1.28, .275, .31, .46, et=.40, eb=1.30, belt=.86),
        st(1.44, .165, .345, .445, et=.40, eb=1.30, belt=.86),
        st(1.52, .07, .37, .435, et=.40, eb=1.30, belt=.86),
    ], f.shade, rings=10, k=5, caps=("round", "dome"), cap_size=(.02, .02), cap_rings=2)
    kart.pair(kart.stripe, "Deck stripe", deck, .06, 1.40,
              lambda s: (.20 - .12 * s / 1.4, .245 - .13 * s / 1.4), f.accent, rings=12, columns=2,
              lift=.003)
    round_lamp(kart, "Searchlight", (0.0, .60, 1.22), (0.0, .06, 1.0), .05, f, housing=f.chrome,
               depth=.12)
    for side, lens in ((-1.0, f.tail), (1.0, f.lamp)):
        round_lamp(kart, "Running light", (side * .382, .545, 1.10), (side, .15, .45), .03, f,
                   lens=lens, segments=12)

    gunwale = kit.Loft([
        st(-.74, .115, .40, .585, x=.47, et=.40, eb=.40, belt=.45),
        st(-.45, .13, .40, .600, x=.47, et=.40, eb=.40, belt=.45),
        st(-.10, .13, .41, .615, x=.45, et=.40, eb=.40, belt=.45),
        st(.12, .12, .43, .630, x=.41, et=.40, eb=.40, belt=.45),
    ])
    kart.pair(kart.loft, "Gunwale", gunwale, f.paint, rings=6, k=4, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=2)
    kart.pair(kart.stripe, "Coaming", gunwale, -.70, .08, lambda s: (-.075, .015), f.shade,
              rings=8, columns=2, lift=.004)

    centre = (.60, .335, 0.0)
    for part in (
        kart.lathe("Pontoon", [(0.0, -.47), (.050, -.455), (.085, -.42), (.105, -.36),
                               (.112, -.28), (.112, .20), (.104, .30)], f.shade, centre, "z", 16),
        kart.lathe("Pontoon nose", [(.104, .30), (.080, .375), (.042, .425), (0.0, .445)],
                   f.accent, centre, "z", 16),
        kart.lathe("Pontoon band", [(.111, -.20), (.1155, -.195), (.1155, -.15), (.111, -.145)],
                   f.accent, centre, "z", 16),
    ):
        kart.mirror(part)

    bucket_seat(kart, f)

    hatch = kit.Loft([
        st(-1.19, .40, .52, .600, et=.38, eb=.30, belt=.30),
        st(-1.05, .46, .51, .625, et=.38, eb=.30, belt=.30),
        st(-.90, .50, .49, .650, et=.38, eb=.30, belt=.30),
        st(-.72, .50, .47, .665, et=.38, eb=.30, belt=.30),
    ])
    kart.loft("Engine hatch", hatch, f.paint, rings=6, k=6, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=3)
    for lo in (-.15, -.035, .08):
        kart.stripe("Hatch louvre", hatch, -1.10, -.84, lambda s, lo=lo: (lo, lo + .07), f.dark,
                    rings=4, columns=1, lift=.003)
    kart.pair(kart.loft, "Tail fin", kit.Loft([
        st(0.0, .024, .72, 1.14, et=.9, eb=.9),
        st(.19, .020, .90, 1.20, et=.9, eb=.9),
        st(.37, .014, 1.07, 1.25, et=.9, eb=.9),
    ], fin_frame((.42, .56, 0.0), .14)), f.accent, rings=4, k=3, caps=("none", "round"),
        cap_size=(None, .014), cap_rings=2)
    for side in (-1.0, 1.0):
        tail_lamp(kart, f, "Tail lamp", (side * .30, .562, -1.228), (.12, .028, .02))
    # The jet: a hull-toned fairing between the megaphones ends in a chrome nozzle.
    kart.loft("Jet fairing", [
        st(-.96, .060, .25, .40, et=.6, eb=.5),
        st(-1.10, .082, .25, .44, et=.6, eb=.5),
        st(-1.20, .084, .26, .45, et=.6, eb=.5),
    ], f.shade, rings=3, k=4, caps=("round", "dome"), cap_size=(.02, .05), cap_rings=2)
    kart.lathe("Jet nozzle", [(.072, 1.195), (.080, 1.215), (.082, 1.250), (.076, 1.268),
                              (.060, 1.270), (.055, 1.255)], f.chrome, (0.0, .355, 0.0), "-z", 16)
    kart.lathe("Jet bore", [(.055, 1.255), (.050, 1.215), (0.0, 1.215)], f.dark,
               (0.0, .355, 0.0), "-z", 16)
    megaphones(kart, f, flare=.104)

    across = kit.Frame("x")
    kart.loft("Bow foil", kit.Loft([
        st(-.60, .050, .262, .292, x=-1.410, et=.5, eb=.5),
        st(-.36, .066, .242, .272, x=-1.395, et=.5, eb=.5),
        st(0.0, .072, .232, .262, x=-1.385, et=.5, eb=.5),
        st(.36, .066, .242, .272, x=-1.395, et=.5, eb=.5),
        st(.60, .050, .262, .292, x=-1.410, et=.5, eb=.5),
    ], across), f.paint, rings=8, k=3, caps=("round", "round"), cap_size=(.012, .012), cap_rings=2)
    kart.mirror(plate(kart, "Foil endplate", (.60, .29, 1.40), (.018, .11, .17), f.accent, radius=.007))
    axles(kart, f)


def build_redline(kart, f):
    """Redline: a muscle-car kart. A long slab hood with twin rally stripes and twin scoops,
    a full-width chrome grille with big round lamps, slab doors with a flank flash and a flat
    rear deck that ends in a stock-car spoiler over a split tail-lamp bar."""
    floor_tub(kart, f)
    hood = kit.Loft([
        st(.02, .42, .27, .650, et=.30, eb=.30, belt=.42),
        st(.22, .45, .27, .700, et=.28, eb=.30, belt=.42),
        st(.50, .46, .27, .700, et=.26, eb=.30, belt=.42),
        st(.85, .46, .27, .680, et=.26, eb=.30, belt=.42),
        st(1.15, .465, .27, .650, et=.26, eb=.30, belt=.42),
        st(1.32, .48, .265, .625, et=.27, eb=.30, belt=.43),
        st(1.46, .475, .26, .600, et=.30, eb=.30, belt=.44),
    ])
    kart.loft("Hood", hood, f.paint, rings=12, k=6, caps=("round", "round"),
              cap_size=(.03, .035), cap_rings=3)
    kart.pair(kart.stripe, "Rally stripe", hood, .05, 1.45, lambda s: (.045, .125), f.accent,
              rings=12, columns=2, lift=.003)
    scoop = kit.Loft([
        st(.50, .050, .655, .700, x=.30, et=.5, eb=.5),
        st(.62, .072, .655, .735, x=.30, et=.5, eb=.5),
        st(.80, .078, .650, .742, x=.30, et=.5, eb=.5),
        st(.92, .076, .640, .738, x=.30, et=.5, eb=.5),
    ])
    kart.pair(kart.loft, "Hood scoop", scoop, f.paint, rings=4, k=3, caps=("dome", "flat"),
              cap_size=(.06, None), cap_rings=3)
    kart.mirror(plate(kart, "Scoop mouth", (.30, .712, .924), (.118, .042, .012), f.dark,
                      radius=.005))

    # Full-width grille: a chrome surround, a dark mesh with two chrome bars, big round lamps.
    plate(kart, "Grille surround", (0.0, .445, 1.494), (.84, .19, .02), f.chrome, radius=.008)
    plate(kart, "Grille", (0.0, .445, 1.501), (.78, .15, .016), f.dark, radius=.006)
    for y in (.422, .468):
        kart.tube("Grille bar", [(-.235, y, 1.511), (.235, y, 1.511)], .0075, f.chrome, sides=6,
                  caps=("round", "round"), cap_rings=2, smooth_path=False)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Headlamp", (side * .33, .445, 1.509), (0.0, 0.0, 1.0), .057, f,
                   depth=.05)
    across = kit.Frame("x")
    kart.loft("Front bumper", kit.Loft([
        st(-.52, .040, .255, .312, x=-1.455),
        st(-.42, .048, .250, .318, x=-1.515),
        st(0.0, .050, .248, .320, x=-1.528),
        st(.42, .048, .250, .318, x=-1.515),
        st(.52, .040, .255, .312, x=-1.455),
    ], across), f.chrome, rings=10, k=4, caps=("round", "round"), cap_size=(.025, .025), cap_rings=2)

    door = kit.Loft([
        st(-.66, .100, .27, .640, x=.44, et=.35, eb=.30, belt=.45),
        st(-.50, .125, .26, .615, x=.455, et=.35, eb=.30, belt=.45),
        st(-.10, .130, .26, .600, x=.46, et=.35, eb=.30, belt=.45),
        st(.20, .125, .26, .625, x=.455, et=.35, eb=.30, belt=.45),
        st(.36, .110, .27, .650, x=.44, et=.35, eb=.30, belt=.45),
    ])
    kart.pair(kart.loft, "Door", door, f.paint, rings=6, k=4, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=2)
    kart.pair(kart.stripe, "Door flash", door, -.60, .30, lambda s: (.395, .455), f.accent,
              rings=8, columns=2, side="side", lift=.003)

    bucket_seat(kart, f)

    deck = kit.Loft([
        st(-.70, .50, .52, .670, et=.30, eb=.30, belt=.40),
        st(-.85, .53, .52, .685, et=.28, eb=.30, belt=.40),
        st(-1.05, .54, .52, .690, et=.28, eb=.30, belt=.40),
        st(-1.22, .53, .52, .690, et=.30, eb=.30, belt=.40),
    ])
    kart.loft("Rear deck", deck, f.paint, rings=6, k=6, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=3)
    kart.pair(kart.stripe, "Deck stripe", deck, -1.20, -.74, lambda s: (.045, .125), f.accent,
              rings=6, columns=2, lift=.003)
    kart.lathe("Fuel filler", [(0.0, .688), (.034, .690), (.036, .700), (.030, .708), (0.0, .710)],
               f.chrome, (.36, 0.0, -1.0), "y", 12)
    # Stock-car spoiler: a blade standing up off the deck's trailing edge between endplates.
    kart.rbox("Rear spoiler", (0.0, .728, -1.222), (1.04, .016, .11), f.paint, k=2,
              exponent=.3, radius=.006, pitch=.95)
    kart.mirror(plate(kart, "Spoiler endplate", (.528, .715, -1.205), (.014, .12, .15), f.dark,
                      radius=.006))
    for side in (-1.0, 1.0):
        tail_lamp(kart, f, "Tail lamp", (side * .245, .605, -1.262), (.35, .040, .02))
    plate(kart, "Tail badge", (0.0, .605, -1.262), (.075, .052, .024), f.chrome, radius=.006)
    bumper = kart.tube("Rear bumperette", [(.385, .515, -1.262), (.50, .515, -1.262),
                                           (.545, .515, -1.20)], .017, f.chrome, sides=8,
                       steps=3, caps=("round", "round"), cap_rings=2)
    kart.mirror(bumper)
    megaphones(kart, f, flare=.106)
    valance(kart, f)
    axles(kart, f)


def build_afterglow(kart, f):
    """Afterglow: a low wedge GT. A tapering nose rides over a pearl splitter, lamp strips
    trail back along its shoulders, sculpted sidepods carry dark intakes, twin haunches frame a
    louvred engine deck and a wing on swan-neck struts sits over a full-width light blade."""
    floor_tub(kart, f)
    nose = kit.Loft([
        st(.00, .40, .28, .660, et=.40, eb=.30, belt=.38),
        st(.20, .43, .28, .680, et=.40, eb=.30, belt=.38),
        st(.42, .45, .28, .670, et=.42, eb=.30, belt=.38),
        st(.70, .46, .28, .615, et=.44, eb=.30, belt=.38),
        st(.98, .46, .27, .550, et=.46, eb=.30, belt=.38),
        st(1.18, .47, .26, .500, et=.48, eb=.30, belt=.38),
        st(1.32, .50, .255, .460, et=.50, eb=.30, belt=.38),
        st(1.46, .46, .255, .425, et=.54, eb=.30, belt=.38),
    ])
    kart.loft("Nose", nose, f.paint, rings=12, k=6, caps=("round", "dome"),
              cap_size=(.03, .05), cap_rings=3)

    def shoulder(s, lo=.035, hi=.056):
        v = nose.values(s)
        belt = v["y0"] + (v["y1"] - v["y0"]) * v["belt"]
        return belt + lo, belt + hi

    # A pearl line runs back from each lamp strip along the shoulder, like a light trail.
    kart.pair(kart.stripe, "Light trail", nose, .44, 1.25, lambda s: shoulder(s, .03, .062),
              f.accent, rings=12, columns=1, side="side", lift=.003)
    kart.pair(kart.stripe, "Nose skirt", nose, .04, 1.42, lambda s: (.282, .338), f.shade,
              rings=10, columns=2, side="side", lift=.003)
    kart.pair(kart.stripe, "Lamp strip", nose, 1.25, 1.45, lambda s: shoulder(s, .02, .062),
              f.lamp, rings=6, columns=1, side="side", lift=.004)
    kart.pair(kart.stripe, "Nose duct", nose, .66, .92,
              lambda s: (.10, .12 + .07 * (.92 - s) / .26), f.dark, rings=3, columns=1, lift=.003)
    kart.rbox("Front intake", (0.0, .305, 1.488), (.50, .07, .05), f.dark, k=2, exponent=.3,
              radius=.012)
    kart.loft("Splitter", [
        st(1.16, .42, .222, .248, et=.35, eb=.35),
        st(1.27, .57, .222, .248, et=.35, eb=.35),
        st(1.45, .58, .222, .246, et=.35, eb=.35),
        st(1.54, .46, .222, .244, et=.35, eb=.35),
    ], f.accent, rings=6, k=3, caps=("round", "round"), cap_size=(.012, .012), cap_rings=2)
    kart.mirror(plate(kart, "Splitter fence", (.575, .272, 1.37), (.014, .075, .19), f.accent,
                      radius=.006))

    pod = kit.Loft([
        st(-.62, .07, .30, .500, x=.46, et=.40, eb=.35, belt=.40),
        st(-.50, .10, .28, .520, x=.47, et=.40, eb=.35, belt=.40),
        st(-.30, .14, .27, .535, x=.55, et=.40, eb=.35, belt=.40),
        st(.00, .155, .27, .540, x=.575, et=.40, eb=.35, belt=.40),
        st(.22, .15, .27, .535, x=.575, et=.40, eb=.35, belt=.40),
        st(.36, .13, .28, .510, x=.57, et=.40, eb=.35, belt=.40),
    ])
    kart.pair(kart.loft, "Sidepod", pod, f.paint, rings=8, k=4, caps=("dome", "round"),
              cap_size=(.06, .025), cap_rings=3)
    kart.pair(kart.stripe, "Pod sill", pod, -.50, .34, lambda s: (.285, .345), f.shade,
              rings=8, columns=2, side="side", lift=.003)
    kart.mirror(plate(kart, "Pod intake", (.575, .40, .384), (.19, .14, .022), f.dark,
                      radius=.01))

    bucket_seat(kart, f)

    deck = kit.Loft([
        st(-1.21, .33, .52, .635, et=.40, eb=.30, belt=.35),
        st(-1.10, .35, .52, .645, et=.40, eb=.30, belt=.35),
        st(-.90, .34, .52, .640, et=.40, eb=.30, belt=.35),
        st(-.70, .30, .52, .615, et=.40, eb=.30, belt=.35),
    ])
    kart.loft("Engine deck", deck, f.paint, rings=6, k=6, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=3)
    for s in (-1.10, -1.035, -.97, -.905):
        kart.stripe("Engine louvre", deck, s, s + .032, lambda s: (-.17, .17), f.dark, rings=1,
                    columns=4, lift=.003)
    # Haunches rise beside the deck, outboard of the megaphones and inside the rear tires.
    haunch = kit.Loft([
        st(-1.22, .10, .30, .680, x=.465, et=.40, eb=.35, belt=.45),
        st(-1.05, .11, .32, .690, x=.465, et=.40, eb=.35, belt=.45),
        st(-.85, .11, .42, .670, x=.46, et=.40, eb=.35, belt=.45),
        st(-.68, .09, .43, .600, x=.455, et=.40, eb=.35, belt=.45),
    ])
    kart.pair(kart.loft, "Haunch", haunch, f.paint, rings=6, k=4, caps=("round", "dome"),
              cap_size=(.03, .07), cap_rings=3)
    for x in (.40, .53):
        kart.mirror(plate(kart, "Diffuser strake", (x, .262, -1.15), (.012, .085, .19), f.dark,
                          radius=.005))

    across = kit.Frame("x")
    kart.loft("Rear wing", kit.Loft([
        st(-.56, .074, .817, .853, x=1.238, et=.55, eb=.40, belt=.35),
        st(-.40, .084, .813, .859, x=1.24, et=.55, eb=.40, belt=.35),
        st(0.0, .086, .812, .861, x=1.24, et=.55, eb=.40, belt=.35),
        st(.40, .084, .813, .859, x=1.24, et=.55, eb=.40, belt=.35),
        st(.56, .074, .817, .853, x=1.238, et=.55, eb=.40, belt=.35),
    ], across), f.paint, rings=8, k=4, caps=("round", "round"), cap_size=(.012, .012), cap_rings=2)
    kart.mirror(plate(kart, "Wing endplate", (.576, .808, -1.24), (.016, .15, .23), f.dark,
                      radius=.007))
    # Swan-neck struts climb from the deck, arch over the leading edge and hang the wing.
    path = kit.catmull_rom([Vector(p) for p in ((.20, .612, -.97), (.20, .750, -1.05),
                                                (.20, .872, -1.135), (.20, .905, -1.20),
                                                (.20, .866, -1.25))], 3)
    samples = []
    for i, point in enumerate(path):
        ahead, behind = path[min(i + 1, len(path) - 1)], path[max(i - 1, 0)]
        samples.append((point, (1.0, 0.0, 0.0), ahead - behind, .012, .028))
    kart.mirror(kart.sweep("Wing strut", samples, f.dark, k=2, exponent=.6,
                           caps=("flat", "round")))
    tail_lamp(kart, f, "Light blade", (0.0, .585, -1.256), (.92, .022, .016))
    megaphones(kart, f, flare=.104)
    valance(kart, f, top=.50)
    axles(kart, f)


def build_limewire(kart, f):
    """Limewire: a rally buggy. A rounded snout with a zigzag stripe sits behind a tube bull
    bar carrying four rally lamps over a skid plate, side tubs wear rub strips, a chrome air
    cleaner crowns the exposed engine and a chrome roll hoop arches over a rear light bar."""
    floor_tub(kart, f)
    snout = kit.Loft([
        st(.00, .38, .28, .650, et=.70, eb=.50, belt=.45),
        st(.20, .42, .28, .675, et=.70, eb=.50, belt=.45),
        st(.45, .46, .28, .668, et=.70, eb=.50, belt=.45),
        st(.75, .46, .28, .630, et=.70, eb=.50, belt=.45),
        st(1.00, .44, .285, .575, et=.70, eb=.50, belt=.45),
        st(1.22, .40, .29, .520, et=.70, eb=.50, belt=.45),
        st(1.32, .32, .30, .478, et=.70, eb=.50, belt=.45),
    ])
    kart.loft("Snout", snout, f.paint, rings=12, k=6, caps=("round", "round"),
              cap_size=(.03, .03), cap_rings=3)

    def live_wire(s, half):
        # Two long runs joined by a sharp jag, like a spark jumping down the snout.
        if s <= .60:
            c = .07 - .12 * (s - .15) / .45
        elif s <= .70:
            c = -.05 + .10 * (s - .60) / .10
        else:
            c = .05 - .12 * (s - .70) / .45
        return c - half, c + half

    # A shadow-toned outline under a pearl core reads on light and dark paints alike.
    kart.stripe("Live wire edge", snout, .15, 1.15, lambda s: live_wire(s, .046), f.shade,
                rings=20, columns=2, lift=.003)
    kart.stripe("Live wire", snout, .15, 1.15, lambda s: live_wire(s, .024), f.accent,
                rings=20, columns=1, lift=.0055)
    kart.pair(kart.stripe, "Snout skirt", snout, .04, 1.20, lambda s: (.292, .345), f.shade,
              rings=10, columns=2, side="side", lift=.003)
    plate(kart, "Grille", (0.0, .385, 1.35), (.34, .10, .02), f.dark, radius=.008)

    # Bull bar: one dark tube from the skid plate up round the snout, with a lower rung.
    bar = [(-.34, .212, 1.22), (-.355, .36, 1.36), (-.35, .50, 1.415), (-.29, .55, 1.43),
           (0.0, .558, 1.435)]
    bar += [(-x, y, z) for x, y, z in reversed(bar[:-1])]
    kart.tube("Bull bar", bar, .022, f.dark, sides=8, steps=4, caps=("round", "round"),
              cap_rings=2)
    kart.tube("Bull bar rung", [(-.352, .37, 1.368), (.352, .37, 1.368)], .016, f.dark, sides=8,
              caps=("none", "none"), smooth_path=False)
    for x in (-.27, -.09, .09, .27):
        round_lamp(kart, "Rally lamp", (x, .612, 1.448), (0.0, 0.0, 1.0), .05, f,
                   housing=f.chrome, depth=.07, segments=12)
    kart.rbox("Skid plate", (0.0, .232, 1.30), (.74, .024, .30), f.under, k=2, exponent=.3,
              radius=.01, pitch=-.42)

    tub = kit.Loft([
        st(-.66, .065, .30, .555, x=.47, et=.55, eb=.45, belt=.45),
        st(-.54, .10, .28, .590, x=.47, et=.55, eb=.45, belt=.45),
        st(-.38, .14, .27, .608, x=.52, et=.55, eb=.45, belt=.45),
        st(-.10, .16, .27, .615, x=.555, et=.55, eb=.45, belt=.45),
        st(.18, .155, .27, .610, x=.555, et=.55, eb=.45, belt=.45),
        st(.30, .13, .275, .590, x=.55, et=.55, eb=.45, belt=.45),
    ])
    kart.pair(kart.loft, "Side tub", tub, f.paint, rings=8, k=4, caps=("round", "dome"),
              cap_size=(.03, .07), cap_rings=3)
    kart.pair(kart.stripe, "Rub strip", tub, -.55, .28, lambda s: (.315, .37), f.shade,
              rings=8, columns=2, side="side", lift=.003)

    bucket_seat(kart, f)

    # Exposed engine: a dark block under a chrome pancake air cleaner, headers into the pipes.
    kart.rbox("Engine block", (0.0, .455, -.90), (.27, .21, .34), f.dark, k=3)
    kart.lathe("Air cleaner", [(0.0, .552), (.088, .553), (.114, .563), (.118, .598),
                               (.110, .611), (.030, .617), (0.0, .619)], f.chrome,
               (0.0, 0.0, -.90), "y", 24)
    header = kart.tube("Exhaust header", [(.12, .49, -.80), (.19, .48, -.81), (.225, .435, -.84),
                                          (.23, .405, -.875)], .026, f.chrome, sides=8, steps=3,
                       caps=("round", "none"), cap_rings=2)
    kart.mirror(header)

    # Roll hoop from the tub tails over the engine, braced down to the rear light bar.
    hoop = [(-.45, .53, -.63), (-.40, .74, -.80), (-.36, .85, -.95), (-.21, .868, -1.02),
            (0.0, .872, -1.03)]
    hoop += [(-x, y, z) for x, y, z in reversed(hoop[:-1])]
    kart.tube("Roll hoop", hoop, .021, f.chrome, sides=8, steps=4, caps=("round", "round"),
              cap_rings=2)
    for side in (-1.0, 1.0):
        kart.tube("Hoop brace", [(side * .35, .852, -.965), (side * .43, .565, -1.19)], .016,
                  f.chrome, sides=8, caps=("round", "round"), cap_rings=2, smooth_path=False)
    rear = [(-.36, .26, -1.15), (-.47, .42, -1.19), (-.455, .552, -1.20), (-.30, .565, -1.205),
            (0.0, .567, -1.205)]
    rear += [(-x, y, z) for x, y, z in reversed(rear[:-1])]
    kart.tube("Light bar", rear, .022, f.dark, sides=8, steps=3, caps=("round", "round"),
              cap_rings=2)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Tail lamp", (side * .38, .566, -1.236), (0.0, 0.0, -1.0), .036, f,
                   lens=f.tail, housing=f.dark, depth=.05, segments=12)
    megaphones(kart, f, flare=.10)
    axles(kart, f)


def build_silver_arrow(kart, f):
    """Silver Arrow: a streamliner from the golden age of road racing. A long rounded bonnet
    with a chrome hinge, leather straps and side louvres ends in an oval slatted grille
    between teardrop lamp pods; cockpit flanks carry race roundels and side headers, and a
    headrest fairing flows back into a boat tail over the megaphones."""
    floor_tub(kart, f)
    bonnet = kit.Loft([
        st(.00, .30, .28, .655, et=.70, eb=.55, belt=.42),
        st(.25, .34, .28, .680, et=.70, eb=.55, belt=.42),
        st(.55, .34, .285, .668, et=.70, eb=.55, belt=.42),
        st(.85, .31, .29, .628, et=.70, eb=.55, belt=.42),
        st(1.15, .26, .295, .560, et=.70, eb=.55, belt=.42),
        st(1.42, .20, .30, .485, et=.70, eb=.55, belt=.42),
    ])
    kart.loft("Bonnet", bonnet, f.paint, rings=12, k=6, caps=("round", "round"),
              cap_size=(.03, .02), cap_rings=3)

    def across(s, inset=.03):
        hw = bonnet.values(s)["hw"] - inset
        return -hw, hw

    kart.stripe("Bonnet hinge", bonnet, .03, 1.40, lambda s: (-.009, .009), f.chrome, rings=12,
                columns=1, lift=.004)
    for s in (.62, .94):
        kart.stripe("Bonnet strap", bonnet, s, s + .045, across, f.dark, rings=1, columns=10,
                    lift=.004)
    for s in (.25, .31, .37, .43, .49):
        kart.pair(kart.stripe, "Bonnet louvre", bonnet, s, s + .026, lambda s: (.475, .58),
                  f.dark, rings=1, columns=2, side="side", lift=.003)

    # Oval grille: a chrome collar round the bonnet's mouth, a dark grille and chrome slats.
    kart.loft("Grille collar", [
        st(1.40, .207, .293, .492, et=.70, eb=.55, belt=.42),
        st(1.46, .212, .290, .495, et=.70, eb=.55, belt=.42),
    ], f.chrome, rings=1, k=6, caps=("none", "round"), cap_size=(None, .012), cap_rings=2)
    kart.loft("Grille", [
        st(1.466, .178, .312, .472, et=.70, eb=.55, belt=.42),
        st(1.476, .178, .312, .472, et=.70, eb=.55, belt=.42),
    ], f.dark, rings=1, k=5, caps=("none", "flat"))
    for x, y0, y1 in ((0.0, .318, .466), (.06, .322, .462), (.12, .338, .446)):
        for side in ((1.0,) if x == 0.0 else (-1.0, 1.0)):
            kart.tube("Grille slat", [(side * x, y0, 1.482), (side * x, y1, 1.482)], .0065,
                      f.chrome, sides=6, caps=("round", "round"), cap_rings=2, smooth_path=False)
    pod = kart.lathe("Lamp pod", [(0.0, 1.00), (.030, 1.03), (.052, 1.09), (.064, 1.17),
                                  (.067, 1.25), (.064, 1.295), (.060, 1.31)], f.paint,
                     (.31, .45, 0.0), "z", 16)
    kart.mirror(pod)
    for side in (-1.0, 1.0):
        round_lamp(kart, "Headlamp", (side * .31, .45, 1.31), (0.0, 0.0, 1.0), .048, f,
                   depth=.04)

    flank = kit.Loft([
        st(-.66, .075, .30, .575, x=.39, et=.55, eb=.40, belt=.45),
        st(-.52, .10, .28, .605, x=.39, et=.55, eb=.40, belt=.45),
        st(-.20, .10, .27, .615, x=.395, et=.55, eb=.40, belt=.45),
        st(.05, .095, .275, .625, x=.38, et=.55, eb=.40, belt=.45),
        st(.14, .085, .28, .630, x=.36, et=.55, eb=.40, belt=.45),
    ])
    kart.pair(kart.loft, "Cockpit flank", flank, f.paint, rings=8, k=4, caps=("dome", "round"),
              cap_size=(.05, .03), cap_rings=3)
    kart.pair(kart.stripe, "Coaming", flank, -.60, .10, lambda s: (-.085, -.01), f.shade,
              rings=8, columns=2, lift=.004)

    def roundel(zc, yc, r):
        def edges(s):
            h = max(r * r - (s - zc) ** 2, 0.0) ** .5
            return yc - h, yc + h
        return edges

    # Race roundels: a shadow-toned ring round a pearl disc, pressed onto each flank.
    kart.pair(kart.stripe, "Roundel ring", flank, -.17 - .082, -.17 + .082,
              roundel(-.17, .45, .084), f.shade, rings=12, columns=2, side="side", lift=.003)
    kart.pair(kart.stripe, "Roundel", flank, -.17 - .057, -.17 + .057, roundel(-.17, .45, .058),
              f.accent, rings=10, columns=2, side="side", lift=.0055)
    header = kart.tube("Exhaust header", [(.44, .44, -.60), (.40, .43, -.72), (.30, .41, -.80),
                                          (.24, .403, -.84), (.23, .402, -.875)], .028, f.chrome,
                       sides=8, steps=3, caps=("round", "none"), cap_rings=2)
    kart.mirror(header)

    bucket_seat(kart, f)

    tail = kit.Loft([
        st(-1.22, .17, .52, .640, et=.60, eb=.45, belt=.30),
        st(-1.05, .27, .52, .675, et=.60, eb=.45, belt=.30),
        st(-.86, .33, .52, .690, et=.60, eb=.45, belt=.30),
        st(-.68, .35, .52, .680, et=.60, eb=.45, belt=.30),
    ])
    kart.loft("Boat tail", tail, f.paint, rings=6, k=6, caps=("dome", "round"),
              cap_size=(.10, .03), cap_rings=3)
    kart.loft("Headrest fairing", [
        st(-1.15, .045, .62, .675, et=.6, eb=.6),
        st(-.95, .085, .62, .740, et=.6, eb=.6),
        st(-.78, .10, .62, .790, et=.6, eb=.6),
        st(-.70, .10, .62, .795, et=.6, eb=.6),
    ], f.paint, rings=6, k=4, caps=("dome", "round"), cap_size=(.06, .03), cap_rings=3)
    kart.lathe("Fuel filler", [(0.0, .668), (.034, .670), (.037, .692), (.030, .700), (0.0, .702)],
               f.chrome, (.21, 0.0, -.90), "y", 12)
    round_lamp(kart, "Tail lamp", (0.0, .582, -1.318), (0.0, 0.0, -1.0), .036, f, lens=f.tail,
               housing=f.chrome, depth=.06, segments=12)
    megaphones(kart, f, flare=.10)
    valance(kart, f, top=.48)
    axles(kart, f)


BUILDERS = {
    "gold-rush": (build_gold_rush, "GoldRush", "#e9aa2e", "#f0d8aa"),
    "riptide": (build_riptide, "Riptide", "#26bfc8", "#e0f4f1"),
    "redline": (build_redline, "Redline", "#db454e", "#f3d9ce"),
    "afterglow": (build_afterglow, "Afterglow", "#8366d5", "#e1d5fb"),
    "limewire": (build_limewire, "Limewire", "#83bf58", "#e4edc4"),
    "silver-arrow": (build_silver_arrow, "SilverArrow", "#c8ccd0", "#f1ece4"),
}


# Legacy bodies -------------------------------------------------------------------------
# Name, paint, trim, hood widths at four stations, hood heights, body style.
DESIGNS = [
    ("gold-rush", "#e9aa2e", "#f0d8aa", (.62, .57, .39, .15), (.65, .72, .56, .41), "split"),
    ("riptide", "#26bfc8", "#e0f4f1", (.55, .52, .47, .32), (.59, .60, .51, .42), "fins"),
    ("redline", "#db454e", "#f3d9ce", (.54, .59, .54, .46), (.73, .79, .72, .58), "duct"),
    ("afterglow", "#8366d5", "#e1d5fb", (.59, .51, .36, .22), (.56, .57, .47, .36), "wing"),
    ("limewire", "#83bf58", "#e4edc4", (.51, .55, .49, .37), (.68, .75, .66, .46), "hoop"),
    ("silver-arrow", "#c8ccd0", "#f1ece4", (.43, .46, .33, .13), (.66, .72, .63, .43), "twin"),
]


def position(x, height, forward):
    return (x, -forward, height)


def linear_color(code):
    rgb = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(c / 12.92 if c < .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)


def material(name, code, metallic=.0, roughness=.4, coat=.0, emission=.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear_color(code), 1.0)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .22
    shader.inputs["Emission Color"].default_value = mat.diffuse_color
    shader.inputs["Emission Strength"].default_value = emission
    return mat


class Body:
    def __init__(self, index, name, paint, trim):
        self.index = index
        self.name = name
        self.parts = []
        self.collection = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(self.collection)
        self.paint = material(f"KartPaint_{index}", paint, .24, .27, .48)
        self.accent = material(f"KartAccent_{index}", trim, .32, .32)
        self.shade = material(f"KartShade_{index}", paint, .35, .43)
        self.shade.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (
            *(v * .37 for v in linear_color(paint)), 1.0)
        self.carbon = bpy.data.materials["Graphite"]
        self.steel = bpy.data.materials["Satin Alloy"]
        self.light = bpy.data.materials["Lamps"]
        self.tail = bpy.data.materials["Tail Lamps"]

    def assign(self, obj, name, mat):
        obj.name = name
        obj.data.materials.append(mat)
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        self.collection.objects.link(obj)
        self.parts.append(obj)
        return obj

    def loft(self, name, rings, mat, x=0.0, exponent=.68, sides=28):
        vertices = []
        for forward, half_width, base, crown in rings:
            for side in range(sides):
                angle = side * 2 * pi / sides
                cx, sy = cos(angle), sin(angle)
                vertices.append(position(
                    x + half_width * copysign(abs(cx) ** exponent, cx),
                    (base + crown) * .5 + (crown - base) * .5 * copysign(abs(sy) ** exponent, sy),
                    forward,
                ))
        faces = [tuple(range(sides - 1, -1, -1))]
        for ring in range(len(rings) - 1):
            for side in range(sides):
                at = ring * sides + side
                nxt = ring * sides + (side + 1) % sides
                faces.append((at, nxt, nxt + sides, at + sides))
        faces.append(tuple(range(len(vertices) - sides, len(vertices))))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        for polygon in mesh.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        for edge in mesh.edges:
            # Keep the end-cap boundary crisp while the ring sides shade smoothly.
            edge.use_edge_sharp = all(i < sides for i in edge.vertices) or all(
                i >= len(vertices) - sides for i in edge.vertices)
        obj = bpy.data.objects.new(name, mesh)
        return self.assign(obj, name, mat)

    def box(self, name, center, dimensions, mat, roundness=.02, yaw=0):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=position(*center))
        obj = bpy.context.object
        obj.dimensions = position(dimensions[0], dimensions[1], -dimensions[2])
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        obj.rotation_euler.z = yaw
        bevel = obj.modifiers.new("Filleted edges", "BEVEL")
        bevel.width = roundness
        bevel.segments = 3
        bpy.ops.object.modifier_apply(modifier=bevel.name)
        return self.assign(obj, name, mat)

    def tube(self, name, start, end, radius, mat, sides=16, taper=1.0):
        a, b = Vector(position(*start)), Vector(position(*end))
        difference = b - a
        bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=radius, radius2=radius * taper,
                                        depth=difference.length, location=(a + b) / 2)
        obj = bpy.context.object
        obj.rotation_euler = difference.to_track_quat("Z", "Y").to_euler()
        for polygon in obj.data.polygons:
            polygon.use_smooth = len(polygon.vertices) == 4
        return self.assign(obj, name, mat)

    def line(self, name, points, radius, mat):
        """A continuous pipe so elbows have one smooth surface and no end caps."""
        curve = bpy.data.curves.new(name, "CURVE")
        curve.dimensions = "3D"
        curve.resolution_u = 12
        curve.bevel_depth = radius
        curve.bevel_resolution = 3
        curve.use_fill_caps = True
        spline = curve.splines.new("BEZIER")
        spline.bezier_points.add(len(points) - 1)
        for control, point in zip(spline.bezier_points, points):
            control.co = position(*point)
            control.handle_left_type = control.handle_right_type = "AUTO"
        obj = bpy.data.objects.new(name, curve)
        self.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        return self.assign(bpy.context.object, name, mat)

    def make(self, widths, heights, rear_style):
        self.loft("Undertray", [
            (-1.36, .30, .25, .34), (-1.22, .67, .23, .43), (-.74, .72, .23, .45),
            (.13, .64, .23, .43), (.92, .65, .24, .41), (1.39, .39, .25, .37),
            (1.44, .14, .26, .34),
        ], kit.material("Gunmetal", "#505660", .35, .52))
        stations = (.16, .44, .85, 1.26)
        self.loft("Front fairing", [(.07, widths[0] * .82, .36, heights[0] - .04)] +
                  [(z, width, .34 if i < 3 else .37, h)
                   for i, (z, width, h) in enumerate(zip(stations, widths, heights))] +
                  [(1.38, widths[-1] * .51, .37, max(.39, heights[-1] - .035))], self.paint,
                  exponent=.5 if self.index in (2, 3, 5) else .79)
        self.nose_detail(stations, widths, heights, rear_style)
        self.loft("Rear shroud", [
            (-1.35, .30, .36, .50), (-1.24, .55, .39, .61), (-1.12, .60, .40, .69),
            (-1.04, .64, .41, .73), (-.92, .58, .41, .74), (-.79, .48, .40, .73),
            (-.66, .34, .40, .58),
        ], self.paint)
        self.box("Seat base", (0, .50, -.24), (.62, .15, .70), self.carbon, .055)
        self.box("Seat back", (0, .655, -.59), (.48, .33, .14), self.carbon, .05)
        for side in (-1, 1):
            self.loft("Bucket seat bolster", [
                (-.61, .045, .56, .72), (-.50, .075, .53, .69), (-.26, .066, .54, .62),
                (.01, .052, .54, .57),
            ], self.shade, x=side * .225, sides=16)
        self.box("Rear grille", (0, .46, -1.31), (.55, .18, .08), self.carbon, .025)
        for line in range(5):
            self.box("Grille slat", (0, .402 + line * .024, -1.357), (.39, .009, .016), self.steel, .003)
        for side in (-1, 1):
            x = side * (.52 if self.index in (0, 3) else .55)
            pod_width = (.19, .23, .17, .19, .24, .18)[self.index]
            self.loft("Side pod", [
                (-.80, pod_width * .4, .36, .47), (-.64, pod_width, .32, .61),
                (-.37, pod_width, .33, .63), (.19, pod_width * .90, .34, .56),
                (.51, pod_width * .34, .37, .47),
            ], self.paint, x=x, exponent=.52 if self.index == 2 else .72)
            self.box("Sill runner", (side * .63, .343, -.08), (.119, .09, 1.01), self.shade, .028)
            self.box("Radiator inlet", (side * .655, .513, -.40), (.085, .119, .35), self.carbon, .025)
            for fin in range(3):
                self.box("Intake fin", (side * .701, .515, -.51 + fin * .10), (.018, .086, .012), self.steel, .004)
            for z in (-.43, .05, .31):
                self.tube("Flush pod fastener", (side * .632, .392, z),
                          (side * .632, .401, z), .018, self.steel, sides=8)
            self.loft("Sill brightwork", [
                (-.66, .030, .40, .428), (-.44, .050, .40, .429), (.12, .050, .418, .444),
                (.45, .019, .419, .437),
            ], self.accent, x=side * .632, sides=12)
            self.tail_light(side, rear_style)
            self.tube("Bumper stay", (side * .38, .35, -1.07), (side * .55, .36, -1.33), .037, self.steel)
        self.tube("Rear bumper", (-.56, .361, -1.34), (.56, .361, -1.34), .043, self.steel)
        self.rear_detail(rear_style)

    def nose_detail(self, stations, widths, heights, style):
        stripes = (-.13, .13) if style in ("duct", "hoop") else (0,)
        for x in stripes:
            self.loft("Nose stripe", [
                (z, width * (.25 if style == "split" else .12), h - .025 - abs(x) * .15,
                 h + .008 - abs(x) * .15)
                for z, width, h in zip(stations, widths, heights)
            ], self.accent, x=x, sides=16)
        if style == "duct":
            self.box("Rally honeycomb surround", (0, .495, 1.297), (.78, .17, .16), self.shade, .04)
            self.box("Rally intake", (0, .493, 1.373), (.63, .102, .027), self.carbon, .026)
            for z in (.462, .492, .522):
                self.box("Intake cross bar", (0, z, 1.39), (.565, .007, .012), self.steel, .003)
        if style in ("wing", "split"):
            self.loft("Air splitter", [
                (1.08, .61, .30, .36), (1.26, .65, .28, .33), (1.43, .55, .275, .319),
                (1.49, .40 if style == "split" else .51, .275, .308),
            ], self.shade if style == "split" else self.accent, exponent=.48)
        for side in (-1, 1):
            if style == "hoop":
                self.line("Brush guard", [(side * .48, .36, 1.02), (side * .52, .45, 1.29),
                          (side * .38, .48, 1.43), (side * .20, .41, 1.42)], .029, self.steel)
                for x in (.28, .43):
                    self.tube("Rally lamp shell", (side * x, .51, 1.248),
                              (side * x, .51, 1.316), .069, self.carbon, sides=24)
                    self.tube("Rally lamp lens", (side * x, .51, 1.316),
                              (side * x, .51, 1.325), .056, self.light, sides=24)
                continue
            if style in ("fins", "wing", "twin"):
                self.loft("Floating front quarter", [
                    (1.00, .14, .31, .39), (1.14, .18, .30, .48), (1.27, .15, .30, .47),
                    (1.39, .085, .29, .43), (1.46, .033, .29, .37),
                ], self.paint if style == "fins" else self.shade, x=side * .39,
                    exponent=.48 if style == "wing" else .72)
            y, width, x = {
                "duct": (.53, .155, .47), "split": (.43, .20, .38), "fins": (.435, .173, .42),
                "wing": (.438, .15, .40), "twin": (.425, .11, .40),
            }[style]
            self.box("Front lamp housing", (side * x, y, 1.22), (width + .034, .075, .16),
                     self.carbon, .028, side * .18)
            self.box("Front lamp", (side * x, y + .003, 1.301), (width, .033, .022),
                     self.light, .010, side * .18)

    def tail_light(self, side, style):
        if style in ("duct", "twin"):
            for offset in (-.066, .065):
                x, height = side * (.399 + offset), .53 + (0.025 if offset > 0 else 0.0)
                self.tube("Tail lamp surround", (x, height, -1.24), (x, height, -1.32),
                          .053, self.carbon, sides=24)
                self.tube("Circular tail lens", (x, height, -1.32), (x, height, -1.33),
                          .041, self.tail, sides=24)
        else:
            self.box("Tail lamp housing", (side * .397, .531, -1.260),
                     (.29, .111, .087), self.carbon, .035, side * .08)
            length = .235 if style in ("split", "wing") else .20
            self.box("Tail lamp", (side * .397, .534, -1.309),
                     (length, .041, .027), self.tail, .016, side * .08)
            if style == "fins":
                self.box("Tail lamp return", (side * .499, .576, -1.307),
                         (.035, .097, .022), self.tail, .010)

    def rear_detail(self, style):
        if style == "split":
            for side in (-1, 1):
                self.loft("Split ducktail", [
                    (-1.41, .13, .74, .78), (-1.31, .19, .72, .81), (-1.19, .22, .69, .79),
                    (-.98, .17, .64, .70),
                ], self.accent, x=side * .34)
        if style in ("fins", "twin"):
            for side in (-1, 1):
                if style == "fins":
                    self.loft("Swept hydrofoil", [
                        (-1.46, .021, .67, .86), (-1.28, .041, .58, .98), (-1.13, .057, .57, .94),
                        (-.97, .073, .56, .85), (-.79, .068, .54, .72), (-.61, .021, .51, .56),
                    ], self.paint, x=side * .47)
                    self.loft("Foil edge cap", [
                        (-1.43, .019, .84, .884), (-1.28, .028, .943, .997),
                        (-1.11, .022, .904, .953), (-.93, .013, .804, .855),
                    ], self.accent, x=side * .47, sides=16)
                else:
                    self.loft("Streamlined motor pod", [
                        (-1.44, .093, .55, .71), (-1.32, .141, .52, .77), (-1.12, .170, .49, .83),
                        (-.93, .124, .48, .76), (-.74, .046, .49, .63),
                    ], self.accent, x=side * .416)
                    self.tube("Motor pod outlet", (side * .416, .63, -1.36),
                              (side * .416, .63, -1.459), .077, self.steel, sides=24)
                    self.tube("Outlet bore", (side * .416, .63, -1.454),
                              (side * .416, .63, -1.464), .058, self.carbon, sides=24)
        if style == "duct":
            self.loft("Upper intake", [
                (-1.38, .19, .57, .71), (-1.23, .28, .61, .80), (-1.04, .34, .64, .86),
                (-.90, .29, .66, .87), (-.78, .235, .67, .83),
            ], self.shade, exponent=.43)
            self.box("Intake mouth", (0, .750, -.771), (.40, .10, .037), self.carbon, .032)
            for side in (-1, 1):
                for slat in range(4):
                    self.box("Engine vent", (side * .183, .818 - slat * .012, -1.048 - slat * .054),
                             (.16, .019, .028), self.carbon, .006, side * .22)
        if style == "wing":
            for side in (-1, 1):
                self.tube("Wing stay", (side * .36, .56, -1.01), (side * .47, .87, -1.20),
                          .037, self.steel, taper=.68)
                self.loft("Foil end plate", [
                    (-1.43, .020, .797, .920), (-1.35, .029, .781, .951),
                    (-1.20, .026, .800, .940), (-1.07, .016, .829, .897),
                ], self.paint, x=side * .633, exponent=.45, sides=16)
            self.loft("Low foil", [
                (-1.42, .60, .877, .890), (-1.34, .60, .851, .902), (-1.24, .63, .833, .897),
                (-1.14, .63, .834, .878), (-1.08, .59, .844, .861),
            ], self.accent, exponent=.57)
        if style == "hoop":
            self.line("Roll cage hoop", [
                (-.42, .53, -1.20), (-.36, .81, -1.15), (-.24, .99, -1.11),
                (.24, .99, -1.11), (.36, .81, -1.15), (.42, .53, -1.20),
            ], .039, self.steel)
            for side in (-1, 1):
                self.tube("Cage diagonal", (side * .39, .58, -1.28), (-side * .22, .961, -1.13),
                          .022, self.steel)
                self.box("Recovery loop", (side * .30, .404, -1.398), (.086, .071, .086),
                         self.accent, .022)

        for span in range(-2, 3):
            self.loft("Diffuser vane", [
                (-1.43, .013, .232, .341), (-1.37, .023, .208, .343), (-1.09, .022, .224, .331),
            ], self.carbon, x=span * .105, sides=12)

    def finish(self):
        bpy.ops.object.select_all(action="DESELECT")
        for part in self.parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        # Keep the named parts editable in the .blend while batching by material in each GLB.
        bpy.ops.object.duplicate()
        bpy.ops.object.join()
        obj = bpy.context.object
        obj.name = self.name
        bpy.context.scene.cursor.location = (0, 0, 0)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        for material_index in reversed(range(len(obj.data.materials))):
            if not any(face.material_index == material_index for face in obj.data.polygons):
                obj.data.materials.pop(index=material_index)
        bpy.ops.export_scene.gltf(filepath=str(HERE.parent / f"{self.name}.glb"),
                                  export_format="GLB", use_selection=True)
        obj.data.calc_loop_triangles()
        print(f"{self.name}: {len(obj.data.loop_triangles)} triangles, {len(obj.data.materials)} materials")
        bpy.data.objects.remove(obj, do_unlink=True)
        # Space out the editable source so the roster can be inspected at once.
        offset = Vector(((self.index % 3 - 1) * 3.2, (self.index // 3 - .5) * 4.1, 0))
        for part in self.parts:
            part.location += offset


def layout_offset(index):
    """Space out the editable sources so the roster can be inspected at once."""
    return ((index % 3 - 1) * 3.2, (index // 3 - .5) * 4.1, 0.0)


def legacy_exhausts(body, f):
    """Bake the shared megaphones into a legacy body until it is rebuilt with kit.py."""
    pipes = kit.Kart(body.name, f"{body.name} exhausts")
    megaphones(pipes, f)
    for part in pipes.parts:
        pipes.collection.objects.unlink(part)
        body.collection.objects.link(part)
        body.parts.append(part)
    bpy.data.collections.remove(pipes.collection)


def requested():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for arg in args:
        if arg.startswith("--only="):
            return [name for name in arg.split("=", 1)[1].split(",") if name]
    return []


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
    only = requested()
    kit.reset_scene("Campus Circuit Bodywork")
    material("Graphite", "#262a34", .22, .58)
    material("Satin Alloy", "#acbac6", .74, .31)
    material("Lamps", "#c8edff", .25, .24, emission=.6)
    material("Tail Lamps", "#ff5149", .14, .29, emission=1.3)
    for index, name in enumerate(ORDER):
        if only and name not in only:
            continue
        if name in BUILDERS:
            build, object_name, paint, accent = BUILDERS[name]
            kart = kit.Kart(name)
            build(kart, Finish(name, paint, accent))
            report_parts(kart)
            kart.export(ROOT / f"{name}.glb", object_name, layout_offset(index))
            continue
        design = DESIGNS[index]
        body = Body(index, design[0], design[1], design[2])
        body.make(design[3], design[4], design[5])
        legacy_exhausts(body, Finish(name, design[1], design[2]))
        body.finish()
    if not only:
        kit.save_blend(HERE / "kart-bodies.blend", 15.0)


if __name__ == "__main__":
    main()
