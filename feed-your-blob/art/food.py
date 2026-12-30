"""Prompt 04: the 16 foods. Names, lengths and tilts come from FoodConfig."""
import math
import random
import sys

import kit  # imports bpy first, which mathutils needs
from kit import Model, Part, ball, box, carve, cylinder, fit, join, lathe, mix, prism, scatter, smoothstep, stick, torus, tube
from mathutils import Vector

FOODS = kit.config("FoodConfig")["List"]


def up(low, high, bottom, top):
    """Paint that fades from one color to another with height."""
    return lambda p, n: mix(bottom, top, smoothstep(low, high, p.z))


# Kitchen floor -------------------------------------------------------------------------------
def crumb():
    """A broken bit of chocolate chip cookie, so it reads as food and not as a pebble."""

    def chunk(size, seed):
        shape = ball(size, 14, 9).scale(1.3, 1, 0.78).wobble(size * 0.13, 2.4 / size, seed).smooth(180)
        # Snapped off on one side: flat, pale and rough.
        shape.warp(lambda p: (min(p.x, size * (0.62 + 0.1 * math.sin(p.z * 6 / size) * math.cos(p.y * 5 / size))), p.y, p.z)).smooth(38)
        return shape.paint(lambda p, n: "#ffdc9a" if n.x > 0.75 else mix("#b06a26", "#e3a655", smoothstep(-0.6, 0.9, n.z)))

    def chip(x, y, z, size):
        return ball(size, 9, 6).scale(1, 1, 0.8).move(x, y, z).paint(up(z - size, z + size, "#3b1d10", "#7a4529"))

    return join(
        chunk(1.0, 3).move(0, 0, 0.78), chip(-0.25, -0.78, 1.15, 0.3), chip(0.35, -0.2, 1.5, 0.27), chip(-0.8, 0.15, 1.25, 0.25),
        chunk(0.4, 8).move(1.35, -0.7, 0.31), chunk(0.27, 5).move(-1.3, -0.85, 0.21), chip(0.55, -1.25, 0.14, 0.17),
    )


def fry():
    """Crinkle-cut, because a plain stick with a red end looks like a match."""
    import bmesh

    def bar(length, thick, cuts, bevel, segments):
        shape = box(length, thick, thick, bevel, segments)
        long_edges = [e for e in shape.bm.edges if abs((e.verts[0].co - e.verts[1].co).x) > length * 0.5]
        bmesh.ops.subdivide_edges(shape.bm, edges=long_edges, cuts=cuts, use_grid_fill=True)
        return shape

    def bend(depth):
        return lambda p: (p.x, p.y, p.z * (1 + depth * math.sin(p.x * 2 * math.pi / 1.05)) - 0.03 * p.x * p.x)

    potato = bar(7, 1.5, 26, 0.14, 1).warp(bend(0.22)).smooth(55)
    potato.paint(lambda p, n: mix(mix("#f2b431", "#ffe58a", smoothstep(-0.5, 0.75, p.z + 0.03 * p.x * p.x)), "#d98e1c", smoothstep(2.9, 3.6, -p.x)))
    # Ketchup coats one end smoothly and drips, instead of sitting on it like a match head.
    sauce = bar(2.5, 2.0, 5, 0.42, 3).warp(lambda p: (p.x + 0.16 * math.sin(p.y * 3 + p.z * 2) * smoothstep(0.4, 1.2, -p.x), p.y, p.z)).move(2.5, 0, 0).warp(bend(0.07)).smooth(180)
    sauce.paint(up(-1.1, 0.8, "#b80f1f", "#ff4035"))
    drip = tube([(2.0, -0.9, 0.0), (1.98, -1.02, -0.5), (1.96, -1.0, -1.15), (1.96, -0.96, -1.75)], [0.25, 0.27, 0.22, 0.36], 8, 180).paint("#d8182a")
    blob_ = tube([(3.0, -0.9, -0.1), (3.0, -1.0, -0.65), (3.0, -0.96, -1.3)], [0.2, 0.22, 0.28], 8, 180).paint("#d8182a")
    return join(potato, sauce, drip, blob_)


def grape():
    body = ball(1.35, 20, 13).scale(1, 1, 1.12).move(0, 0, 1.5).paint(up(0.1, 2.8, "#5a189a", "#b04cf0"))
    shine = ball(0.36, 10, 6).scale(1, 0.4, 1.3).rotate(y=24).move(-0.55, -1.02, 2.2).paint("#ecd2ff")
    stem = tube([(0, 0, 2.85), (0.03, 0, 3.25), (0.2, 0, 3.6)], [0.2, 0.15, 0.19], 7).paint("#7a5230")
    leaf = leaf_shape(1.5, 1.05).rotate(y=-20, z=12).move(0.12, -0.1, 3.05)
    return join(body, shine, stem, leaf)


