"""The giant's kitchen: floor, walls, window, front door with its cat flap, counter with sink and
stove, fridge, table, the ruler and cutting board that players climb, beams and a lamp.

Everything is modeled in the game's own coordinates and sizes come from LayoutConfig, because that
is what players stand on. Each piece is one mesh. Usage: python3 art/kitchen.py [--quick|--no-render]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import bmesh  # noqa: E402
import kit  # noqa: E402
from kit import Model, Part, box, carve, join, mix, prism, shade, torus, tube  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

LAYOUT = kit.config("LayoutConfig")
SOLID = {s["Name"]: s for s in LAYOUT["Solids"]}
RAMP = {r["Name"]: r for r in LAYOUT["Ramps"]}

BUTTER, BUTTER_DARK, CREAM = "#ffe6b3", "#ffd990", "#fff4df"
TILE_LIGHT, TILE_DARK = "#fbefd9", "#efc9a2"
SAGE, SAGE_DARK = "#9ed0ae", "#7db592"
WOOD, WOOD_DARK, MAPLE = "#d99a5f", "#b87a45", "#f0c68c"
CORAL, CORAL_DARK = "#f2705d", "#d9574a"
ICE, WHITE, STEEL, BRASS = "#d3effb", "#fffaf2", "#c9d3dd", "#ffc64a"
CLOTH_A, CLOTH_B, CLOTH_C = "#f7fbff", "#c2e0f5", "#8fc4ea"
SKY, INK = "#9fdcf7", "#4a3b52"


# Helpers in the game's coordinates (X east, Y up, Z south) ------------------------------------
def at(x, y, z):
    return Vector((-x, z, y))


def place(shape, x=0, y=0, z=0):
    return shape.move(*at(x, y, z))


def slab(low, high, bevel=0.6, segments=1):
    """A rounded box between two corners."""
    size = [h - l for l, h in zip(low, high)]
    shape = box(size[0], size[2], size[1], bevel, segments)
    return place(shape, *((l + h) / 2 for l, h in zip(low, high)))


def solid(name):
    return SOLID[name]["Min"], SOLID[name]["Max"]


FACES = {
    # Which way a panel faces: (u, v, out) to game coordinates.
    "up": lambda u, v, w: (u, w, v),
    "south": lambda u, v, w: (u, v, w),
    "north": lambda u, v, w: (u, v, -w),
    "east": lambda u, v, w: (w, v, u),
    "west": lambda u, v, w: (-w, v, u),
}


def panel(face, plane, us, vs, thick, color, groove=0.0, dip=0.35, seams="#d9c3a3", split=0):
    """A flat panel of tiles or planks with V-shaped grooves between them, closed at the back.

    `us` and `vs` are the lines between tiles, `plane` is where its surface is. color(i, j, u, v).
    `split` cuts long tiles into shorter faces so shadows can be painted on them."""

    def lines(edges):
        rows = [(edges[0], 0.0)]
        for a, b in zip(edges, edges[1:]):
            count = max(1, round((b - a) / split)) if split else 1
            for k in range(1, count):
                rows.append((a + (b - a) * k / count, 0.0))
            if b != edges[-1]:
                rows += [(b - groove, 0.0), (b, dip), (b + groove, 0.0)] if groove else [(b, 0.0)]
        rows.append((edges[-1], 0.0))
        return rows

    sign = -1 if face in ("north", "west") else 1
    out = FACES[face]
    rows, columns = lines(us), lines(vs)
    bm = bmesh.new()
    grid = [[bm.verts.new(at(*out(u, v, sign * plane - max(du, dv)))) for v, dv in columns] for u, du in rows]
    painted = {}

    def cell(edges, value):
        for k in range(len(edges) - 1):
            if value <= edges[k + 1]:
                return k
        return len(edges) - 2

    for a in range(len(rows) - 1):
        for b in range(len(columns) - 1):
            new = bm.faces.new((grid[a][b], grid[a + 1][b], grid[a + 1][b + 1], grid[a][b + 1]))
            u, v = (rows[a][0] + rows[a + 1][0]) / 2, (columns[b][0] + columns[b + 1][0]) / 2
            sunk = rows[a][1] != rows[a + 1][1] or columns[b][1] != columns[b + 1][1]
            sunk = sunk or (rows[a][1] > 0 and rows[a + 1][1] > 0) or (columns[b][1] > 0 and columns[b + 1][1] > 0)
            painted[new] = seams if sunk else color(cell(us, u), cell(vs, v), u, v)
    # The sides and back, as a fan so no triangle is a sliver.
    edge = [grid[a][0] for a in range(len(rows))] + [grid[-1][b] for b in range(1, len(columns))]
    edge += [grid[a][-1] for a in range(len(rows) - 2, -1, -1)] + [grid[0][b] for b in range(len(columns) - 2, 0, -1)]
    corners = {}
    for u in (rows[0][0], rows[-1][0]):
        for v in (columns[0][0], columns[-1][0]):
            corners[(u, v)] = bm.verts.new(at(*out(u, v, sign * plane - thick)))
    c = [corners[(rows[0][0], columns[0][0])], corners[(rows[-1][0], columns[0][0])], corners[(rows[-1][0], columns[-1][0])], corners[(rows[0][0], columns[-1][0])]]
    sides = [[grid[a][0] for a in range(len(rows))], [grid[-1][b] for b in range(len(columns))], [grid[a][-1] for a in reversed(range(len(rows)))], [grid[0][b] for b in reversed(range(len(columns)))]]
    for index, run in enumerate(sides):
        start, end = c[index], c[(index + 1) % 4]
        middle = len(run) // 2
        for k in range(len(run) - 1):
            bm.faces.new((run[k], run[k + 1], start if k < middle else end))
        bm.faces.new((run[middle], start, end))
    bm.faces.new(c)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shape = kit.Shape(bm).smooth(20)
    fallback = kit.rgb(color(0, 0, (us[0] + us[-1]) / 2, (vs[0] + vs[-1]) / 2))
    for item in bm.faces:
        value = kit.rgb(painted.get(item, fallback))
        for loop in item.loops:
            loop[shape.layer] = (*value, 1)
    return shape


def evenly(low, high, step):
    count = max(1, round((high - low) / step))
    return [low + (high - low) * k / count for k in range(count + 1)]


def noise(i, j, amount=0.04):
    """A tiny brightness change per tile or plank, always the same."""
    return random.Random(i * 7919 + j * 104729).uniform(-amount, amount)


# Pieces ---------------------------------------------------------------------------------------
def floor():
    low, high = solid("KitchenFloor")
    house = LAYOUT["House"]
    door = LAYOUT["Door"]["Width"] / 2
    x0, x1, z0, z1 = house["Min"][0], house["Max"][0], house["Min"][2], house["Max"][2]
    tiles = panel(
        "up", 0, evenly(x0 - 1, x1 + 1, 20), evenly(z0 - 1, z1 + 1, 20), 3.5,
        lambda i, j, u, v: shade(TILE_DARK if (i + j) % 2 else TILE_LIGHT, noise(i, j)), groove=0.45, dip=0.4, seams="#dcb892",
    )
    under = slab((low[0], low[1], low[2]), (high[0], -2.5, high[2]), 0.2).paint(WOOD_DARK)
    sill = slab((-door - 1, -3, z1 + 0.5), (door + 1, 0, high[2] + 1.2), 0.25).paint(WOOD)
    mat = slab((-19, -0.6, 82), (19, 0.14, 99), 0.12).paint(CORAL)
    inner = slab((-17, -0.6, 84), (17, 0.2, 97), 0.12).paint(shade(CORAL, 0.35))
    paw = paw_print("up", 0.27, 0, 90.5, 5.2, CORAL_DARK, thick=0.6, turn=180)
    return join(tiles, under, sill, mat, inner, paw)


def paw_print(face, plane, u, v, size, color, thick=0.4, turn=0):
    toes = [(-0.62, 0.42, 0.24), (-0.23, 0.78, 0.26), (0.23, 0.78, 0.26), (0.62, 0.42, 0.24)]
    pads = [kit.cylinder(r * size, thick, 12).move(x * size, y * size, 0) for x, y, r in toes]
    pads.append(kit.cylinder(0.46 * size, thick, 14).scale(1.12, 0.85, 1).move(0, -0.12 * size, 0))
    shape = join(*pads).smooth(30).paint(color).rotate(z=turn)
    out, sign = FACES[face], (-1 if face in ("north", "west") else 1)
    # The drawing is flat on x and y; its thickness goes into the surface.
    return shape.warp(lambda p: at(*out(u + p.x, v + p.y, sign * plane - thick + p.z))) if _keeps_hand(face) else shape.warp(
        lambda p: at(*out(u - p.x, v + p.y, sign * plane - thick + p.z))
    )


def _keeps_hand(face):
    out = FACES[face]
    a, b, c = (at(*out(*axis)) - at(*out(0, 0, 0)) for axis in ((1, 0, 0), (0, 1, 0), (0, 0, 1)))
    return a.dot(b.cross(c)) > 0


WALL_IN = 0.5  # wallpaper sits this far behind the line where players bump into the wall
RAIL = 46


def wall(face, plane, u0, u1, tall=150, low=0):
    """Wainscot, chair rail, striped wallpaper and crown for a stretch of wall seen from inside."""
    sign = -1 if face in ("north", "west") else 1
    parts = []

    def trim(a, b, v0, v1, out_by, color, bevel=0.5):
        out = FACES[face]
        p, q = out(a, v0, sign * plane - 3), out(b, v1, sign * plane + out_by)
        return slab([min(m, n) for m, n in zip(p, q)], [max(m, n) for m, n in zip(p, q)], bevel).paint(color)

    if low < RAIL:
        parts.append(planks(face, plane - sign * 0.35, evenly(u0, u1, 11), [2, 14, 30, RAIL + 1]))
        parts.append(trim(u0, u1, 0, 7, 0, WHITE, 0.6))
        parts.append(trim(u0, u1, RAIL, RAIL + 4, 0.7, WHITE, 0.7))
    start = RAIL + 3 if low < RAIL else low
    rows = [start, start + 5, start + 16, 90, 122, tall - 9, tall - 3]
    rows = [r for k, r in enumerate(rows) if k == 0 or r > rows[k - 1] + 1]
    parts.append(panel(face, plane - sign * WALL_IN, evenly(u0, u1, 13), rows, 3, lambda i, j, u, v: BUTTER_DARK if i % 2 else BUTTER))
    parts.append(trim(u0, u1, tall - 8, tall, 1.6, WHITE, 0.8))
    parts.append(trim(u0, u1, tall - 11, tall - 7.4, 0.7, SAGE, 0.5))
    return parts


def planks(face, plane, edges, rows):
    """Like `panel`, but grooves only run up and down."""
    sign = -1 if face in ("north", "west") else 1
    out = FACES[face]
    gap = 0.35
    profile = [(edges[0], 0.0)]
    for edge in edges[1:-1]:
        profile += [(edge - gap, 0.0), (edge, 0.45), (edge + gap, 0.0)]
    profile.append((edges[-1], 0.0))
    bm = bmesh.new()
    front = [[bm.verts.new(at(*out(u, v, sign * plane - d))) for v in rows] for u, d in profile]
    back = [[bm.verts.new(at(*out(u, v, sign * plane - 3))) for v in (rows[0], rows[-1])] for u, _ in profile]
    tone = {}
    for a in range(len(profile) - 1):
        sunk = profile[a][1] != profile[a + 1][1]
        shadefor = "#e9d3b2" if sunk else shade(CREAM, noise(a, 3, 0.03))
        for b in range(len(rows) - 1):
            tone[bm.faces.new((front[a][b], front[a + 1][b], front[a + 1][b + 1], front[a][b + 1]))] = shadefor
        tone[bm.faces.new((back[a][0], back[a + 1][0], back[a + 1][1], back[a][1]))] = CREAM
        tone[bm.faces.new((front[a][0], front[a + 1][0], back[a + 1][0], back[a][0]))] = CREAM
        tone[bm.faces.new((front[a][-1], front[a + 1][-1], back[a + 1][1], back[a][1]))] = CREAM
    for a in (0, -1):
        ring = front[a] + [back[a][1], back[a][0]]
        tone[bm.faces.new(ring)] = CREAM
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shape = kit.Shape(bm).smooth(20)
    for item, color in tone.items():
        for loop in item.loops:
            loop[shape.layer] = (*kit.rgb(color), 1)
    return shape


def shell(name, inside=1.0):
    """The body of a wall behind its wallpaper. Prompt 12 dresses the outside."""
    low, high = solid(name)
    low, high = list(low), list(high)
    axis = min(range(3), key=lambda k: high[k] - low[k])
    middle = (low[axis] + high[axis]) / 2
    if middle > 0:
        low[axis] += inside
    else:
        high[axis] -= inside
    return slab(low, high, 0.0).paint(BUTTER_DARK)


def wall_north():
    low, high = solid("WallNorthWest")
    window = LAYOUT["Window"]
    x, y, _ = window["Center"]
    w0, w1, top = x - window["Width"] / 2, x + window["Width"] / 2, y + window["Height"]
    plane = LAYOUT["House"]["Min"][2]
    fridge = solid("FridgeTop")[1]
    counter = solid("Counter")[1]
    parts = [shell(n) for n in ("WallNorthWest", "WallNorthEast", "WallUnderWindow", "WallOverWindow")]
    # Backsplash tiles between the counter and the window.
    splash = counter[1] + 20
    parts.append(panel(
        "south", plane - 0.35, evenly(fridge[0], counter[0] + 1, 10), [counter[1] - 2, counter[1] + 9, splash], 2.5,
        lambda i, j, u, v: shade(mix(SAGE, "#ffffff", 0.72 if (i + j) % 2 else 0.5), noise(i, j, 0.03)), groove=0.35, dip=0.35, seams="#fff8ea",
    ))
    parts.append(slab((fridge[0], splash - 0.6, plane - 2), (counter[0] + 1, splash + 1.6, plane + 0.7), 0.5).paint(WHITE))
    rows = [splash, 90, 110, top]

    def stripes(u0, u1, vs):
        lines = [u0] + [e for e in (low[0] + 13 * k for k in range(40)) if u0 + 2 < e < u1 - 2] + [u1]
        parts.append(panel("south", plane - WALL_IN, lines, vs, 2.5, lambda i, j, u, v: BUTTER_DARK if int((u - low[0]) // 13) % 2 else BUTTER))

    stripes(fridge[0], w0, rows)
    stripes(w1, -low[0] - 5, rows)
    stripes(low[0] + 5, -low[0] - 5, [top, 141, 147])
    for v0, v1, by, color in ((142, 150, 1.6, WHITE), (139, 142.6, 0.7, SAGE)):
        parts.append(slab((low[0] + 5, v0, plane - 3), (-low[0] - 5, v1, plane + by), 0.7).paint(color))
    return join(*parts)


def wall_west():
    low, high = solid("WallWest")
    side = solid("FridgeSide")[1]
    return join(shell("WallWest"), *wall("east", high[0], side[2] - 1, high[2]))


def wall_east():
    low, high = solid("WallEast")
    return join(shell("WallEast"), *wall("west", low[0], solid("Counter")[1][2] - 1, high[2]), *wall("west", low[0], low[2], solid("Counter")[1][2] - 1, low=solid("Counter")[1][1] - 2))


DOOR_HALF, DOOR_TOP = 42, 122


def wall_south():
    west, east = solid("WallSouthWest"), solid("WallSouthEast")
    plane = west[0][2]
    parts = []
    for name, u0, u1 in (("WallSouthWest", west[0][0], -DOOR_HALF - 5), ("WallSouthEast", DOOR_HALF + 5, east[1][0])):
        low, high = solid(name)
        parts.append(slab((u0, 0, plane + 1), (u1, high[1], high[2]), 0).paint(BUTTER_DARK))
        parts += wall("north", plane, max(u0, LAYOUT["House"]["Min"][0]), min(u1, LAYOUT["House"]["Max"][0]))
    parts.append(slab((-DOOR_HALF - 5, DOOR_TOP + 1, plane + 1), (DOOR_HALF + 5, 150, west[1][2]), 0).paint(BUTTER_DARK))
    parts.append(panel("north", plane + WALL_IN, evenly(-DOOR_HALF - 5, DOOR_HALF + 5, 13), [DOOR_TOP, 134, 147], 2, lambda i, j, u, v: BUTTER_DARK if i % 2 else BUTTER))
    for v0, v1, by, color in ((142, 150, 1.6, WHITE), (139, 142.6, 0.7, SAGE)):
        parts.append(slab((-DOOR_HALF - 5, v0, plane - by), (DOOR_HALF + 5, v1, plane + 3), 0.7).paint(color))
    return join(*parts)


def front_door():
    """The giant's own door, seen from both sides, with the cat flap players use."""
    low, high = solid("WallOverDoor")
    z0, z1 = low[2], high[2]
    half, top = LAYOUT["Door"]["Width"] / 2, LAYOUT["Door"]["Height"]
    parts = []
    # Frame around the big door.
    for x in (-1, 1):
        a, b = sorted((x * DOOR_HALF, x * (DOOR_HALF + 7)))
        parts.append(slab((a, 0, z0 - 0.05), (b, DOOR_TOP + 7, z1 + 1), 1.0, 2).paint(WHITE))
    parts.append(slab((-DOOR_HALF - 9, DOOR_TOP, z0 - 1.2), (DOOR_HALF + 9, DOOR_TOP + 8, z1 + 1.5), 1.2, 2).paint(WHITE))
    # The door itself, in planks around the opening.
    back, front = z0 + 0.6, z1 - 0.6
    # Something dark behind the gaps between the planks.
    for a, b, y in ((-DOOR_HALF - 1, -half - 1, 0.3), (half + 1, DOOR_HALF + 1, 0.3), (-half - 2, half + 2, top + 1)):
        parts.append(slab((a, y, back + 0.8), (b, DOOR_TOP + 1, front - 0.8), 0).paint(shade(WOOD_DARK, -0.4)))
    width = (DOOR_HALF - half) / 2
    for x in (-1, 1):
        for k in range(2):
            a, b = sorted((x * (half + k * width), x * (half + (k + 1) * width)))
            parts.append(slab((a + 0.12, 0.2, back), (b - 0.12, DOOR_TOP - 0.2, front), 0.7).paint(shade(WOOD, noise(k, x + 5, 0.05))))
    for k in range(2):
        a = -half + k * half
        parts.append(slab((a + 0.12, top, back), (a + half - 0.12, DOOR_TOP - 0.2, front), 0.7).paint(shade(WOOD, noise(k, 9, 0.05))))
    for y in (70, 104):
        parts.append(slab((-DOOR_HALF + 3, y, z0 - 0.4), (DOOR_HALF - 3, y + 8, z1 + 0.4), 0.9).paint(WOOD_DARK))
    # Round window high up, and a big brass knob.
    parts.append(torus(9, 1.6, 24, 8).rotate(x=90).move(*at(0, 91, z0 - 0.2)).paint(BRASS))
    for z, turn in ((z0 - 0.3, 90), (z1 + 0.3, -90)):
        parts.append(kit.lathe([(4, 0), (4, 0.8), (1.6, 1.4), (1.6, 3), (3.4, 4), (4, 6), (3, 8), (0, 8.8)], 18, 60).rotate(x=turn).move(*at(32, 58, z)).paint(BRASS))
    # Frame of the cat flap. The opening is exactly as wide as the way through.
    for x in (-1, 1):
        a, b = sorted((x * half, x * (half + 3.4)))
        parts.append(slab((a, 0, z0 - 0.5), (b, top + 3.4, z1 + 0.5), 0.8, 2).paint(CORAL))
    parts.append(slab((-half - 3.4, top, z0 - 0.5), (half + 3.4, top + 3.4, z1 + 0.5), 0.8, 2).paint(CORAL))
    # The flap, swung all the way up and stuck there.
    for z, away in ((z0 - 0.4, -1), (z1 + 0.4, 1)):
        a, b = sorted((z, z + away * 1.2))
        parts.append(slab((-half + 0.6, top + 4, a), (half - 0.6, top + 4 + 25, b), 0.5, 2).paint(SKY))
        parts.append(paw_print("north" if away < 0 else "south", z + away * 1.45, 0, top + 17, 7, WHITE, thick=0.6))
        for x in (-8, 8):
            parts.append(slab((x - 1.6, top + 2.4, a - 0.3), (x + 1.6, top + 5.4, b + 0.3), 0.4).paint(BRASS))
    return join(*parts)


