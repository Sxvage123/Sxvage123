"""Everything outside: the lawn with its paths, the front of the giant's house, the arch with the
game's name, hills and trees, and what every blob pen is made of.
Usage: python3 art/yard.py [--quick|--no-render]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402, F401
import bmesh  # noqa: E402
import kit  # noqa: E402
from kit import Model, Part, ball, box, cylinder, join, lathe, mix, prism, shade, subdivide, tube  # noqa: E402
from kitchen import BRASS, CORAL, CREAM, INK, LAYOUT, SKY, WHITE, WOOD, WOOD_DARK, _basis, at, noise, panel, paw_print, slab, solid  # noqa: E402
from mathutils import Vector  # noqa: E402
from props import _placed  # noqa: E402

GRASS, GRASS_DARK, LEAF = "#8fd16a", "#7fc45d", "#5fb05a"
PATH, PATH_EDGE = "#f6dfae", "#dcb981"
SIDING = "#ffe3a3"
FENCE = LAYOUT["PenFence"]
PEN = LAYOUT["PenRadius"]
FRONT = LAYOUT["Door"]["Center"][2] + 6


# Ground -----------------------------------------------------------------------------------------
def sheet_of(rows, color, thick=0.0):
    """A strip of ground from rows of (x, y, z) points, colored per face."""
    bm = bmesh.new()
    grid = [[bm.verts.new(at(*p)) for p in row] for row in rows]
    shape = kit.Shape(bm).smooth(30)
    for i in range(len(rows) - 1):
        for j in range(len(rows[0]) - 1):
            face = bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
            face.normal_update()
            if face.normal.z < 0:
                face.normal_flip()
            for loop in face.loops:
                loop[shape.layer] = (*kit.rgb(color(i, j, loop.vert.co)), 1)
    return shape


def closed_sheet(rows, color, under):
    """The same with a flat bottom and sides, because models may not have open edges."""
    top = sheet_of(rows, color)
    bm = top.bm
    edges = [e for e in bm.edges if e.is_boundary]
    made = bmesh.ops.extrude_edge_only(bm, edges=edges)
    fresh = [v for v in made["geom"] if isinstance(v, bmesh.types.BMVert)]
    for v in fresh:
        v.co.z = under
    # A fan from the middle, so no triangle is a sliver.
    hub = bm.verts.new(sum((v.co for v in fresh), Vector()) / len(fresh))
    for edge in [e for e in bm.edges if e.is_boundary]:
        bm.faces.new((edge.verts[0], edge.verts[1], hub))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return top


def spokes():
    """Unit vectors from the door to every pen, and how far the paths go."""
    door = Vector((0, 0, FRONT))
    for pen in LAYOUT["Pens"]:
        away = Vector(pen["Spawn"]) - door
        yield away.normalized(), away.length


def ground():
    low, high = solid("Yard")
    xs = [low[0] + 20 * k for k in range(18)]
    zs = [low[2] + 18 * k for k in range(9)]

    def lawn(i, j, p):
        return shade(GRASS if (i + j) % 2 else GRASS_DARK, noise(i, j, 0.015))

    parts = [closed_sheet([[(x, 0, z) for x in xs] for z in zs], lawn, low[1])]

    def ribbon(way, start, end, half, y, color):
        side = Vector((way.z, 0, -way.x))
        rows = []
        for k in range(4):
            middle = Vector((0, 0, FRONT)) + way * (start + (end - start) * k / 3)
            rows.append([tuple(middle + side * s * half + Vector((0, y, 0))) for s in (-1, 1)])
        return closed_sheet(rows, lambda i, j, p: color, 0.01)

    def round_place(center, radius, y, color, a=0, b=360, steps=24):
        points = [(center.x + radius * math.cos(math.radians(a + (b - a) * k / steps)), center.z + radius * math.sin(math.radians(a + (b - a) * k / steps))) for k in range(steps + 1)]
        if b - a == 360:
            points.pop()
        flat = prism([(-x, z) for x, z in points][::-1], y - 0.01)
        return flat.move(z=0.01).paint(color)

    door = Vector((0, 0, FRONT))
    # One clear path from the door to every pen. Pieces that touch are never at exactly the same height,
    # or they would flicker.
    for y, wider, color in ((0.05, 1.1, PATH_EDGE), (0.1, 0, PATH)):
        parts.append(round_place(door, 24 + wider, y, color, 0, 180, 20))
        for way, length in spokes():
            parts.append(ribbon(way, 22.5, length - 5, 4.5 + wider, y + 0.015, color))
            parts.append(round_place(door + way * length, 7.5 + wider, y, color, steps=18))
    return Model("Yard_Ground", [_placed("Ground", join(*parts), 2400, ao=0, casts=False)], grounded=False)


def meadow():
    """Soft hills all around, so the world does not end at the fence."""
    low, high = solid("Yard")
    rings = [0, 8, 30, 60, 100, 160, 240, 340, 460]
    rows = []
    count = 44
    for r in rings:
        row = []
        for k in range(count + 1):
            a = math.radians(-32 + 244 * k / count)
            c, s = math.cos(a), math.sin(a)
            # The edge of the yard in that direction, seen from its middle.
            middle = 160
            reach = min((high[0] - 1) / max(abs(c), 1e-6), (high[2] - 1 - middle) / s if s > 1e-6 else 1e9, 1e9 if s > 0 else 240)
            x, z = c * (reach + r), middle + s * (reach + r)
            up = kit.smoothstep(12, 200, r) * (46 + 26 * math.sin(a * 3 + 1) + 16 * math.sin(a * 7 + r * 0.02))
            row.append((x, up - 0.4, z))
        rows.append(row)

    def color(i, j, p):
        return shade(mix(GRASS_DARK, "#a5d886", min(1, i / 9)), 0.03 * math.sin(j * 1.9 + i))

    parts = [closed_sheet(rows, color, -6)]
    # Next to the house, up to its walls.
    wall = solid("WallEast")[1][0]
    for side in (-1, 1):
        a, b = sorted((side * (wall - 1), side * 230))
        parts.append(slab((a, -3, -130), (b, -0.25, 107), 0).paint(GRASS_DARK))
    return Model("Yard_Meadow", [_placed("Meadow", join(*parts), 1100, ao=0, casts=False)], grounded=False)


# The house --------------------------------------------------------------------------------------
def bloom(x, y, z, size, color):
    """A flat, round flower facing south."""
    petals = [ball(size * 0.58, 5, 3).scale(1, 0.4, 1).move(size * 0.6 * math.cos(k * 1.5708), 0, size * 0.6 * math.sin(k * 1.5708)) for k in range(4)]
    heart = ball(size * 0.42, 6, 3).scale(1, 0.55, 1).move(0, -0.18 * size, 0).paint(BRASS)
    return join(join(*petals).paint(color), heart).rotate(z=180).move(*at(x, y, z))


def house():
    plane = FRONT
    west, east = solid("WallSouthWest")[0][0], solid("WallSouthEast")[1][0]
    top = solid("WallSouthEast")[1][1]
    parts = []
    boards = [10 * k for k in range(16)]
    for a, b in ((west, -52), (52, east)):
        parts.append(panel("south", plane + 0.5, [a, a + (b - a) / 2, b], boards, 1.2, lambda i, j, u, v: shade(SIDING, 0.03 * ((j * 7 + i) % 3 - 1)), groove=0.4, dip=0.4, seams="#e6bd74"))
    parts.append(panel("south", plane + 0.5, [-52, 0, 52], [131, 140, 150], 1.2, lambda i, j, u, v: SIDING, groove=0.4, dip=0.4, seams="#e6bd74"))
    for x in (west + 2.5, east - 2.5):
        parts.append(slab((x - 3, 0, plane - 2), (x + 3, top, plane + 1.6), 0.6).paint(WHITE))
    # A round, tiled edge of the roof.
    tiles = 11
    wide = (east - west + 24) / tiles
    for row in range(3):
        for k in range(tiles):
            x = west - 12 + wide * (k + 0.5)
            tone = shade(CORAL, 0.07 * (((k * 5 + row * 3) % 4) / 3 - 0.5))
            tile = box(wide - 0.3, 13, 2.4, 0.7, 1).rotate(x=38)
            parts.append(tile.move(*at(x, top + 1 + row * 7.4, plane + 7 - row * 9.4)).paint(tone))
    parts.append(slab((west - 12, top - 4.5, plane + 9), (east + 12, top - 1, plane + 12.5), 0.9).paint(WHITE))
    # Two windows with curtains and flower boxes, like eyes next to the door.
    for x in (-94, 94):
        y0, y1, half = 44, 88, 21
        parts.append(slab((x - half, y0, plane + 0.2), (x + half, y1, plane + 1.0), 0).paint(lambda p, n: mix("#7fc4ea", "#d9f3ff", (p.z - 44) / 44)))
        for side in (-1, 1):
            a, b = sorted((x + side * half, x + side * (half - 9)))
            parts.append(slab((a, y0 + 2, plane + 0.6), (b, y1, plane + 1.5), 0.5).paint("#fff6e6"))
            c, d = sorted((x + side * (half - 0.5), x + side * (half + 3.4)))
            parts.append(slab((c, y0 - 2, plane), (d, y1 + 3, plane + 2.4), 0.6).paint(WHITE))
        parts.append(slab((x - half - 5, y1, plane), (x + half + 5, y1 + 4, plane + 3), 0.7).paint(WHITE))
        parts.append(slab((x - 0.9, y0, plane + 0.4), (x + 0.9, y1, plane + 1.8), 0.2).paint(WHITE))
        parts.append(slab((x - half, 65, plane + 0.3), (x + half, 66.8, plane + 1.65), 0.2).paint(WHITE))
        parts.append(slab((x - half - 4, y0 - 9, plane), (x + half + 4, y0 - 1, plane + 7), 0.9).paint(CORAL))
        parts.append(slab((x - half - 2, y0 - 2, plane + 1), (x + half + 2, y0 + 1.4, plane + 6), 1.2).paint(LEAF))
        for k in range(6):
            parts.append(bloom(x - half + 1 + k * 8, y0 + 2.6 + (k % 2), plane + 5.4, 2.1, ("#ff8fb3", "#fff3f8", "#b79bff")[k % 3]))
    # Lanterns beside the door.
    for x in (-58, 58):
        parts.append(slab((x - 1, 62, plane), (x + 1, 64, plane + 6), 0.4).paint(INK))
        parts.append(lathe([(0, 0), (2.4, 0), (3, 1), (3.3, 7), (0, 7)], 10, 30).move(*at(x, 53, plane + 6)).paint("#fff0b0"))
        parts.append(lathe([(0, 0), (4.2, 0), (4.2, 0.8), (1, 3.6), (0, 3.8)], 10, 30).move(*at(x, 60, plane + 6)).paint(INK))
    # The doormat, with a paw like the one on the flap.
    parts.append(slab((-13, 0.02, plane + 3), (13, 0.32, plane + 15), 0.12).paint("#c98a55"))
    parts.append(paw_print("up", 0.36, 0, plane + 9.6, 3.4, WHITE, 0.12, 180))
    return Model("Yard_House", [_placed("House", join(*parts), 5200, ao=0.18, casts=False)], grounded=False)


def hedge(name):
    low, high = solid(name)
    parts = []
    count = round((high[0] - low[0]) / 13)
    for k in range(count):
        a = low[0] + (high[0] - low[0]) * k / count
        b = low[0] + (high[0] - low[0]) * (k + 1) / count
        lump = subdivide(box(b - a + 0.8, high[2] - low[2], high[1] - low[1], 1.7, 1), 0)
        tone = shade(LEAF, noise(k, 3, 0.05))
        lump.move(*at((a + b) / 2, (low[1] + high[1]) / 2, (low[2] + high[2]) / 2))
        parts.append(lump.paint(lambda p, n, t=tone: mix(shade(t, -0.18), shade(t, 0.12), p.z / 8)))
        parts.append(bloom((a + b) / 2 + 2 * (k % 3 - 1), 5.6 - (k % 2) * 2, high[2] + 0.1, 0.85, ("#fff3f8", "#ff8fb3")[k % 2]))
    return join(*parts)


def hedges():
    return Model("Yard_Hedges", [_placed("Hedges", join(hedge("HedgeWest"), hedge("HedgeEast")), 2200, ao=0.2)], grounded=False)


# Letters ----------------------------------------------------------------------------------------
def arc(x, y, rx, ry, a, b, steps=6):
    return [(x + rx * math.cos(math.radians(a + (b - a) * k / steps)), y + ry * math.sin(math.radians(a + (b - a) * k / steps))) for k in range(steps + 1)]


def closed(points):
    # Goes a little past the start, so the seam does not show.
    return points + [points[1]]


LETTERS = {
    # Width, and lines drawn with a fat pen in a box one high.
    "F": (0.55, [[(0, 0), (0, 1), (0.55, 1)], [(0, 0.53), (0.45, 0.53)]]),
    "E": (0.55, [[(0.55, 0), (0, 0), (0, 1), (0.55, 1)], [(0, 0.52), (0.45, 0.52)]]),
    "D": (0.62, [[(0, 0), (0, 1), (0.2, 1), *arc(0.22, 0.5, 0.4, 0.5, 90, -90), (0, 0)]]),
    "Y": (0.68, [[(0, 1), (0.34, 0.5), (0.68, 1)], [(0.34, 0.5), (0.34, 0)]]),
    "O": (0.74, [closed(arc(0.37, 0.5, 0.37, 0.5, 90, 450, 12))]),
    "U": (0.64, [[(0, 1), *arc(0.32, 0.32, 0.32, 0.32, 180, 360), (0.64, 1)]]),
    "R": (0.6, [[(0, 0), (0, 1), (0.3, 1), *arc(0.32, 0.74, 0.27, 0.26, 90, -90, 5), (0, 0.48)], [(0.28, 0.48), (0.6, 0)]]),
    "B": (0.6, [[(0, 0), (0, 1), (0.28, 1), *arc(0.3, 0.76, 0.24, 0.24, 90, -90, 5), (0, 0.52)], [(0, 0.52), (0.3, 0.52), *arc(0.32, 0.26, 0.28, 0.26, 90, -90, 5), (0, 0)]]),
    "L": (0.52, [[(0, 1), (0, 0), (0.52, 0)]]),
    "!": (0.1, [[(0.05, 1), (0.05, 0.36)], [(0.05, 0.02), (0.05, 0.06)]]),
    "H": (0.62, [[(0, 0), (0, 1)], [(0.62, 0), (0.62, 1)], [(0, 0.5), (0.62, 0.5)]]),
    "M": (0.8, [[(0, 0), (0, 1), (0.4, 0.42), (0.8, 1), (0.8, 0)]]),
    " ": (0.25, []),
}


def words(text, size, pen, colors):
    """Fat, round letters standing up, seen from -Y, with the middle of the baseline at the origin."""
    gap = 0.24 + pen
    width = sum(LETTERS[c][0] for c in text) + gap * (len(text) - 1)
    x, parts, count = -width / 2, [], 0
    for c in text:
        for line in LETTERS[c][1]:
            points = [((x + u) * size, 0, v * size) for u, v in line]
            parts.append(tube(points, pen * size, 5).scale(1, 0.7, 1).paint(colors[count % len(colors)]))
        count += c != " "
        x += LETTERS[c][0] + gap
    return join(*parts)


def sign():
    """The arch over the path: the game's name for who comes from the pens, the way home on the back."""
    west, east = solid("ArchWest"), solid("ArchEast")
    z0, z1 = west[0][2], west[1][2]
    middle = (z0 + z1) / 2
    top = west[1][1]
    parts = []
    for low, high in (west, east):
        x = (low[0] + high[0]) / 2
        parts.append(cylinder(2, top, 10, 0.4).move(*at(x, 0, middle)).paint(lambda p, n: WOOD if n.z < 0.5 else WOOD_DARK))
        parts.append(lathe([(0, 0), (2.9, 0), (3, 1.4), (2.3, 2.4), (0, 2.4)], 12, 30).move(*at(x, 0, middle)).paint(WOOD_DARK))
        parts.append(ball(3, 12, 8).move(*at(x, top + 1.5, middle)).paint(BRASS))
    board0, board1 = top - 19, top + 1
    left, right = west[0][0] - 5, east[1][0] + 5
    parts.append(slab((left, board0 - 1.2, middle - 1.1), (right, board1 + 1.2, middle + 1.1), 1.0, 2).paint(CORAL))
    parts.append(slab((left + 1.6, board0 + 0.4, middle - 1.5), (right - 1.6, board1 - 0.4, middle + 1.5), 0.6).paint(CREAM))

    def front(shape, x, y):
        return shape.rotate(z=180).move(*at(x, y, middle + 1.9))

    parts.append(front(words("FEED YOUR", 5.2, 0.13, ["#5aa9e6"]), 0, board0 + 12.4))
    parts.append(front(words("BLOB!", 9.0, 0.14, ["#6cc24a", "#ff8f3f", "#a56cf0", "#f25d7a", "#ffb52e"]), 0, board0 + 1.9))
    back = join(words("HOME", 8.2, 0.14, ["#6cc24a"]).move(7, 0, 0), heart(5.4).move(-19.5, 0, 4.2))
    parts.append(back.move(*at(0, board0 + 5.6, middle - 1.9)))
    return Model("Yard_Arch", [_placed("Arch", join(*parts), 3000, ao=0.12)], grounded=False)