def leaf_shape(length, width, color="#58b947"):
    points = 9
    outline = []
    for i in range(points + 1):
        t = i / points
        outline.append((length * t, width / 2 * math.sin(math.pi * t ** 0.8)))
    outline += [(x, -y) for x, y in reversed(outline[1:-1])]
    outline.reverse()
    shape = prism([(x, y) for x, y in outline], 0.12)
    return shape.warp(lambda p: (p.x, p.y, p.z + 0.25 * math.sin(p.x / length * math.pi) - abs(p.y) * 0.25)).paint(lambda p, n: mix(color, "#a8e063", 0.6 * smoothstep(0, length, p.x)))


def moldy_cheese():
    wedge = prism([(-2.5, -1.5), (2.5, -1.75), (2.5, 1.75), (-2.5, 1.5)], 2.9, 0)
    # Slope the top into a classic wedge.
    wedge.warp(lambda p: (p.x, p.y, p.z if p.z < 0.1 else 1.05 + (p.x + 2.5) / 5 * 2.05))
    holes = [((0.9, -1.78, 1.2), 0.55), ((-0.75, -1.66, 0.75), 0.36), ((1.85, -1.8, 2.15), 0.3), ((2.5, 0.4, 1.7), 0.6), ((1.2, 0.5, 2.62), 0.52), ((-1.3, 0.55, 1.62), 0.34), ((2.5, -1.0, 0.7), 0.32)]
    cutters = [ball(r, 12, 8).move(*c) for c, r in holes]
    cheese = carve(wedge, *cutters).smooth(38)

    def color(p, n):
        for center, r in holes:
            if (p - Vector(center)).length < r * 1.03:
                return "#d08a12"
        return mix("#f5b921", "#ffd95a", smoothstep(-0.2, 1, n.z))

    cheese.paint(color)
    fuzz = []
    # Mold: lumpy green-blue islands with a paler rim, plus a slime trail.
    for (x, y), size, seed in (((-0.1, -0.7), 0.8, 1), ((-1.75, -0.35), 0.52, 2), ((1.9, -0.75), 0.56, 3), ((0.35, 1.0), 0.5, 5)):
        z = 1.05 + (x + 2.5) / 5 * 2.05
        fuzz.append(ball(size, 10, 6).scale(1.15, 1, 0.42).wobble(0.13, 5, seed).rotate(y=-22).move(x, y, z).paint(lambda p, n: mix("#2f9e63", "#a7f070", max(0.0, n.z) ** 2)))
        for k in range(3):
            a = k * 2.1 + seed
            fuzz.append(ball(size * 0.24, 6, 4).move(x + size * 0.55 * math.cos(a), y + size * 0.55 * math.sin(a), z + size * 0.42 + 0.22 * math.cos(a)).paint("#d5ff9c"))
    drip = tube([(-0.35, -1.55, 1.95), (-0.35, -1.74, 1.6), (-0.34, -1.76, 1.1), (-0.34, -1.75, 0.72)], [0.24, 0.24, 0.2, 0.3], 8, 180).paint("#58c46b")
    return join(cheese, drip, *fuzz)


# Countertop ----------------------------------------------------------------------------------
def strawberry():
    body = lathe([(0, 0), (0.55, 0.12), (1.1, 0.6), (1.62, 1.4), (1.95, 2.3), (2.02, 3.0), (1.8, 3.6), (1.25, 3.95), (0, 4.0)], 20, 180)
    body.wobble(0.05, 1.2, 2).paint(up(0, 3.6, "#c9102b", "#ff3f4e"))
    seeds = [stick(ball(0.15, 6, 4).scale(0.75, 0.5, 1.2).rotate(x=90), p, n, sink=-0.0).paint("#ffe08a") for p, n in scatter(body, 22, 11, lambda p, n: 0.5 < p.z < 3.4, 0.62)]
    leaves = [leaf_shape(2.0, 1.0, "#3f9d3a").rotate(y=16, z=360 / 6 * k + 12).move(0, 0, 3.98) for k in range(6)]
    stem = tube([(0, 0, 3.9), (0.05, 0, 4.5), (0.3, 0, 4.95)], [0.22, 0.17, 0.22], 7).paint("#6bbf59")
    return join(body, stem, *seeds, *leaves)