def window():
    spot = LAYOUT["Window"]
    x, y, z = spot["Center"]
    a, b, top = x - spot["Width"] / 2, x + spot["Width"] / 2, y + spot["Height"]
    parts = [
        slab((a - 5, y - 2, z - 5), (a + 1.5, top + 4, z + 1.2), 0.9, 2).paint(WHITE),
        slab((b - 1.5, y - 2, z - 5), (b + 5, top + 4, z + 1.2), 0.9, 2).paint(WHITE),
        slab((a - 5, top - 1.5, z - 5), (b + 5, top + 4, z + 1.2), 0.9, 2).paint(WHITE),
        slab((a - 7, y - 3, z - 5), (b + 7, y + 1, z + 4), 0.9, 2).paint(WHITE),
    ]
    for k in (1, 2):
        c = a + (b - a) * k / 3
        parts.append(slab((c - 1.2, y, z - 4), (c + 1.2, top, z - 1), 0.5).paint(WHITE))
    parts.append(slab((a, y + 30, z - 4), (b, y + 32.4, z - 1), 0.5).paint(WHITE))
    # Rod and curtains tied back at the sides.
    rod = tube([at(a - 14, top + 9, z + 4), at(b + 14, top + 9, z + 4)], 1.1, 8).paint(BRASS)
    parts.append(rod)
    for end in (a - 14, b + 14):
        parts.append(kit.ball(2.2, 10, 7).move(*at(end, top + 9, z + 4)).paint(BRASS))
    for side in (-1, 1):
        edge = a if side < 0 else b
        parts.append(curtain(edge + side * 2, side, y - 4, top + 9.5, z + 4))
    return join(*parts)


