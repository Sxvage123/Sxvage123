"""Prompt 10: the giant, asleep in his armchair.

Several models, because code moves them separately: "Giant" (chair, body, legs, left arm) stays put
and breathes, "GiantHead" turns on its neck, and the right arm (sleeve, elbow, forearm, hand)
stretches across the room like rubber. Sizes are in studs; a player is 5 tall.
"""
import math

import kit  # imports bpy first, which mathutils needs
from kit import Model, Part, ball, box, carve, cylinder, fuse, join, lathe, mix, smoothstep, torus, tube
from mathutils import Matrix, Vector

SKIN, SKIN_LIGHT, SKIN_DARK = "#a48be8", "#c4b0ff", "#7d63c4"
PINK, CREAM, BLUE = "#ff7f8f", "#fff3d6", "#5aa9e6"
CORAL, INK = "#ff5d52", "#2b2140"
CHAIR, CHAIR_LIGHT, WOOD = "#1f8f8a", "#38b8ab", "#8a5a36"

NECK = (0, -3, 85)  # where the head model sits on the body
HEAD_SCALE = 1.16
HAND_SCALE = 0.86
SHOULDER = (-14, 0, 77)  # his right arm starts here


def skin(p, n, low=0.0, high=30.0):
    base = mix(SKIN, SKIN_LIGHT, smoothstep(low, high, p.z))
    return mix(SKIN_DARK, base, smoothstep(-1.1, 0.2, n.z))


def oval(x, y, z, wide, deep, tall, segments=20, rings=14):
    return ball(1, segments, rings).scale(wide, deep, tall).move(x, y, z)


