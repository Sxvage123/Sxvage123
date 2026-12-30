"""Draws what a player would see in 3D, from build/snapshots/*.json (made by tools/snapshot.luau).

This is Blender's idea of the game, not Roblox's: positions, sizes, shapes and colors are the real
ones, but light and shadows will differ a little. Usage: python3 art/scene.py <name> [<name> ...]
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import kit  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SHOTS = os.path.join(HERE, "..", "build", "snapshots")
FIELD_OF_VIEW = 70  # Roblox's default, top to bottom

library = {}
for batch in os.listdir(os.path.join(HERE, "out")):
    if batch.endswith(".json"):
        with open(os.path.join(HERE, "out", batch)) as handle:
            library.update(json.load(handle))


def to_blender(v):
    return Vector((-v[0], v[2], v[1]))


def real_mesh(model, part):
    info = library[model][part]
    name = f"{model}.{part}"
    if name in bpy.data.meshes:
        return bpy.data.meshes[name], info
    mesh = bpy.data.meshes.new(name)
    corners = info["corners"]
    low = [Vector(v) - Vector(info["center"]) for v in info["vertices"]]
    size = info["size"]
    faces = [(corners[i][0], corners[i + 1][0], corners[i + 2][0]) for i in range(0, len(corners), 3)]
    # Shrunk to a 1 x 1 x 1 box, so any part size can be applied as a scale.
    mesh.from_pydata([[c / s for c, s in zip(v, size)] for v in low], [], faces)
    attribute = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for index, corner in enumerate(corners):
        attribute.data[index].color = (*(c / 255 for c in info["colors"][corner[2]]), 1)
    mesh.normals_split_custom_set([Vector(info["normals"][corner[1]]).normalized() for corner in corners])
    return mesh, info


def cube():
    if "Cube" not in bpy.data.meshes:
        mesh = bpy.data.meshes.new("Cube")
        points = [(x, y, z) for x in (-0.5, 0.5) for y in (-0.5, 0.5) for z in (-0.5, 0.5)]
        mesh.from_pydata(points, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
        attribute = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        for item in attribute.data:
            item.color = (1, 1, 1, 1)
    return bpy.data.meshes["Cube"]


# Roblox axes to Blender axes, as a matrix.
AXES = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
BLOCKS = {"KitchenFloor": (232, 214, 182), "Yard": (142, 196, 116), "Counter": (190, 150, 112), "TableTop": (170, 118, 78)}


def add_parts(parts):
    for part in parts:
        color = part["Color"]
        if part["Model"] in library and part["Part"] in library[part["Model"]]:
            mesh, info = real_mesh(part["Model"], part["Part"])
            tint = color if info["tint"] else (255, 255, 255)
        else:
            mesh, tint = cube(), BLOCKS.get(part["Part"], color if part["Visual"] else (170, 172, 180))
        obj = bpy.data.objects.new("Piece", mesh)
        x, y, z, *r = part["CFrame"]
        place = Matrix(((r[0], r[1], r[2], x), (r[3], r[4], r[5], y), (r[6], r[7], r[8], z), (0, 0, 0, 1)))
        obj.matrix_world = AXES @ place @ Matrix.Diagonal((*part["Size"], 1))
        bpy.context.scene.collection.objects.link(obj)
        if not mesh.materials:
            mesh.materials.append(None)
        # Walls let the sun in, as they do in the game.
        obj.visible_shadow = obj.visible_diffuse = part.get("Shadow", True)
        obj.material_slots[0].link = "OBJECT"
        obj.material_slots[0].material = kit.paint_material(tuple(c / 255 for c in tint), clear=part.get("Clear", 0))
        if part.get("Words"):
            add_words(part["Words"], AXES @ place, part["Size"])


def add_words(text, place, size):
    """The writing on a sign, about as big as Roblox would make it."""
    curve = bpy.data.curves.new("Words", "FONT")
    curve.body, curve.align_x, curve.align_y = text, "CENTER", "CENTER"
    material = bpy.data.materials.new("Words")
    material.use_nodes = True
    material.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 1
    material.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (1, 1, 1, 1)
    curve.materials.append(material)
    obj = bpy.data.objects.new("Words", curve)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.update()
    wide, tall = obj.dimensions.x, obj.dimensions.y
    scale = min(size[0] * 0.9 / max(wide, 0.01), size[1] * 0.6 / max(tall, 0.01))
    # Text lies flat facing +Z and reads along +X. The front of a part is -Z in Roblox.
    obj.matrix_world = place @ Matrix(((-1, 0, 0, 0), (0, 1, 0, 0), (0, 0, -1, -size[2] / 2 - 0.05), (0, 0, 0, 1))) @ Matrix.Scale(scale, 4)


def add_lamps(lamps):
    for lamp in lamps:
        light = bpy.data.lights.new("Lamp", "POINT")
        light.energy, light.shadow_soft_size = 14 * lamp["Brightness"] * lamp["Range"] ** 2, 4
        light.color = [(c / 255) ** 2.2 for c in lamp["Color"]]
        obj = bpy.data.objects.new("Lamp", light)
        obj.location = to_blender(lamp["At"])
        bpy.context.scene.collection.objects.link(obj)


def draw(shot):
    kit.clear_scene()
    kit.game_light()
    add_parts(shot["Parts"])
    add_lamps(shot["Lamps"])
    screen = shot["Screen"]
    wide = screen["Width"] / screen["Height"]
    lens = 18 / (math.tan(math.radians(FIELD_OF_VIEW / 2)) * wide)
    shrink = min(1, 960 / screen["Width"])
    size = (int(screen["Width"] * shrink), int(screen["Height"] * shrink))
    path = kit.shoot(f"../../build/snapshots/{shot['Name']}", to_blender(shot["Eye"]), to_blender(shot["LookAt"]), size=size, lens=lens, samples=20)
    print(path)


def draw_icons():
    """The little 3D pictures in slots and windows, from the same camera the game uses."""
    with open(os.path.join(SHOTS, "icons.list")) as handle:
        icons = json.load(handle)
    os.makedirs(os.path.join(SHOTS, "icons"), exist_ok=True)
    bpy.context.scene.render.film_transparent = True
    for icon in icons:
        kit.clear_scene()
        kit.studio(ground=False, fill=1.0, sun=2.6)
        # Light comes from the camera's side, as in the game.
        bpy.data.objects["Sun"].rotation_euler = (math.radians(40), 0, math.radians(20))
        add_parts(icon["Parts"])
        # Roblox's field of view is top to bottom. Blender's is along the longer side.
        wide = icon["Wide"]
        lens = 18 / math.tan(math.radians(icon["FieldOfView"] / 2)) / max(wide, 1)
        kit.shoot(f"../../build/snapshots/icons/{icon['Name']}", to_blender(icon["Eye"]), to_blender(icon["LookAt"]), size=(int(320 * wide), 320), lens=lens, samples=16)
    bpy.context.scene.render.film_transparent = False


def main():
    kit.reset()
    if "--icons" in sys.argv:
        draw_icons()
    names = [a for a in sys.argv[1:] if not a.startswith("--")]
    for file in sorted(os.listdir(SHOTS)):
        name = file[:-5]
        if file.endswith(".json") and (name in names or (not names and "--icons" not in sys.argv)):
            with open(os.path.join(SHOTS, file)) as handle:
                draw(json.load(handle))


main()
