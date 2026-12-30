"""Prompt 15: what tells a new player that their blob is hungry, without a single word.

A wailing face for the blob, tears, and a thought bubble for a french fry.
Usage: python3 art/guide.py [--quick|--no-render]
"""
import math

import kit  # imports bpy first, which mathutils needs
from blob import MOUTH, build, eye_center, place, smile, sticker, surface
from food import build as foods, show
from kit import Model, Part, ball, fuse, join, mix, smoothstep, tube
from mathutils import Vector

INK = "#2a1b3d"


def sad_face():
    """Goes over the blob while its own mouth and drool are hidden. Same origin as the blob."""
    x0, z0 = MOUTH[0], 2.55

    def wail(wide, up, down):
        # A bean that hangs down at the corners.
        outline = []
        for k in range(32):
            a = 2 * math.pi * k / 32
            x = wide * math.cos(a)
            z = (up if math.sin(a) > 0 else down) * math.sin(a) - 0.62 * (x / wide) ** 2
            outline.append((x, z))
        return outline

    lips = sticker(wail(1.95, 1.28, 0.78), (x0, z0), 0.1).paint(INK)
    inside = sticker(wail(1.74, 1.08, 0.6), (x0, z0), 0.15).paint(lambda p, n: mix("#8c1c44", "#4d0f31", smoothstep(2.0, 3.4, p.z)))
    tongue = sticker([(1.0 * math.cos(a), 0.4 * math.sin(a)) for a in (2 * math.pi * k / 18 for k in range(18))], (x0, z0 - 0.2), 0.17, dome=0.3).paint("#ff7da3")
    brows = []
    for side in (-1, 1):
        # High in the middle, low outside: worried.
        points = [surface(side * x, z, 0.42) for x, z in ((0.55, 8.42), (1.2, 8.3), (1.9, 8.0), (2.55, 7.55))]
        brows.append(tube(points, [0.16, 0.27, 0.27, 0.14], 8, smooth=180).paint(INK))
    pools = []
    for side in (-1, 1):
        # Tears that well up along the bottom of the eyes.
        eye = eye_center(side)
        path = []
        for k in range(7):
            a = math.radians(-150 + 120 * k / 6)
            path.append(eye + Vector((1.62 * math.cos(a), -0.55 - 0.45 * abs(math.sin(a)), 1.66 * math.sin(a))))
        pools.append(tube(path, [0.12, 0.26, 0.34, 0.38, 0.34, 0.26, 0.12], 8, smooth=180).paint("#a9e4ff"))
    return join(lips, inside, tongue, *brows, *pools)


def tear():
    path = [(0, 0, z) for z in (-0.5, -0.36, -0.05, 0.3, 0.62, 0.95)]
    return tube(path, [0.0, 0.34, 0.5, 0.36, 0.15, 0.0], 12, smooth=180).paint(lambda p, n: mix("#5fc0ff", "#e4f8ff", smoothstep(-0.4, 0.7, p.z)))


def bubble():
    """A cloud, flat enough to hold a picture in front of it, and two puffs that lead to who thinks it."""
    lumps = [((0, 0), 2.3), ((-2.1, 0.35), 1.65), ((2.1, 0.3), 1.7), ((-1.1, 1.45), 1.6), ((1.1, 1.5), 1.65), ((-1.15, -1.1), 1.5), ((1.2, -1.1), 1.5)]

    def cloud(grow, back):
        return fuse(*[ball(radius + grow, 18, 12).scale(1, 0.42, 1).move(x, back, z) for (x, z), radius in lumps], voxel=0.24, soften=4, triangles=700)

    parts = [cloud(0, 0).paint(lambda p, n: mix("#e6ecff", "#ffffff", smoothstep(-2.6, 0.6, p.z)))]
    # A dark rim behind it, so it stands out against the sky.
    parts.append(cloud(0.24, 0.5).paint(INK))
    for (x, z), radius in (((-2.6, -3.35), 0.62), ((-3.45, -4.5), 0.4)):
        parts.append(ball(radius, 14, 10).scale(1, 0.5, 1).move(x, 0, z).paint("#ffffff"))
        parts.append(ball(radius + 0.18, 14, 10).scale(1, 0.4, 1).move(x, 0.35, z).paint(INK))
    return join(*parts)


def models():
    return [
        Model("SadFace", [Part("SadFace", sad_face(), budget=2600, ao=0, casts=False)], grounded=False),
        Model("Tear", [Part("Tear", tear(), budget=160, ao=0, casts=False)], grounded=False),
        Model("Bubble", [Part("Bubble", bubble(), budget=2700, ao=0, casts=False)], grounded=False),
    ]


def main():
    kit.reset()
    made = models()
    for model in made:
        print(f"  {model.name}: {model.triangles}")
    kit.export("Guide", made)

    face, drop, cloud = made
    kit.clear_scene()
    kit.studio()
    blob, addons = build()
    blob.parts = [part for part in blob.parts if part.name not in ("Mouth", "Drool")]
    for part in blob.parts:
        if part.name.startswith("Lid"):
            part.turn = None
    place(blob, addons, "Plain")
    face.place((0, 0, 0))
    for side in (-1, 1):
        for step in range(4):
            drop.place((side * (2.6 + step * 0.6), -5.3 - step * 0.25, 4.6 - step * 1.1 + 0.25 * (step % 2)), scale=0.8)
    cloud.place((5.6, 0, 14.6))
    show(foods({"Fry"}), "Fry", (5.6, -1.7, 14.9), 4.0)
    kit.shoot("guide", (6, -34, 13), (1.6, 0, 8.4), (1000, 1000), samples=48)


if __name__ == "__main__":
    main()