def stripes_along(shape, segments, a=CREAM, b=BLUE, per=2):
    """Stripes that run the long way on a lathe or tube, so stretching it never smears them."""
    shape.bm.faces.ensure_lookup_table()
    shape.bm.faces.index_update()
    for face in shape.bm.faces:
        color = kit.rgb(a if (face.index % segments) // per % 2 else b)
        for loop in face.loops:
            loop[shape.layer] = (*color, 1)
    return shape


# Body ------------------------------------------------------------------------------------------
BODY_PROFILE = [(0, 32), (13, 32.5), (17.5, 36), (19.4, 42), (20.2, 49), (19.9, 56), (18.3, 63), (15.8, 69.5), (13.6, 75), (11.6, 80), (9.2, 84), (6, 87), (0, 88)]


def body_warp(p):
    # Flatter at the back, and a belly that hangs forward.
    y = p.y * (0.72 if p.y > 0 else 0.98)
    return (p.x * 1.02, y - 2.0 * math.exp(-(((p.z - 48) / 12) ** 2)), p.z)


def make_body():
    segments = 48
    torso = stripes_along(lathe(BODY_PROFILE, segments, smooth=180), segments).warp(body_warp)
    pieces = [torso]
    for z, y in ((44, -21.9), (54, -21.2), (64, -17.6), (73, -14.0)):
        pieces.append(cylinder(1.9, 1.1, 14, 0.3).rotate(x=90).rotate(x=-10 if z > 60 else 0).move(0, y + 0.7, z).paint(CORAL))
    collar = torus(9.8, 2.4, 28, 10, 0.75).scale(1.15, 0.95, 1).move(0, 0, 80).paint(CREAM)
    shoulders = [ball(6.75, 20, 14).move(side * SHOULDER[0], SHOULDER[1] + 0.3, SHOULDER[2]).paint(BLUE) for side in (-1, 1)]
    return join(*pieces, collar, *shoulders)


def make_legs():
    pieces = []
    for side in (-1, 1):
        segments = 20
        path = [(side * 8, 2, 41), (side * 8.6, -12, 42), (side * 9, -22, 41.4), (side * 9, -27.5, 37), (side * 9, -29, 29), (side * 9, -29, 20), (side * 9, -29, 13)]
        pieces.append(stripes_along(tube(path, [8.4, 8.4, 8.2, 7.8, 7.2, 6.8, 6.8], segments, 180), segments))
        pieces.append(torus(6.4, 1.5, 24, 8).move(side * 9, -29, 13).paint(CREAM))
        pieces.append(cylinder(4.4, 9, 16).move(side * 9, -29, 5).paint(SKIN))
    return join(*pieces)


def make_slippers():
    """Bunny slippers: the first thing a tiny player sees of him."""
    pieces = []
    for side in (-1, 1):
        x = side * 9
        shoe = fuse(oval(x, -34, 5.2, 6.6, 10.5, 5.6), oval(x, -40, 5.6, 6.2, 6, 5.8), voxel=0.55, triangles=900)
        shoe.warp(lambda p: (p.x, p.y, max(0.0, p.z)))
        pieces.append(shoe.paint(lambda p, n: mix("#ffb3c4", "#ffd9e0", smoothstep(0, 9, p.z))))
        for ear, lean in ((-1, -16), (1, 24)):
            outer = oval(0, 0, 5, 1.9, 1.1, 5.6, 12, 8).paint("#ffc4d0")
            inner = oval(0, -0.75, 4.8, 1.1, 0.6, 4.2, 10, 6).paint(PINK)
            pieces.append(join(outer, inner).rotate(x=-28, y=lean).move(x + ear * 2.4, -38.5, 9.6))
        for eye in (-1, 1):
            pieces.append(oval(x + eye * 2.3, -45.2, 7.0, 0.85, 0.6, 1.1, 10, 6).paint(INK))
        pieces.append(oval(x, -46.0, 5.0, 1.1, 0.8, 0.8, 10, 6).paint(CORAL))
    return join(*pieces)


def make_chair():
    pieces = [
        box(54, 48, 27, 4, 3).move(0, 2, 17.5).paint(lambda p, n: mix("#176f6c", CHAIR, smoothstep(4, 26, p.z))),
        box(36, 42, 9, 3.4, 3).move(0, -2.4, 32.5).paint(CHAIR_LIGHT),
        box(50, 14, 78, 6, 3).rotate(x=-3).move(0, 20, 60).paint(lambda p, n: mix(CHAIR, CHAIR_LIGHT, smoothstep(40, 98, p.z))),
    ]
    for side in (-1, 1):
        pieces.append(box(11.5, 47, 28, 5, 4).move(side * 21.2, 1.4, 39).paint(lambda p, n: mix(CHAIR, CHAIR_LIGHT, smoothstep(26, 54, p.z))))
        # The round front of the armrest, with a swirl button.
        pieces.append(cylinder(5.6, 1.8, 24, 0.6).rotate(x=90).move(side * 21.2, -21.6, 46.5).paint(CHAIR_LIGHT))
        pieces.append(oval(side * 21.2, -23.4, 46.5, 1.8, 0.8, 1.8, 14, 8).paint(CORAL))
        for y in (-16, 20):
            pieces.append(cylinder(3.4, 5, 14, 0.4, top=4.4).move(side * 21, y, 0).paint(WOOD))
    for x, z in ((-13, 88), (13, 88), (0, 80)):
        pieces.append(oval(x, 13.2 - (z - 60) * 0.052, z, 1.7, 0.7, 1.7, 12, 7).paint(CORAL))
    # A patch, badly sewn on.
    patch = box(11, 1, 9, 0.4, 1).rotate(y=8).move(15.5, -22.0, 17).paint("#ffc145")
    pieces.append(patch)
    for x, z in ((10, 20.5), (13.6, 21.4), (17.2, 21.9), (20.8, 14.2), (17.2, 12.7), (13.6, 12.2), (10.6, 15.8), (20.3, 18.6)):
        pieces.append(box(1.6, 0.5, 0.5, 0.12, 1).rotate(y=60 if abs(x - 15.5) > 4.6 else 98).move(x, -22.6, z).paint(CREAM))
    return join(*pieces)


# Hands and arms ----------------------------------------------------------------------------------
def make_hand(side=1):
    """Palm down on z=0, fingers toward the front, thumb toward +x (his right hand). Wrist at the back."""
    bones = [oval(0, 2.4, 4.0, 8.0, 7.4, 4.6), oval(0, 8.6, 4.8, 4.6, 5.4, 4.2)]
    tips = []
    for x, turn, length in ((-6.0, -20, 8.6), (-2.1, -6, 10.4), (2.1, 6, 10.2), (6.0, 19, 8.8)):
        way = Vector((math.sin(math.radians(turn)), -math.cos(math.radians(turn)), 0))
        start = Vector((x, -1.5, 3.4))
        path = [start + way * length * t + Vector((0, 0, lift)) for t, lift in ((0, 0.4), (0.35, 1.1), (0.7, 0.4), (0.95, -0.6))]
        bones.append(tube(path, [2.7, 2.65, 2.6, 2.3], 12))
        bones.append(ball(2.62, 14, 10).move(*path[-1]))
        tips.append((path[-1] + way * 1.2, turn))
    thumb = [Vector((5.5, 4.6, 3.6)), Vector((9.2, 2.6, 3.8)), Vector((11.2, -0.8, 3.2))]
    bones += [tube(thumb, [3.0, 2.8, 2.5], 12), ball(2.7, 14, 10).move(*thumb[-1])]
    tips.append((thumb[-1] + Vector((0.6, -1.4, 0)), 28))
    flesh = fuse(*bones, voxel=0.42, soften=5, triangles=2600)
    flesh.warp(lambda p: (p.x, p.y, max(0.0, p.z - 0.6)))
    flesh.paint(lambda p, n: mix(mix("#8f76d8", "#ffb0c8", 0.35), skin(p, n, 0, 9), smoothstep(-0.5, 0.35, n.z)))
    nails = [oval(0, 0, 0, 1.25, 1.55, 0.7, 12, 6).rotate(x=-22).rotate(z=turn).move(p.x, p.y, 4.05).paint("#f2e2ff") for p, turn in tips]
    # Small enough that everything you see lands inside the warning circle.
    hand = join(flesh, *nails).scale(HAND_SCALE)
    return hand if side > 0 else hand.scale(-1, 1, 1)


def make_sleeve():
    """One stretchy piece of pajama, 10 long toward the front."""
    segments = 20
    return stripes_along(tube([(0, 0, 0), (0, -10, 0)], [7.4, 6.4], segments, 60), segments)


def make_elbow():
    return join(ball(6.7, 20, 14).paint(BLUE), torus(5.6, 1.7, 24, 10).rotate(x=90).move(0, -4.2, 0).paint(CREAM))


def make_forearm():
    return tube([(0, 0, 0), (0, -10, 0)], [5.0, 3.6], 18, 60).paint(lambda p, n: mix(SKIN_DARK, SKIN_LIGHT, smoothstep(-0.9, 0.8, n.z)))


def make_left_arm():
    segments = 20
    sleeve = stripes_along(tube([(12, 0, 79), (17.5, 1.5, 73), (22.5, 2, 65), (24.5, 0, 58)], [7.0, 7.6, 7.2, 6.6], segments, 180), segments)
    elbow = ball(6.7, 20, 14).move(24.5, 0, 57).paint(BLUE)
    way = (Vector((17.5, -19, 55)) - Vector((24.5, 0, 57))).normalized()
    start = Vector((24.5, 0, 57))
    cuff = torus(5.6, 1.7, 24, 10).rotate(x=90).rotate(z=math.degrees(math.atan2(way.x, -way.y))).move(*(start + way * 4.4)).paint(CREAM)
    forearm = tube([start, start + way * 14], [5.0, 4.5], 18, 60).paint(lambda p, n: mix(SKIN_DARK, SKIN_LIGHT, smoothstep(-0.9, 0.8, n.z)))
    return join(sleeve, elbow, cuff, forearm)


# Resting on the belly: position, then degrees: tipped up, turned inward, turned out to the side.
REST_LEFT = ((8.5, -21.5, 55), (74, -58, 16))
REST_RIGHT = ((-8.5, -21.0, 61), (74, 58, -16))


# Head --------------------------------------------------------------------------------------------
EYE_RADIUS = 5.0
EYE = (5.9, -11.6, 20.6)
JAW = (0, 0.5, 6.0)


def make_head():
    face = fuse(
        oval(0, 0, 18, 15.2, 13.6, 13.4, 28, 18),
        oval(0, -1.5, 9.5, 16.2, 13.6, 9.4, 28, 18),
        oval(-10.5, -7.5, 9.5, 6.2, 6.2, 5.8), oval(10.5, -7.5, 9.5, 6.2, 6.2, 5.8),
        oval(-5.9, -9.6, 20.4, 6.2, 5.2, 6.4), oval(5.9, -9.6, 20.4, 6.2, 5.2, 6.4),
        oval(-17.3, 1.5, 15.5, 3.4, 3.2, 5.6), oval(17.3, 1.5, 15.5, 3.4, 3.2, 5.6),
        oval(0, 2, 2, 8.5, 8, 5),
        voxel=0.7, soften=8, triangles=3400,
    )
    face = carve(face, oval(0, -13.5, 5.0, 9.6, 8.0, 3.4, 28, 16))

    def paint(p, n):
        inside = (p.x / 9.75) ** 2 + ((p.y + 13.5) / 8.15) ** 2 + ((p.z - 5.0) / 3.55) ** 2
        if inside < 1.03 and (Vector((0, -13.5, 5.0)) - p).dot(n) > 0:
            return mix("#6b1838", "#3a0d24", smoothstep(-14, -7, p.y))
        color = skin(p, n, 2, 28)
        blush = max(0.0, 1 - math.hypot((abs(p.x) - 11.5) / 5.0, (p.z - 9.0) / 4.0)) if p.y < -4 else 0
        inner_ear = max(0.0, 1 - math.hypot((p.y - 0.2) / 2.6, (p.z - 15.3) / 4.2)) if abs(p.x) > 17.4 else 0
        return mix(color, PINK, min(0.8, blush * 1.1 + inner_ear * 1.4))

    face.paint(paint)
    nose = fuse(oval(0, -18.0, 13.2, 5.6, 5.0, 4.8), oval(-4.3, -15.2, 12.0, 2.7, 2.7, 2.3), oval(4.3, -15.2, 12.0, 2.7, 2.7, 2.3), voxel=0.45, triangles=700)
    nose.paint(lambda p, n: mix("#e85a78", "#ff9aa6", smoothstep(9.5, 17, p.z)))
    shine = oval(-1.9, -22.0, 15.4, 1.1, 0.7, 0.8, 12, 6).paint("#ffe3e6")
    tufts = []
    for side in (-1, 1):
        for x, y, z, lean in ((14.2, 3, 21, 62), (15.0, 5.5, 18.5, 84), (13.6, 7.5, 20.5, 70)):
            tufts.append(tube([(0, 0, 0), (0.6, 0, 3), (0.2, 0, 5.6), (1.2, 0, 8)], [2.2, 2.1, 1.4, 0.0], 9, 180).rotate(y=lean).scale(side, 1, 1).move(side * x, y, z).paint("#4a2f7a"))
    return join(face, nose, shine, *tufts)


def make_jaw():
    """Lower lip, chin and two harmless tusks. Turns around the hinge near his ears."""
    chin = fuse(oval(0, -9.0, -1.2, 11.4, 8.4, 4.4, 24, 14), oval(0, -14.0, 0.6, 8.6, 3.9, 2.6, 24, 14), voxel=0.5, triangles=1500)
    chin.paint(lambda p, n: skin(p, n, -8, 6))
    tongue = oval(0, -13.0, 2.6, 5.2, 4.4, 1.6, 18, 10).paint("#ff6f91")
    tusks = [lathe([(1.7, 0), (1.75, 1.6), (1.35, 3.6), (0.6, 5.0), (0, 5.4)], 14, 180).rotate(y=side * -8, x=8).move(side * 6.2, -16.0, 1.6).paint("#fffbe8") for side in (-1, 1)]
    return join(chin, tongue, *tusks).move(0, 0, 2.0).move(-JAW[0], -JAW[1], -JAW[2])


def eye_disc(radius, size, lift, color, dx=0.0, dz=0.0, points=24, rings=3):
    """A round spot lying on the eyeball, facing front."""
    import bmesh

    def on_ball(x, z, r):
        flat = Vector((x / radius, 0, z / radius))
        flat.y = -math.sqrt(max(0.0, 1 - flat.x ** 2 - flat.z ** 2))
        return flat * r

    bm = bmesh.new()
    hub = bm.verts.new(on_ball(dx, dz, radius + lift))
    loops = [[bm.verts.new(on_ball(dx + size * t * math.cos(a), dz + size * t * math.sin(a), radius + lift)) for a in (2 * math.pi * i / points for i in range(points))] for t in ((r + 1) / rings for r in range(rings))]
    back = [bm.verts.new(on_ball(dx + size * math.cos(a), dz + size * math.sin(a), radius - 0.3)) for a in (2 * math.pi * i / points for i in range(points))]
    bottom = bm.verts.new(on_ball(dx, dz, radius - 0.3))
    for i in range(points):
        j = (i + 1) % points
        bm.faces.new((hub, loops[0][i], loops[0][j]))
        for a, b in zip(loops, loops[1:]):
            bm.faces.new((a[i], b[i], b[j], a[j]))
        bm.faces.new((loops[-1][i], back[i], back[j], loops[-1][j]))
        bm.faces.new((bottom, back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit.Shape(bm).smooth(60).paint(color)


def make_eye():
    white = ball(EYE_RADIUS, 24, 16).paint("#fffdf2")
    return join(
        white,
        eye_disc(EYE_RADIUS, 2.9, 0.08, "#ffb524"),
        eye_disc(EYE_RADIUS, 1.65, 0.16, INK),
        eye_disc(EYE_RADIUS, 0.7, 0.24, "#ffffff", -0.95, 1.05, 14, 2),
    )


def make_lid():
    """The front quarter of a shell over the eye, straight up at rest. Turns forward to close."""
    import bmesh

    outer, inner, wide, long = EYE_RADIUS + 0.75, EYE_RADIUS + 0.35, 20, 10
    # A band from the hinge line (x axis) sweeping 125 degrees, like half an orange peel.
    sweep = math.radians(125)

    def point(u, v, r):
        across = math.pi * u
        turn = sweep * v
        x, c = math.cos(across) * r, math.sin(across) * r
        # v = 0 is the lid's edge. At rest the edge points up and slightly forward.
        return (x, c * math.sin(turn - math.radians(12)), c * math.cos(turn - math.radians(12)))

    bm = bmesh.new()
    sheets = []
    for r in (outer, inner):
        sheets.append([[bm.verts.new(point(max(0.02, min(0.98, i / wide)), j / long, r)) for i in range(wide + 1)] for j in range(long + 1)])
    top, under = sheets
    for j in range(long):
        for i in range(wide):
            bm.faces.new((top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i]))
            bm.faces.new((under[j][i + 1], under[j][i], under[j + 1][i], under[j + 1][i + 1]))
    for i in range(wide):
        bm.faces.new((top[0][i + 1], top[0][i], under[0][i], under[0][i + 1]))
        bm.faces.new((top[long][i], top[long][i + 1], under[long][i + 1], under[long][i]))
    for j in range(long):
        bm.faces.new((top[j][0], top[j + 1][0], under[j + 1][0], under[j][0]))
        bm.faces.new((top[j + 1][wide], top[j][wide], under[j][wide], under[j + 1][wide]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lid = kit.Shape(bm).smooth(60).paint(lambda p, n: mix("#8f76d8", "#b7a2f5", smoothstep(-6, 6, p.z)))
    lash = [point(max(0.03, min(0.97, i / 16)), -0.01, outer - 0.1) for i in range(17)]
    return join(lid, tube(lash, 0.55, 8, 180).paint(INK))


def make_brow():
    return tube([(-5.4, 0.6, -0.9), (-2.6, -0.4, 0.7), (0.6, -0.8, 1.1), (3.6, -0.4, 0.5), (5.8, 0.7, -0.9)], [1.0, 1.9, 2.1, 1.8, 0.9], 12, 180).paint("#4a2f7a")


def make_cap():
    spine = [(0, 1.5, 24.5), (0, 2, 29), (0.4, 2.6, 33), (2.2, 3, 37), (6.2, 3, 40.5), (11.5, 2.4, 41.4), (16.5, 1.4, 38.8), (19.6, 0.4, 34), (20.6, -0.2, 29.5)]
    radii = [13.4, 12.9, 11.4, 9.4, 7.2, 5.4, 4.0, 2.9, 2.0]
    cap = tube(spine, radii, 28, 180)
    cap.bm.faces.ensure_lookup_table()
    cap.bm.faces.index_update()
    for face in cap.bm.faces:
        color = kit.rgb(CORAL if (face.index // 28) % 2 == 0 else "#ffd23f")
        for loop in face.loops:
            loop[cap.layer] = (*color, 1)
    trim = torus(13.6, 2.5, 36, 12).scale(1.02, 0.98, 1).wobble(0.35, 0.8, seed=3).move(0, 1.2, 24.6).paint(lambda p, n: mix("#e9d9bb", CREAM, smoothstep(-0.8, 0.4, n.z)))
    pom = ball(3.9, 18, 12).wobble(0.4, 1.4, seed=5).move(20.8, -0.4, 26.4).paint(lambda p, n: mix("#e9d9bb", CREAM, smoothstep(-0.8, 0.4, n.z)))
    return join(cap, trim, pom).rotate(x=-8, about=(0, 0, 22))


def make_bubble():
    return join(ball(1, 18, 12).move(0, 0, 0.98).paint("#bfe9ff"))


def build():
    giant = Model("Giant", [
        Part("Chair", make_chair(), budget=4200, ao=0.45),
        Part("Body", make_body().move(0, 0, -36), at=(0, 0, 36), budget=3600, ao=0.35),
        Part("Legs", make_legs(), budget=2200, ao=0.35),
        Part("Slippers", make_slippers(), budget=3600, ao=0.3),
        Part("ArmL", make_left_arm(), budget=1800, ao=0.3),
    ])
    # Pieces of the head turn on their own pivots, so each is scaled together with its place.
    brow, bubble = (6.6, -13.6, 27.4), (-4.6, -17.2, 10.6)
    pieces = [
        ("Head", make_head(), (0, 0, 0), 6000, 0.35, True),
        ("Jaw", make_jaw(), JAW, 2600, 0.2, False),
        ("Cap", make_cap(), (0, 0, 0), 2200, 0.25, True),
        ("Bubble", make_bubble(), bubble, 500, 0, False),
    ]
    for letter, side in (("L", 1), ("R", -1)):
        eye = (side * EYE[0], EYE[1], EYE[2])
        pieces += [
            ("Eye" + letter, make_eye(), eye, 1400, 0, False),
            ("Lid" + letter, make_lid(), eye, 1300, 0, False),
            ("Brow" + letter, make_brow().scale(side, 1, 1), (side * brow[0], brow[1], brow[2]), 300, 0, False),
        ]
    head = Model("GiantHead", [
        Part(name, shape.scale(HEAD_SCALE), at=Vector(at) * HEAD_SCALE, budget=budget, ao=ao, casts=casts) for name, shape, at, budget, ao, casts in pieces
    ], grounded=False)
    hand = Model("GiantHand", [Part("Hand", make_hand(), budget=3400, ao=0.3)])
    left_hand = Model("GiantLeftHand", [Part("Hand", make_hand(-1), budget=3400, ao=0.3)])
    arm = [
        Model("GiantSleeve", [Part("Sleeve", make_sleeve(), budget=300, ao=0)], grounded=False),
        Model("GiantElbow", [Part("Elbow", make_elbow(), budget=1200, ao=0)], grounded=False),
        Model("GiantForearm", [Part("Forearm", make_forearm(), budget=300, ao=0)], grounded=False),
    ]
    return giant, head, (hand, left_hand), arm


# Poses for the pictures. The game has its own copy in ClientConfig.Giant.
MOODS = {
    "Asleep": dict(head=(14, 13, 0), lids=(118, 118), brows=(-8, 0), jaw=7, eyes=(0, 0), bubble=3.4),
    "Stirring": dict(head=(6, 5, 12), lids=(72, 118), brows=(-14, 2.2), jaw=2, eyes=(-10, 20), bubble=0),
    "Awake": dict(head=(10, 0, -14), lids=(8, 8), brows=(20, -0.6), jaw=14, eyes=(14, -10), bubble=0),
}


def turned(objects, name, matrix):
    for obj in objects:
        if obj.name.split(".")[0] == name:
            obj.matrix_world = obj.matrix_world @ matrix


def rot(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 4, axis)


def resting(at, turn):
    return Matrix.Translation(at) @ rot("Z", turn[2]) @ rot("X", turn[0]) @ rot("Z", turn[1])


def segment(model, start, end):
    start, end = Vector(start), Vector(end)
    turn = Vector((0, -1, 0)).rotation_difference(end - start).to_matrix().to_4x4()
    for obj in model.place():
        obj.matrix_world = Matrix.Translation(start) @ turn @ Matrix.Diagonal((1, (end - start).length / 10, 1, 1))


def pose(models, mood, hand_at=None):
    giant, head, (hand, left_hand), (sleeve, elbow, forearm) = models
    look = MOODS[mood]
    giant.place()
    pitch, roll, yaw = look["head"]
    placed = head.place()
    base = Matrix.Translation(NECK) @ rot("Z", yaw) @ rot("X", pitch) @ rot("Y", roll)
    for obj in placed:
        obj.matrix_world = base @ obj.matrix_world
    turned(placed, "Jaw", rot("X", look["jaw"]))
    for side, letter in ((1, "L"), (-1, "R")):
        turned(placed, "Lid" + letter, rot("X", look["lids"][0 if letter == "L" else 1]))
        turned(placed, "Eye" + letter, rot("Z", look["eyes"][1]) @ rot("X", look["eyes"][0]))
        turned(placed, "Brow" + letter, Matrix.Translation((0, 0, look["brows"][1])) @ rot("Y", side * -look["brows"][0]))
    turned(placed, "Bubble", Matrix.Translation((0, 0, -look["bubble"] * 1.2)) @ Matrix.Scale(max(0.001, look["bubble"]), 4))
    for rest, model in ((REST_LEFT, left_hand),) if hand_at else ((REST_LEFT, left_hand), (REST_RIGHT, hand)):
        for obj in model.place():
            obj.matrix_world = resting(*rest)
    if hand_at:
        for obj in hand.place():
            obj.matrix_world = Matrix.Translation(hand_at) @ rot("Z", math.degrees(math.atan2(hand_at[0], -hand_at[1])))
        wrist, bend = Vector(hand_at) + Vector((0, 6, 4.3)), (Vector(SHOULDER) + Vector(hand_at)) / 2 + Vector((0, 0, 30))
    else:
        at, turn = REST_RIGHT
        wrist = resting(at, turn) @ Vector((0, 6, 4.3))
        bend = Vector((-24.5, 0, 58))
    segment(sleeve, SHOULDER, bend)
    segment(forearm, bend, wrist)
    turn = Vector((0, -1, 0)).rotation_difference(wrist - bend).to_matrix().to_4x4()
    for obj in elbow.place():
        obj.matrix_world = Matrix.Translation(bend) @ turn


def main():
    kit.reset()
    models = build()
    giant, head, hands, arm = models
    for model in (giant, head, *hands, *arm):
        print(f"  {model.name}: " + "  ".join(f"{p.name}:{p.triangles}" for p in model.parts))
    kit.export("Giant", [giant, head, *hands, *arm])
    shots = (
        ("giant_asleep", "Asleep", None, (-30, -175, 70), (0, -4, 66), (900, 1000), 42),
        ("giant_stirring", "Stirring", None, (20, -150, 74), (0, -4, 80), (900, 1000), 52),
        ("giant_awake", "Awake", (-45, -95, 0), (-150, -190, 70), (-20, -40, 50), (1200, 1000), 34),
        ("giant_from_floor", "Asleep", None, (18, -120, 7), (0, 0, 58), (1200, 1000), 28),
    )
    for name, mood, hand_at, eye, at, size, lens in shots:
        kit.clear_scene()
        kit.studio(floor="#e8d6b6")
        pose(models, mood, hand_at)
        kit.person((-24, -62, 0))
        kit.shoot(name, eye, at, size, lens=lens, samples=40)


if __name__ == "__main__":
    main()
