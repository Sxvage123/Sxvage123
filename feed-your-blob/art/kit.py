"""Shared Blender toolkit. Every model in the game is built, checked, exported and previewed with this.

Conventions
- 1 Blender unit = 1 stud. Z is up. The front of every model faces -Y.
- A Model is a set of named Parts. Each Part becomes one MeshPart in Roblox.
- A Part's origin is its pivot: the point code rotates or scales it around.
- Color is painted on the mesh (no textures). Parts marked `tint` are painted in grays, because
  game code multiplies them by a color.
"""
import json
import math
import os
import random
import subprocess
import sys

import bpy  # must come first: it provides bmesh and mathutils
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
PREVIEWS = os.path.join(HERE, "previews")
TRIANGLE_LIMIT = 20000
QUICK = "--quick" in sys.argv  # small, fast renders while iterating


def config(name):
    """Reads a Luau config module by running it, so numbers live in one place."""
    root = os.path.dirname(HERE)
    env = dict(os.environ, PATH="/opt/tools/bin:" + os.environ["PATH"])
    result = subprocess.run(["lune", "run", "tools/dump-config", name], cwd=root, env=env, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return json.loads(result.stdout)


# Color ---------------------------------------------------------------------------------------
def rgb(value):
    """'#ff8800', (255, 136, 0) or (1, .53, 0) to floats in sRGB."""
    if isinstance(value, str):
        value = value.lstrip("#")
        return tuple(int(value[i : i + 2], 16) / 255 for i in (0, 2, 4))
    if max(value) > 1:
        return tuple(channel / 255 for channel in value)
    return tuple(value)


def mix(a, b, t):
    a, b = rgb(a), rgb(b)
    t = min(1.0, max(0.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def shade(color, amount):
    """Positive lightens, negative darkens."""
    return mix(color, (1, 1, 1), amount) if amount >= 0 else mix(color, (0, 0, 0), -amount)


def smoothstep(low, high, value):
    t = min(1.0, max(0.0, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)


# Shapes --------------------------------------------------------------------------------------
class Shape:
    """A closed mesh plus one color per face corner."""

    def __init__(self, bm):
        self.bm = bm
        self.layer = bm.loops.layers.float_color.get("Col") or bm.loops.layers.float_color.new("Col")
        self.crease = 40

    # Transforms return self so calls can be chained.
    def move(self, x=0, y=0, z=0):
        bmesh.ops.translate(self.bm, verts=self.bm.verts, vec=(x, y, z))
        return self

    def rotate(self, x=0, y=0, z=0, about=(0, 0, 0)):
        for axis, degrees in (("X", x), ("Y", y), ("Z", z)):
            if degrees:
                turn = Matrix.Rotation(math.radians(degrees), 3, axis)
                bmesh.ops.rotate(self.bm, verts=self.bm.verts, cent=about, matrix=turn)
        return self

    def scale(self, x=1, y=None, z=None):
        y, z = (x if y is None else y), (x if z is None else z)
        bmesh.ops.scale(self.bm, verts=self.bm.verts, vec=(x, y, z))
        if x * y * z < 0:
            bmesh.ops.reverse_faces(self.bm, faces=self.bm.faces)
        return self

    def warp(self, fn):
        """fn(Vector) -> (x, y, z) for every vertex."""
        for vert in self.bm.verts:
            vert.co = fn(vert.co.copy())
        return self

    def wobble(self, amount, frequency=1.0, seed=0):
        """Soft lumps, so nothing looks machine-made."""
        rng = random.Random(seed)
        waves = [
            (Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized() * frequency * rng.uniform(0.7, 1.5), rng.uniform(0, 6.28))
            for _ in range(5)
        ]
        self.bm.normal_update()
        moves = [(v, v.normal * amount * sum(math.sin(w.dot(v.co) + p) for w, p in waves) / 2.2) for v in self.bm.verts]
        for vert, offset in moves:
            vert.co += offset
        return self

    def paint(self, color):
        """A color, or fn(position, normal) -> color, evaluated per face corner."""
        fixed = None if callable(color) else rgb(color)
        self.bm.normal_update()
        for face in self.bm.faces:
            for loop in face.loops:
                value = fixed or rgb(color(loop.vert.co, face.normal))
                loop[self.layer] = (*value, 1)
        return self

    def paint_faces(self, color, where):
        """Repaint whole faces where where(center, normal) is true."""
        value = rgb(color)
        self.bm.normal_update()
        for face in self.bm.faces:
            if where(face.calc_center_median(), face.normal):
                for loop in face.loops:
                    loop[self.layer] = (*value, 1)
        return self

    def smooth(self, crease=40):
        """Edges sharper than this many degrees stay hard."""
        self.crease = crease
        return self

    def copy(self):
        other = Shape(self.bm.copy())
        other.crease = self.crease
        return other

    @property
    def bounds(self):
        points = np.array([v.co for v in self.bm.verts])
        return points.min(0), points.max(0)


def _modified(bm, *modifiers):
    """Runs Blender modifiers (bevel, subdivision, decimate) on a bmesh."""
    mesh = bpy.data.meshes.new("tmp")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("tmp", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for kind, settings in modifiers:
        mod = obj.modifiers.new(kind, kind)
        for key, value in settings.items():
            setattr(mod, key, value)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    result = bmesh.new()
    result.from_mesh(evaluated.to_mesh())
    evaluated.to_mesh_clear()
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(mesh)
    return result


def box(x, y, z, bevel=0.0, segments=2):
    """Rounded box, centered."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(x, y, z))
    if bevel > 0:
        bm = _modified(bm, ("BEVEL", dict(width=min(bevel, min(x, y, z) * 0.49), segments=segments, limit_method="NONE")))
    return Shape(bm)


def ball(radius=1.0, segments=20, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    return Shape(bm).smooth(180)


def lathe(profile, segments=24, smooth=40):
    """Spins (radius, height) points around Z. Radius 0 at either end closes to a point; otherwise it is capped."""
    bm = bmesh.new()
    rings = []
    for radius, height in profile:
        if radius <= 1e-6:
            rings.append([bm.verts.new((0, 0, height))])
        else:
            rings.append([bm.verts.new((radius * math.cos(2 * math.pi * i / segments), radius * math.sin(2 * math.pi * i / segments), height)) for i in range(segments)])
    for low, high in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(low) == 1 and len(high) == 1:
                continue
            if len(low) == 1:
                bm.faces.new((low[0], high[j], high[i]))
            elif len(high) == 1:
                bm.faces.new((low[i], low[j], high[0]))
            else:
                bm.faces.new((low[i], low[j], high[j], high[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return Shape(bm).smooth(smooth)


def cylinder(radius, height, segments=20, bevel=0.0, top=None):
    """Standing on z=0. `top` sets a different radius for the top edge."""
    top = radius if top is None else top
    if bevel <= 0:
        return lathe([(radius, 0), (top, height)], segments)
    b = bevel
    k = 0.3
    profile = [(radius - b, 0), (radius - b * k, b * k), (radius, b), (top, height - b), (top - b * k, height - b * k), (top - b, height)]
    return lathe(profile, segments, 50)


def tube(path, radii, segments=10, smooth=60):
    """A rounded rope through 3D points. `radii` is a number or one per point."""
    path = [Vector(p) for p in path]
    if not hasattr(radii, "__len__"):
        radii = [radii] * len(path)
    bm = bmesh.new()
    rings = []
    normal = None
    for index, point in enumerate(path):
        forward = (path[min(index + 1, len(path) - 1)] - path[max(index - 1, 0)]).normalized()
        if normal is None:
            normal = forward.orthogonal().normalized()
        else:
            normal = (normal - forward * normal.dot(forward)).normalized()
        side = forward.cross(normal)
        radius = max(radii[index], 1e-4)
        if radii[index] <= 1e-3:
            rings.append([bm.verts.new(point)])
        else:
            rings.append([bm.verts.new(point + (normal * math.cos(a) + side * math.sin(a)) * radius) for a in (2 * math.pi * i / segments for i in range(segments))])
    for low, high in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(low) == 1:
                bm.faces.new((low[0], high[j], high[i]))
            elif len(high) == 1:
                bm.faces.new((low[i], low[j], high[0]))
            else:
                bm.faces.new((low[i], low[j], high[j], high[i]))
    for ring in (rings[0], rings[-1]):
        if len(ring) > 1:
            bm.faces.new(ring)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return Shape(bm).smooth(smooth)


def prism(outline, height, bevel=0.0, segments=2):
    """Extrudes a 2D outline (list of (x, y), counterclockwise) from z=0 up."""
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new((x, y, 0)) for x, y in outline])
    extruded = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, verts=[v for v in extruded["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0, height))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0:
        bm = _modified(bm, ("BEVEL", dict(width=bevel, segments=segments, limit_method="ANGLE", angle_limit=math.radians(50))))
    return Shape(bm)


def torus(radius, thickness, segments=28, sides=12, squash=1.0):
    bm = bmesh.new()
    rings = []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        rings.append([])
        for j in range(sides):
            b = 2 * math.pi * j / sides
            r = radius + thickness * math.cos(b)
            rings[-1].append(bm.verts.new((r * math.cos(a), r * math.sin(a), thickness * squash * math.sin(b))))
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((a[j], b[j], b[k], a[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return Shape(bm).smooth(180)


def carve(shape, *cutters):
    """Cuts closed shapes out of a shape. Paint afterwards."""
    crease = shape.crease
    objects = []
    for source in (shape, *cutters):
        mesh = bpy.data.meshes.new("cut")
        source.bm.to_mesh(mesh)
        obj = bpy.data.objects.new("cut", mesh)
        bpy.context.scene.collection.objects.link(obj)
        objects.append(obj)
    for cutter in objects[1:]:
        mod = objects[0].modifiers.new("Cut", "BOOLEAN")
        mod.operation, mod.solver, mod.object = "DIFFERENCE", "EXACT", cutter
    evaluated = objects[0].evaluated_get(bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    bm.from_mesh(evaluated.to_mesh())
    evaluated.to_mesh_clear()
    for obj in objects:
        mesh = obj.data
        bpy.data.objects.remove(obj)
        bpy.data.meshes.remove(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    result = Shape(bm)
    result.crease = crease
    return result


def fit(shape, length):
    """Scales so the longest side is `length`, then centers it standing on z=0."""
    low, high = shape.bounds
    factor = length / max(high - low)
    shape.scale(float(factor))
    low, high = shape.bounds
    return shape.move(-(low[0] + high[0]) / 2, -(low[1] + high[1]) / 2, -low[2])


def scatter(shape, count, seed, where=lambda p, n: True, apart=0.5):
    """Random well-spaced points on a surface, as (position, normal), for seeds and sprinkles."""
    rng = random.Random(seed)
    bm = shape.bm
    bm.normal_update()
    faces = list(bm.faces)
    weights = [f.calc_area() for f in faces]
    found = []
    for _ in range(count * 60):
        face = rng.choices(faces, weights)[0]
        mixw = [rng.random() for _ in face.verts]
        point = sum((v.co * w for v, w in zip(face.verts, mixw)), Vector()) / sum(mixw)
        if where(point, face.normal) and all((point - q).length > apart for q, _ in found):
            found.append((point, face.normal.copy()))
            if len(found) == count:
                break
    return found


def stick(shape, point, normal, spin=0.0, sink=0.0):
    """Stands a shape (built along +Z at the origin) on a surface point."""
    turn = Vector((0, 0, 1)).rotation_difference(normal).to_matrix() @ Matrix.Rotation(spin, 3, "Z")
    return shape.warp(lambda p: turn @ p).move(*(point - normal * sink))


def subdivide(shape, levels=1):
    crease = shape.crease
    out = Shape(_modified(shape.bm, ("SUBSURF", dict(levels=levels, render_levels=levels))))
    out.crease = crease
    return out


def decimate(shape, triangles):
    current = sum(len(f.verts) - 2 for f in shape.bm.faces)
    if current <= triangles:
        return shape
    crease = shape.crease
    out = Shape(_modified(shape.bm, ("DECIMATE", dict(ratio=triangles / current))))
    out.crease = crease
    return out


def fuse(*shapes, voxel=0.5, soften=6, triangles=2000):
    """Melts overlapping shapes into one smooth skin, like pressing clay together. Paint afterwards."""
    melted = _modified(join(*shapes).bm, ("REMESH", dict(mode="VOXEL", voxel_size=voxel, use_smooth_shade=True)), ("SMOOTH", dict(factor=0.5, iterations=soften)))
    count = sum(len(f.verts) - 2 for f in melted.faces)
    if count > triangles:
        melted = _modified(melted, ("DECIMATE", dict(ratio=triangles / count)))
    bmesh.ops.triangulate(melted, faces=[f for f in melted.faces if len(f.verts) > 3])
    bmesh.ops.dissolve_degenerate(melted, edges=melted.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(melted, faces=melted.faces)
    return Shape(melted).smooth(180)


def join(*shapes):
    """Combines closed shapes into one. They may overlap; each stays closed."""
    target = bmesh.new()
    layer = target.loops.layers.float_color.new("Col")
    sharp = target.edges.layers.int.new("Sharp")
    for shape in shapes:
        shape.bm.normal_update()
        shape.bm.verts.index_update()
        own_sharp = shape.bm.edges.layers.int.get("Sharp")
        verts = [target.verts.new(v.co) for v in shape.bm.verts]
        for face in shape.bm.faces:
            new = target.faces.new([verts[v.index] for v in face.verts])
            for old_loop, new_loop in zip(face.loops, new.loops):
                new_loop[layer] = old_loop[shape.layer]
        target.edges.ensure_lookup_table()
        for edge in shape.bm.edges:
            new = target.edges.get((verts[edge.verts[0].index], verts[edge.verts[1].index]))
            hard = edge[own_sharp] if own_sharp else (len(edge.link_faces) == 2 and math.degrees(edge.calc_face_angle(0)) > shape.crease)
            new[sharp] = 1 if hard else 0
    result = Shape(target)
    result.joined = True
    return result


# Parts and models ----------------------------------------------------------------------------
class Part:
    def __init__(self, name, shape, at=(0, 0, 0), tint=False, budget=1000, ao=0.35, casts=True):
        # `casts` is off for moving pieces, whose baked shadow would stay behind when they move.
        self.casts = casts
        self.name, self.at, self.tint, self.budget, self.ao = name, Vector(at), tint, budget, ao
        shape = join(shape)
        bm = shape.bm
        sharp = bm.edges.layers.int.get("Sharp")
        for edge in bm.edges:
            edge.smooth = not edge[sharp]
        for face in bm.faces:
            face.smooth = True
        # Triangulation uses each face's normal, so stale normals split concave faces wrongly.
        bm.normal_update()
        flat = [f for f in bm.faces if len(f.verts) > 4]
        want = sum(f.calc_area() for f in flat)
        pieces = bmesh.ops.triangulate(bm, faces=flat, ngon_method="EAR_CLIP")["faces"] if flat else []
        got = sum(f.calc_area() for f in pieces)
        if flat and abs(got - want) > want * 0.02:
            raise ValueError(f"{name}: a concave face was split wrongly ({got:.2f} square studs from {want:.2f})")
        bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY")
        self.mesh = bpy.data.meshes.new(name)
        bm.to_mesh(self.mesh)
        self.triangles = len(bm.faces)
        self._check(bm)
        bm.free()

    def _check(self, bm):
        problems = []
        if self.triangles > min(self.budget, TRIANGLE_LIMIT):
            problems.append(f"{self.triangles} triangles, budget {self.budget}")
        open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
        if open_edges:
            problems.append(f"{open_edges} open edges (not watertight)")
        flat = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
        if flat:
            problems.append(f"{flat} zero-area triangles")
        loose = sum(1 for v in bm.verts if not v.link_faces)
        if loose:
            problems.append(f"{loose} loose vertices")
        # Each closed shell must point outward: its signed volume has to be positive.
        bm.faces.index_update()
        seen = set()
        for start in bm.faces:
            if start.index in seen:
                continue
            stack, volume = [start], 0.0
            seen.add(start.index)
            while stack:
                face = stack.pop()
                a, b, c = (v.co for v in face.verts)
                volume += a.dot(b.cross(c)) / 6
                for edge in face.edges:
                    for other in edge.link_faces:
                        if other.index not in seen:
                            seen.add(other.index)
                            stack.append(other)
            if volume <= 0:
                problems.append("a shell is inside out")
                break
        if problems:
            raise ValueError(f"{self.name}: " + "; ".join(problems))

    def bake_ao(self, tree, offset, ground, reach=None, lift=None, mend=False):
        """Darkens creases and undersides by casting rays, then multiplies that into the paint.

        `reach` is how far away something can be and still cast shade, `lift` how far rays start from
        the surface. By default both follow the size of the part.
        `mend` repairs corners that are buried in other pieces."""
        if self.ao <= 0:
            return
        coords = np.array([v.co for v in self.mesh.vertices])
        size = float(np.linalg.norm(coords.max(0) - coords.min(0)))
        reach = reach or size * 0.45
        lift = lift or size * 0.004
        rng = random.Random(7)
        directions = []
        while len(directions) < 40:
            d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
            if 0.05 < d.length <= 1:
                directions.append(d.normalized())
        light = []
        for vert in self.mesh.vertices:
            normal = vert.normal
            origin = vert.co + offset + normal * lift
            blocked = total = 0.0
            inside = 0
            for direction in directions:
                facing = direction.dot(normal)
                if facing <= 0.05:
                    continue
                total += facing
                hit = tree.ray_cast(origin, direction, reach)
                if mend and hit[0] is not None and direction.dot(hit[1]) > 0:
                    inside += 1
                if hit[0] is not None:
                    blocked += facing * (1 - hit[3] / reach)
                elif ground is not None and direction.z < 0 and (origin.z - ground) / -direction.z < reach:
                    blocked += facing * 0.6 * (1 - (origin.z - ground) / -direction.z / reach)
            light.append(None if inside > 6 else 1 - self.ao * (blocked / total if total else 0))
        # A corner stuck inside another piece is pitch dark, and would stain everything up to the next
        # corner. It takes the light of its neighbors instead.
        while None in light and any(l is not None for l in light):
            around = [[] for _ in light]
            for edge in self.mesh.edges:
                a, b = edge.vertices
                if light[b] is not None:
                    around[a].append(light[b])
                if light[a] is not None:
                    around[b].append(light[a])
            filled = [l if l is not None or not near else sum(near) / len(near) for l, near in zip(light, around)]
            if filled == light:
                break
            light = filled
        light = [1 - self.ao * 0.3 if l is None else l for l in light]
        colors = self.mesh.color_attributes["Col"].data
        for loop in self.mesh.loops:
            c = colors[loop.index].color
            k = light[loop.vertex_index]
            # Shadows lean slightly warm-purple instead of gray, which keeps colors lively.
            tone = (k, k, k) if self.tint else (k ** 0.95, k ** 1.12, k ** 0.98)
            colors[loop.index].color = (c[0] * tone[0], c[1] * tone[1], c[2] * tone[2], 1)


class Model:
    def __init__(self, name, parts, size=None, grounded=True):
        """`size` is the expected (x, y, z) in studs; None entries are not checked."""
        self.name, self.parts = name, parts
        tree_verts, tree_faces = [], []
        for part in parts:
            if not part.casts:
                continue
            base = len(tree_verts)
            tree_verts += [v.co + part.at for v in part.mesh.vertices]
            tree_faces += [tuple(base + i for i in p.vertices) for p in part.mesh.polygons]
        tree = BVHTree.FromPolygons(tree_verts, tree_faces)
        points = np.array([v.co + part.at for part in parts for v in part.mesh.vertices])
        self.low, self.high = points.min(0), points.max(0)
        for part in parts:
            part.bake_ao(tree, part.at, self.low[2] if grounded else None)
        actual = self.high - self.low
        for axis, want in enumerate(size or ()):
            if want is not None and abs(actual[axis] - want) > want * 0.08:
                raise ValueError(f"{name}: {'xyz'[axis]} is {actual[axis]:.2f} studs, expected {want}")
        if grounded and abs(self.low[2]) > max(0.02, actual[2] * 0.01):
            raise ValueError(f"{name}: bottom is at z={self.low[2]:.3f}, should be 0")

    @property
    def triangles(self):
        return sum(p.triangles for p in self.parts)

    def place(self, at=(0, 0, 0), turn=0, scale=1.0, tints=None, skip=(), collection=None, gloss=None):
        """Puts the model in the scene for a render."""
        root = Matrix.Translation(at) @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Scale(scale, 4)
        placed = []
        for part in self.parts:
            if part.name in skip:
                continue
            obj = bpy.data.objects.new(part.name, part.mesh)
            obj.matrix_world = root @ Matrix.Translation(part.at)
            tint = (tints or {}).get(part.name, (tints or {}).get("*", (1, 1, 1))) if part.tint else (1, 1, 1)
            obj.data = part.mesh.copy()
            obj.data.materials.clear()
            obj.data.materials.append(paint_material(rgb(tint), **(gloss or {})))
            bpy.context.scene.collection.objects.link(obj)
            placed.append(obj)
        return placed


# Export --------------------------------------------------------------------------------------
def to_roblox(v):
    """Blender (Z up, front -Y) to Roblox (Y up, front -Z). Matches the FBX axis settings below."""
    return (-v[0], v[2], v[1])


def export(batch, models):
    """Writes one FBX to import by hand, and the same meshes as JSON for the runtime loader."""
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    objects, record = [], {}
    for model in models:
        entry = {}
        for part in model.parts:
            obj = bpy.data.objects.new(f"{model.name}_{part.name}" if len(model.parts) > 1 else model.name, part.mesh)
            bpy.context.scene.collection.objects.link(obj)
            obj.location = part.at
            objects.append(obj)
            entry[part.name] = _record(part)
        record[model.name] = entry
    bpy.context.view_layer.update()
    for obj in objects:
        obj.select_set(True)
        if tuple(obj.scale) != (1, 1, 1) or any(abs(r) > 1e-9 for r in obj.rotation_euler):
            raise ValueError(f"{obj.name}: transforms are not applied")
    path = os.path.join(OUT, f"{batch}.fbx")
    bpy.ops.export_scene.fbx(
        filepath=path, use_selection=True, object_types={"MESH"}, apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="Z", axis_up="Y", add_leaf_bones=False, bake_anim=False, path_mode="COPY",
        embed_textures=True, colors_type="SRGB", mesh_smooth_type="OFF", use_mesh_modifiers=True,
    )
    with open(os.path.join(OUT, f"{batch}.json"), "w") as handle:
        json.dump(record, handle, separators=(",", ":"))
    for obj in objects:
        bpy.data.objects.remove(obj)
    print(f"[{batch}] {len(models)} models, {len(objects)} meshes, {sum(m.triangles for m in models)} triangles")


def _record(part):
    mesh = part.mesh
    points = np.array([to_roblox(v.co) for v in mesh.vertices])
    low, high = points.min(0), points.max(0)
    colors = mesh.color_attributes["Col"].data
    normals = mesh.corner_normals
    corners, palette, normal_list = [], {}, {}
    for polygon in mesh.polygons:
        for loop_index in polygon.loop_indices:
            color = tuple(int(round(min(1, max(0, c)) * 255)) for c in colors[loop_index].color[:3])
            normal = tuple(int(round(c * 100)) for c in to_roblox(normals[loop_index].vector))
            corners.append((mesh.loops[loop_index].vertex_index, normal_list.setdefault(normal, len(normal_list)), palette.setdefault(color, len(palette))))
    return {
        "tint": part.tint,
        "offset": [round(float(c), 4) for c in to_roblox(part.at)],
        "center": [round(float(c), 4) for c in (low + high) / 2],
        "size": [round(float(c), 4) for c in high - low],
        "vertices": [[round(float(c), 4) for c in p] for p in points],
        "normals": list(normal_list), "colors": list(palette),
        "corners": corners,
    }


# Preview rendering ---------------------------------------------------------------------------
_materials = {}


def paint_material(tint=(1, 1, 1), roughness=0.38, metallic=0.0, coat=0.25, glow=0.0, clear=0.0):
    key = (tuple(round(c, 3) for c in tint), roughness, metallic, coat, glow, clear)
    if key in _materials:
        return _materials[key]
    material = bpy.data.materials.new("Paint")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    attribute = nodes.new("ShaderNodeVertexColor")
    attribute.layer_name = "Col"
    # The attribute holds sRGB numbers, so convert to linear like Roblox does when it draws them.
    gamma = nodes.new("ShaderNodeGamma")
    gamma.inputs["Gamma"].default_value = 2.2
    multiply = nodes.new("ShaderNodeVectorMath")
    multiply.operation = "MULTIPLY"
    multiply.inputs[1].default_value = tuple(c ** 2.2 for c in tint)
    links.new(attribute.outputs["Color"], gamma.inputs["Color"])
    links.new(gamma.outputs["Color"], multiply.inputs[0])
    links.new(multiply.outputs["Vector"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Alpha"].default_value = 1 - clear
    if glow:
        links.new(multiply.outputs["Vector"], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = glow
    _materials[key] = material
    return material


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="cycles")
    bpy.ops.preferences.addon_enable(module="io_scene_fbx")
    _materials.clear()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("World")


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)


def studio(sky="#cfe9ff", floor="#f4ead9", sun=3.1, fill=0.82, ground=True, extent=400):
    """Bright, soft toy-photo lighting."""
    scene = bpy.context.scene
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (*(c ** 2.2 for c in rgb(sky)), 1)
    background.inputs["Strength"].default_value = fill
    light = bpy.data.lights.new("Sun", "SUN")
    light.energy, light.angle = sun, math.radians(12)
    light.color = (1.0, 0.95, 0.86)
    obj = bpy.data.objects.new("Sun", light)
    obj.rotation_euler = (math.radians(48), math.radians(-14), math.radians(-32))
    scene.collection.objects.link(obj)
    if ground:
        mesh = bpy.data.meshes.new("Ground")
        e = extent
        mesh.from_pydata([(-e, -e, 0), (e, -e, 0), (e, e, 0), (-e, e, 0)], [], [(0, 1, 2, 3)])
        material = bpy.data.materials.new("Ground")
        material.use_nodes = True
        material.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*(c ** 2.2 for c in rgb(floor)), 1)
        material.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
        mesh.materials.append(material)
        plane = bpy.data.objects.new("Ground", mesh)
        scene.collection.objects.link(plane)


def game_light():
    """The sun where the game puts it, and about as much light from the sky."""
    studio(sky="#dfeefb", ground=False, fill=0.95, sun=2.7)
    x, y, z = config("ClientConfig")["Light"]["SunFrom"]
    toward = Vector((-x, z, y))
    bpy.data.objects["Sun"].rotation_euler = toward.to_track_quat("Z", "Y").to_euler()


def label(text, at, size=1.0, color="#4a3b52"):
    curve = bpy.data.curves.new("Label", "FONT")
    curve.body, curve.size, curve.align_x = text, size, "CENTER"
    obj = bpy.data.objects.new("Label", curve)
    obj.location = at
    material = bpy.data.materials.new("Label")
    material.use_nodes = True
    material.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*(c ** 2.2 for c in rgb(color)), 1)
    curve.materials.append(material)
    bpy.context.scene.collection.objects.link(obj)


def person(at=(0, 0, 0)):
    """The gray 5-stud block that shows how big things are next to a player."""
    shape = join(box(2, 1, 3, 0.2).move(0, 0, 1.5).paint("#8d99a6"), box(1.2, 1.2, 1.3, 0.35).move(0, 0, 4.2).paint("#aab4bf"))
    Model("Person", [Part("Person", shape, ao=0)], grounded=False).place(at)


def shoot(name, look_from, look_at, size=(1000, 700), lens=50, samples=48, ortho=None):
    if "--no-render" in sys.argv:
        return None
    scene = bpy.context.scene
    camera = bpy.data.cameras.new("Camera")
    camera.lens, camera.clip_end = lens, 5000
    if ortho:
        camera.type, camera.ortho_scale = "ORTHO", ortho
    obj = bpy.data.objects.new("Camera", camera)
    obj.location = look_from
    obj.rotation_euler = (Vector(look_at) - Vector(look_from)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(obj)
    scene.camera = obj
    if QUICK:
        size, samples = (int(size[0] * 0.55), int(size[1] * 0.55)), 12
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    os.makedirs(PREVIEWS, exist_ok=True)
    scene.render.filepath = os.path.join(PREVIEWS, name + ".png")
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(obj)
    return scene.render.filepath


def sheet(name, source, widths):
    """Shrinks a render to small sizes side by side, to judge how it reads as an icon."""
    if "--no-render" in sys.argv:
        return
    from PIL import Image

    image = Image.open(os.path.join(PREVIEWS, source + ".png")).convert("RGB")
    copies = [image.resize((w, int(image.height * w / image.width)), Image.LANCZOS) for w in widths]
    canvas = Image.new("RGB", (sum(c.width for c in copies) + 20 * (len(copies) + 1), max(c.height for c in copies) + 40), "#ffffff")
    x = 20
    for copy in copies:
        canvas.paste(copy, (x, 20))
        x += copy.width + 20
    canvas.save(os.path.join(PREVIEWS, name + ".png"))
