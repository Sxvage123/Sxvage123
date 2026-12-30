"""Prompt 03: the blob. Body, eyes, eyelids, cheeks, mouth, and one add-on for each special form.

Built at 10 studs tall. The game scales it from 3 to 30.
"""
import math

import kit  # imports bpy first, which mathutils needs
from kit import Model, Part, ball, box, join, lathe, mix, smoothstep, tube
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HEIGHT = 10.0
FINISH = {"Gold": {"metallic": 0.55, "roughness": 0.24}}
# Colors and add-ons come from the game's own config, so the art and the game cannot disagree.
FORMS = {form["Id"]: (tuple(form["Color"]), form.get("AddOn"), FINISH.get(form["Id"], {})) for form in kit.config("BlobConfig")["Forms"]}

# (radius, height) down the side of a gumdrop, ending in a soft-serve tip.
PROFILE = [
    (4.7, 0.0), (5.5, 0.14), (5.95, 0.55), (6.02, 1.05), (5.82, 1.6), (5.52, 2.25), (5.28, 3.0), (5.08, 3.8),
    (4.84, 4.6), (4.62, 5.4), (4.28, 6.2), (3.8, 6.95), (3.15, 7.6), (2.4, 8.12), (1.7, 8.5), (1.15, 8.85),
    (0.8, 9.2), (0.55, 9.55), (0.33, 9.85), (0.0, 10.05),
]


def body_warp(p):
    angle = math.atan2(p.y, p.x)
    low = 1 - smoothstep(0.2, 3.2, p.z)
    # Puddle lobes around the foot, and a slightly squashed front-to-back shape.
    lobes = 1 + low * (0.03 * math.sin(7 * angle + 0.6) + 0.022 * math.sin(4 * angle + 2.0))
    tip = max(0.0, p.z - 8.3)
    return (p.x * lobes * 1.03 + tip * tip * 0.34, p.y * lobes * 0.96 + tip * 0.1, p.z)


def make_body():
    body = lathe(PROFILE, 48, smooth=180).warp(body_warp)
    return body.paint(lambda p, n: mix("#d3d3da", "#ffffff", smoothstep(-0.5, 4.5, p.z)))


BODY = make_body()
TREE = BVHTree.FromBMesh(BODY.bm)


def surface(x, z, lift=0.0):
    """The point on the blob's front at (x, z), pushed `lift` studs out."""
    hit, normal, _, _ = TREE.ray_cast(Vector((x, -20, z)), Vector((0, 1, 0)))
    if hit is None:
        raise ValueError(f"the blob has no surface at x={x}, z={z}")
    return hit + normal * lift