def cookie():
    disc = lathe([(0, 0), (3.2, 0), (3.75, 0.2), (3.95, 0.6), (3.7, 1.02), (3.0, 1.26), (1.5, 1.36), (0, 1.38)], 30, 60)
    disc.wobble(0.09, 1.1, 6)
    bite = [cylinder(1.05, 4, 14).move(x, y, -1) for x, y in ((3.35, 2.75), (2.2, 3.75), (4.15, 1.55))]
    disc = carve(disc, *bite).smooth(42)
    disc.paint(lambda p, n: "#f2cf8d" if (n.z < 0.35 and p.x + p.y > 3.4 and 0.05 < p.z < 1.3) else mix("#b8752e", "#dfa253", smoothstep(-0.1, 0.9, n.z)))
    chips = []
    for x, y, r in ((-1.8, 1.7, 0.62), (0.2, 2.15, 0.52), (-2.6, -0.4, 0.52), (-0.4, 0.2, 0.66), (1.7, 0.55, 0.56), (-1.3, -1.9, 0.62), (0.75, -1.75, 0.68), (2.45, -1.35, 0.5), (0.4, -3.0, 0.42)):
        chips.append(ball(r, 10, 7).scale(1, 1, 0.75).wobble(0.06, 3, int(x * 7)).move(x, y, 1.32).paint(up(1.2, 1.8, "#3b1d10", "#6f3d24")))
    return join(disc, *chips)


def chili():
    path, radii = [], []
    for i in range(12):
        t = i / 11
        path.append((-3.6 + 7.2 * t, 0, 1.35 - 1.15 * math.sin(t * math.pi * 0.95) + 1.15 * t ** 3))
        radii.append((0.98 * (1 - t ** 2.2) + 0.05) * (0.86 + 0.14 * math.sin(t * 3)) if i < 11 else 0)
    body = tube(path, radii, 14, 180).paint(lambda p, n: mix(mix("#e01020", "#ff5a3c", max(0, n.z) * 0.6), "#ff9d2e", smoothstep(1.6, 3.6, p.x)))
    shine = tube([(-2.3, -0.62, 1.32), (-1.2, -0.74, 0.96), (0.1, -0.72, 0.8)], [0.0, 0.15, 0.0], 6, 180).paint("#ffc9bd")
    cap = lathe([(0, 0.34), (0.6, 0.3), (1.02, 0.02), (1.1, -0.28), (0.95, -0.22), (0, -0.1)], 10, 60).warp(lambda p: (p.x, p.y, p.z - 0.16 * abs(math.sin(2.5 * math.atan2(p.y, p.x))) * (math.hypot(p.x, p.y) > 0.9)))
    cap.rotate(y=-62).move(-3.65, 0, 1.36).paint(up(0.2, 2.2, "#2f8f3a", "#6fd04f"))
    stem = tube([(-3.8, 0, 1.4), (-4.35, 0, 1.78), (-4.6, 0, 2.4), (-4.4, 0, 2.95)], [0.24, 0.2, 0.18, 0.25], 8).paint("#4aa844")
    flames = []
    # A little flame at the tip says "Fire" before the player ever reads anything.
    for dx, size, lean in ((0, 1.45, 12), (-0.55, 0.95, -18), (0.5, 0.9, 40)):
        rings = [(0, 0), (0.36, 0.22), (0.5, 0.6), (0.4, 1.05), (0.2, 1.5), (0, 1.95)]
        flame = lathe([(r * size, z * size) for r, z in rings], 9, 180).paint(lambda p, n, s=size: mix(mix("#fff17a", "#ffb01f", smoothstep(0.1 * s, 0.8 * s, p.z)), "#ff5a1f", smoothstep(0.8 * s, 1.9 * s, p.z)))
        flames.append(flame.rotate(y=lean).move(3.4 + dx, 0, 0.85))
    return join(body, shine, cap, stem, *flames)