def curtain(edge, side, bottom, top, z):
    """Hangs from the rod, gathered by a ribbon."""
    folds, width = 6, 21
    count = folds * 4
    levels = [(top, 1.0), (top - 12, 0.93), (bottom + 24, 0.66), (bottom + 17, 0.42), (bottom + 13, 0.42), (bottom + 5, 0.6), (bottom, 0.68)]
    bm = bmesh.new()
    rings = []
    for height, wide in levels:
        ring = []
        for face_side in (1, -1):
            order = range(count + 1) if face_side > 0 else range(count, -1, -1)
            for k in order:
                t = k / count
                wave = math.sin(t * folds * 2 * math.pi) * (1.0 if wide > 0.5 else 0.6)
                ring.append(bm.verts.new(at(edge + side * (6 - t * width * wide), height, z + wave + face_side * 0.35)))
        rings.append(ring)
    size = len(rings[0])
    faces = {}
    for index, (high, low) in enumerate(zip(rings, rings[1:])):
        for k in range(size):
            m = (k + 1) % size
            faces[bm.faces.new((high[k], high[m], low[m], low[k]))] = index
    for ring in (rings[0], rings[-1]):
        for k in range(count):
            faces[bm.faces.new((ring[k], ring[k + 1], ring[size - 2 - k], ring[size - 1 - k]))] = -1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    shape = kit.Shape(bm).smooth(75)
    for item, index in faces.items():
        color = BRASS if index == 3 else CORAL if index != 5 else shade(CORAL, 0.35)
        for loop in item.loops:
            loop[shape.layer] = (*kit.rgb(color), 1)
    return shape


