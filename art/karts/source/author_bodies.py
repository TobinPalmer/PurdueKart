"""Build the Campus Circuit kart bodies and export one Godot-ready GLB per body.

Run from the repository root (Blender 5.2 or newer):
  blender -b --factory-startup --python art/karts/source/author_bodies.py [-- --only=gold-rush]

Every body is modelled with kit.py and the shared fittings in body_parts.py: smooth lofted
panels, a sculpted bucket seat, chrome megaphones that end at the boost jets, lamps with
rolled bezels, a cream race-number plate at the tail and a gunmetal chassis tray with a
ladder frame. Each exports as one mesh with nine surfaces. A full run also saves
kart-bodies.blend with every body's named parts.
`--only` rebuilds and exports the listed bodies without saving kart-bodies.blend, and
`--parts` lists the triangle cost of each part.
"""
import sys
from pathlib import Path

from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import kit  # noqa: E402
from body_parts import (Finish, axles, bucket_seat, fin_frame, floor_tub, megaphones,  # noqa: E402
                        number_plate, plate, race_roundel, round_lamp, tail_lamp, valance)
from kit import station as st  # noqa: E402

ROOT = HERE.parent


def build_gold_rush(kart, f):
    """Gold Rush: a hot-rod roadster with a striped wedge nose, bug-eye lamps on a tube
    bumper, numbered sponson pods, an exposed chrome-dressed engine, a split ducktail and
    megaphones."""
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
    race_roundel(kart, f, pod, -.05, .39, "49", ring=.085, disc=.060, figures=.08)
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
        round_lamp(kart, "Tail lamp", (side * .40, .612, -1.27), (0.0, 0.0, -1.0), .064, f,
                   lens=f.tail, housing=f.chrome, depth=.07, bezel=f.dark)
    number_plate(kart, f, (0.0, .612, -1.272), "49", depth=.02)
    megaphones(kart, f, flare=.108)
    valance(kart, f)
    axles(kart, f)


