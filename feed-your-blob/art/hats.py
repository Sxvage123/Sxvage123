"""Prompt 14: hats and skins for blobs. Only blobs ever wear them, never a player's avatar.

Everything is modeled right on the 10 stud blob from blob.py, with the hat's own origin at the
blob's origin, so code only has to put it in the same place as the body.
Usage: python3 art/hats.py [--quick|--no-render]
"""
import math

import kit  # imports bpy first, which mathutils needs
from blob import BODY, FORMS, build, eye_center, place, surface
from kit import Model, Part, ball, box, cylinder, fuse, join, lathe, mix, scatter, smoothstep, stick, torus, tube
from mathutils import Vector

# Where hats sit: just wide enough to hide the blob's curly tip.
BASE = 7.95
# A little to the side looks cheeky instead of stiff.
TILT = dict(x=-4, y=6, about=(0, 0, BASE))
INK = "#2a1b3d"


def patches(shape, color):
    """Gives every face one flat color, so stripes stay sharp. `color` is fn(middle) -> color."""
    for face in shape.bm.faces:
        value = kit.rgb(color(face.calc_center_median()))
        for loop in face.loops:
            loop[shape.layer] = (*value, 1)
    return shape


def party_hat():
    tall, wide = 5.4, 2.6

    def stripes(p):
        turn = math.atan2(p.y, p.x) / (2 * math.pi) * 40 + p.z / tall * 12
        return "#ffd84d" if math.floor(turn / 5) % 2 else "#ff4f9a"

    cone = lathe([(0, 0), (wide, 0), (wide * 1.02, 0.12)] + [(wide * (1 - t / 12), 0.12 + tall * t / 12) for t in range(1, 12)] + [(0.0, tall + 0.1)], 40, 60)
    patches(cone, stripes).move(0, 0, BASE)
    band = torus(wide, 0.34, 30, 8).move(0, 0, BASE + 0.12).paint("#5ad1ff")
    puffs = [ball(0.42, 9, 6).move(*(Vector((math.sin(a) * math.cos(b), math.cos(a) * math.cos(b), math.sin(b))) * 0.52)) for b, count in ((-0.5, 5), (0.35, 5), (1.3, 2)) for a in (2 * math.pi * k / count + b for k in range(count))]
    pompom = join(*puffs).move(0, 0, BASE + tall + 0.35).paint("#5ad1ff")
    return join(cone, band, pompom).rotate(**TILT)


def chef_hat():
    band = lathe([(0, 0), (2.5, 0), (2.6, 0.15), (2.55, 1.9), (0, 1.9)], 32, 50).paint(lambda p, n: mix("#d9dcea", "#ffffff", smoothstep(0, 1.2, p.z)))
    # Pleats around the band.
    pleats = [box(0.16, 0.16, 1.45, 0.05, 1).move(2.58 * math.cos(a), 2.58 * math.sin(a), 0.98).paint("#cfd4e6") for a in (2 * math.pi * k / 16 for k in range(16))]
    puff = fuse(
        *[ball(1.55, 16, 10).move(1.95 * math.cos(a), 1.95 * math.sin(a), 3.0) for a in (2 * math.pi * k / 6 + 0.3 for k in range(6))],
        ball(2.3, 18, 12).move(0, 0, 3.5),
        voxel=0.24, soften=5, triangles=1500,
    ).paint(lambda p, n: mix("#dfe3f2", "#ffffff", smoothstep(1.8, 3.4, p.z)))
    return join(band, *pleats, puff).move(0, 0, BASE).rotate(**TILT)


def propeller_cap():
    colors = ("#ff4d4d", "#ffd23f", "#3f8efc", "#5bd15b", "#ff4d4d", "#ffd23f", "#3f8efc", "#5bd15b")
    cap = lathe([(0, 0), (2.62, 0), (2.7, 0.15), (2.68, 0.6), (2.5, 1.35), (2.1, 2.05), (1.5, 2.6), (0.8, 2.92), (0, 3.0)], 40, 180)
    patches(cap, lambda p: colors[int((math.atan2(p.y, p.x) / (2 * math.pi) + 1) * 8) % 8])
    # The little peak in front.
    peak = lathe([(0, 0), (1.95, 0), (2.05, 0.12), (1.95, 0.26), (0, 0.42)], 24, 50).scale(1.15, 1.0, 1).move(0, -2.0, 0.05).paint("#3f8efc")
    post = join(cylinder(0.2, 1.1, 10).move(0, 0, 3.4), ball(0.34, 10, 7).move(0, 0, 2.98)).paint("#ffd23f")
    hat = join(cap, peak, post).move(0, 0, BASE).rotate(**TILT)
    # It really spins, so it is its own piece, turning around its middle.
    blades = [ball(1, 14, 8).scale(1.25, 0.46, 0.13).rotate(x=side * 22).move(side * 1.3, 0, 0).paint(color) for side, color in ((-1, "#ff4d4d"), (1, "#5bd15b"))]
    propeller = join(*blades, ball(0.36, 10, 7).paint("#ffd23f")).rotate(x=TILT["x"], y=TILT["y"])
    hub = ball(0.1, 6, 4).move(0, 0, BASE + 4.0).rotate(**TILT)
    low, high = hub.bounds
    return hat, propeller, tuple((a + b) / 2 for a, b in zip(low, high))


