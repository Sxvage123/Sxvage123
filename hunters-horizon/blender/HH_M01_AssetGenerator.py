# Hunter's Horizon - Milestone 1 asset generator
# Blender 4.5 LTS. No add-ons, downloads or textures are needed.
#
# Creates seven original low-poly models, saves an editable .blend file and
# exports every model as its own FBX file for the Roblox Studio 3D Importer.
#
# UNITS: 1 Blender unit is meant to be 1 Roblox stud. A stud is not a meter.
# AXES:  Blender X = Roblox X, Blender Z (up) = Roblox Y, Blender Y = Roblox -Z.
#
# Running the script again replaces only its own earlier models. Everything
# else in your Blender file stays untouched.

import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

# ---------------------------------------------------------------------------
# SETTINGS - the only lines you may want to change
# ---------------------------------------------------------------------------

# Folder for the results. Leave it empty to use a folder named
# "HuntersHorizon/M01_Assets" inside your personal user folder.
# Windows example: r"C:\Users\You\Desktop\HuntersHorizon"
OUTPUT_DIRECTORY = r""

# Open the results in your file manager when the script is done.
OPEN_FOLDER_WHEN_DONE = True

# ---------------------------------------------------------------------------
# Names, sizes (Blender X, Y, Z) and triangle budgets
# ---------------------------------------------------------------------------

SCENE_NAME = "HH_M01_Assets"
TAG = "hh_m01_generated"
BLEND_NAME = "HH_M01_Assets.blend"
REPORT_NAME = "HH_M01_Report.txt"

MODELS = {
    "HH_TestPlatform": {"size": (20, 20, 2), "budget": 500},
    "HH_TestWall": {"size": (2, 40, 20), "budget": 1000},
    "HH_TestTree": {"size": (22, 22, 35), "budget": 3500},
    "HH_TestBranch": {"size": (12, 5, 2), "budget": 500},
    "HH_TestTarget": {"size": (4, 3, 6), "budget": 1500},
    "HH_TestArch": {"size": (16, 3, 16), "budget": 1500},
    "HH_TestRock": {"size": (8, 8, 7), "budget": 500},
}

# Every mesh has exactly one simple material. The names are also used by the
# Roblox scripts to apply the same colors inside Studio.
COLORS = {
    "HH_TestPlatform_Stone": "6F7683",
    "HH_TestPlatform_Edge": "8D94A1",
    "HH_TestWall_Rock": "5E6675",
    "HH_TestWall_Trim": "C39A4C",
    "HH_TestTree_Trunk": "6B4A32",
    "HH_TestTree_Foliage": "3F7A4C",
    "HH_TestTree_FoliageLight": "5C9A57",
    "HH_TestBranch_Wood": "7A5639",
    "HH_TestBranch_Top": "94A05C",
    "HH_TestTarget_Wood": "8A6240",
    "HH_TestTarget_White": "E9E3D3",
    "HH_TestTarget_Red": "C2433F",
    "HH_TestTarget_Gold": "E5B85A",
    "HH_TestArch_Wood": "6E4B31",
    "HH_TestArch_Gold": "E5B85A",
    "HH_TestRock_Dark": "646A72",
    "HH_TestRock_Mid": "7A8088",
    "HH_TestRock_Light": "929890",
}
METALLIC = {"HH_TestWall_Trim", "HH_TestTarget_Gold", "HH_TestArch_Gold"}

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


# ---------------------------------------------------------------------------
# Mesh helpers
# ---------------------------------------------------------------------------

def add_face(bm, points, outward):
    """Adds one face whose front side looks toward `outward`."""
    points = [Vector(p) for p in points]
    normal = Vector((0, 0, 0))
    for index, point in enumerate(points):
        following = points[(index + 1) % len(points)]
        normal += point.cross(following)
    if normal.length < 1e-9:
        return None
    if normal.dot(outward) < 0:
        points.reverse()
    return bm.faces.new([bm.verts.new(p) for p in points])


