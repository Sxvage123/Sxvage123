"""Things around the kitchen: the hiding spots (an upside-down mug, bowl and pot), the little pots
that clang, books, a crate, a jar of utensils, a dish towel, tools on the wall, and the arrow that
points at important places. Usage: python3 art/props.py [--quick|--no-render]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402, F401
import kit  # noqa: E402
from kit import Model, Part, ball, box, carve, cylinder, fuse, join, lathe, prism, shade, tube  # noqa: E402
from kitchen import BRASS, CORAL, CREAM, INK, LAYOUT, MAPLE, STEEL, STOVE, WHITE, WOOD, WOOD_DARK, _basis, at, slab, solid  # noqa: E402
from mathutils import Vector  # noqa: E402

HIDE = LAYOUT["Hideouts"][0]
RADIUS, HEIGHT = HIDE["Radius"], HIDE["Height"]
WAY_WIDE, WAY_TALL = LAYOUT["WayIn"]["Width"], LAYOUT["WayIn"]["Height"]


# Hiding spots -----------------------------------------------------------------------------------
def arch(half, tall, steps=8):
    """Half the way in at each side, round at the top, as (across, up)."""
    path = [(-half, -1), (-half, tall - half)]
    path += [(-half * math.cos(math.pi * k / steps), tall - half + half * math.sin(math.pi * k / steps)) for k in range(1, steps)]
    return path + [(half, tall - half), (half, -1)]


def cover(outer, inner, paint, inside, segments=28):
    """A hollow upside-down thing with an arch cut in the front (-Y), and its glowing edge."""
    # From the top of the inside, down around the rim, and up the outside.
    profile = inner[::-1] + outer
    shell = lathe(profile, segments, 45)
    half = WAY_WIDE / 2
    cutter = prism(arch(half, WAY_TALL)[::-1], 12)
    # The drawing is flat; stand it up in front of the cup.
    cutter = _basis(cutter, lambda p: Vector((p.x, -p.z - 2, p.y)))
    whole = carve(shell, cutter)

    def radius_at(z, points):
        for (r0, z0), (r1, z1) in zip(points, points[1:]):
            if min(z0, z1) - 1e-6 <= z <= max(z0, z1) + 1e-6 and abs(z1 - z0) > 1e-6:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return points[0][0]

    def color(p, n):
        r = math.hypot(p.x, p.y)
        # Whatever faces the middle is the inside.
        if n.x * p.x + n.y * p.y < -0.2 * r or (r < RADIUS + 0.35 and n.z < -0.3 and p.z > 2):
            return inside
        return paint(p, n)

    whole.paint(color)
    edge = []
    for x, z in arch(half, WAY_TALL):
        z = max(z, 0.15)
        r = radius_at(z, outer) - 0.25
        edge.append(Vector((x, -math.sqrt(max(0.1, r * r - x * x)) - 0.1, z)))
    glow = tube(edge, 0.62, 7).paint("#ffffff")
    return whole, glow


def hideout(name, whole, glow, *extras):
    return Model(f"Hideout_{name}", [
        Part("Shell", join(whole, *extras), budget=1500, ao=0.3),
        Part("Glow", glow, tint=True, budget=260, ao=0),
    ])


def mug():
    top = HEIGHT + 1
    outer = [(RADIUS + 1.05, 0), (RADIUS + 1.15, 0.5), (RADIUS + 1, 1.2), (RADIUS + 1, 5), (RADIUS + 1, 11.9), (RADIUS + 1, 12), (RADIUS + 1, 13.7), (RADIUS + 1, 13.8), (RADIUS + 0.95, top - 1.6), (RADIUS + 0.5, top - 0.6), (RADIUS - 0.6, top - 0.1), (RADIUS - 1.2, top), (0, top)]
    inner = [(RADIUS + 0.1, 0), (RADIUS + 0.1, 12), (RADIUS - 0.8, HEIGHT - 0.4), (0, HEIGHT - 0.2)]

    def paint(p, n):
        if 11.95 < p.z < 13.75:
            return WHITE
        return CORAL if p.z > 1.6 else shade(CORAL, 0.25)

    whole, glow = cover(outer, inner, paint, shade(CORAL, -0.45))
    # The handle sits high enough to walk under.
    handle = tube([(0, RADIUS + 0.3, 14), (0, RADIUS + 3, 14), (0, RADIUS + 4.4, 12.8), (0, RADIUS + 4.4, 10.4), (0, RADIUS + 3, 9.2), (0, RADIUS + 0.3, 9.2)], 0.9, 8).paint(CORAL)
    return hideout("Mug", whole, glow, handle)


def bowl():
    top = HEIGHT + 1.2
    outer = [(RADIUS + 1.5, 0), (RADIUS + 1.6, 0.6), (RADIUS + 1.3, 1.5), (RADIUS + 1.3, 1.6), (RADIUS + 1.2, 6), (RADIUS + 0.75, 9.8), (RADIUS + 0.35, 11.4), (RADIUS + 0.3, 11.5), (RADIUS - 0.35, 12.9), (RADIUS - 0.4, 13), (RADIUS - 2.2, 14.8), (RADIUS - 3.4, 15.4), (RADIUS - 3.4, top), (RADIUS - 3.9, top + 0.3), (0, top + 0.3)]
    inner = [(RADIUS + 0.1, 0), (RADIUS + 0.1, 9), (RADIUS - 1.2, 12), (RADIUS - 3.4, 14.2), (0, 14.6)]
    blue = "#5aa9e6"

    def paint(p, n):
        if p.z > 14.9 or p.z < 1.55:
            return WHITE
        return "#ffd66b" if 11.45 < p.z < 12.95 else blue

    whole, glow = cover(outer, inner, paint, shade(blue, -0.5))
    return hideout("Bowl", whole, glow)


def pot():
    top = HEIGHT + 1
    outer = [(RADIUS + 1.5, 0), (RADIUS + 1.6, 0.4), (RADIUS + 1.5, 0.9), (RADIUS + 1, 1.3), (RADIUS + 1, 7), (RADIUS + 1, top - 2.2), (RADIUS + 1, top - 0.9), (RADIUS + 0.2, top - 0.1), (RADIUS - 0.4, top), (0, top)]
    inner = [(RADIUS + 0.1, 0), (RADIUS + 0.1, 13), (RADIUS - 0.6, HEIGHT - 0.4), (0, HEIGHT - 0.2)]
    mint = "#6fc9a8"

    def paint(p, n):
        if p.z > top - 1.6:
            return "#d98a52"
        return mint if p.z > 1.2 else shade(mint, 0.4)

    whole, glow = cover(outer, inner, paint, shade(mint, -0.5))
    handles = []
    for side in (-1, 1):
        a = side * (RADIUS + 0.4)
        out = side * (RADIUS + 3.4)
        handles.append(tube([(a, 2.6, 10), (out - side, 2.6, 10), (out, 1.6, 10), (out, -1.6, 10), (out - side, -2.6, 10), (a, -2.6, 10)], 0.8, 8).paint(INK))
    return hideout("Pot", whole, glow, *handles)


# Little things ----------------------------------------------------------------------------------
def small_pot():
    """The one that clangs. Its pivot is the middle of the bottom."""
    body = lathe([(1.5, 0), (1.95, 0.35), (2.1, 1.2), (2.1, 3), (2.35, 3.15), (2.35, 3.45), (1.9, 3.5), (1.8, 0.6), (0, 0.45)], 13, 45)
    body.paint(lambda p, n: "#8fb4c9" if math.hypot(p.x, p.y) > 1.97 or p.z < 0.3 else "#5f7f93")
    grip = tube([(1.9, 0, 2.8), (3.1, 0, 3.0), (4.6, 0, 3.3)], [0.42, 0.42, 0.55], 7).paint(CORAL)
    return Model("SmallPot", [Part("SmallPot", join(body, grip), budget=420)])


def arrow():
    """Bounces over things worth going to. White, so code can give it any color."""
    outline = [(0, 0), (3.2, 3.4), (1.35, 3.4), (1.35, 7), (-1.35, 7), (-1.35, 3.4), (-3.2, 3.4)]
    shape = _basis(prism(outline, 1.5, 0.3, 1), lambda p: Vector((p.x, -p.z + 0.75, p.y))).paint("#ffffff")
    return Model("Arrow", [Part("Arrow", shape, tint=True, budget=140, ao=0.12)], grounded=False)


def rounded(name, height):
    """A solid from the map, as low and high corners in the model's own space, standing on the origin."""
    low, high = solid(name)
    middle = ((low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2)
    return [a - m for a, m in zip(low, middle)], [b - m for b, m in zip(high, middle)]


def books():
    (x0, _, z0), (x1, tall, z1) = rounded("Books", 0)
    each = tall / 3
    parts = []
    for k, (color, dx, dz) in enumerate(((CORAL, 0, 0), ("#5aa9e6", 0.3, 0.2), ("#ffcf5a", 0.1, -0.25))):
        y = k * each
        a, b = (x0 + abs(dx), z0 + abs(dz)), (x1 - abs(dx) * 0.4, z1 - abs(dz) * 0.4)
        parts.append(slab((a[0], y, a[1]), (b[0], y + 0.6, b[1]), 0.25).paint(color))
        parts.append(slab((a[0], y + each - 0.6, a[1]), (b[0], y + each, b[1]), 0.25).paint(color))
        parts.append(slab((a[0], y, a[1]), (a[0] + 1, y + each, b[1]), 0.45, 2).paint(color))
        parts.append(slab((a[0] + 0.6, y + 0.4, a[1] + 0.3), (b[0] - 0.3, y + each - 0.4, b[1] - 0.3), 0.1).paint(CREAM))
        for z in (a[1] + 3, b[1] - 3.6):
            parts.append(slab((a[0] - 0.12, y + 0.3, z), (a[0] + 0.5, y + each - 0.3, z + 0.8), 0.1).paint(BRASS))
    return Model("Books", [Part("Books", join(*parts), budget=1000)])


def crate():
    (x0, _, z0), (x1, tall, z1) = rounded("Crate", 0)
    parts = []
    for x in (x0 + 0.9, x1 - 0.9):
        for z in (z0 + 0.9, z1 - 0.9):
            parts.append(slab((x - 0.9, 0, z - 0.9), (x + 0.9, tall, z + 0.9), 0.3).paint(WOOD_DARK))
    for k in range(3):
        y = 0.6 + k * 3.9
        tone = shade(MAPLE, (-0.04, 0.05, 0)[k])
        for z in (z0 + 0.25, z1 - 0.85):
            parts.append(slab((x0 + 0.2, y, z), (x1 - 0.2, y + 3.1, z + 0.6), 0.25).paint(tone))
        for x in (x0 + 0.25, x1 - 0.85):
            parts.append(slab((x, y, z0 + 0.2), (x + 0.6, y + 3.1, z1 - 0.2), 0.25).paint(tone))
    # Full of apples, up to the top, so it looks as solid as it is.
    parts.append(slab((x0 + 0.5, 0.3, z0 + 0.5), (x1 - 0.5, tall - 0.4, z1 - 0.5), 0.1).paint("#8a3a34"))
    for a in range(3):
        for b in range(3):
            x = x0 + 3.4 + a * (x1 - x0 - 6.8) / 2
            z = z0 + 3.2 + b * (z1 - z0 - 6.4) / 2
            red = "#e4483f" if (a + b) % 3 else "#8ccf5a"
            parts.append(ball(2.9, 9, 6).move(*at(x, tall - 2.2, z)).paint(red))
    return Model("Crate", [Part("Crate", join(*parts), budget=2400)])


def jar():
    (x0, _, _), (x1, tall, _) = rounded("UtensilJar", 0)
    r = (x1 - x0) / 2
    pottery = lathe([(r - 0.5, 0), (r - 0.1, 0.5), (r, 2), (r, tall - 1.6), (r + 0.1, tall - 0.6), (r - 0.2, tall), (r - 0.8, tall), (r - 0.9, tall - 1.5), (0, tall - 1.6)], 18, 50)
    pottery.paint(lambda p, n: WHITE if tall * 0.42 < p.z < tall * 0.62 else "#ff9f6b")
    parts = [pottery]
    # A spatula, a wooden spoon and a whisk.
    grip = [(-1.2, 0.4, tall - 4), (-2.6, 0.8, tall + 9)]
    parts.append(tube(grip, 0.45, 6).paint(INK))
    parts.append(box(4.6, 0.5, 6.4, 0.2).rotate(y=-6).move(-3.1, 0.9, tall + 12).paint(STEEL))
    parts.append(tube([(1.4, 0.6, tall - 4), (3.4, 1.0, tall + 10)], 0.5, 6).paint(WOOD))
    parts.append(ball(2.4, 12, 8).scale(1, 0.42, 1.35).rotate(y=8).move(3.9, 1.0, tall + 12.6).paint(WOOD))
    parts.append(tube([(0.3, -1.2, tall - 4), (0.2, -1.6, tall + 5)], 0.45, 6).paint(CORAL))
    for k in range(3):
        a = math.pi * k / 3
        loop = [(0.2 + 1.7 * math.sin(t) * math.cos(a), -1.7 + 1.7 * math.sin(t) * math.sin(a), tall + 5 + 3.2 * (1 - math.cos(t))) for t in [2 * math.pi * s / 8 for s in range(9)]]
        parts.append(tube(loop, 0.2, 4).paint(STEEL))
    return Model("UtensilJar", [Part("UtensilJar", join(*parts), budget=1800)])


def towel():
    """Hangs over the oven's rail. Modeled in place."""
    front = solid("Counter")[1][2]
    middle, rail = (STOVE[0] + STOVE[1]) / 2 + 4, 33.6
    face = front - 1.3 + 1.9
    parts = []
    stripes = [("#fffaf2", 0, 11), ("#5aa9e6", 11, 13), ("#fffaf2", 13, 15), ("#5aa9e6", 15, 17), ("#fffaf2", 17, 19.6)]
    for color, a, b in stripes:
        parts.append(slab((middle - 7, rail - b, face - 0.05), (middle + 7, rail - a, face + 0.55), 0.12).paint(color))
    parts.append(slab((middle - 7, rail - 0.4, face - 2.1), (middle + 7, rail + 0.45, face + 0.55), 0.4, 2).paint("#fffaf2"))
    return Model("Towel", [_placed("Towel", join(*parts), 400)], grounded=False)


def wall_tools():
    """A pan, a ladle and a big wooden spoon on hooks, on the wall above the ruler. In place."""
    wall = solid("WallEast")[0][0]
    parts = [slab((wall - 1.4, 112, -34), (wall + 0.4, 115, 40), 0.6).paint(WOOD_DARK)]

    def hung(shape, z):
        # Drawn facing -Y with the hook at the origin, then turned to hang on the east wall.
        return _basis(shape, lambda p: at(wall - 1.6 + p.y, 113 + p.z, z + p.x))

    pan = join(
        tube([(0, 0, 0), (0, 0, -16)], [0.9, 1.2], 8).paint(INK),
        cylinder(11, 2.6, 28, 0.5).rotate(x=90).move(0, 1, -27).paint("#5b5f78"),
        cylinder(9.6, 0.8, 28).rotate(x=90).move(0, -1.4, -27).paint("#43465c"),
    )
    parts.append(hung(pan, -18))
    spoon = join(tube([(0, 0, 0), (0, 0, -24)], [0.9, 1.1], 8).paint(MAPLE), ball(5.2, 16, 9).scale(0.85, 0.3, 1.25).move(0, 0, -29).paint(MAPLE), ball(4, 14, 8).scale(0.8, 0.22, 1.15).move(0, -0.75, -29).paint(shade(MAPLE, -0.14)))
    parts.append(hung(spoon, 8))
    ladle = join(tube([(0, 0, 0), (0, 0, -22)], [0.7, 0.8], 8).paint(STEEL), ball(4.6, 14, 8).scale(1, 0.4, 0.85).move(0, 0, -25).paint(STEEL), ball(3.6, 12, 7).scale(1, 0.3, 0.8).move(0, -0.75, -24.6).paint(shade(STEEL, -0.3)))
    parts.append(hung(ladle, 28))
    for z in (-18, 8, 28):
        parts.append(ball(1.1, 8, 6).move(*at(wall - 1.8, 113.2, z)).paint(BRASS))
    return Model("WallTools", [_placed("WallTools", join(*parts), 2400)], grounded=False)


def slipper():
    """One fuzzy bunny slipper, toe to the front (-Y). Only a picture in the upgrade window: nobody wears it."""
    pink, soft = "#ff9fc0", "#ffe3ee"
    body = fuse(
        ball(1, 24, 14).scale(1.25, 1.35, 1.05).move(0, -1.35, 0.95),
        ball(1, 24, 14).scale(1.12, 1.5, 0.95).move(0, 0.9, 0.82),
        voxel=0.13, soften=8, triangles=1500,
    )
    body = carve(body, ball(1, 20, 12).scale(0.82, 1.35, 1.1).move(0, 1.0, 1.55), box(6, 9, 2).move(0, 0, -0.86))

    def paint(p, n):
        inside = (p.x / 0.86) ** 2 + ((p.y - 1.0) / 1.4) ** 2 + ((p.z - 1.55) / 1.15) ** 2
        if inside < 1.0:
            return soft
        return "#e0708f" if p.z < 0.34 else pink

    parts = [body.paint(paint)]
    for side in (-1, 1):
        ear = ball(1, 14, 10).scale(0.36, 0.22, 1.0).move(0, 0, 0.9)
        ear.paint(lambda p, n: "#ff6f9f" if n.y < -0.55 and abs(p.x) < 0.24 and 0.35 < p.z < 1.5 else pink)
        parts.append(ear.rotate(x=-14, y=side * 16).move(side * 0.5, -1.2, 1.65))
        parts.append(ball(0.17, 10, 8).move(side * 0.42, -2.4, 1.36).paint(INK))
        parts.append(ball(0.15, 10, 6).scale(1, 0.5, 0.7).move(side * 0.72, -2.3, 1.02).paint("#ff6f9f"))
    parts.append(ball(0.2, 10, 8).scale(1.2, 0.8, 0.8).move(0, -2.66, 1.12).paint("#e0507f"))
    return join(*parts)


def slippers():
    pair = join(slipper().rotate(z=10).move(-1.5, 0, -0.14), slipper().rotate(z=-10).move(1.5, 0.35, -0.14))
    return Model("Slippers", [Part("Slippers", pair, budget=7000)])


def plank():
    """A board of a smashed fence, spinning around its middle. White, so it can match any fence."""
    board = box(5, 0.7, 1.2, 0.16, 1).paint("#ffffff")
    return Model("Plank", [Part("Plank", board, tint=True, budget=140, ao=0.1)], grounded=False)


def _placed(name, shape, budget, **more):
    """A part modeled where it belongs in the world."""
    low, high = shape.bounds
    middle = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]))
    shape.move(*(-middle))
    return Part(name, shape, at=middle, budget=budget, **more)


def preview(models):
    kit.game_light()
    kit.studio(ground=True)
    spread = {"Hideout_Mug": (30, 0), "Hideout_Bowl": (6, 0), "Hideout_Pot": (-18, 0), "SmallPot": (18, -14), "Arrow": (-4, -14), "Books": (-48, 0), "Crate": (50, 4), "UtensilJar": (-34, -10), "Slippers": (2, -24), "Plank": (-12, -16)}
    for model in models:
        if model.name in spread:
            model.place((*spread[model.name], 0), turn=12 if "Hideout" in model.name else 0, tints={"*": (255, 210, 60)})
    kit.person((8, -14, 0))
    kit.person((30, -9, 0))
    kit.shoot("props", (-6, -92, 38), (1, 0, 7), size=(1500, 760), lens=38)


def main():
    kit.reset()
    models = [mug(), bowl(), pot(), small_pot(), arrow(), books(), crate(), jar(), towel(), wall_tools(), slippers(), plank()]
    for model in models:
        print(f"  {model.name:24} {model.triangles:6}")
    kit.export("Props", models)
    preview(models)


if __name__ == "__main__":
    main()