def hills():
    """What you see through the window."""
    parts = []
    for z, low, high, color, seed in ((-150, 92, 9, "#a9dcb0", 1), (-136, 82, 8, "#8ccf8f", 5), (-122, 72, 6, "#6fbf77", 9)):
        rng = random.Random(seed)
        phases = [rng.uniform(0, 6) for _ in range(3)]
        xs = [-150 + 11 * k for k in range(34)]
        top = [low + high * (math.sin(x / 31 + phases[0]) + 0.5 * math.sin(x / 17 + phases[1])) for x in xs]
        outline = [(xs[0], 40), (xs[-1], 40)] + [(x, t) for x, t in zip(reversed(xs), reversed(top))]
        shape = prism(outline, 3).smooth(30)
        parts.append(shape.warp(lambda p, z=z: at(p.x, p.y, z + p.z) if _keeps_hand("south") else at(-p.x, p.y, z + p.z)).paint(lambda p, n, c=color, l=low: mix(c, shade(c, 0.3), (p.z - l) / 14 + 0.4)))
    return join(*parts)


# Counter --------------------------------------------------------------------------------------
def cabinet_door(x0, x1, y0, y1, z, knob=0, color=SAGE):
    parts = [
        slab((x0 + 0.5, y0, z - 2), (x1 - 0.5, y1, z), 0.6).paint(color),
        slab((x0 + 4, y0 + 3.6, z - 1), (x1 - 4, y1 - 3.6, z + 0.45), 0.5).paint(shade(color, 0.22)),
    ]
    if knob:
        kx = x1 - 2.3 if knob > 0 else x0 + 2.3
        parts.append(round_knob(kx, y1 - 8, z))
    return parts


def round_knob(x, y, z, size=1.25):
    return kit.lathe([(size * 0.55, -0.4), (size * 0.55, 0.3), (size, 0.8), (size * 0.8, 1.4), (0, 1.6)], 12, 60).rotate(x=-90).move(*at(x, y, z)).paint(BRASS)


def drawer(x0, x1, y0, y1, z, color=SAGE):
    middle = (x0 + x1) / 2
    return [
        slab((x0 + 0.5, y0, z - 2), (x1 - 0.5, y1, z), 0.6).paint(color),
        slab((middle - 6, (y0 + y1) / 2 - 0.8, z - 0.3), (middle + 6, (y0 + y1) / 2 + 0.8, z + 1.3), 0.6).paint(BRASS),
    ]


SINK = (31, 65)
STOVE = (68, 106)
TOP_THICK = 4


def counter():
    low, high = solid("Counter")
    x0, x1, front, top = low[0], high[0], high[2], high[1]
    face = front - 1.3
    parts = [
        slab((x0, 4, low[2]), (x1, top - TOP_THICK + 0.3, face - 1), 0.2).paint(SAGE_DARK),
        slab((x0, 0, low[2]), (x1, 5, face - 1.25), 0.2).paint(shade(SAGE_DARK, -0.35)),
    ]
    # The top, in pieces around the sink. Joints are straight and closed.
    ty = top - TOP_THICK
    for a, b in ((x0 + 0.02, SINK[0]), (SINK[1], x1 - 0.02)):
        parts.append(slab((a, ty, low[2]), (b, top, front), 0.7, 2).paint(CREAM))
    parts.append(slab((SINK[0] - 1, ty, low[2]), (SINK[1] + 1, top - 0.02, low[2] + 6), 0.4).paint(CREAM))
    y0, y1 = 6, top - TOP_THICK - 0.8
    # West to east: doors, drawers, a door, the sink's doors, the oven, and a door behind the ruler.
    parts += cabinet_door(x0 + 0.5, x0 + 17, y0, y1, face, 1) + cabinet_door(x0 + 17, x0 + 33.5, y0, y1, face, -1)
    third = (y1 - y0) / 3
    for k in range(3):
        parts += drawer(x0 + 33.5, 4, y0 + third * k + (0.4 if k else 0), y0 + third * (k + 1), face)
    parts += cabinet_door(4, SINK[0] - 0.5, y0, y1, face, 1)
    parts += cabinet_door(SINK[0] - 0.5, 48, y0, 34, face, 1) + cabinet_door(48, SINK[1] + 1, y0, 34, face, -1)
    parts += cabinet_door(STOVE[1] + 0.5, x1 - 0.5, y0, y1, face, 0)
    return join(*parts)