def add_panels(bm, center, u, v, half_u, half_v, u_cuts, v_cuts, bevel, wanted=None):
    """A flat wall of stones or planks with V-shaped joints.

    The panels lie exactly in the plane through `center`. Only the joints and
    the outer border are lower by `bevel`. Two such walls that meet at a box
    edge therefore form a clean bevel without a gap. `u_cuts` may hold one
    list per row, which gives staggered stones.
    """
    normal = u.cross(v)
    vs = [-half_v + bevel] + list(v_cuts) + [half_v - bevel]
    rows = u_cuts if u_cuts and isinstance(u_cuts[0], tuple) else [u_cuts] * (len(vs) - 1)

    def point(a, b, depth):
        return center + u * a + v * b - normal * depth

    for j in range(len(vs) - 1):
        us = [-half_u + bevel] + list(rows[j]) + [half_u - bevel]
        for i in range(len(us) - 1):
            if wanted is not None and not wanted(i, j):
                continue
            a0, a1, b0, b1 = us[i], us[i + 1], vs[j], vs[j + 1]
            low = [point(a0, b0, bevel), point(a1, b0, bevel), point(a1, b1, bevel), point(a0, b1, bevel)]
            top = [
                point(a0 + bevel, b0 + bevel, 0), point(a1 - bevel, b0 + bevel, 0),
                point(a1 - bevel, b1 - bevel, 0), point(a0 + bevel, b1 - bevel, 0),
            ]
            add_face(bm, top, normal)
            for k in range(4):
                n = (k + 1) % 4
                add_face(bm, [low[k], low[n], top[n], top[k]], normal)


def add_box(bm, center, size, bevel, skip=(), cuts_x=(), cuts_y=(), cuts_z=()):
    """A beveled box. `skip` names hidden sides that are not created."""
    center = Vector(center)
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    sides = {
        "+X": (X * hx, Y, Z, hy, hz, cuts_y, cuts_z), "-X": (-X * hx, Z, Y, hz, hy, cuts_z, cuts_y),
        "+Y": (Y * hy, Z, X, hz, hx, cuts_z, cuts_x), "-Y": (-Y * hy, X, Z, hx, hz, cuts_x, cuts_z),
        "+Z": (Z * hz, X, Y, hx, hy, cuts_x, cuts_y), "-Z": (-Z * hz, Y, X, hy, hx, cuts_y, cuts_x),
    }
    for name, (offset, u, v, half_u, half_v, u_cuts, v_cuts) in sides.items():
        if name not in skip:
            add_panels(bm, center + offset, u, v, half_u, half_v, u_cuts, v_cuts, bevel)


def add_band(bm, center, inner, outer, height, axis):
    """A square ring around a post or beam, without hidden faces inside."""
    center = Vector(center)
    u, v = {"x": (Y, Z), "z": (X, Y)}[axis]
    along = u.cross(v)
    signs = ((1, 1), (-1, 1), (-1, -1), (1, -1))
    for k in range(4):
        n = (k + 1) % 4
        side = u * (signs[k][0] + signs[n][0]) + v * (signs[k][1] + signs[n][1])

        def corner(index, size, level):
            su, sv = signs[index]
            return center + u * (su * size[0] / 2) + v * (sv * size[1] / 2) + along * (level * height / 2)

        add_face(bm, [corner(k, outer, -1), corner(n, outer, -1), corner(n, outer, 1), corner(k, outer, 1)], side)
        for level in (-1, 1):
            add_face(bm, [corner(k, inner, level), corner(n, inner, level),
                          corner(n, outer, level), corner(k, outer, level)], along * level)