def pizza_slice():
    half, length = 5.4, 16.5

    def triangle(w, front, back):
        return [(0, front), (w, back), (w * 0.5, back + 0.9), (-w * 0.5, back + 0.9), (-w, back)]

    base = prism(triangle(half, -length / 2, length / 2 - 1.2), 1.0, 0.3).paint(lambda p, n: mix("#d9973f", "#f0bd6b", smoothstep(-1, 0.6, n.z)))
    sauce = prism(triangle(half * 0.93, -length / 2 + 0.9, length / 2 - 1.5), 0.55, 0.15).move(0, 0, 0.85).paint("#d62f1f")
    # Cheese that sags over the edges in drips.
    outline = []
    left, right = Vector((-half * 0.93, length / 2 - 1.4)), Vector((half * 0.93, length / 2 - 1.4))
    tip = Vector((0, -length / 2 + 0.55))
    for a, b in ((tip, right), (left, tip)):
        for i in range(12):
            t = i / 12
            p = a.lerp(b, t)
            side = Vector(((b - a).y, -(b - a).x)).normalized()
            outline.append(tuple(p + side * (0.18 + 0.5 * max(0, math.sin(t * math.pi * 5)))))
        if a is tip:
            outline.append(tuple(right))
    cheese = prism(outline, 0.75, 0.24, 2).move(0, 0, 1.2)

    def droop(p):
        edge = abs(p.x) - (p.y - tip.y) / (right.y - tip.y) * half * 0.93
        return (p.x, p.y, p.z - 0.85 * smoothstep(0.0, 0.7, edge))

    cheese.warp(droop).smooth(50).paint(lambda p, n: mix("#f7a81b", "#ffd75e", smoothstep(-0.3, 0.9, n.z)))
    crust = tube([(-half - 0.55, length / 2 - 1.15, 1.1), (-half * 0.55, length / 2 + 0.05, 1.35), (0, length / 2 + 0.35, 1.45), (half * 0.55, length / 2 + 0.05, 1.35), (half + 0.55, length / 2 - 1.15, 1.1)], [1.05, 1.45, 1.5, 1.45, 1.05], 11, 180)
    crust.wobble(0.1, 1.0, 3).paint(up(0.2, 2.7, "#b86a22", "#f0b45c"))
    tops = []
    for x, y, r in ((-1.9, 4.1, 1.5), (2.2, 3.1, 1.4), (-0.5, -0.4, 1.4), (0.35, -4.1, 1.0)):
        disc = lathe([(0, 0), (r, 0), (r * 1.04, 0.2), (r * 0.96, 0.44), (r * 0.8, 0.36), (0, 0.27)], 14, 40)
        tops.append(disc.move(x, y, 1.83).paint(lambda p, n, r=r, x=x, y=y: mix("#e0402f", "#a8201a", smoothstep(r * 0.72, r * 0.95, math.hypot(p.x - x, p.y - y)))))
    for x, y, turn in ((0.4, 5.6, 20), (-1.6, 1.6, 140), (1.3, 0.4, 250), (-0.2, -2.4, 70)):
        tops.append(leaf_shape(1.5, 0.95, "#2f8f3a").rotate(z=turn).move(x, y, 1.98))
    return join(base, sauce, cheese, crust, *tops)


# Fridge --------------------------------------------------------------------------------------
def cupcake():
    segments = 32
    cup = lathe([(2.0, 0), (2.15, 0.1), (2.75, 2.7), (2.6, 2.8)], segments, 25)
    cup.warp(lambda p: (p.x * (1 + 0.05 * math.cos(16 * math.atan2(p.y, p.x))), p.y * (1 + 0.05 * math.cos(16 * math.atan2(p.y, p.x))), p.z))
    cup.paint(lambda p, n: mix("#29b6c6", "#7de8ee", smoothstep(-0.2, 0.4, math.cos(16 * math.atan2(p.y, p.x)))))
    path, radii = [], []
    turns, steps = 3.1, 44
    for i in range(steps + 1):
        t = i / steps
        a = t * turns * 2 * math.pi
        r = 2.05 * (1 - t) ** 0.85
        path.append((r * math.cos(a), r * math.sin(a), 3.15 + 3.0 * t))
        radii.append(1.0 * (1 - t * 0.62) if 0 < i < steps else 0.0)
    swirl = tube(path, radii, 9, 180).paint(up(2.6, 6.4, "#ff6fa5", "#ffc2da"))
    core = lathe([(0, 2.6), (2.6, 2.7), (2.2, 3.6), (1.2, 5.0), (0, 6.0)], 16, 180).paint("#ff86b3")
    cherry = ball(0.72, 14, 9).move(0.05, 0, 6.95).paint(up(6.3, 7.6, "#b3001b", "#ff3347"))
    stem = tube([(0.05, 0, 7.5), (0.2, 0, 8.05), (0.62, 0, 8.45)], [0.09, 0.08, 0.11], 5).paint("#4f7f32")
    colors = ("#fff275", "#7de8ee", "#ffffff", "#9b5de5")
    sprinkles = [stick(box(0.2, 0.2, 0.62, 0).rotate(x=90, z=37 * i), p, n, sink=-0.05).paint(colors[i % 4]) for i, (p, n) in enumerate(scatter(swirl, 16, 21, lambda p, n: n.z > 0.1 and math.hypot(p.x, p.y) > p.z * -0.35 + 2.6, 0.95))]
    return join(cup, core, swirl, cherry, stem, *sprinkles)