def sink():
    """A farmhouse sink, full to the brim with soapy water, so it is flat to walk on."""
    low, high = solid("Counter")
    front, top = high[2], high[1]
    a, b = SINK
    z0, z1 = low[2] + 6, front
    parts = [
        slab((a, 34.6, front - 6), (b, top - 0.4, z1 + 0.2), 1.6, 3).paint(WHITE),
        slab((a, 40, z0), (b, top - 1.2, z1 - 3), 0.2).paint(WHITE),
        slab((a, top - 3, z0), (a + 3, top + 0.12, z1), 0.8, 2).paint(WHITE),
        slab((b - 3, top - 3, z0), (b, top + 0.12, z1), 0.8, 2).paint(WHITE),
        slab((a, top - 3, z0), (b, top + 0.12, z0 + 3), 0.8, 2).paint(WHITE),
        slab((a, top - 3, z1 - 3.4), (b, top + 0.12, z1 + 0.15), 0.9, 2).paint(WHITE),
    ]
    water = panel("up", top - 0.18, evenly(a + 2, b - 2, 7), evenly(z0 + 2, z1 - 2.5, 7), 1.2, lambda i, j, u, v: shade(SKY, 0.12 + noise(i, j, 0.06)))
    parts.append(water)
    rng = random.Random(4)
    for k in range(20):
        # Suds gather along the rim, away from where food floats.
        edge = rng.random()
        along = rng.uniform(0.04, 0.96)
        if edge < 0.35:
            x, z = a + 3 + 28 * along, z0 + rng.uniform(3.4, 5.5)
        elif edge < 0.6:
            x, z = a + rng.uniform(3.4, 5.4), z0 + 3 + (z1 - z0 - 7) * along
        elif edge < 0.8:
            x, z = b - rng.uniform(3.4, 5.4), z0 + 3 + (z1 - z0 - 7) * along
        else:
            x, z = a + 3 + 28 * along, z1 - rng.uniform(4, 5.6)
        size = rng.uniform(1.1, 2.3)
        parts.append(kit.ball(size, 8, 5).scale(1, 1, 0.42).move(*at(x, top - 0.25, z)).paint("#ffffff"))
    middle, back = (a + b) / 2, low[2] + 3
    parts.append(kit.cylinder(2.6, 1.6, 16, 0.4).move(*at(middle, top - 0.2, back)).paint(STEEL))
    neck = [at(middle, top + h, back + o) for h, o in ((0.5, 0), (9, 0), (14, 0.8), (17.5, 3.5), (18.6, 7), (17.5, 10.4), (14.5, 12), (12.5, 12.2))]
    parts.append(tube(neck, [1.5, 1.4, 1.4, 1.4, 1.4, 1.4, 1.5, 1.7], 10).paint(STEEL))
    for side, color in ((-1, CORAL), (1, "#6bb7e8")):
        x = middle + side * 7
        parts.append(kit.cylinder(1.5, 3.4, 12, 0.3).move(*at(x, top - 0.2, back)).paint(STEEL))
        parts.append(kit.ball(1.9, 12, 8).scale(1, 1, 0.75).move(*at(x, top + 4, back)).paint(color))
    return join(*parts)


def stove():
    low, high = solid("Counter")
    front, top = high[2], high[1]
    a, b = STOVE
    face = front - 1.3
    dark, glow = "#54465f", "#ffb35c"
    parts = [slab((a, top - 2, low[2] + 6), (b, top + 0.14, front - 4), 0.5, 2).paint(dark)]
    for x in (a + 10, b - 10):
        for z, size in ((-68, 6.4), (-86, 5.4)):
            for r, color in ((size, "#7a6a86"), (size * 0.72, dark), (size * 0.5, CORAL), (size * 0.26, dark)):
                parts.append(kit.cylinder(r, 0.5, 20).move(*at(x, top - 0.32 + 0.03 * (size - r), z)).paint(color))
    # Oven door with a warm glow, a rail to hang towels on, and four knobs.
    y1 = top - TOP_THICK - 0.6
    parts.append(slab((a + 0.4, 6, face - 2), (b - 0.4, y1, face), 0.6).paint(WHITE))
    parts.append(slab((a + 2.5, 8, face - 1), (b - 2.5, 36, face + 0.55), 0.7, 2).paint(CORAL))
    parts.append(slab((a + 7, 12, face), (b - 7, 28.5, face + 0.8), 0.7, 2).paint(dark))
    parts.append(slab((a + 9, 14, face), (b - 9, 26.5, face + 1.0), 0.4).paint(lambda p, n: mix(glow, "#ff8a4c", (26 - p.z) / 12)))
    parts.append(slab((a + 5, 32, face), (b - 5, 33.8, face + 1.9), 0.7, 2).paint(STEEL))
    for k in range(4):
        x = a + 7 + (b - a - 14) * k / 3
        parts.append(kit.cylinder(2.3, 1.4, 14, 0.3).rotate(x=-90).move(*at(x, 43.5, face - 0.1)).paint(dark))
        parts.append(slab((x - 0.35, 43.5, face + 1), (x + 0.35, 45.4, face + 1.6), 0.1).paint(WHITE))
    return join(*parts)


# Fridge ---------------------------------------------------------------------------------------
def gnawed(width, height, seed=3, points=22):
    """The outline of a bitten arch, as big as the opening it stands for."""
    rng = random.Random(seed)
    half, corner = width / 2, 8
    path = [(-half, -0.1)]
    path += [(-half, height - corner)] + [(-half + corner - corner * math.cos(t), height - corner + corner * math.sin(t)) for t in (0.5, 1.05)] + [(-half + corner, height)]
    path += [(half - corner, height)] + [(half - corner + corner * math.sin(t), height - corner + corner * math.cos(t)) for t in (0.5, 1.05)] + [(half, height - corner)]
    path += [(half, -0.1)]
    # Walk along it and add bites.
    dense = []
    for p, q in zip(path, path[1:]):
        steps = max(1, round(math.dist(p, q) / 2.6))
        dense += [(p[0] + (q[0] - p[0]) * k / steps, p[1] + (q[1] - p[1]) * k / steps) for k in range(steps)]
    dense.append(path[-1])
    outline = []
    for k, (x, y) in enumerate(dense):
        # Teeth marks stick into the opening a little. They never go outside it.
        grow = 0.0 if y < 0 else -(0.9 if k % 2 else 0.0) * rng.uniform(0.6, 1)
        away = math.hypot(x, y - height * 0.4) or 1
        outline.append((x + x / away * grow, y + max(0, y - height * 0.4) / away * grow))
    return outline