def add_tube(bm, rings, cap_start=False, cap_end=True):
    """Connects rings of points (all of the same length) to a tube."""
    centers = [sum(ring, Vector((0, 0, 0))) / len(ring) for ring in rings]
    count = len(rings[0])
    for a in range(len(rings) - 1):
        middle = (centers[a] + centers[a + 1]) / 2
        for k in range(count):
            n = (k + 1) % count
            quad = [rings[a][k], rings[a][n], rings[a + 1][n], rings[a + 1][k]]
            outward = sum(quad, Vector((0, 0, 0))) / 4 - middle
            # Two triangles, because the four points are rarely flat.
            add_face(bm, [quad[0], quad[1], quad[2]], outward)
            add_face(bm, [quad[0], quad[2], quad[3]], outward)
    if cap_start:
        add_face(bm, rings[0], centers[0] - centers[1])
    if cap_end:
        add_face(bm, rings[-1], centers[-1] - centers[-2])


def circle(center, radius, count, u, v, phase=0.0, wobble=None):
    points = []
    for k in range(count):
        angle = phase + 2 * math.pi * k / count
        r = radius * (wobble(angle, k) if wobble else 1)
        points.append(Vector(center) + u * (math.cos(angle) * r) + v * (math.sin(angle) * r))
    return points


def add_limb(bm, start, end, r0, r1, sides, cap_end=True):
    """A straight tapered cylinder between two points."""
    start, end = Vector(start), Vector(end)
    direction = (end - start).normalized()
    u = direction.cross(Z if abs(direction.z) < 0.9 else X).normalized()
    v = direction.cross(u)
    add_tube(bm, [circle(start, r0, sides, u, v), circle(end, r1, sides, u, v)], False, cap_end)


def bounds(meshes):
    points = [vert.co for bm in meshes for vert in bm.verts]
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return low, high


def fit_to(meshes, low, high):
    """Stretches the meshes slightly, so that they fill an exact box."""
    old_low, old_high = bounds(meshes)
    for bm in meshes:
        for vert in bm.verts:
            for axis in range(3):
                span = old_high[axis] - old_low[axis]
                share = (vert.co[axis] - old_low[axis]) / span
                vert.co[axis] = low[axis] + share * (high[axis] - low[axis])


# ---------------------------------------------------------------------------
# The seven models. Each returns {mesh name: bmesh}.
# The origin is the middle of the ground below the model.
# ---------------------------------------------------------------------------

def build_platform():
    stone, edge = bmesh.new(), bmesh.new()
    bevel = 0.14
    center = Vector((0, 0, 1))
    cuts = (-7.9, -2.4, 3.0, 7.9)

    def is_inner(i, j):
        return 1 <= i <= 3 and 1 <= j <= 3

    add_panels(stone, center + Z, X, Y, 10, 10, cuts, cuts, bevel, is_inner)
    add_panels(edge, center + Z, X, Y, 10, 10, cuts, cuts, bevel, lambda i, j: not is_inner(i, j))
    add_box(edge, center, (20, 20, 2), bevel, skip=("+Z", "-Z"), cuts_x=(-3.1, 3.8), cuts_y=(-3.6, 2.9))
    add_panels(stone, center - Z, Y, X, 10, 10, (), (), bevel)
    return {"HH_TestPlatform_Stone": stone, "HH_TestPlatform_Edge": edge}


def build_wall():
    rock, trim = bmesh.new(), bmesh.new()
    size, bevel, center = (2, 40, 20), 0.12, Vector((0, 0, 10))
    heights = (-5.2, 0.4, 5.3)
    stones = [(-12.4, -3.1, 5.8, 13.2), (-15.1, -8.2, 1.4, 9.7), (-11.0, -4.4, 3.6, 14.6), (-14.0, -5.9, 0.5, 8.1)]
    for direction in (1, -1):
        add_panels(rock, center + X * direction, Y * direction, Z, 20, 10, stones, heights, bevel)
    add_box(trim, center, size, bevel, skip=("+X", "-X"), cuts_y=(-13.6, -6.9, 0.8, 7.2, 13.9), cuts_z=heights)
    return {"HH_TestWall_Rock": rock, "HH_TestWall_Trim": trim}