def build_riptide(kart, f):
    """Riptide: a jet-boat roadster. A paint deck overhangs a deep-toned V hull that lifts
    into the bow, sponsons ride between the wheels, swept twin fins rise from a louvred
    engine hatch with porthole tail lamps, a jet nozzle sits between the megaphones and a
    hydrofoil spans the nose."""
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

    # The hatch ends in a tall transom that carries the porthole lamps and the number.
    hatch = kit.Loft([
        st(-1.19, .42, .51, .655, et=.38, eb=.30, belt=.30),
        st(-1.05, .465, .505, .66, et=.38, eb=.30, belt=.30),
        st(-.90, .50, .49, .665, et=.38, eb=.30, belt=.30),
        st(-.72, .50, .47, .67, et=.38, eb=.30, belt=.30),
    ])
    kart.loft("Engine hatch", hatch, f.paint, rings=6, k=6, caps=("round", "round"),
              cap_size=(.02, .03), cap_rings=3)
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
        round_lamp(kart, "Tail lamp", (side * .31, .575, -1.212), (0.0, 0.0, -1.0), .064, f,
                   lens=f.tail, housing=f.dark, depth=.05, bezel=f.dark)
    number_plate(kart, f, (0.0, .58, -1.212), "12")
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
    rear deck that ends in a stock-car spoiler over split tail-lamp bars and a number plate."""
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
        tail_lamp(kart, f, "Tail lamp", (side * .32, .605, -1.262), (.30, .060, .02))
    number_plate(kart, f, (0.0, .605, -1.258), "70", depth=.02)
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
    # The number plate stands in front of the blade's middle and leaves two lit wings.
    tail_lamp(kart, f, "Light blade", (0.0, .585, -1.256), (.92, .06, .016))
    number_plate(kart, f, (0.0, .58, -1.276), "77", depth=.016)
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
        round_lamp(kart, "Tail lamp", (side * .38, .566, -1.236), (0.0, 0.0, -1.0), .064, f,
                   lens=f.tail, housing=f.dark, depth=.05, bezel=f.dark)
    number_plate(kart, f, (0.0, .566, -1.233), "44")
    megaphones(kart, f, flare=.10)
    axles(kart, f)


def build_silver_arrow(kart, f):
    """Silver Arrow: a streamliner from the golden age of road racing. A long rounded bonnet
    with a chrome hinge, leather straps and side louvres ends in an oval slatted grille
    between teardrop lamp pods; cockpit flanks carry numbered race roundels and side headers,
    and a headrest fairing flows back into a cut-off boat tail with a lamp bar, over a
    valance that carries the number plate between the megaphones."""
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
    race_roundel(kart, f, flank, -.17, .45, "25")
    header = kart.tube("Exhaust header", [(.44, .44, -.60), (.40, .43, -.72), (.30, .41, -.80),
                                          (.24, .403, -.84), (.23, .402, -.875)], .028, f.chrome,
                       sides=8, steps=3, caps=("round", "none"), cap_rings=2)
    kart.mirror(header)

    bucket_seat(kart, f)

    # The boat tail is cut off square so that its end can carry a lamp bar.
    tail = kit.Loft([
        st(-1.24, .18, .515, .645, et=.60, eb=.45, belt=.32),
        st(-1.05, .27, .52, .675, et=.60, eb=.45, belt=.30),
        st(-.86, .33, .52, .690, et=.60, eb=.45, belt=.30),
        st(-.68, .35, .52, .680, et=.60, eb=.45, belt=.30),
    ])
    kart.loft("Boat tail", tail, f.paint, rings=6, k=6, caps=("round", "round"),
              cap_size=(.025, .03), cap_rings=3)
    kart.loft("Headrest fairing", [
        st(-1.15, .045, .62, .675, et=.6, eb=.6),
        st(-.95, .085, .62, .740, et=.6, eb=.6),
        st(-.78, .10, .62, .790, et=.6, eb=.6),
        st(-.70, .10, .62, .795, et=.6, eb=.6),
    ], f.paint, rings=6, k=4, caps=("dome", "round"), cap_size=(.06, .03), cap_rings=3)
    kart.lathe("Fuel filler", [(0.0, .668), (.034, .670), (.037, .692), (.030, .700), (0.0, .702)],
               f.chrome, (.21, 0.0, -.90), "y", 12)
    tail_lamp(kart, f, "Tail lamp", (0.0, .58, -1.27), (.30, .06, .02))
    megaphones(kart, f, flare=.10)
    # A taller, wider valance runs up into the tail and carries the number plate.
    valance(kart, f, rear=-1.255, width=.12, top=.54)
    number_plate(kart, f, (0.0, .455, -1.281), "25")
    axles(kart, f)


# Body name: builder, exported object name, preview paint and preview accent, in roster order.
BUILDERS = {
    "gold-rush": (build_gold_rush, "GoldRush", "#e9aa2e", "#f0d8aa"),
    "riptide": (build_riptide, "Riptide", "#26bfc8", "#e0f4f1"),
    "redline": (build_redline, "Redline", "#db454e", "#f3d9ce"),
    "afterglow": (build_afterglow, "Afterglow", "#8366d5", "#e1d5fb"),
    "limewire": (build_limewire, "Limewire", "#83bf58", "#e4edc4"),
    "silver-arrow": (build_silver_arrow, "SilverArrow", "#c8ccd0", "#f1ece4"),
}


def layout_offset(index):
    """Space out the editable sources so the roster can be inspected at once."""
    return ((index % 3 - 1) * 3.2, (index // 3 - .5) * 4.1, 0.0)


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
    for index, (name, (build, object_name, paint, accent)) in enumerate(BUILDERS.items()):
        if only and name not in only:
            continue
        kart = kit.Kart(name)
        build(kart, Finish(name, paint, accent))
        report_parts(kart)
        kart.export(ROOT / f"{name}.glb", object_name, layout_offset(index))
    if not only:
        kit.save_blend(HERE / "kart-bodies.blend", 15.0)


if __name__ == "__main__":
    main()