def sunglasses():
    parts = []
    for side in (-1, 1):
        eye = eye_center(side)
        # Big enough to cover the eyes, right in front of them.
        points = [(1.98 * math.copysign(abs(math.cos(a)) ** 0.72, math.cos(a)), (1.62 if math.sin(a) > 0 else 1.78) * math.copysign(abs(math.sin(a)) ** 0.72, math.sin(a))) for a in (2 * math.pi * k / 26 for k in range(26))]
        front = eye.y - 2.35

        def flat(radius_scale, y0, y1, color, x=0.0, z=0.0):
            shape = kit.prism([(px * radius_scale, pz * radius_scale) for px, pz in points], abs(y1 - y0), 0.1, 2)
            shape.warp(lambda p: (p.x, -p.z, p.y))
            return shape.move(eye.x + x, y1, eye.z - 0.1 + z).paint(color)

        parts.append(flat(1.0, front, front + 0.62, INK))
        parts.append(flat(0.84, front - 0.12, front + 0.3, "#4b3f78"))
        for dx, wide in ((-0.62, 0.34), (0.05, 0.16)):
            shine = box(wide, 0.1, 1.75, 0.04, 1).rotate(y=28).move(eye.x + dx, front - 0.13, eye.z + 0.25).paint("#ffffff")
            parts.append(shine)
        # The arm hugs the side of the head.
        path = [(side * 3.6, front + 0.35, eye.z + 0.6), (side * 4.0, -3.2, eye.z + 0.7), (side * 4.16, -1.2, eye.z + 0.75), (side * 4.1, 0.6, eye.z + 0.7), (side * 3.9, 1.6, eye.z + 0.1)]
        parts.append(tube(path, [0.3, 0.3, 0.28, 0.26, 0.2], 8).paint(INK))
    left, right = eye_center(-1), eye_center(1)
    y = (left.y + right.y) / 2 - 2.05
    parts.append(tube([(-0.5, y, left.z + 0.55), (0, y - 0.1, left.z + 0.75), (0.5, y, right.z + 0.55)], 0.34, 8).paint(INK))
    return join(*parts)


def sprinkles():
    colors = ("#fff275", "#5ad1ff", "#ffffff", "#8cf06a", "#a66bff", "#ff8a3d")

    def free(p, n):
        # Leave the face alone.
        face = p.y < 0 and abs(p.x) < 4.1 and 1.0 < p.z < 8.4
        return not face and 0.9 < p.z < 9.3
    pieces = []
    for i, (p, n) in enumerate(scatter(BODY, 78, 9, free, 1.15)):
        pieces.append(stick(tube([(0, -0.42, 0), (0, 0.42, 0)], 0.2, 6, 180), p, n, spin=i * 2.1, sink=-0.06).paint(colors[i % 6]))
    # A few on the cheeks' outside and the chin, so the front looks sweet too.
    for i, (x, z) in enumerate(((-4.35, 2.4), (4.35, 2.4), (-3.4, 1.3), (3.4, 1.35), (-1.2, 1.0), (1.3, 1.02), (-4.5, 5.2), (4.5, 5.25), (-2.9, 2.3), (2.95, 2.25))):
        p = surface(x, z)
        n = (p - Vector((0, 0, p.z + 0.4))).normalized()
        pieces.append(stick(tube([(0, -0.42, 0), (0, 0.42, 0)], 0.2, 6, 180), p, n, spin=i * 1.7, sink=-0.06).paint(colors[(i + 2) % 6]))
    return join(*pieces)


def models():
    hat, propeller, at = propeller_cap()
    return [
        Model("Hat_Party", [Part("Hat", party_hat(), budget=2700, ao=0.2)], grounded=False),
        Model("Hat_Chef", [Part("Hat", chef_hat(), budget=3200, ao=0.25)], grounded=False),
        Model("Hat_Propeller", [Part("Hat", hat, budget=2200, ao=0.2), Part("Propeller", propeller, at=at, budget=700, ao=0, casts=False)], grounded=False),
        Model("Hat_Sunglasses", [Part("Hat", sunglasses(), budget=2800, ao=0.1)], grounded=False),
        Model("Skin_Sprinkles", [Part("Skin", sprinkles(), budget=7200, ao=0)], grounded=False),
    ]


def main():
    kit.reset()
    hats = models()
    for model in hats:
        print(f"  {model.name}: {model.triangles}")
    kit.export("Hats", hats)

    # Every hat on every form, the way the game puts them on.
    lift = {form["Id"]: form.get("HatUp", 0) for form in kit.config("BlobConfig")["Forms"]}
    kit.clear_scene()
    kit.studio(ground=False)
    blob, addons = build()
    for column, form in enumerate(FORMS):
        for row, model in enumerate(hats):
            at = ((column - 2) * 15, 0, (2 - row) * 17.5)
            place(blob, addons, form, at=at)
            up = 0 if model.name in ("Hat_Sunglasses", "Skin_Sprinkles") else lift[form]
            model.place((at[0], at[1], at[2] + up))
    kit.shoot("hats", (30, -200, 70), (0, 0, 7), (1500, 1750), samples=32, ortho=94)


if __name__ == "__main__":
    main()