def build_tree():
    rng = random.Random(3107)
    trunk, foliage, light = bmesh.new(), bmesh.new(), bmesh.new()

    # Trunk: roots at the ground, grooved bark, a slight organic bend. At a
    # height of 11 the trunk is straight and about 1.6 thick (radius), because
    # the separate branches are attached there.
    sides = 15
    profile = [
        (0.0, 2.55, 0.34, 0.0), (0.9, 2.15, 0.22, 0.0), (2.6, 1.85, 0.10, 0.0), (6.0, 1.7, 0.05, 0.0),
        (11.0, 1.62, 0.04, 0.0), (15.0, 1.42, 0.04, 0.35), (19.5, 1.12, 0.04, 0.55), (25.0, 0.7, 0.03, 0.3),
    ]
    rings = []
    for height, radius, lobes, bend in profile:
        twist = height * 0.035

        def wobble(angle, k, lobes=lobes):
            bark = 1.0 if k % 3 else 0.9
            return bark * (1 + lobes * math.cos(5 * angle))

        rings.append(circle((bend, bend * 0.6, height), radius, sides, X, Y, twist, wobble))
    add_tube(trunk, rings, cap_start=True, cap_end=True)

    # Leaf clusters: (x, y, z, radius, squash, is light)
    clusters = [
        (0.0, 0.0, 27.5, 6.6, 0.8, False),
        (6.4, 1.2, 23.4, 4.7, 0.76, False), (1.8, 6.6, 24.2, 4.6, 0.76, False),
        (-5.4, 4.4, 22.8, 4.6, 0.74, False), (-6.2, -3.2, 24.0, 4.8, 0.76, False),
        (-0.4, -6.8, 23.0, 4.5, 0.76, False), (5.4, -4.8, 24.6, 4.6, 0.76, False),
        (1.4, 0.8, 31.4, 4.3, 0.86, True), (4.6, 3.4, 28.4, 3.7, 0.8, True),
        (-3.8, 1.6, 29.0, 3.9, 0.8, True), (-0.8, -4.2, 28.6, 3.8, 0.8, True),
    ]
    for x, y, z, radius, squash, is_light in clusters:
        ball = bmesh.new()
        bmesh.ops.create_icosphere(ball, subdivisions=2, radius=1)
        target = light if is_light else foliage
        for face in ball.faces:
            points = []
            for vert in face.verts:
                # The same direction always gets the same bump, so there are
                # no holes between neighbouring faces.
                d = vert.co.normalized()
                bump = 1 + 0.11 * math.sin(d.x * 7 + x) * math.cos(d.y * 6 + y) + 0.07 * math.sin(d.z * 9 + z)
                points.append(Vector((x + d.x * radius * bump, y + d.y * radius * bump, z + d.z * radius * bump * squash)))
            # Faces deep inside another cluster can never be seen.
            hidden = any(
                other != (x, y, z, radius, squash, is_light) and all(
                    ((p.x - other[0]) / (other[3] * 0.84)) ** 2 + ((p.y - other[1]) / (other[3] * 0.84)) ** 2
                    + ((p.z - other[2]) / (other[3] * other[4] * 0.84)) ** 2 < 1 for p in points)
                for other in clusters)
            if not hidden:
                add_face(target, points, sum(points, Vector((0, 0, 0))) / 3 - Vector((x, y, z)))
        ball.free()
    fit_to([foliage, light], (-11, -11, 18.2), (11, 11, 35))

    # Limbs carry the outer clusters. Their ends are inside trunk and leaves.
    for x, y, z in ((5.2, 1.0, 22.6), (1.4, 5.6, 23.2), (-4.6, 3.4, 22.0), (-5.0, -2.6, 23.0), (0.0, -5.6, 22.0)):
        start = Vector((0.45, 0.3, 17.0 + rng.uniform(0, 1.6)))
        add_limb(trunk, start, (x, y, z), 0.62, 0.28, 6, cap_end=False)
    return {"HH_TestTree_Trunk": trunk, "HH_TestTree_Foliage": foliage, "HH_TestTree_FoliageLight": light}