def ice_cream():
    segments = 20
    cone = lathe([(0, 0), (0.25, 0.12)] + [(0.25 + 1.95 * (i / 9), 0.12 + 5.1 * (i / 9)) for i in range(1, 10)] + [(2.05, 5.4)], segments, 25)
    # Twist the grid so the painted squares become waffle diamonds.
    cone.warp(lambda p: (p.x * math.cos(p.z * 0.16) - p.y * math.sin(p.z * 0.16), p.x * math.sin(p.z * 0.16) + p.y * math.cos(p.z * 0.16), p.z))
    cone.bm.normal_update()
    for face in cone.bm.faces:
        c = face.calc_center_median()
        a = int((math.atan2(c.y, c.x) - c.z * 0.16 + 4 * math.pi) / (2 * math.pi) * segments + 0.001)
        dark = (a + int((c.z - 0.12) / 0.567)) % 2 == 0
        for loop in face.loops:
            loop[cone.layer] = (*kit.rgb("#d9953f" if dark else "#f7c876"), 1)
    collar = lathe([(1.8, 4.85), (2.35, 4.95), (2.5, 5.2), (2.4, 5.45), (1.9, 5.5)], segments, 180).paint("#eeb45c")

    def scoop(radius, z, low, high, seed):
        body = ball(radius, 16, 10).wobble(0.09, 1.4, seed).move(0, 0, z).paint(up(z - radius, z + radius * 0.8, low, high))
        skirt = torus(radius * 0.9, radius * 0.24, 20, 6, 0.85)
        skirt.warp(lambda p: (p.x, p.y, p.z - 0.34 * max(0, math.sin(5 * math.atan2(p.y, p.x) + seed)))).move(0, 0, z - radius * 0.52).paint(low)
        return [body, skirt]

    pieces = [cone, collar, *scoop(2.35, 6.75, "#4cc0f5", "#a9e8ff", 1), *scoop(1.95, 9.55, "#cfe9fb", "#ffffff", 4)]
    for x, y, z, h, r, side, back in ((0.55, 0.1, 10.9, 1.9, 0.42, 16, 0), (-0.45, 0, 10.95, 1.45, 0.36, -18, 0), (0.1, 0.55, 10.8, 1.5, 0.36, 2, -26)):
        crystal = lathe([(r * 0.7, 0), (r, h * 0.6), (0, h)], 6, 5).paint(lambda p, n, h=h: mix("#3fb2f7", "#e4f8ff", smoothstep(0, h, p.z)))
        pieces.append(crystal.rotate(x=-back, y=side).move(x, y, z))
    drip = tube([(0.9, -1.9, 5.9), (0.92, -2.4, 5.3), (0.92, -2.38, 4.6), (0.9, -2.16, 4.1)], [0.3, 0.3, 0.24, 0.36], 8, 180).paint("#4cc0f5")
    return join(*pieces, drip)


def cake_slice():
    def wedge(inset, z, height, bevel, grow=0.0):
        w, l = 3.7 - inset, 6.2 - inset
        outline = [(0, -l - grow), (w + grow * 0.6, l), (w * 0.52, l + 0.75), (-w * 0.52, l + 0.75), (-w - grow * 0.6, l)]
        return prism(outline, height, bevel, 2).move(0, 0, z)

    sponge = "#f6c667"
    layers = [
        wedge(0.12, 0, 2.1, 0.12).paint(up(0, 2, "#e5a63f", sponge)),
        wedge(0, 2.0, 0.75, 0.26, 0.12).paint("#fff6ea"),
        wedge(0.12, 2.65, 2.1, 0.12).paint(up(2.6, 4.7, "#e5a63f", sponge)),
        wedge(0, 4.6, 1.15, 0.36, 0.28).paint(lambda p, n: mix("#f0568c", "#ff9cc0", smoothstep(-0.2, 0.9, n.z))),
    ]
    back = tube([(-3.75, 6.3, 0.1), (-3.75, 6.3, 2.5), (-3.75, 6.3, 5.2)], 0.1, 4)
    icing = prism([(3.95, 5.9), (3.95, 6.6), (2.1, 7.55), (-2.1, 7.55), (-3.95, 6.6), (-3.95, 5.9)], 5.5, 0.25, 2).paint(lambda p, n: mix("#e84d84", "#ff86b1", smoothstep(0, 5.5, p.z)))
    del back
    drips = []
    for x_side in (-1, 1):
        for t, long in ((0.24, 0.8), (0.42, 1.5), (0.6, 0.95), (0.78, 1.75)):
            x, y = x_side * (3.75 * t + 0.1), -6.35 + 12.5 * t
            drips.append(tube([(x, y, 5.1), (x + x_side * 0.24, y - 0.08, 4.75), (x + x_side * 0.22, y - 0.08, 4.75 - long * 0.6), (x + x_side * 0.2, y - 0.08, 4.75 - long)], [0.42, 0.42, 0.34, 0.42], 8, 180).paint("#f0568c"))
    swirl = lathe([(0, 5.6), (1.5, 5.65), (1.6, 6.1), (1.1, 6.55), (0, 6.7)], 14, 180).warp(lambda p: (p.x * (1 + 0.1 * math.cos(7 * math.atan2(p.y, p.x))), p.y * (1 + 0.1 * math.cos(7 * math.atan2(p.y, p.x))) + 3.6, p.z)).paint("#fff6ea")
    berry = strawberry_small().move(0, 3.6, 6.35)
    return join(*layers, icing, swirl, berry, *drips)