def sticker(outline, center, lift, depth=0.5, dome=0.0, rings=4):
    """A closed shape that hugs the blob's front. `outline` is (x, z) around `center`."""
    import bmesh

    bm = bmesh.new()
    cx, cz = center
    front = [bm.verts.new(surface(cx, cz, lift + dome))]
    loops = []
    for ring in range(1, rings + 1):
        t = ring / rings
        puff = lift + dome * math.sqrt(max(0.0, 1 - t * t))
        loops.append([bm.verts.new(surface(cx + x * t, cz + z * t, puff)) for x, z in outline])
    count = len(outline)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((front[0], loops[0][i], loops[0][j]))
        for a, b in zip(loops, loops[1:]):
            bm.faces.new((a[i], b[i], b[j], a[j]))
    back = [bm.verts.new(surface(cx + x * 0.94, cz + z * 0.94, -depth)) for x, z in outline]
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((loops[-1][i], back[i], back[j], loops[-1][j]))
    hub = bm.verts.new(surface(cx, cz, -depth))
    for i in range(count):
        bm.faces.new((hub, back[(i + 1) % count], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit.Shape(bm).smooth(55)


# Face ----------------------------------------------------------------------------------------
EYE_RADIUS = 1.72
EYE_X, EYE_Z = 1.82, 6.1
LID_REST = -58


def eye_center(side):
    return surface(side * EYE_X, EYE_Z, -0.62)


def eye_cap(look, x, z, wide, tall, lift, color, points=22, rings=4):
    """A spot painted on the eyeball as real geometry. It follows the ball exactly, so eyelids can slide over it.

    `x`, `z` move it from where the eye is looking, and `wide`, `tall` are its half-sizes, all in studs.
    """
    import bmesh

    turn = Vector((0, -1, 0)).rotation_difference(look)

    def on_ball(dx, dz, radius):
        flat = Vector(((x + dx) / EYE_RADIUS, 0, (z + dz) / EYE_RADIUS))
        flat.y = -math.sqrt(max(0.0, 1 - flat.x ** 2 - flat.z ** 2))
        return turn @ (flat * radius)

    bm = bmesh.new()
    middle = bm.verts.new(on_ball(0, 0, EYE_RADIUS + lift))
    grid = []
    for ring in range(1, rings + 1):
        t = ring / rings
        drop = lift if ring < rings else lift * 0.35
        grid.append([bm.verts.new(on_ball(wide * t * math.cos(a), tall * t * math.sin(a), EYE_RADIUS + drop)) for a in (2 * math.pi * i / points for i in range(points))])
    back = [bm.verts.new(on_ball(wide * math.cos(a), tall * math.sin(a), EYE_RADIUS - 0.2)) for a in (2 * math.pi * i / points for i in range(points))]
    for i in range(points):
        j = (i + 1) % points
        bm.faces.new((middle, grid[0][i], grid[0][j]))
        for near, far in zip(grid, grid[1:]):
            bm.faces.new((near[i], far[i], far[j], near[j]))
        bm.faces.new((grid[-1][i], back[i], back[j], grid[-1][j]))
    hub = bm.verts.new(on_ball(0, 0, EYE_RADIUS - 0.2))
    for i in range(points):
        bm.faces.new((hub, back[(i + 1) % points], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit.Shape(bm).smooth(60).paint(color)


def make_eye(side):
    white = ball(EYE_RADIUS, 24, 16).paint(lambda p, n: mix("#dfe6f5", "#ffffff", smoothstep(-1.5, 0.6, p.z)))
    # Slightly cross-eyed on purpose: the blob is staring at the food in front of it.
    look = Vector((-side * 0.2, -1, -0.02)).normalized()
    return join(
        white,
        eye_cap(look, 0, 0, 1.08, 1.2, 0.05, "#2a1b3d", 26, 4),
        eye_cap(look, -0.36, 0.5, 0.36, 0.38, 0.11, "#ffffff", 16, 3),
        eye_cap(look, 0.36, -0.5, 0.18, 0.18, 0.1, "#ffffff", 12, 2),
    )


def make_lid():
    """The top half of a shell around the eye. Rotate it forward (around X) to blink."""
    outer, inner = EYE_RADIUS + 0.26, EYE_RADIUS + 0.12
    steps = 7
    arc = [math.pi / 2 * i / steps for i in range(steps + 1)]
    profile = [(inner * math.cos(a), inner * math.sin(a)) for a in reversed(arc)] + [(outer * math.cos(a), outer * math.sin(a)) for a in arc]
    import bmesh

    bm = bmesh.new()
    segments, rings = 22, []
    for r, z in profile:
        if r < 1e-5:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / segments), r * math.sin(2 * math.pi * i / segments), z)) for i in range(segments)])
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                bm.faces.new((a[i], b[0], a[j]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Rest pose: tipped back so it reads as a brow, not a sleepy lid.
    return kit.Shape(bm).smooth(60).paint("#ececf0").rotate(x=LID_REST)


def smile(width, top, bottom, count=26):
    """A big open D-shaped grin as (x, z) offsets, counterclockwise seen from the front."""
    points = []
    for i in range(count):
        a = 2 * math.pi * i / count
        x, z = math.cos(a), math.sin(a)
        points.append((width * math.copysign(abs(x) ** 0.8, x), (top * math.copysign(abs(z) ** 0.6, z) + 0.16 * x * x) if z > 0 else bottom * z))
    return points


MOUTH = (0, 3.35)


def make_mouth():
    lips = sticker(smile(2.42, 0.62, 1.86), MOUTH, 0.1, dome=0.0).paint("#3d0f2b")
    inside = sticker(smile(2.2, 0.46, 1.66), MOUTH, 0.15).paint(lambda p, n: mix("#8c1c44", "#4d0f31", smoothstep(1.8, 3.9, p.z)))
    tongue = sticker([(1.35 * math.cos(a), 0.62 * math.sin(a)) for a in (2 * math.pi * i / 18 for i in range(18))], (0.1, 2.42), 0.17, dome=0.3).paint(
        lambda p, n: mix("#ff5d8f", "#ff9dbb", smoothstep(2.0, 2.9, p.z))
    )
    teeth = []
    for x, wide in ((-0.95, 0.4), (0.95, 0.4)):
        spot = surface(x, 3.52, 0.2)
        teeth.append(box(wide * 2, 0.36, 0.72, 0.17, 2).move(*spot).paint("#fffdf4").smooth(60))
    return join(lips, inside, tongue, *teeth)


def make_drool():
    start = surface(1.5, 2.55, 0.26)
    path = [start + Vector(d) for d in ((0, 0.25, 0.3), (0.02, 0.05, 0.12), (0.05, -0.06, -0.3), (0.07, -0.16, -0.85), (0.08, -0.24, -1.35), (0.08, -0.27, -1.72), (0.08, -0.27, -1.95))]
    return tube(path, [0.16, 0.24, 0.2, 0.25, 0.4, 0.33, 0.0], 10, smooth=180).paint(lambda p, n: mix("#7fd0ff", "#dff6ff", smoothstep(0.7, 2.7, p.z)))


def make_cheeks():
    spots = [sticker([(0.72 * math.cos(a), 0.46 * math.sin(a)) for a in (2 * math.pi * i / 14 for i in range(14))], (side * 3.25, 4.22), 0.03, dome=0.1, rings=2) for side in (-1, 1)]
    return join(*spots).paint("#ff8fab")


# Form add-ons --------------------------------------------------------------------------------
def flame(height, width, sway, twist=0.0):
    """One cartoon flame tongue: fat at the bottom, whipping to a point."""
    steps = 9
    path, radii = [], []
    for i in range(steps + 1):
        t = i / steps
        path.append((sway * math.sin(t * 3.4) * t * 0.9, 0, height * t))
        radii.append(width * (math.sin(math.pi * min(1, 0.22 + t * 0.78)) ** 0.8) * (1 - t * 0.25) if i < steps else 0.0)
    return tube(path, radii, 9, smooth=180).scale(1, 0.62, 1).rotate(z=twist)


def make_fire():
    flames = []
    # (x, y, z base, height, width, sway, lean sideways, lean back)
    plan = [
        (0.0, 0.5, 7.3, 6.6, 1.55, 1.0, 0, 6),
        (-1.35, 0.35, 7.0, 4.9, 1.2, -0.85, -20, 4),
        (1.45, 0.35, 7.0, 5.2, 1.2, 0.9, 20, 4),
        (-2.5, 0.7, 6.2, 3.4, 0.95, -0.7, -40, 4),
        (2.55, 0.7, 6.2, 3.5, 0.95, 0.7, 40, 4),
        (0.1, 2.0, 6.9, 5.2, 1.3, -0.9, 0, -26),
        (-0.75, -0.35, 7.6, 3.6, 0.95, 0.6, -10, 10),
        (0.8, -0.35, 7.6, 3.2, 0.9, -0.5, 11, 10),
    ]
    for x, y, z, height, width, sway, side, back in plan:
        flames.append(
            flame(height, width, sway)
            .paint(lambda p, n, h=height: mix(mix("#fff27a", "#ffb01f", smoothstep(0.05 * h, 0.42 * h, p.z)), "#f5331d", smoothstep(0.42 * h, 0.95 * h, p.z)))
            .rotate(x=-back, y=side)
            .move(x, y, z)
        )
    return join(*flames)


def make_toxic():
    """Slime poured over the head, running down in drips, with bubbles."""
    import bmesh

    segments, rows = 72, 7

    def edge(angle):
        # Height where the slime stops. Kept above the eyes at the front, long at the sides and back.
        front = max(0.0, math.cos(angle + math.pi / 2)) ** 1.5
        wave = (0.5 + 0.5 * math.sin(angle * 9 + 0.4)) ** 1.6
        varied = 0.62 + 0.38 * math.sin(angle * 2 + 2.2)
        drip = 0.35 + 3.9 * wave * varied
        # Short dribbles over the brow so the eyes stay clear.
        return 7.75 - drip * (1 - front) - 0.75 * front * wave

    def outward(angle, z):
        origin = Vector((math.cos(angle) * 20, math.sin(angle) * 20, z))
        hit, normal, _, _ = TREE.ray_cast(origin, Vector((-math.cos(angle), -math.sin(angle), 0)))
        return hit, normal

    bm = bmesh.new()
    outer, inner = [], []
    for row in range(rows + 1):
        t = row / rows
        ring_out, ring_in = [], []
        for i in range(segments):
            angle = 2 * math.pi * i / segments
            z = 8.55 + (edge(angle) - 8.55) * t
            hit, normal = outward(angle, z)
            # Thick at the rounded bottom lip, like real goo.
            thick = 0.2 + 0.26 * math.sin(math.pi * min(1, t * 0.95 + 0.02)) + 0.2 * smoothstep(0.55, 0.88, t)
            if row == rows:
                thick = 0.12
            ring_out.append(bm.verts.new(hit + normal * thick))
            ring_in.append(bm.verts.new(hit - normal * 0.25))
        outer.append(ring_out)
        inner.append(ring_in)
    for i in range(segments):
        j = (i + 1) % segments
        for a, b in zip(outer, outer[1:]):
            bm.faces.new((a[i], a[j], b[j], b[i]))
        for a, b in zip(inner, inner[1:]):
            bm.faces.new((a[i], b[i], b[j], a[j]))
        bm.faces.new((outer[-1][i], outer[-1][j], inner[-1][j], inner[-1][i]))
        bm.faces.new((outer[0][j], outer[0][i], inner[0][i], inner[0][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    slime = kit.Shape(bm).smooth(180).paint(lambda p, n: mix("#5fc916", "#c8ff4d", smoothstep(3.0, 8.6, p.z)))
    cap = lathe([(0.0, 8.05), (1.6, 8.2), (1.95, 8.45), (1.75, 8.8), (1.2, 9.12), (0.95, 9.5), (0.7, 9.95), (0.35, 10.3), (0.0, 10.45)], 20, 180)
    cap.warp(lambda p: (p.x + max(0, p.z - 8.3) ** 2 * 0.32, p.y + max(0, p.z - 8.3) * 0.1, p.z)).paint("#c8ff4d")
    bubbles = []
    for x, y, z, r in ((-2.55, -0.5, 8.35, 0.78), (-1.55, 0.6, 9.45, 0.5), (2.75, 0.2, 8.2, 0.62), (3.95, -0.6, 6.85, 0.42), (-4.35, 0.2, 6.35, 0.5), (-3.3, -0.2, 9.75, 0.32), (2.6, 0.4, 9.75, 0.36)):
        bubbles.append(ball(r, 12, 8).paint(lambda p, n, r=r: mix("#8bea2c", "#f3ffc4", smoothstep(-r, r, p.z))).move(x, y, z))
    return join(slime, cap, *bubbles)


def crystal(height, radius):
    shape = lathe([(radius * 0.72, 0), (radius, height * 0.62), (0, height)], 6, smooth=5)
    return shape.paint(lambda p, n: mix(mix("#58b8f5", "#bfeaff", smoothstep(0, height, p.z)), "#ffffff", 0.75 * max(0.0, n.x * 0.5 + n.z * 0.7)))


def make_frost():
    spikes = []
    # (x, y, z base, height, radius, lean sideways, lean back, turn)
    for x, y, z, height, radius, side, back, turn in (
        (0.0, 0.5, 7.2, 5.6, 1.05, 3, 4, 10),
        (-1.35, 0.4, 6.9, 4.3, 0.85, -24, 2, 25),
        (1.4, 0.4, 6.9, 4.6, 0.88, 25, 2, 0),
        (-2.5, 0.6, 6.0, 3.6, 0.72, -52, 0, 12),
        (2.55, 0.6, 6.0, 3.3, 0.7, 53, 0, 40),
        (0.5, 2.1, 6.4, 4.2, 0.85, 6, -38, 5),
        (-1.4, 2.0, 5.8, 3.4, 0.7, -22, -48, 30),
        (-0.6, -1.15, 7.7, 2.1, 0.5, -12, 22, 20),
        (0.75, -1.05, 7.75, 1.7, 0.42, 16, 20, 50),
    ):
        spikes.append(crystal(height, radius).rotate(z=turn).rotate(x=-back, y=side).move(x, y, z))
    # Snow piled around the roots of the crystals.
    for x, y, z, r in ((0.05, -1.15, 8.35, 1.3), (-1.55, -0.75, 8.0, 1.15), (1.65, -0.7, 7.95, 1.2), (0, 1.3, 8.3, 1.6), (-2.85, 0.2, 7.25, 1.0), (2.9, 0.25, 7.2, 1.0)):
        spikes.append(ball(r, 14, 9).scale(1.12, 1.05, 0.62).wobble(0.05, 1.6, seed=int(x * 10)).paint(lambda p, n: mix("#cfe6fb", "#ffffff", smoothstep(-0.4, 0.3, p.z))).move(x, y, z))
    return join(*spikes)


def make_crown():
    import bmesh

    points, segments = 5, 30
    radius, wall = 2.35, 0.26

    def height(i):
        phase = (i / segments * points) % 1
        spike = 1 - abs(phase - 0.5) * 2
        return 0.95 + 1.75 * spike ** 1.25

    bm = bmesh.new()
    rings = {name: [] for name in ("ob", "ot", "ib", "it")}
    for i in range(segments):
        a = 2 * math.pi * i / segments
        flare = 1 + 0.07 * height(i)
        for name, r, z in (("ob", radius, 0), ("ot", radius * flare, height(i)), ("ib", radius - wall, 0), ("it", radius * flare - wall, height(i))):
            rings[name].append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
    for i in range(segments):
        j = (i + 1) % segments
        for a, b in (("ob", "ot"), ("ot", "it"), ("it", "ib"), ("ib", "ob")):
            bm.faces.new((rings[a][i], rings[a][j], rings[b][j], rings[b][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    band = kit.Shape(bm).smooth(35).paint(lambda p, n: mix("#ff9f1c", "#ffe169", smoothstep(-0.2, 2.4, p.z)))
    rim = lathe([(2.2, -0.12), (2.5, -0.12), (2.62, 0.08), (2.62, 0.34), (2.5, 0.52), (2.2, 0.52)], segments, 60).paint("#ffbf2e")
    # A washer, so hollow out the lathe's flat caps by keeping it thin: the head fills the middle.
    pieces = [band, rim]
    gems = ("#ff3b5c", "#38c6ff", "#ff3b5c", "#5be37d", "#38c6ff")
    for k in range(points):
        a = 2 * math.pi * (k + 0.5) / points
        tip = radius * (1 + 0.07 * 2.7)
        pieces.append(ball(0.36, 10, 6).paint(lambda p, n: mix("#ffc531", "#fff6cf", smoothstep(-0.3, 0.3, p.z))).move(tip * math.cos(a) * 0.96, tip * math.sin(a) * 0.96, 2.82))
        gem = ball(0.46, 8, 5).scale(1, 0.5, 1.15).smooth(20).paint(lambda p, n, c=gems[k]: mix(c, "#ffffff", 0.55 * max(0.0, n.z)))
        pieces.append(gem.rotate(z=math.degrees(a) + 90).move((radius + 0.14) * math.cos(a), (radius + 0.14) * math.sin(a), 1.22))
    # Turn it so one point faces front, tilt it, and set it on the head.
    return join(*pieces).rotate(z=-90 - 36).scale(1.0).rotate(x=-6, y=-7).move(0.05, 0.1, 7.55)


def build():
    parts = [
        Part("Body", BODY, tint=True, budget=2500, ao=0.3),
        Part("EyeL", make_eye(-1), at=eye_center(-1), budget=1300, ao=0.2),
        Part("EyeR", make_eye(1), at=eye_center(1), budget=1300, ao=0.2),
        Part("LidL", make_lid(), at=eye_center(-1), tint=True, budget=800, ao=0, casts=False),
        Part("LidR", make_lid(), at=eye_center(1), tint=True, budget=800, ao=0, casts=False),
        Part("Cheeks", make_cheeks(), budget=300, ao=0),
        Part("Mouth", make_mouth(), budget=1200, ao=0),
        Part("Drool", make_drool(), budget=220, ao=0),
    ]
    blob = Model("Blob", parts, size=(None, None, HEIGHT))
    addons = [
        Model("ToxicGoo", [Part("ToxicGoo", make_toxic(), budget=3800)], grounded=False),
        Model("FireHair", [Part("FireHair", make_fire(), budget=1500, ao=0.15)], grounded=False),
        Model("FrostCrystals", [Part("FrostCrystals", make_frost(), budget=1800)], grounded=False),
        Model("GoldCrown", [Part("GoldCrown", make_crown(), budget=1700, ao=0.25)], grounded=False),
    ]
    return blob, addons


def place(blob, addons, form, at=(0, 0, 0), turn=0, scale=1.0):
    color, addon, finish = FORMS[form]
    blob.place(at, turn, scale, tints={"*": color}, gloss=None)
    if finish:
        import bpy

        for obj in bpy.context.scene.objects:
            if obj.name.startswith(("Body", "Lid")) and abs((obj.matrix_world.translation - Vector(at)).length) < 12 * scale:
                obj.data.materials[0] = kit.paint_material(kit.rgb(color), **finish)
    for model in addons:
        if model.name == addon:
            glow = {"glow": 0.35} if form == "Fire" else ({"metallic": 0.5, "roughness": 0.25} if form == "Gold" else {})
            model.place(at, turn, scale, gloss=glow)


def main():
    kit.reset()
    blob, addons = build()
    for part in blob.parts:
        print(f"  {part.name}: {part.triangles}")
    for model in addons:
        print(f"  {model.name}: {model.triangles}")
    kit.export("Blob", [blob, *addons])

    kit.clear_scene()
    kit.studio()
    place(blob, addons, "Plain")
    kit.shoot("blob_hero", (7, -27, 11), (0, 0, 4.9), (900, 800), samples=64)

    kit.clear_scene()
    kit.studio()
    for index, form in enumerate(FORMS):
        place(blob, addons, form, at=((index - 2) * 15.5, 0, 0))
    kit.shoot("blob_forms", (0, -92, 22), (0, 0, 6.4), (1800, 560), lens=41, samples=64)
    kit.sheet("blob_sizes", "blob_forms", (640, 256, 128))


if __name__ == "__main__":
    main()