def build_branch():
    rng = random.Random(512)
    wood, top = bmesh.new(), bmesh.new()
    # (x, half width, depth below the flat top, end lift)
    sections = [
        (-6.0, 1.75, 2.0), (-4.7, 1.55, 1.95), (-3.0, 2.05, 1.8), (-1.0, 2.5, 1.7),
        (1.4, 2.5, 1.5), (3.4, 2.1, 1.2), (5.0, 1.5, 0.85), (6.0, 0.8, 0.45),
    ]
    rim = 0.13  # height of the small bevel around the flat top
    lower_rings, inner_edges = [], []
    for index, (x, width, depth) in enumerate(sections):
        ring = []
        for k in range(8):
            angle = math.pi * k / 7
            bump = 1 if k in (0, 7) or index in (0, 3) else rng.uniform(0.93, 1.0)
            ring.append(Vector((x, math.cos(angle) * width, 2 - rim - math.sin(angle) ** 0.8 * (depth - rim) * bump)))
        lower_rings.append(ring)
        inset = min(0.2, width * 0.3)
        end = 0.12 if index == len(sections) - 1 else 0
        inner_edges.append((Vector((x - end, width - inset, 2)), Vector((x - end, -width + inset, 2))))

    for a in range(len(sections) - 1):
        depth = (sections[a][2] + sections[a + 1][2]) / 2
        middle = Vector(((sections[a][0] + sections[a + 1][0]) / 2, 0, 2 - depth * 0.3))
        for k in range(7):
            quad = [lower_rings[a][k], lower_rings[a][k + 1], lower_rings[a + 1][k + 1], lower_rings[a + 1][k]]
            outward = sum(quad, Vector((0, 0, 0))) / 4 - middle
            add_face(wood, [quad[0], quad[1], quad[2]], outward)
            add_face(wood, [quad[0], quad[2], quad[3]], outward)
        left0, right0 = inner_edges[a]
        left1, right1 = inner_edges[a + 1]
        add_face(top, [left0, left1, right1, right0], Z)
        add_face(top, [lower_rings[a][0], lower_rings[a + 1][0], left1, left0], Y + Z)
        add_face(top, [lower_rings[a][7], lower_rings[a + 1][7], right1, right0], Z - Y)
    # Closed ends.
    add_face(wood, lower_rings[0] + [inner_edges[0][1], inner_edges[0][0]], -X)
    add_face(wood, lower_rings[-1], X)
    add_face(top, [lower_rings[-1][0], lower_rings[-1][7], inner_edges[-1][1], inner_edges[-1][0]], X + Z)
    # Two broken twigs make the silhouette more natural.
    add_limb(wood, (0.6, 1.7, 1.2), (1.9, 2.45, 0.75), 0.3, 0.12, 5)
    add_limb(wood, (2.9, -1.4, 1.2), (4.0, -2.35, 0.95), 0.26, 0.1, 5)
    fit_to([wood, top], (-6, -2.5, 0), (6, 2.5, 2))
    return {"HH_TestBranch_Wood": wood, "HH_TestBranch_Top": top}