def heart(size):
    outline = []
    for k in range(20):
        t = 2 * math.pi * k / 20
        outline.append((16 * math.sin(t) ** 3 / 17 * size, (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 17 * size))
    outline.reverse()
    return _basis(prism(outline, 1.0, 0.3, 1), lambda p: Vector((p.x, -p.z + 0.5, p.y))).paint("#f25d7a")


# Things that stand around, many times over --------------------------------------------------------
def tree():
    trunk = tube([(0, 0, -2), (0.3, 0, 8), (0, 0, 16)], [2.6, 1.7, 1.4], 7).paint(WOOD_DARK)
    crown = [ball(9, 10, 6).move(0, 0, 22), ball(6.5, 8, 5).move(6, 2, 18), ball(6.2, 8, 5).move(-6, -1.5, 19), ball(5.5, 8, 5).move(-1, 1, 30)]
    for k, lump in enumerate(crown):
        lump.paint(lambda p, n, t=shade(LEAF, (0.02, -0.05, 0.05, 0.1)[k]): mix(shade(t, -0.2), shade(t, 0.14), 0.5 + 0.5 * n.z))
    return Model("Tree", [_placed("Tree", join(trunk, *crown), 750)], grounded=False)


def bush():
    lumps = [ball(4, 9, 6).move(0, 0, 2.4), ball(3, 8, 5).move(3.6, 0.4, 1.6), ball(2.8, 8, 5).move(-3.4, -0.3, 1.5)]
    for k, lump in enumerate(lumps):
        lump.paint(lambda p, n, t=shade(LEAF, (0.04, -0.03, 0.08)[k]): mix(shade(t, -0.2), shade(t, 0.12), 0.5 + 0.5 * n.z))
    return Model("Bush", [_placed("Bush", join(*lumps), 300)], grounded=False)


def flowers():
    parts = []
    for k, (x, y, tall, color) in enumerate(((0, 0, 1.6, "#ff8fb3"), (1.6, 0.8, 1.2, "#fffaf2"), (-1.4, 0.9, 1.3, "#b79bff"))):
        parts.append(tube([(x, y, 0), (x, y, tall)], 0.12, 4).paint(LEAF))
        parts.append(ball(0.5, 6, 3).scale(1, 1, 0.6).move(x, y, tall).paint(color))
        parts.append(ball(0.24, 4, 3).move(x, y, tall + 0.22).paint(BRASS))
    return Model("Flowers", [_placed("Flowers", join(*parts), 330, ao=0.1, casts=False)], grounded=False)


def yard_fence():
    """20 studs of white picket fence, along X, with its middle at the origin."""
    parts = [box(20, 0.5, 0.9).move(0, 0, z).paint(shade(WHITE, -0.06)) for z in (2.4, 5.6)]
    for k in range(4):
        x = -7.5 + 5 * k
        outline = [(-1.3, 0), (1.3, 0), (1.3, 6.5), (0, 8), (-1.3, 6.5)]
        parts.append(_basis(prism(outline, 0.7), lambda p, x=x: Vector((p.x + x, -p.z + 0.35, p.y))).paint(WHITE))
    return Model("YardFence", [_placed("YardFence", join(*parts), 200, ao=0.12)], grounded=False)


# Pens. The middle of the pen is the origin, and the opening is toward -Y ----------------------------
def post_at(index):
    angle = math.radians(FENCE["OpenDegrees"] / 2 + (360 - FENCE["OpenDegrees"]) * index / FENCE["Pieces"])
    return Vector((math.sin(angle), -math.cos(angle), 0)) * PEN


def ring(post, rails, last=None):
    """Posts and rails all the way around. post(index) and rails(length) are drawn along X."""
    parts = []
    count = FENCE["Pieces"]
    for index in range(count + 1):
        p = post_at(index)
        parts.append(post(index).rotate(z=math.degrees(math.atan2(p.x, -p.y))).move(p.x, p.y, 0))
    for index in range(count):
        a, b = post_at(index), post_at(index + 1)
        way = b - a
        middle = (a + b) / 2
        for rail in rails(way.length, index):
            parts.append(rail.rotate(z=math.degrees(math.atan2(way.y, way.x))).move(middle.x, middle.y, 0))
    return join(*parts)


HIGH = FENCE["Height"]


def pen_plain():
    def post(index):
        return cylinder(0.8, HIGH + 0.4, 7, 0.0).paint(shade(WOOD, noise(index, 1, 0.05)))

    def rails(length, index):
        return [box(length - 0.8, 0.45, 0.9).move(0, 0, z).paint(shade(WOOD, 0.1 + noise(index, z, 0.04))) for z in (1.4, 3.1)]

    return ring(post, rails)


def pen_picket():
    def post(index):
        return join(box(1.5, 1.5, HIGH + 0.2, 0).move(0, 0, HIGH / 2 + 0.1).paint(WHITE), ball(1, 7, 4).move(0, 0, HIGH + 0.7).paint(CORAL))

    def rails(length, index):
        parts = [box(length - 1, 0.4, 0.7).move(0, 0, z).paint(WHITE) for z in (1.2, 3)]
        for x in (-0.18, 0.18):
            parts.append(box(1.5, 0.7, HIGH - 0.6).move(x * length, 0, HIGH / 2).paint("#ffd9e4" if x > 0 else WHITE))
        return parts

    return ring(post, rails)


def pen_candy():
    def post(index):
        cane = lathe([(0, 0), (0.9, 0), (0.9, 1), (0.9, 2), (0.9, 3), (0.9, HIGH), (0, HIGH)], 6, 70).paint("#f25d7a")
        cane.paint_faces(WHITE, lambda c, n: int(c.z) % 2 == 1)
        return join(cane, ball(1.2, 7, 3).move(0, 0, HIGH + 0.9).paint(("#ffd23f", "#6cc24a", "#5aa9e6", "#ff8f3f")[index % 4]))

    def rails(length, index):
        color = ("#7fd6ff", "#ffb3d1")[index % 2]
        return [tube([(-length / 2, 0, z), (length / 2, 0, z)], 0.52, 4).paint(color) for z in (1.4, 3.3)]

    return ring(post, rails)


def pen_royal():
    purple, gold = "#7a4fd0", BRASS

    def post(index):
        parts = [box(1.7, 1.7, HIGH + 0.4, 0).move(0, 0, HIGH / 2 + 0.2).paint(purple), box(2.2, 2.2, 0.5).move(0, 0, HIGH + 0.5).paint(gold)]
        parts.append(lathe([(0, 0), (1, 0.7), (0.4, 1.6), (0, 2.2)], 6, 40).move(0, 0, HIGH + 0.7).paint(gold))
        return join(*parts)

    def rails(length, index):
        parts = [box(length - 1.2, 0.8, 0.6).move(0, 0, z).paint(gold) for z in (0.9, 3.6)]
        parts.append(box(length - 1.2, 0.35, 2.2).move(0, 0, 2.2).paint(shade(purple, 0.18)))
        parts.append(ball(0.85, 6, 3).scale(1, 0.75, 1).move(0, 0, 2.2).paint("#ff6fa5" if index % 2 else "#63d8ff"))
        return parts

    return ring(post, rails)


def pens():
    models = []
    for level, make in enumerate((pen_plain, pen_picket, pen_candy, pen_royal)):
        models.append(Model(f"Pen_{level}", [Part("Fence", make(), budget=2300, ao=0.2)], grounded=False))
    return models


def pen_mat():
    """What the blob sits on. White, so code can give every pen its own color."""
    edge = lathe([(0, 0), (PEN - 1.3, 0), (PEN - 1.3, 0.1), (PEN - 2.6, 0.2), (0, 0.2)], 30, 20)
    edge.paint("#ffffff")
    inner = lathe([(0, 0), (PEN - 5, 0), (PEN - 5, 0.26), (0, 0.26)], 30, 20).paint("#dcdce6")
    return Model("PenMat", [Part("Mat", join(edge, inner), tint=True, budget=560, ao=0, casts=False)], grounded=False)


def pen_bowl():
    bowl = LAYOUT["PenBowl"]
    r, h = bowl["Radius"], bowl["Height"]
    body = lathe([(0, 0), (r - 0.2, 0), (r + 0.1, 0.25), (r - 0.35, h - 0.1), (r - 0.6, h), (r - 1, h - 0.45), (0, h - 0.45)], 14, 45)
    body.paint(lambda p, n: "#ffffff")
    food = [ball(0.6, 5, 3).move(0.95 * math.cos(k * 1.26), 0.95 * math.sin(k * 1.26), h - 0.3).paint(("#d98a4a", "#c47438")[k % 2]) for k in range(5)]
    food.append(ball(0.75, 6, 4).move(0, 0, h - 0.05).paint("#d98a4a"))
    return Model("PenBowl", [Part("Bowl", body, tint=True, budget=330), Part("Food", join(*food), budget=300)])


def pen_sign():
    """The name goes on the flat front of the board. It faces -Y."""
    post = join(tube([(0, 0.8, 0), (0, 0.8, 9.6)], 0.55, 6), box(10.6, 0.9, 5.6, 0.45, 1).move(0, 0.55, 7.6)).paint(WOOD_DARK)
    board = box(9.6, 0.5, 4.6, 0.2, 1).move(0, 0, 7.6).paint("#ffffff")
    return Model("PenSign", [Part("Frame", post, budget=200, ao=0.12), Part("Board", board, tint=True, budget=80, ao=0)])


def trophy():
    """White, so one that was won can be gold and one that was not can be gray."""
    cup = lathe([(0, 0), (1.15, 0), (1.1, 0.5), (0.3, 0.9), (0.28, 1.5), (1.15, 2.4), (1.35, 3.5), (1.1, 3.5), (0, 2.1)], 9, 40).paint("#ffffff")
    grips = [tube([(x * 1.2, 0, 3.2), (x * 1.95, 0, 3.05), (x * 1.95, 0, 2.4), (x * 0.95, 0, 2.05)], 0.18, 4).paint("#ffffff") for x in (-1, 1)]
    return Model("Trophy", [Part("Trophy", join(cup, *grips), tint=True, budget=360, ao=0.25)])


def chevron():
    """Lies on the path and points the way: toward -Y."""
    outline = [(-2.6, 0.9), (0, -1.7), (2.6, 0.9), (2.6, 2.6), (0, 0), (-2.6, 2.6)]
    return Model("Chevron", [Part("Chevron", prism(outline, 0.14).paint("#ffffff"), tint=True, budget=30, ao=0, casts=False)], grounded=False)


# Pictures ---------------------------------------------------------------------------------------
def props_of(names):
    for prop in LAYOUT["Props"]:
        if prop["Model"] in names:
            x, y, z, *r = prop["CFrame"]
            turn = math.degrees(math.atan2(r[2], r[8]))
            yield prop["Model"], at(x, y, z), turn, prop.get("Scale", 1)


def preview(models):
    named = {m.name: m for m in models}
    kit.game_light()
    for name, spot, turn, scale in props_of(named):
        named[name].place(spot, turn=turn, scale=scale)
    colors = [(242, 93, 122), (255, 143, 63), (255, 201, 60), (108, 194, 74), (90, 169, 230), (165, 108, 240)]
    for k, pen in enumerate(LAYOUT["Pens"]):
        center = at(*pen["Center"])
        to = at(*pen["Spawn"]) - center
        turn = math.degrees(math.atan2(to.x, -to.y))
        tint = {"*": colors[k]}
        named[f"Pen_{min(3, k)}"].place(center, turn=turn)
        named["PenMat"].place(center, turn=turn, tints=tint)

        def local(v):
            return center + Vector((v.x * math.cos(math.radians(turn)) - v.y * math.sin(math.radians(turn)), v.x * math.sin(math.radians(turn)) + v.y * math.cos(math.radians(turn)), v.z))

        named["PenBowl"].place(local(Vector((0, -LAYOUT["PenBowl"]["Distance"], 0))), turn=turn, tints={"Bowl": colors[k]})
        named["PenSign"].place(local(post_at(FENCE["Pieces"]) + Vector((0, -1.4, 0))), turn=turn, tints={"Board": colors[k]})
        for n in range(5):
            named["Trophy"].place(local(post_at(n) + Vector((0, 0, HIGH + 1))), turn=turn, tints={"*": (255, 201, 60) if n < k else (120, 116, 140)})
        kit.person(at(*pen["Spawn"]))
    if "--no-render" not in sys.argv:
        kit.shoot("yard", at(0, 150, 330), at(0, 10, 150), size=(1500, 860), lens=26)
        kit.shoot("yard_low", at(6, 11, 246), at(0, 26, 106), size=(1500, 860), lens=24)
        kit.shoot("yard_door", at(-3, 9, 108), at(0, 9, 200), size=(1500, 860), lens=22)


def main():
    kit.reset()
    models = [ground(), meadow(), house(), hedges(), sign(), tree(), bush(), flowers(), yard_fence(), *pens(), pen_mat(), pen_bowl(), pen_sign(), trophy(), chevron()]
    for model in models:
        print(f"  {model.name:24} {model.triangles:6}")
    kit.export("Yard", models)
    preview(models)


if __name__ == "__main__":
    main()