def fridge():
    side_low, side_high = solid("FridgeSide")
    top_low, top_high = solid("FridgeTop")
    shelf_low, shelf_high = solid("FridgeShelf")
    drawer_low, drawer_high = solid("FridgeDrawer")
    x0, x1 = side_low[0], top_high[0]
    front, roof = side_high[2], top_high[1]
    inner_x0, inner_x1 = side_high[0], solid("FridgeDivider")[0][0]
    hole = LAYOUT["FridgeHole"]
    back = side_low[2]
    parts = []
    # Outer body: west side, east side with the hole, roof.
    parts.append(slab((x0, 0, back), (inner_x0 - 0.6, roof, front), 1.2, 2).paint(CORAL))
    east = slab((inner_x1 + 0.6, 0, back), (x1, roof, front), 1.2, 2)
    outline = gnawed(hole["Width"], hole["Height"])
    cut = prism([(x, y) for x, y in outline][::-1] if _area(outline) < 0 else outline, 12)
    # Stand the outline up so it cuts from west to east.
    turn = _basis(cut, lambda p: at(hole["Center"][0] - 6 + p.z, hole["Center"][1] + p.y, hole["Center"][2] + p.x))
    parts.append(carve(east, turn).smooth(30).paint(lambda p, n: CORAL if abs(n.x) > 0.6 or not _in_hole(p, hole) else WHITE))
    parts.append(slab((x0, top_low[1] + 0.6, back), (x1, roof, front), 1.6, 3).paint(CORAL))
    # Liner.
    liner = [
        slab((inner_x0 - 1, 1, back), (inner_x0, top_low[1] + 1, front - 1), 0.3).paint(ICE),
        slab((x0 + 2, top_low[1], back), (x1 - 2, top_low[1] + 1, front - 1), 0.3).paint(ICE),
        panel("south", back + 0.5, evenly(inner_x0, inner_x1, 12.4), [1, 27, 52, 66, 92, top_low[1] + 0.5], 0.45, lambda i, j, u, v: shade(ICE, noise(i, 2, 0.02)), groove=0.5, dip=0.3, seams="#cfe6f0"),
    ]
    inner = slab((inner_x1, 1, back), (inner_x1 + 1, top_low[1] + 1, front - 1), 0.3)
    liner.append(carve(inner, turn.copy()).smooth(30).paint(ICE))
    parts += liner
    # Rubber seal around the front.
    for a, b in (((x0 + 0.6, 1, front - 0.8), (inner_x0 + 0.1, top_low[1], front + 0.35)), ((inner_x1 - 0.1, 1, front - 0.8), (x1 - 0.6, top_low[1], front + 0.35)), ((x0 + 0.6, top_low[1] - 0.6, front - 0.8), (x1 - 0.6, top_low[1] + 1.8, front + 0.35))):
        parts.append(slab(a, b, 0.4).paint(WHITE))
    # Shelf players stand on, and a wire shelf above.
    parts.append(slab((inner_x0 - 0.2, shelf_low[1], back), (inner_x1 + 0.2, shelf_high[1], shelf_high[2]), 0.6, 2).paint("#c5e6f2"))
    parts.append(slab((inner_x0 - 0.2, shelf_low[1] - 0.2, shelf_high[2] - 0.9), (inner_x1 + 0.2, shelf_high[1] + 0.04, shelf_high[2] + 0.1), 0.5, 2).paint(STEEL))
    for k in range(8):
        z = back + 3 + 4.3 * k
        parts.append(tube([at(inner_x0 - 0.3, 92, z), at(inner_x1 + 0.3, 92, z)], 0.55, 6).paint(STEEL))
    parts.append(slab((inner_x0 - 0.2, 91.4, back + 34), (inner_x1 + 0.2, 94, back + 35.4), 0.5).paint(STEEL))
    # A lamp in the ceiling.
    parts.append(slab((-104, top_low[1] - 1.6, -82), (-86, top_low[1] + 0.4, -68), 0.8, 2).paint("#fff3b8"))
    parts.append(slab((-101, shelf_low[1] - 1.4, -72), (-89, shelf_low[1] + 0.4, -62), 0.7, 2).paint("#fff3b8"))
    # The crisper drawer, pulled out, with a lid to stand on.
    dx0, dx1, dz = drawer_low[0], drawer_high[0], drawer_high[2]
    dt = drawer_high[1]
    parts.append(slab((dx0 + 0.3, 1.5, back), (dx1 - 0.3, dt - 1.6, dz - 1.4), 0.8).paint("#bfe3f0"))
    parts.append(slab((dx0, dt - 2.4, back), (dx1, dt, dz), 0.8, 2).paint(ICE))
    parts.append(slab((dx0, 0.6, dz - 3), (dx1, dt - 1.2, dz - 0.35), 1.0, 2).paint("#d5edf6"))
    parts.append(slab((dx0 + 8, 5, dz - 1), (dx1 - 8, dt - 9, dz - 0.05), 0.8, 2).paint("#b3dcec"))
    parts.append(slab((dx0 + 17, dt - 8, dz - 1), (dx1 - 17, dt - 5, dz + 1.0), 0.8, 2).paint(CORAL))
    for x in (dx0 + 3, dx1 - 3):
        parts.append(slab((x - 2.5, 0, dz - 9), (x + 2.5, 3, dz - 4), 0.5).paint(STEEL))
    parts.append(slab((x0, 0, back), (x1, 1.6, front - 1), 0.4).paint(CORAL_DARK))
    return join(*parts)


def _area(outline):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1])) / 2


def _basis(shape, fn):
    """Moves a shape with a rigid map, turning it right side out if the map mirrors."""
    a, b, c = (fn(Vector(axis)) - fn(Vector((0, 0, 0))) for axis in ((1, 0, 0), (0, 1, 0), (0, 0, 1)))
    shape.warp(fn)
    if a.dot(b.cross(c)) < 0:
        bmesh.ops.reverse_faces(shape.bm, faces=shape.bm.faces)
    return shape


def _in_hole(p, hole):
    return abs(p.y - hole["Center"][2]) < hole["Width"] / 2 + 3 and hole["Center"][1] - 2 < p.z < hole["Center"][1] + hole["Height"] + 3