def strawberry_small():
    body = lathe([(1.0, 0), (1.35, 0.35), (1.3, 0.95), (0.95, 1.7), (0.45, 2.3), (0, 2.5)], 14, 180).paint(up(0, 2.4, "#d3122e", "#ff4557"))
    seeds = [stick(ball(0.12, 5, 3), p, n).paint("#ffe08a") for p, n in scatter(body, 12, 5, lambda p, n: 0.3 < p.z < 2.1, 0.55)]
    return join(body, *seeds)


def milk():
    w = 3.4
    body = box(w * 2, w * 2, 11, 0.28, 2).move(0, 0, 5.5).paint("#f7fbff")
    band = box(w * 2 + 0.1, w * 2 + 0.1, 3.6, 0.28, 2).move(0, 0, 1.9).paint(up(0, 3.6, "#1769d2", "#3f98f7"))
    # Gable roof, folded like a real carton.
    roof = prism([(-w, 0), (w, 0), (0.42, 4.1), (-0.42, 4.1)], w * 2, 0.16, 2).rotate(x=90).move(0, w, 10.75).paint(lambda p, n: mix("#1f74da", "#63b0ff", smoothstep(-0.2, 0.8, n.z)))
    fin = box(0.95, w * 2 + 0.05, 1.9, 0.2, 2).move(0, 0, 15.6).paint("#eef6ff")
    cap = cylinder(1.05, 0.9, 16, 0.2).rotate(y=48).move(1.75, -0.2, 12.85).paint("#ff4d5e")

    def flat(outline, color, lift=0.14, at=(0, 0), z=0.0):
        """A raised sticker on the front."""
        return prism(outline, lift, 0.05, 1).rotate(x=90).move(at[0], -w + 0.02, z).paint(color)

    drop = [(1.45 * math.sin(a) * (1 if math.cos(a) < 0 else (1 - 0.5 * math.cos(a) ** 1.5)), -1.45 * -math.cos(a) * (1.0 if math.cos(a) < 0 else 1.55)) for a in (-2 * math.pi * i / 22 for i in range(22))]
    label = flat(drop, "#2f8df0", 0.2, (0, 0), 6.9)
    glint = flat([(0.34 * math.cos(a), 0.62 * math.sin(a)) for a in (2 * math.pi * i / 10 for i in range(10))], "#d4ebff", 0.3, (-0.55, 0), 6.55)
    # Cow patches wrap onto the sides so it reads as milk from every angle.
    patches = []
    for x, z, sx, sz, seed in ((-2.3, 9.4, 1.2, 1.0, 1), (2.45, 4.7, 1.0, 1.25, 2), (2.4, 9.5, 0.85, 0.75, 3), (-2.6, 4.6, 0.75, 0.6, 5)):
        rng = random.Random(seed)
        outline = [(sx * (1 + rng.uniform(-0.2, 0.2)) * math.cos(a), sz * (1 + rng.uniform(-0.2, 0.2)) * math.sin(a)) for a in (2 * math.pi * i / 11 for i in range(11))]
        patches.append(flat(outline, "#33333f", 0.12, (x, 0), z))
    for side in (-1, 1):
        for y, z, s in ((-0.8, 8.6, 1.5), (1.5, 5.2, 1.1)):
            patches.append(ball(s, 12, 7).scale(0.06, 1.15, 0.9).move(side * (w + 0.02), y, z).paint("#33333f"))
    return join(body, band, roof, fin, cap, label, glint, *patches)


# Giant's table -------------------------------------------------------------------------------
def donut():
    ring = torus(3.1, 1.75, 26, 9, 0.82).paint(up(-1.3, 0.9, "#c77a2c", "#f0b765"))
    icing = torus(3.1, 1.92, 34, 11, 0.84)

    def drape(p):
        a = math.atan2(p.y, p.x)
        limit = -0.05 + 0.42 * math.sin(a * 7 + 1) * (math.hypot(p.x, p.y) > 3.1) + 0.2 * math.sin(a * 4)
        # Everything under the wavy line tucks up inside the dough.
        if p.z < limit:
            r = math.hypot(p.x, p.y)
            pull = 3.1 + (r - 3.1) * 0.8
            return (p.x / r * pull, p.y / r * pull, max(p.z * 0.4, -0.2) + 0.1)
        return p

    icing.warp(drape).smooth(70).paint(lambda p, n: mix("#ff4f9a", "#ff9cca", smoothstep(-0.3, 1.0, n.z)))
    colors = ("#fff275", "#5ad1ff", "#ffffff", "#8cf06a", "#a66bff")
    sprinkles = [stick(tube([(0, -0.38, 0), (0, 0.38, 0)], 0.15, 6, 180), p, n, spin=i * 2.1, sink=-0.08).paint(colors[i % 5]) for i, (p, n) in enumerate(scatter(icing, 18, 3, lambda p, n: n.z > 0.45, 1.0))]
    return join(ring, icing, *sprinkles)


