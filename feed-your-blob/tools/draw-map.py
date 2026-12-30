"""Draws the map from above, straight from LayoutConfig. Usage: python3 tools/draw-map.py"""
import json
import os
import subprocess

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
SCALE = 3
ROOM_LOOK = {"Floor": (5, "#2a9d3a"), "Counter": (12, "#e4572e"), "Fridge": (13, "#2277cc"), "Table": (16, "#aa22aa")}
COLORS = {"KitchenFloor": "#f4e3c3", "Yard": "#a7d58a", "Counter": "#d9b38c", "TableTop": "#b5835a", "Giant": "#8aa8ff", "FridgeShelf": "#dff3ff", "FridgeDrawer": "#b8dcf0"}


def config(name):
    env = dict(os.environ, PATH="/opt/tools/bin:" + os.environ["PATH"])
    return json.loads(subprocess.run(["lune", "run", "tools/dump-config", name], cwd=ROOT, env=env, capture_output=True, text=True, check=True).stdout)


def main():
    layout = config("LayoutConfig")
    image = Image.new("RGB", (360 * SCALE, 372 * SCALE), "#cfe8b8")
    draw = ImageDraw.Draw(image)

    def at(point):
        return ((point[0] + 180) * SCALE, (point[2] + 112) * SCALE)

    def circle(point, radius, **look):
        x, y = at(point)
        draw.ellipse([x - radius * SCALE, y - radius * SCALE, x + radius * SCALE, y + radius * SCALE], **look)

    for solid in sorted(layout["Solids"], key=lambda s: s["Max"][1]):
        if solid["Name"] != "FridgeTop":
            draw.rectangle([at(solid["Min"]), at(solid["Max"])], fill=None if solid.get("Barrier") else COLORS.get(solid["Name"], "#999"), outline="#555")
    for ramp in layout["Ramps"]:
        a, b, half = ramp["From"], ramp["To"], ramp["Width"] / 2
        draw.rectangle([at([a[0] - half, 0, min(a[2], b[2])]), at([a[0] + half, 0, max(a[2], b[2])])], fill="#ffcf5a", outline="#a60")
    for pen in layout["Pens"]:
        circle(pen["Center"], layout["PenRadius"], fill="#ffe9a8", outline="#a60", width=3)
        circle(pen["Spawn"], 2, fill="red")
    for spot in layout["Spots"]:
        size, color = ROOM_LOOK[spot["Room"]]
        circle(spot["Position"], size / 2, outline=color, width=3)
    for room, points in layout["Routes"].items():
        draw.line([at(p) for p in points], fill=ROOM_LOOK[room][1], width=2)
    image.save(os.path.join(ROOT, "art", "previews", "map.png"))


if __name__ == "__main__":
    main()
