"""Prompt 09: the warning that shows where the giant's hand is about to land.

It has to be understood in a split second, on a phone, by someone who cannot tell red from green:
a striped ring marks the edge, a handprint grows from the middle until it fills the ring, and a big
"!" stands over it. The size comes from GameConfig, so what you see is what can hit you.
"""
import math

import kit
from kit import Model, Part, ball, cylinder, join, lathe, mix, prism, smoothstep, torus

RADIUS = kit.config("GameConfig")["Giant"]["SlamRadius"]
DARK, YELLOW, RED = "#2b2140", "#ffd23f", "#ff4b3e"


def dash(start, end, inner, outer, height):
    """A curved block, for the stripes on the ring."""
    steps = 4
    angles = [start + (end - start) * i / steps for i in range(steps + 1)]
    outline = [(outer * math.cos(a), outer * math.sin(a)) for a in angles] + [(inner * math.cos(a), inner * math.sin(a)) for a in reversed(angles)]
    return prism(outline, height)


def ring():
    base = torus(RADIUS - 0.8, 0.8, 48, 6, 0.4).move(0, 0, 0.3).paint(DARK)
    count = 14
    step = 2 * math.pi / count
    dashes = [dash(i * step, (i + 0.55) * step, RADIUS - 1.35, RADIUS - 0.2, 0.3).move(0, 0, 0.5).paint(YELLOW) for i in range(count)]
    return join(base, *dashes)


def fill():
    inner = RADIUS - 1.6
    disc = cylinder(inner, 0.2, 40).paint(lambda p, n: mix(RED, "#ff8a4c", smoothstep(inner * 0.5, inner, math.hypot(p.x, p.y))))

    def pad(x, y, wide, long, turn=0):
        return ball(1, 14, 8).scale(wide, long, 0.22).rotate(z=turn).move(x, y, 0.2).paint(DARK)

    size = inner / 10.4
    hand = [pad(0, 2.6, 3.7, 3.4)]
    for x, y, long, turn in ((-3.0, -1.7, 2.7, -14), (-1.05, -2.9, 3.1, -4), (1.15, -2.8, 3.0, 5), (3.1, -1.4, 2.5, 16)):
        hand.append(pad(x, y, 0.98, long, turn))
    hand.append(pad(4.3, 2.4, 1.05, 2.5, 52))
    return join(disc, *(piece.scale(size, size, 1) for piece in hand))


def mark():
    """The "!" that floats over the circle."""
    stroke = lathe([(0, 2.6), (0.75, 2.75), (1.15, 5.6), (1.35, 7.2), (0.95, 8.0), (0, 8.2)], 16)
    dot = ball(1.05, 16, 10).move(0, 0, 1.05)
    return join(stroke, dot).paint(lambda p, n: mix("#ff9f1c", YELLOW, smoothstep(0, 6, p.z)))


def dust():
    """A ring of puffs that spreads out when the hand lands."""
    puffs = []
    for i in range(13):
        a = 2 * math.pi * i / 13
        size = (2.6, 3.4, 2.9)[i % 3]
        puffs.append(ball(size, 12, 8).scale(1, 1, 0.85).move(math.cos(a) * 10, math.sin(a) * 10, size * 0.8))
    return join(*puffs).paint(lambda p, n: mix("#d8c3a0", "#fff6e2", smoothstep(0, 5, p.z)))


def snore():
    """One fat letter Z, floating out of the giant's mouth."""
    outline = [(-2.4, -3), (2.4, -3), (2.4, -1.5), (-0.1, -1.5), (2.4, 1.6), (2.4, 3), (-2.4, 3), (-2.4, 1.5), (0.1, 1.5), (-2.4, -1.6)]
    letter = prism(outline, 1.4, 0.22, 2).move(0, 0, -0.7)
    # Standing up, and the right way around for someone in front of him.
    return letter.rotate(x=90).paint(lambda p, n: mix("#9fd3ff", "#ffffff", smoothstep(-3, 2.5, p.z)))


def main():
    kit.reset()
    warning = Model("Warning", [
        Part("Ring", ring(), budget=1600, ao=0, casts=False),
        Part("Fill", fill(), budget=1800, ao=0, casts=False),
        Part("Mark", mark(), budget=700, ao=0.15, casts=False),
    ], size=(RADIUS * 2, RADIUS * 2, None))
    print("  " + "  ".join(f"{p.name}:{p.triangles}" for p in warning.parts))
    extras = [
        Model("Dust", [Part("Dust", dust(), budget=2200, ao=0.2)], grounded=False),
        Model("Snore", [Part("Snore", snore(), budget=500, ao=0)], grounded=False),
    ]
    for model in extras:
        print(f"  {model.name}: {model.triangles}")
    kit.export("Effects", [warning, *extras])
    kit.clear_scene()
    kit.studio(floor="#e8d6b6", fill=0.9)
    warning.place()
    kit.person((3, 2, 0))
    extras[0].place((30, 0, 0))
    extras[1].place((-19, 0, 6))
    kit.shoot("warning", (5, -62, 34), (5, 0, 2), (1100, 560), lens=36, samples=32)


if __name__ == "__main__":
    main()