def burger():
    bottom = lathe([(0, 0), (4.6, 0), (5.3, 0.35), (5.5, 1.0), (5.35, 1.7), (0, 1.75)], 22, 60).paint(up(0, 1.6, "#c9842f", "#eeb35a"))
    patty = lathe([(0, 1.6), (5.4, 1.65), (5.85, 2.0), (5.85, 2.75), (5.4, 3.15), (0, 3.2)], 20, 60).wobble(0.13, 1.7, 3).paint(lambda p, n: mix("#4f2a17", "#7f4a2a", smoothstep(1.6, 3.2, p.z)))
    cheese = box(9.6, 9.6, 0.42, 0.12, 1)
    import bmesh

    bmesh.ops.subdivide_edges(cheese.bm, edges=[e for e in cheese.bm.edges if e.calc_length() > 5], cuts=4, use_grid_fill=True)
    cheese.rotate(z=45).warp(lambda p: (p.x, p.y, p.z + 3.35 - 1.5 * smoothstep(5.0, 7.0, math.hypot(p.x, p.y)))).smooth(50).paint(lambda p, n: mix("#f79f12", "#ffc93c", smoothstep(-0.3, 0.8, n.z)))
    tomato = lathe([(0, 3.5), (4.7, 3.5), (5.2, 3.7), (5.2, 4.05), (4.7, 4.25), (0, 4.25)], 18, 60).paint(up(3.4, 4.3, "#cf1f2b", "#ff4a45"))
    ruffle = 40
    lettuce = lathe([(0, 4.2), (4.6, 4.15), (6.05, 4.2), (6.1, 4.5), (4.6, 4.62), (0, 4.6)], ruffle, 60)
    lettuce.warp(lambda p: (p.x, p.y, p.z + 0.46 * math.sin(10 * math.atan2(p.y, p.x)) * smoothstep(4.4, 6.0, math.hypot(p.x, p.y)))).paint(lambda p, n: mix("#8fdc5a", "#3f9d3a", smoothstep(4.6, 6.1, math.hypot(p.x, p.y))))
    top = lathe([(0, 4.7), (4.9, 4.7), (5.55, 5.0), (5.7, 5.7), (5.35, 6.9), (4.5, 8.0), (3.1, 8.8), (1.5, 9.2), (0, 9.3)], 22, 70).paint(up(4.7, 9.0, "#cf8730", "#f2b45c"))
    seeds = [stick(ball(0.32, 6, 4).scale(0.62, 1.05, 0.4), p, n, spin=i * 1.7).paint("#fff3d1") for i, (p, n) in enumerate(scatter(top, 14, 8, lambda p, n: p.z > 6.6, 1.35))]
    return join(bottom, patty, cheese, tomato, lettuce, top, *seeds)


def roast_chicken():
    skin = lambda p, n: mix(mix("#a9541a", "#e08a35", smoothstep(0.5, 6.0, p.z)), "#f7b65b", 0.75 * max(0.0, n.z) ** 2)  # noqa: E731
    body = ball(1, 24, 15).scale(7.6, 6.0, 5.0)
    body.warp(lambda p: (p.x, p.y * (1 - 0.16 * smoothstep(0, 7, p.x)), p.z + 1.1 * smoothstep(-5, 1, -p.x) * (p.z > 0)))
    body.move(0, 0, 4.7).wobble(0.13, 0.7, 2).paint(skin)
    crease = tube([(-5.2, 0, 9.0), (-2.5, 0, 10.55), (0.8, 0, 10.55), (3.2, 0, 9.6)], [0.0, 0.34, 0.3, 0.0], 7, 180).paint("#a9541a")
    pieces = [body]
    for side in (-1, 1):
        # Drumsticks point up and out past the front, like a cartoon roast.
        thigh = tube(
            [(1.2, side * 4.5, 3.6), (3.4, side * 5.4, 4.6), (5.6, side * 5.3, 6.0), (7.6, side * 4.7, 7.5), (9.0, side * 4.2, 8.7)],
            [2.0, 3.0, 2.75, 1.65, 0.95], 12, 180,
        ).paint(skin)
        bone = tube([(8.6, side * 4.35, 8.4), (10.6, side * 3.7, 10.2)], [0.62, 0.62], 9, 180).paint("#fff6e3")
        knobs = [ball(0.95, 10, 7).move(10.7 + dx, side * 3.6 + dy, 10.4 + dz).paint("#fffaf0") for dx, dy, dz in ((0.35, -0.55, 0.0), (-0.1, 0.55, 0.45))]
        wing = tube([(-3.6, side * 5.0, 6.2), (-1.4, side * 6.4, 5.4), (0.6, side * 6.3, 3.8), (-1.2, side * 6.4, 2.6)], [1.1, 1.35, 1.1, 0.6], 10, 180).paint(skin)
        pieces += [thigh, bone, *knobs, wing]
    shine = ball(1, 12, 7).scale(1.7, 0.75, 0.3).rotate(x=30, y=-8).move(-2.0, -2.9, 9.45).paint("#ffe0ab")
    del crease
    # Turn it so the drumsticks face the player.
    return join(*pieces, shine).rotate(z=-62)