def build_target():
    wood, white, red, gold = bmesh.new(), bmesh.new(), bmesh.new(), bmesh.new()
    count, center = 24, Vector((0, 0, 4))
    front, back = 0.45, -0.05

    def ring(radius, y):
        return circle(center + Y * y, radius, count, X, Z)

    # The painted face looks along +Y, which is -Z (forward) in Roblox.
    radii = [2.0, 1.82, 1.4, 0.97, 0.52]
    owners = [wood, white, red, white]
    for index, owner in enumerate(owners):
        outer, inner = ring(radii[index], front), ring(radii[index + 1], front)
        for k in range(count):
            n = (k + 1) % count
            add_face(owner, [outer[k], outer[n], inner[n], inner[k]], Y)
    add_face(gold, ring(radii[-1], front), Y)
    outer, behind = ring(2.0, front), ring(2.0, back)
    for k in range(count):
        n = (k + 1) % count
        middle = (outer[k] + outer[n]) / 2 - center
        add_face(wood, [outer[k], outer[n], behind[n], behind[k]], Vector((middle.x, 0, middle.z)))
    add_face(wood, behind, -Y)

    # Post, foot cross and a rear brace.
    add_box(wood, (0, -0.25, 2.65), (0.5, 0.4, 4.7), 0.06, skip=("-Z",))
    add_box(wood, (0, -0.2, 0.17), (3.2, 0.5, 0.34), 0.06)
    add_box(wood, (0, 0.0, 0.2), (0.5, 3.0, 0.4), 0.06)
    add_limb(wood, (0, -1.25, 0.36), (0, -0.42, 3.0), 0.15, 0.15, 6)
    return {"HH_TestTarget_Wood": wood, "HH_TestTarget_White": white,
            "HH_TestTarget_Red": red, "HH_TestTarget_Gold": gold}


def build_arch():
    wood, gold = bmesh.new(), bmesh.new()
    for side in (-1, 1):
        x = side * 6.4
        add_box(wood, (x, 0, 0.6), (2.6, 3.0, 1.2), 0.12)
        add_box(wood, (x, 0, 7.15), (1.7, 1.7, 12.3), 0.1, skip=("+Z", "-Z"), cuts_z=(-2.0, 2.1))
        # Small support between post and crossbeam, above the free opening.
        add_box(wood, (side * 5.15, 0, 12.8), (1.0, 1.1, 0.8), 0.08, skip=("+Z",))
        add_band(gold, (x, 0, 1.75), (1.45, 1.45), (2.0, 2.0), 0.4, "z")
        add_band(gold, (x, 0, 11.6), (1.45, 1.45), (2.0, 2.0), 0.4, "z")
        add_band(gold, (side * 7.55, 0, 13.95), (1.6, 1.4), (2.2, 2.0), 0.4, "x")
        add_band(gold, (side * 2.4, 0, 13.95), (1.6, 1.4), (2.2, 2.0), 0.4, "x")
        # Short posts between the two beams.
        add_box(wood, (side * 4.2, 0, 15.0), (0.8, 1.0, 0.6), 0.05, skip=("+Z", "-Z"))
    add_box(wood, (0, 0, 13.95), (16.0, 1.9, 1.7), 0.12, cuts_x=(-3.0, 3.0))
    add_box(wood, (0, 0, 15.6), (13.4, 1.5, 0.8), 0.1, cuts_x=(-2.2, 2.2))
    # Gold diamond in the middle of the crossbeam, on both sides.
    for direction in (-1, 1):
        base, tip = direction * 0.95, direction * 1.3
        corners = [Vector((0.75, base, 13.95)), Vector((0, base, 14.7)), Vector((-0.75, base, 13.95)), Vector((0, base, 13.2))]
        for k in range(4):
            a, b = corners[k], corners[(k + 1) % 4]
            add_face(gold, [a, b, Vector((0, tip, 13.95))], Y * direction)
    return {"HH_TestArch_Wood": wood, "HH_TestArch_Gold": gold}