def fridge_door():
    """Swung open flat against the wall, partly behind the giant's armchair."""
    low, high = solid("FridgeSide")
    x, hinge, roof = low[0], high[2], solid("FridgeTop")[1][1]
    chair = SOLID["Giant"]["Min"]
    long = solid("FridgeTop")[1][0] - low[0]
    y0 = solid("FridgeDrawer")[1][1] + 2
    parts = [
        slab((x + 0.1, y0, hinge + 1), (x + 1.2, roof, hinge + long), 0.5).paint(CORAL),
        slab((x + 0.8, y0 + 3, hinge + 4), (x + 1.8, roof - 3, hinge + long - 3), 0.4).paint(ICE),
    ]
    reach = min(chair[2] - 1.5, hinge + long - 4)
    for y in (58, 84):
        parts.append(slab((x + 1.4, y, hinge + 6), (x + 7.5, y + 1.6, reach), 0.5).paint(STEEL))
        parts.append(slab((x + 6.5, y, hinge + 6), (x + 7.6, y + 8, reach), 0.5).paint("#c5e6f2"))
        for z in (hinge + 6, reach - 1.1):
            parts.append(slab((x + 1.4, y, z), (x + 7.5, y + 7, z + 1.1), 0.4).paint("#c5e6f2"))
    for y in (y0 + 8, roof - 14):
        parts.append(slab((x + 0.1, y, hinge - 0.4), (x + 2.6, y + 6, hinge + 2), 0.5).paint(STEEL))
    return join(*parts)


# Table and climbing routes --------------------------------------------------------------------
def table():
    low, high = solid("TableTop")
    x0, y0, z0 = low
    x1, y1, z1 = high
    parts = [slab((x0 + 0.5, y0, z0 + 0.5), (x1 - 0.5, y1 - 0.5, z1 - 0.5), 1.0, 2).paint(WOOD)]
    parts.append(slab((x0 + 5, y0 - 6, z0 + 5), (x1 - 5, y0 + 0.5, z1 - 5), 0.6).paint(WOOD_DARK))
    for name in ("TableLegNW", "TableLegNE", "TableLegSW", "TableLegSE"):
        a, b = solid(name)
        x, z = (a[0] + b[0]) / 2, (a[2] + b[2]) / 2
        r = (b[0] - a[0]) / 2
        # Square blocks where you bump into them, a turned middle above.
        parts.append(slab((a[0] + 0.3, 1.5, a[2] + 0.3), (b[0] - 0.3, 20, b[2] - 0.3), 1.0, 2).paint(WOOD))
        parts.append(slab((a[0], 0, a[2]), (b[0], 3, b[2]), 0.9, 2).paint(WOOD_DARK))
        turned = kit.lathe([(r * 0.8, 19), (r, 21), (r, 23), (r * 0.62, 25.5), (r * 0.78, 34), (r * 0.62, 42), (r, 44.5), (r, 46), (r * 0.8, 48)], 16, 50)
        parts.append(turned.move(*at(x, 0, z)).paint(shade(WOOD, 0.08)))
        parts.append(slab((a[0] + 0.3, 47, a[2] + 0.3), (b[0] - 0.3, y0 + 1, b[2] - 0.3), 1.0, 2).paint(WOOD))
    return join(*parts)


def tablecloth():
    low, high = solid("TableTop")
    x0, _, z0 = low
    x1, y1, z1 = high
    size = 10
    out, drop, thick = 0.45, 8.5, 0.5
    xs, zs = evenly(x0, x1, size), evenly(z0, z1, size)

    def check(i, j):
        return (CLOTH_A, CLOTH_B, CLOTH_C)[(i % 2) + (j % 2)]

    # Top first, then a skirt with a scalloped hem all the way around.
    parts = [panel("up", y1, xs, zs, thick, lambda i, j, u, v: check(i, j))]
    ring = [(x, z0, i, 0) for i, x in enumerate(xs[:-1])] + [(x1, z, len(xs) - 2, j) for j, z in enumerate(zs[:-1])]
    ring += [(x, z1, i - 1, len(zs) - 2) for i, x in reversed(list(enumerate(xs))) if i > 0] + [(x0, z, 0, j - 1) for j, z in reversed(list(enumerate(zs))) if j > 0]
    bm = bmesh.new()
    tone, rows, steps = {}, [], 4
    path = []
    for k, (x, z, i, j) in enumerate(ring):
        nx, nz = ring[(k + 1) % len(ring)][:2]
        for s in range(steps):
            t = s / steps
            path.append((x + (nx - x) * t, z + (nz - z) * t, i, j, drop + 2.2 * math.sin(math.pi * t)))
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    for x, z, i, j, long in path:
        ox = (out if x >= x1 else -out if x <= x0 else 0)
        oz = (out if z >= z1 else -out if z <= z0 else 0)
        rows.append([
            bm.verts.new(at(x, y1, z)), bm.verts.new(at(x + ox, y1 - 0.6, z + oz)), bm.verts.new(at(x + ox * 1.5, y1 - 5, z + oz * 1.5)), bm.verts.new(at(x + ox * 1.9, y1 - long, z + oz * 1.9)),
            bm.verts.new(at(x + ox * 0.6, y1 - long + 0.3, z + oz * 0.6)), bm.verts.new(at(x - ox * 0.4 + (cx - x) * 0.004, y1 - 0.9, z - oz * 0.4 + (cz - z) * 0.004)),
        ])
    for k, row in enumerate(rows):
        after = rows[(k + 1) % len(rows)]
        i, j = path[k][2], path[k][3]
        for m in range(6):
            n = (m + 1) % 6
            new = bm.faces.new((row[m], after[m], after[n], row[n]))
            tone[new] = check(i, j) if m < 2 else check(i + 1, j + 1) if m == 2 else CLOTH_A
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    skirt = kit.Shape(bm).smooth(55)
    for item, color in tone.items():
        for loop in item.loops:
            loop[skirt.layer] = (*kit.rgb(color), 1)
    parts.append(skirt)
    return join(*parts)


def along(ramp):
    """Game coordinates of a point on a ramp: distance from the bottom, sideways, height above it."""
    a, b = Vector(ramp["From"]), Vector(ramp["To"])
    forward = (b - a).normalized()
    side = Vector((-forward.z, 0, forward.x)).normalized()
    up = side.cross(forward).normalized()
    if up.y < 0:
        up = -up
    return (b - a).length, lambda s, w, h: at(*(a + forward * s + side * w + up * h))