def golden_egg():
    profile = []
    for i in range(17):
        a = math.pi * i / 16
        z = -math.cos(a)
        r = math.sin(a) * (1 - 0.16 * z)
        profile.append((3.0 * r if 0 < i < 16 else 0, 4.0 + 4.0 * z))
    egg = lathe(profile, 26, 180).paint(up(0, 7.5, "#f59a0c", "#ffe26b"))
    band = []
    points = 14
    for level, color in ((3.0, "#fff3b0"), (5.0, "#fff3b0")):
        path = []
        for i in range(points * 2 + 1):
            a = 2 * math.pi * i / (points * 2)
            z = level + (0.42 if i % 2 else -0.42)
            c = -(z - 4.0) / 4.0
            r = 3.0 * math.sqrt(max(0, 1 - c * c)) * (1 + 0.16 * c) + 0.03
            path.append((r * math.cos(a), r * math.sin(a), z))
        band.append(tube(path, 0.17, 5, 180).paint(color))
    star = []
    for i in range(10):
        a = math.pi * 2 * i / 10 + math.pi / 2
        r = 0.95 if i % 2 == 0 else 0.42
        star.append((r * math.cos(a), r * math.sin(a)))
    badge = prism(star, 0.5).rotate(x=90).move(0, -2.72, 4.02).smooth(20).paint("#fffbe0")
    return join(egg, *band, badge)


BUILDERS = {
    "Crumb": crumb, "Fry": fry, "Grape": grape, "MoldyCheese": moldy_cheese,
    "Strawberry": strawberry, "Cookie": cookie, "Chili": chili, "PizzaSlice": pizza_slice,
    "Cupcake": cupcake, "IceCream": ice_cream, "CakeSlice": cake_slice, "Milk": milk,
    "Donut": donut, "Burger": burger, "RoastChicken": roast_chicken, "GoldenEgg": golden_egg,
}


def build(only=None):
    models = {}
    for food in FOODS:
        name = food["Id"]
        if only and name not in only:
            continue
        shape = fit(BUILDERS[name](), food["Length"])
        models[name] = Model(f"Food_{name}", [Part(name, shape, budget=1900)])
    return models


def show(models, name, at, size):
    """Places a food tipped the way the game shows it, scaled so its longest side is `size`."""
    import bpy
    from mathutils import Matrix

    food = next(f for f in FOODS if f["Id"] == name)
    model = models[name]
    gloss = {"metallic": 0.7, "roughness": 0.18} if name == "GoldenEgg" else {}
    scale = size / food["Length"]
    center = Vector((0, 0, (model.high[2] - model.low[2]) / 2))
    turn = Matrix.Rotation(math.radians(food.get("Lean", 0)), 4, "X") @ Matrix.Rotation(math.radians(-food.get("Roll", 0)), 4, "Y")
    root = Matrix.Translation(at) @ Matrix.Scale(scale, 4) @ turn @ Matrix.Translation(-center)
    for obj in model.place(gloss=gloss):
        obj.matrix_world = root @ obj.matrix_world
    bpy.context.view_layer.update()


def main():
    only = [a for a in sys.argv[1:] if not a.startswith("--")]
    kit.reset()
    models = build(only)
    print("  " + "  ".join(f"{n}:{m.triangles}" for n, m in models.items()))
    if not only:
        kit.export("Food", list(models.values()))
    kit.clear_scene()
    kit.studio(ground=False, sky="#eef6ff", fill=0.95)
    columns = 4
    for index, name in enumerate(models):
        row, column = divmod(index, columns)
        show(models, name, ((column - 1.5) * 13, 0, -row * 12.5), 10)
    rows = math.ceil(len(models) / columns)
    middle = -(rows - 1) * 12.5 / 2
    kit.shoot("food_all", (0, -120, middle + 38), (0, 0, middle), (1200, int(300 * rows * 0.98)), ortho=52, samples=48)
    if not only:
        kit.sheet("food_icons", "food_all", (256,))


if __name__ == "__main__":
    main()