def build_rock():
    rng = random.Random(77)
    dark, mid, light = bmesh.new(), bmesh.new(), bmesh.new()

    def add_chunk(center, radii, count):
        center = Vector(center)
        hull = bmesh.new()
        golden = math.pi * (3 - math.sqrt(5))
        for index in range(count):
            height = 1 - 2 * (index + 0.5) / count
            flat = math.sqrt(1 - height * height)
            angle = golden * index + rng.uniform(-0.25, 0.25)
            r = rng.uniform(0.78, 1.1)
            point = Vector((math.cos(angle) * flat * radii[0], math.sin(angle) * flat * radii[1], height * radii[2])) * r
            point += center
            point.z = max(point.z, 0)  # flat underside
            hull.verts.new(point)
        bmesh.ops.convex_hull(hull, input=hull.verts)
        middle = sum((v.co for v in hull.verts), Vector((0, 0, 0))) / len(hull.verts)
        for face in hull.faces:
            points = [v.co.copy() for v in face.verts]
            outward = sum(points, Vector((0, 0, 0))) / len(points) - middle
            face.normal_update()
            up = face.normal.z if face.normal.dot(outward) > 0 else -face.normal.z
            tone = up + rng.uniform(-0.22, 0.22)
            add_face(light if tone > 0.45 else mid if tone > -0.1 else dark, points, outward)
        hull.free()

    add_chunk((0.3, 0.2, 1.7), (3.8, 3.7, 5.2), 54)
    add_chunk((-2.4, -1.8, 0.9), (2.2, 2.1, 2.3), 26)
    add_chunk((2.5, -1.9, 0.6), (1.7, 1.7, 1.6), 22)
    fit_to([dark, mid, light], (-4, -4, 0), (4, 4, 7))
    return {"HH_TestRock_Dark": dark, "HH_TestRock_Mid": mid, "HH_TestRock_Light": light}


BUILDERS = {
    "HH_TestPlatform": build_platform,
    "HH_TestWall": build_wall,
    "HH_TestTree": build_tree,
    "HH_TestBranch": build_branch,
    "HH_TestTarget": build_target,
    "HH_TestArch": build_arch,
    "HH_TestRock": build_rock,
}


# ---------------------------------------------------------------------------
# Blender objects
# ---------------------------------------------------------------------------

def remove_previous_run():
    """Deletes only things that this script has created earlier."""
    for collection in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.collections, bpy.data.scenes):
        for item in list(collection):
            if item.get(TAG) and not (collection is bpy.data.scenes and len(bpy.data.scenes) == 1):
                collection.remove(item)


def create_material(name):
    def to_linear(channel):
        return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4

    code = COLORS[name]
    color = [to_linear(int(code[i:i + 2], 16) / 255) for i in (0, 2, 4)] + [1.0]
    material = bpy.data.materials.new(name)
    material[TAG] = True
    material.diffuse_color = color
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    if shader is not None:
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = 0.45 if name in METALLIC else 0.85
        shader.inputs["Metallic"].default_value = 0.6 if name in METALLIC else 0.0
    return material


def add_uv_map(bm):
    """Box projection: 8 units of surface use the full width of a texture."""
    layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        n = face.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        u_axis, v_axis = ((1, 2), (0, 2), (0, 1))[axis]
        for loop in face.loops:
            loop[layer].uv = (loop.vert.co[u_axis] / 8, loop.vert.co[v_axis] / 8)


def create_object(name, bm, collection):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.dissolve_degenerate(bm, dist=0.0001, edges=bm.edges)
    bm.normal_update()
    add_uv_map(bm)
    mesh = bpy.data.meshes.new(name)
    mesh[TAG] = True
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(create_material(name))
    mesh.update()
    if mesh.validate():
        raise RuntimeError(name + " contained invalid geometry.")
    obj = bpy.data.objects.new(name, mesh)
    obj[TAG] = True
    collection.objects.link(obj)
    return obj


def count_triangles(objects):
    return sum(len(polygon.vertices) - 2 for obj in objects for polygon in obj.data.polygons)


def measure(objects):
    points = [vert.co for obj in objects for vert in obj.data.vertices]
    return tuple(max(p[i] for p in points) - min(p[i] for p in points) for i in range(3))


def export_fbx(scene, objects, path):
    view_layer = scene.view_layers[0]
    for obj in scene.objects:
        obj.select_set(obj in objects, view_layer=view_layer)
    view_layer.objects.active = objects[0]
    view_layer.update()
    with bpy.context.temp_override(
        scene=scene, view_layer=view_layer, selected_objects=objects, active_object=objects[0], object=objects[0],
    ):
        bpy.ops.export_scene.fbx(
            filepath=path,
            use_selection=True,
            object_types={"MESH"},
            global_scale=1.0,
            apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_UNITS",
            axis_forward="-Z",
            axis_up="Y",
            bake_space_transform=True,
            mesh_smooth_type="FACE",
            use_mesh_modifiers=True,
            add_leaf_bones=False,
            bake_anim=False,
            path_mode="STRIP",
        )