def ruler():
    ramp = RAMP["CounterRamp"]
    long, spot = along(ramp)
    half, thick = ramp["Width"] / 2, LAYOUT["RampThickness"]
    body = box(long + 3, half * 2, thick, 0.35).move(long / 2 - 1.2, 0, -thick / 2)
    parts = [body.paint(lambda p, n: mix("#ffd76b", "#ffc95a", 0.5 + 0.5 * math.sin(p.x / 9)))]
    marks = int(long // 2)
    for k in range(1, marks):
        tall = 6.4 if k % 5 == 0 else 3.2
        s = 2 * k
        if s > long - 1.5:
            break
        parts.append(box(0.42 if k % 5 else 0.7, tall, 0.5, 0).move(s, half - 0.4 - tall / 2, -0.2).paint(INK))
    for k in range(1, int(long // 10) + 1):
        parts.append(number(str(k), 5.2).move(10 * k, 0, 0).paint(CORAL_DARK))
    parts.append(box(long + 1, 1.0, 0.5, 0).move(long / 2, -half + 1.6, -0.2).paint(CORAL))
    whole = join(*parts)
    return _basis(whole, lambda p: spot(p.x, p.y, p.z))


def number(text, size):
    """Chunky digits lying flat, reading correctly for someone walking up the ruler."""
    curve = bpy.data.curves.new("Digits", "FONT")
    curve.body, curve.size, curve.align_x, curve.align_y = text, size, "CENTER", "CENTER"
    curve.extrude, curve.resolution_u = 0.15, 2
    obj = bpy.data.objects.new("Digits", curve)
    bpy.context.scene.collection.objects.link(obj)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    bm.from_mesh(evaluated.to_mesh())
    evaluated.to_mesh_clear()
    bpy.data.objects.remove(obj)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Up the page is up the ramp. The digits lie on the west half.
    shape = kit.Shape(bm).smooth(30)
    # The ruler is laid out on a mirrored page, so they are mirrored here to come out right.
    return shape.rotate(z=DIGIT_TURN).scale(1, -1, 1).move(0, DIGIT_SIDE, -0.05)


DIGIT_TURN, DIGIT_SIDE = -90, -3.2


def cutting_board():
    ramp = RAMP["TableBridge"]
    long, spot = along(ramp)
    half, thick = ramp["Width"] / 2, LAYOUT["RampThickness"]
    s0, s1, r = -0.8, long + 1.2, 1.8
    outline = []
    for cx, cy, start in ((s1 - r, half - r, 0), (s0 + r, half - r, 90), (s0 + r, -half + r, 180), (s1 - r, -half + r, 270)):
        outline += [(cx + r * math.cos(math.radians(start + d)), cy + r * math.sin(math.radians(start + d))) for d in (0, 30, 60, 90)]
    wood = prism(outline, thick - 0.4, 0.35, 1).move(0, 0, -thick + 0.4)
    parts = [wood.paint(MAPLE)]
    for k, w in enumerate((-half * 0.66, 0, half * 0.66)):
        parts.append(box(s1 - s0 - 2.4, half * 0.6, 0.5, 0.12).move((s0 + s1) / 2, w, -0.27 + 0.02 * k).paint(shade("#e3aa6a" if k == 1 else MAPLE, 0.06)))
    parts.append(kit.cylinder(1.5, 0.5, 16).move(long - 4, 0, -0.42).paint("#8a5a34"))
    whole = join(*parts)
    return _basis(whole, lambda p: spot(p.x, p.y, p.z))


def beams():
    parts = []
    z0, z1 = LAYOUT["House"]["Min"][2] - 1, LAYOUT["House"]["Max"][2] + 1
    for x in (-88, -15, 58):
        parts.append(slab((x - 5, 137, z0), (x + 5, 147, z1), 1.4, 2).paint(WOOD))
    return join(*parts)


def lamp():
    """Hangs over the table, high enough that the giant's arm never touches it."""
    x, z = -15, 5
    parts = [tube([at(x, 138, z), at(x, 131, z)], 0.6, 6).paint(INK)]
    shade_profile = [(2.5, 0), (3.2, -1.5), (9.5, -5), (15, -11), (16.4, -14), (15.4, -14), (14, -11.2), (8.6, -6), (0, -5)]
    parts.append(kit.lathe(shade_profile[::-1], 24, 45).move(*at(x, 132, z)).paint(lambda p, n: "#fff3c4" if n.z < -0.25 else CORAL))
    parts.append(kit.ball(4.4, 14, 9).move(*at(x, 121.5, z)).paint("#fff6c9"))
    return join(*parts)


# Budgets are triangles. Order is only for reading; the game loads the nearest piece first.
PIECES = {
    "Floor": (floor, 3600),
    "WallNorth": (wall_north, 1700),
    "WallWest": (wall_west, 1100),
    "WallEast": (wall_east, 1400),
    "WallSouth": (wall_south, 1500),
    "FrontDoor": (front_door, 3200),
    "Window": (window, 2600),
    "Hills": (hills, 500),
    "Counter": (counter, 2600),
    "Sink": (sink, 3400),
    "Stove": (stove, 2600),
    "Fridge": (fridge, 3200),
    "FridgeDoor": (fridge_door, 700),
    "Table": (table, 3000),
    "Tablecloth": (tablecloth, 2200),
    "Ruler": (ruler, 3200),
    "CuttingBoard": (cutting_board, 600),
    "Beams": (beams, 400),
    "Lamp": (lamp, 700),
}
SHADOW_REACH, SHADOW_DEPTH = 34, 0.45
SOFTER = {"Fridge": 0.28}  # it has its own light inside
LIT = {"Hills", "Lamp"}


def build():
    parts = {}
    for name, (make, budget) in PIECES.items():
        shape = make()
        low, high = shape.bounds
        middle = Vector(((low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]))
        shape.move(*(-middle))
        parts[name] = Part(name, shape, at=middle, budget=budget, ao=0 if name in LIT else SOFTER.get(name, SHADOW_DEPTH))
    # Soft shadows where pieces meet, painted once for the whole room.
    verts, faces = [], []
    for name, part in parts.items():
        if name in LIT:
            continue
        base = len(verts)
        verts += [v.co + part.at for v in part.mesh.vertices]
        faces += [tuple(base + i for i in p.vertices) for p in part.mesh.polygons]
    tree = BVHTree.FromPolygons(verts, faces)
    for part in parts.values():
        part.bake_ao(tree, part.at, None, reach=SHADOW_REACH, lift=0.12, mend=True)
        part.ao = 0
    return [Model(f"Kitchen_{name}", [part], grounded=False) for name, part in parts.items()]


def preview(models):
    kit.game_light()
    for model in models:
        for thing in model.place():
            walls = any(w in model.name for w in ("Wall", "Beams", "Hills", "Lamp", "FrontDoor"))
            thing.visible_shadow = thing.visible_diffuse = not walls
    shots = {
        "kitchen_all": (at(120, 230, 190), at(-10, 20, -10), 26),
        "kitchen_door": (at(4, 9, 96), at(-6, 26, 0), 22),
        "kitchen_counter": (at(-40, 70, -52), at(60, 60, -84), 24),
        "kitchen_ramp": (at(118, 12, 78), at(112, 40, -40), 22),
        "kitchen_fridge": (at(-30, 68, -66), at(-95, 62, -78), 24),
    }
    only = [a for a in sys.argv[1:] if a in shots]
    for name, (eye, target, lens) in shots.items():
        if not only or name in only:
            kit.shoot(name, eye, target, size=(1280, 760), lens=lens, samples=40)


def main():
    kit.reset()
    models = build()
    for model in models:
        print(f"  {model.name:24} {model.triangles:6}")
    kit.export("Kitchen", models)
    preview(models)


if __name__ == "__main__":
    main()