def show_report(lines, folder):
    text = bpy.data.texts.get(REPORT_NAME) or bpy.data.texts.new(REPORT_NAME)
    text.clear()
    text.write("\n".join(lines))
    with open(os.path.join(folder, REPORT_NAME), "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    if bpy.app.background or bpy.context.window is None:
        return

    def draw(menu, _context):
        for line in lines:
            menu.layout.label(text=line)

    bpy.context.window_manager.popup_menu(draw, title="Hunter's Horizon assets", icon="CHECKMARK")
    if OPEN_FOLDER_WHEN_DONE:
        bpy.ops.wm.path_open(filepath=folder)


def main():
    if bpy.app.version < (4, 2, 0):
        raise RuntimeError("Please use Blender 4.5 LTS. This is Blender " + bpy.app.version_string)
    if bpy.context.mode != "OBJECT" and bpy.ops.object.mode_set.poll():
        bpy.ops.object.mode_set(mode="OBJECT")

    folder = OUTPUT_DIRECTORY.strip() or os.path.join(os.path.expanduser("~"), "HuntersHorizon", "M01_Assets")
    folder = os.path.abspath(os.path.expanduser(folder))
    os.makedirs(folder, exist_ok=True)

    # The models live in their own scene, so nothing of yours is mixed in.
    window = bpy.context.window
    if window is not None and window.scene.get(TAG) and len(bpy.data.scenes) > 1:
        window.scene = next(s for s in bpy.data.scenes if not s.get(TAG))
    remove_previous_run()
    taken = [name for name in COLORS if name in bpy.data.objects or name in bpy.data.meshes or name in bpy.data.materials]
    if taken:
        raise RuntimeError("Your Blender file already uses these names. Please rename them first: " + ", ".join(taken))
    scene = bpy.data.scenes.get(SCENE_NAME) or bpy.data.scenes.new(SCENE_NAME)
    scene[TAG] = True
    scene.unit_settings.system = "NONE"
    root = bpy.data.collections.new("HH_M01")
    root[TAG] = True
    scene.collection.children.link(root)

    lines, models, problems = [], {}, []
    for name, info in MODELS.items():
        collection = bpy.data.collections.new(name)
        collection[TAG] = True
        root.children.link(collection)
        objects = [create_object(part, bm, collection) for part, bm in BUILDERS[name]().items()]
        models[name] = objects

        size, triangles = measure(objects), count_triangles(objects)
        if any(abs(size[i] - info["size"][i]) > 0.01 for i in range(3)):
            problems.append("%s has the wrong size: %.2f x %.2f x %.2f" % ((name,) + size))
        if triangles > info["budget"]:
            problems.append("%s has too many triangles: %d" % (name, triangles))
        path = os.path.join(folder, name + ".fbx")
        export_fbx(scene, objects, path)
        # Roblox order: width, height, depth
        lines.append("%s: %d triangles, %g x %g x %g studs -> %s" % (
            name, triangles, round(size[0], 2), round(size[2], 2), round(size[1], 2), path))
    if problems:
        raise RuntimeError("Asset check failed: " + "; ".join(problems))

    # Stand the models next to each other. The FBX files are already written
    # with every model at the center of the world.
    offset = 0.0
    for name, objects in models.items():
        width = MODELS[name]["size"][0]
        for obj in objects:
            obj.location.x = offset + width / 2
        offset += width + 4

    blend_path = os.path.join(folder, BLEND_NAME)
    bpy.data.libraries.write(blend_path, {scene}, fake_user=False, compress=True)
    lines.append("Editable Blender file -> " + blend_path)
    if window is not None:
        window.scene = scene
    show_report(["7 models exported successfully."] + lines, folder)


main()
