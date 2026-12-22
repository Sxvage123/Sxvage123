"""The 16 characters, as plain numpy geometry (see rot_geo for the space conventions).

Each function fills a Char. c.part(name, colour, material) declares a mesh; c.add(name, mesh...)
puts geometry in it. finish() joins every part, scales the character to its target height and
stands it on z=0. Tune a look by editing numbers here, then preview without Blender:
    python blender/build_brainrots.py --soft --only ToastyMcGlorp --out /tmp/rot

CharacterBuilder.luau relies on two things: a part whose name contains eye/pupil/iris/shine/glint
keeps its colour under mutations (so only eye meshes may be called that), and anything wider or
deeper than MAX_WIDTH is scaled down. problems() enforces both.
"""
import math

import numpy as np

import rot_geo as g
from rot_geo import *  # noqa: F401,F403

HEIGHT, MAX_WIDTH = 5.0, 7.0
COSMIC_HEIGHT, COSMIC_MAX_WIDTH = 8.0, 10.5
MAX_MESH_TRIS = 9999
MAX_CHAR_TRIS = 15000
TARGET_TRIS = 14800
EYE_WORDS = ("eye", "pupil", "iris", "shine", "glint")
EYE_PARTS = {"EyeWhite", "EyeShine", "Pupil", "Iris", "IrisGreen", "IrisGold", "IrisOrange"}

WHITE, BLACK = (250, 250, 248), (22, 20, 28)
SP, NEON, METAL, GLASS, FABRIC, WOOD = "SmoothPlastic", "Neon", "Metal", "Glass", "Fabric", "Wood"

BUILDERS = {}


def character(height=HEIGHT):
    def deco(fn):
        BUILDERS[fn.__name__] = (fn, height)
        return fn

    return deco


class Char:
    def __init__(self, cid, height):
        self.id, self.height = cid, height
        self.style, self.geo = {}, {}

    def part(self, name, color, material=SP, transparency=0):
        self.style[name] = (tuple(color), material, transparency)
        self.geo.setdefault(name, [])

    def add(self, name, *meshes):
        self.geo[name] += meshes

    def eye(self, c, R, look=(0, 1, 0), pupil=30, iris=None, iris_part="Iris", lid=None, lid_dir=(0, -0.5, 1), lid_angle=75, segs=18):
        """One expressive eye: white, optional iris and lid, pupil, two highlights."""
        c, look = np.asarray(c, float), unit(look)
        self.part("EyeWhite", WHITE)
        self.part("Pupil", BLACK)
        self.part("EyeShine", (255, 255, 255), NEON)
        self.add("EyeWhite", ball(c, R, segs))
        lift = 0.03
        if iris:
            self.part(iris_part, iris)
            self.add(iris_part, cap_shell(c, R, look, pupil * 1.5, lift, segs, 3))
            lift = 0.055
        self.add("Pupil", cap_shell(c, R, look, pupil, lift, segs, 4))
        up = align_matrix(look)
        a = math.radians(pupil) * 0.55
        d1 = up @ vec(-math.sin(a) * 0.8, math.sin(a), math.cos(a))
        d2 = up @ vec(math.sin(a) * 0.8, -math.sin(a) * 0.9, math.cos(a))
        self.add("EyeShine", cap_shell(c, R, d1, pupil * 0.36, lift + 0.035, 10, 2),
                 cap_shell(c, R, d2, pupil * 0.18, lift + 0.035, 8, 1))
        if lid:
            self.add(lid, cap_shell(c, R, lid_dir, lid_angle, 0.09, segs, 7, sink=0.02, edge=1))

    def eyes(self, x, y, z, R, look=(0, 1, 0), **kw):
        """Mirrored pair. look and lid_dir are for the +X eye; cross-eyed with a negative x."""
        for s in (1, -1):
            k = dict(kw)
            if "lid_dir" in k:
                k["lid_dir"] = (k["lid_dir"][0] * s, *k["lid_dir"][1:])
            self.eye((x * s, y, z), R, (look[0] * s, *look[1:]), **k)

    @property
    def tris(self):
        return sum(m.tris for m in self.geo.values())

    def bounds(self):
        V = np.vstack([m.V for m in self.geo.values()])
        return V.min(0), V.max(0)

    def finish(self):
        self.geo = {k: join(v) for k, v in self.geo.items() if v}
        self.style = {k: self.style[k] for k in self.geo}
        lo, hi = self.bounds()
        s = self.height / (hi[2] - lo[2])
        off = -s * vec((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])
        self.geo = {k: m.apply(np.eye(3) * s, off) for k, m in self.geo.items()}
        return self


def make(cid):
    """Build a character, lowering tessellation until it fits TARGET_TRIS."""
    fn, height = BUILDERS[cid]
    q = 1.0
    for _ in range(6):
        g.set_detail(q)
        try:
            c = Char(cid, height)
            fn(c)
        finally:
            g.set_detail(1.0)
        c.finish()
        if c.tris <= TARGET_TRIS:
            break
        q *= min(0.97, (TARGET_TRIS / c.tris) ** 1.15)
    c.detail = q
    return c


def problems(c):
    """Everything that would make a character unusable, as text."""
    out, total = [], 0
    for n, m in c.geo.items():
        total += m.tris
        if m.tris > MAX_MESH_TRIS:
            out.append(f"{n}: {m.tris} tris (limit {MAX_MESH_TRIS})")
        out += [f"{n}: {b}" for b in check_mesh(m)]
        if any(w in n.lower() for w in EYE_WORDS) != (n in EYE_PARTS):
            out.append(f"{n}: eye words are reserved for eye parts")
    if total > MAX_CHAR_TRIS:
        out.append(f"total {total} tris (limit {MAX_CHAR_TRIS})")
    lo, hi = c.bounds()
    if abs(lo[2]) > 1e-6 or abs(hi[2] - c.height) > 1e-6:
        out.append(f"height range {lo[2]:.3f}..{hi[2]:.3f}, wanted 0..{c.height}")
    cap = COSMIC_MAX_WIDTH if c.height == COSMIC_HEIGHT else MAX_WIDTH
    if max(hi[0] - lo[0], hi[1] - lo[1]) > cap:
        out.append(f"footprint {hi[0] - lo[0]:.2f} x {hi[1] - lo[1]:.2f}, limit {cap}")
    if c.geo["Pupil"].V[:, 1].mean() <= c.geo["EyeWhite"].V[:, 1].mean():
        out.append("eyes look backwards (character must face +Y)")
    return out


# --------------------------------------------------------------------------------------------
# Shared bits
# --------------------------------------------------------------------------------------------
def smile2(x, z, w, h, curve=0.25, open_=0.5):
    """Front-view 2D mouth: grin whose upper lip sags by curve*w."""
    a = np.linspace(-1, 1, 15)
    top = [(x + w * t, z - curve * w * (1 - t * t)) for t in a]
    bot = [(x + w * t, z - curve * w * (1 - t * t) - h * open_ * 2 * math.sqrt(max(0, 1 - t * t)) - 0.02) for t in a[::-1]]
    return s_poly(top + bot)


def webbed_foot(c, L=1.1, W=0.9, toes=3, T=0.13, spread=0.5):
    """SDF frog/croc foot with its heel at c, pointing +Y."""
    c = np.asarray(c, float)
    fs = [s_ball(c + [0, 0.05, T * 0.9], (0.2, 0.25, T * 1.3))]
    for i in range(toes):
        a = (i / (toes - 1) - 0.5) * 2 * spread
        tip = c + [math.sin(a) * W, math.cos(a) * L, T * 0.75]
        fs += [s_seg(c + [0, 0, T], tip, T * 0.95, T * 0.8), s_ball(tip, T * 1.25)]
    fan = [(c[0] + math.sin(t) * W * 0.85, c[1] + math.cos(t) * L * 0.85) for t in np.linspace(-spread, spread, 5)]
    web = I(0.05, s_poly([(c[0], c[1])] + fan, (0, 1)), s_slab(2, c[2] + 0.02, c[2] + T))
    return U(0.1, *fs, web)


def s_ell2_xy(x, y, rx, ry):
    f = s_ell2(x, y, rx, ry)
    return lambda P: f(P[:, [0, 2, 1]])


def shoe(c, s=1.0):
    """SDFs (upper, sole) of a chunky sneaker with its ankle over c."""
    c = np.asarray(c, float)
    upper = U(0.25 * s, s_ball(c + vec(0, 0.42, 0.26) * s, vec(0.34, 0.5, 0.26) * s),
              s_seg(c + vec(0, -0.05, 0.25) * s, c + vec(0, -0.02, 0.52) * s, 0.27 * s, 0.24 * s))
    upper = I(0.03, upper, s_slab(2, c[2] + 0.1 * s, c[2] + 5))
    sole = I(0.05 * s, U(0.3 * s, s_ell2_xy(c[0], c[1] + 0.42 * s, 0.4 * s, 0.56 * s),
                         s_ell2_xy(c[0], c[1] - 0.05 * s, 0.33 * s, 0.33 * s)), s_slab(2, c[2], c[2] + 0.17 * s))
    return upper, sole


def grin_line(f, x, z, w, curve, r=0.045, n=9):
    """Thin closed smile: a tube following the front of SDF f."""
    pts = [on(f, x + w * t, z - curve * (1 - t * t)) for t in np.linspace(-1, 1, n)]
    return tube(pts, [r * 0.6, r, r * 0.6], 14, 7)


def teeth_row(xs, f, z, r, h):
    """Spikes hanging from the front of SDF f at height z."""
    return [cone(r, h, 6).rot(rx=180).at(on(f, x, z) - [0, r * 0.4, 0]) for x in xs]


def project_radial(f, d, z):
    """Surface point and normal of SDF f, coming in along horizontal direction d at height z."""
    t = np.linspace(4, 0, 400)
    P = np.asarray(d) * t[:, None] + [0, 0, z]
    p = P[np.argmax(f(P) < 0)]
    return p, unit(grad(f, p[None])[0])


def polar(deg, r=1.0, z=0.0):
    return vec(math.cos(math.radians(deg)) * r, math.sin(math.radians(deg)) * r, z)


# --------------------------------------------------------------------------------------------
# Common
# --------------------------------------------------------------------------------------------
@character()
def ToastyMcGlorp(c):
    c.part("Body", (176, 104, 46))
    c.part("Crumb", (246, 205, 130))
    c.part("Butter", (255, 226, 92))
    c.part("Legs", (98, 190, 70))
    c.part("ToePads", (255, 158, 66))
    c.part("Mouth", (120, 28, 40))
    c.part("Tongue", (255, 120, 140))
    out = [(-1.3, 0.0), (1.3, 0.0), (1.36, 1.6), (1.68, 1.95), (1.66, 2.5), (1.2, 2.86), (0.4, 2.92), (0, 2.8),
           (-0.4, 2.92), (-1.2, 2.86), (-1.66, 2.5), (-1.68, 1.95), (-1.36, 1.6)]
    # polygon pulled in, then grown back, which rounds the corners
    shape = grow(s_poly([(x - math.copysign(min(0.18, abs(x)), x), z * 0.875 + 0.18 + 1.45) for x, z in out]), 0.24)
    # someone already took a bite: circles cut straight through
    bite = [s_ell2(x, z, r, r) for x, z, r in ((-1.62, 4.02, 0.42), (-1.12, 4.42, 0.36), (-1.75, 3.5, 0.33))]
    c.add("Body", blob(D(0.06, I(0.22, shape, s_slab(1, -0.36, 0.36)), *bite), 3400))
    crumb = D(0.05, I(0.08, grow(shape, -0.22), s_slab(1, -0.43, 0.43)), *[grow(b, 0.03) for b in bite])
    rng = np.random.default_rng(4)
    pores = []
    while len(pores) < 16:
        x, z = rng.uniform(-1.1, 1.1), rng.uniform(1.75, 3.95)
        if not (abs(x) < 0.95 and 1.95 < z < 3.4):  # keep the face clean
            pores.append(s_ball((x, 0.46, z), rng.uniform(0.08, 0.15)))
    c.add("Crumb", blob(D(0.04, crumb, *pores), 3600))
    # butter pat sliding down the forehead
    c.add("Butter", blob(U(0.15, s_rot(s_box((0.35, 0.5, 3.98), (0.75, 0.26, 0.62), 0.09), ry=12, about=(0.35, 0.5, 3.98)),
                           s_seg((0.2, 0.46, 3.7), (0.16, 0.44, 3.25), 0.12, 0.09), s_ball((0.16, 0.45, 3.2), 0.13),
                           s_seg((0.55, 0.46, 3.7), (0.58, 0.44, 3.5), 0.1, 0.09)), 700))
    # mismatched bulging frog eyes on top
    c.eye((0.62, 0.22, 4.62), 0.56, (-0.18, 1, 0.02), pupil=27, lid="Legs", lid_dir=(0.2, -0.75, 0.75), lid_angle=88)
    c.eye((-0.55, 0.22, 4.5), 0.42, (0.35, 1, -0.1), pupil=24, lid="Legs", lid_dir=(-0.2, -0.75, 0.6), lid_angle=88)
    c.add("Mouth", blob(I(0.04, smile2(-0.05, 2.95, 0.82, 0.42, 0.22, 0.55), s_slab(1, 0.3, 0.475)), 700))
    c.add("Tongue", blob(I(0.08, U(0.1, s_ell2(0.2, 2.35, 0.34, 0.24), s_ell2(0.27, 2.12, 0.27, 0.36)), s_slab(1, 0.38, 0.62)), 500))
    # squatting frog legs
    leg = U(0.12, s_path([(0.85, 0, 1.5), (1.85, 0.25, 1.75), (2.0, 0.15, 1.6)], [0.36, 0.33, 0.27], 8),
            s_path([(2.0, 0.15, 1.6), (1.45, -0.25, 0.75), (1.35, -0.1, 0.2)], [0.27, 0.19, 0.16], 8),
            webbed_foot((1.35, -0.1, 0.0), 1.15, 0.95))
    c.add("Legs", blob(leg, 1700).both())
    for a in (-0.5, 0, 0.5):
        c.add("ToePads", ball((1.35 + math.sin(a) * 0.95, -0.1 + math.cos(a) * 1.15 + 0.03, 0.14), (0.15, 0.17, 0.125), 10).both())


@character()
def Sockodile(c):
    c.part("Body", (92, 176, 84), FABRIC)
    c.part("Stripes", (250, 246, 226), FABRIC)
    c.part("ToePatch", (236, 84, 70), FABRIC)
    c.part("Scutes", (40, 122, 70))
    c.part("Legs", (62, 148, 76))
    c.part("Mouth", (186, 44, 66))
    c.part("Teeth", (255, 252, 236))
    leg = s_path([(0, -0.35, 0.7), (0, -0.4, 1.8), (0, -0.3, 2.9), (0, -0.1, 3.6)], [0.86, 0.72, 0.72, 0.82], 12)
    head = U(0.35, leg, s_ball((0, 0.05, 3.75), (0.95, 1.0, 0.82)), s_ball((0, 1.25, 3.72), (0.68, 1.05, 0.4)),
             s_ball((0, 2.1, 3.78), (0.6, 0.45, 0.42)))
    jaw = U(0.3, s_ball((0, 1.0, 3.0), (0.62, 1.1, 0.24)), s_ball((0, 1.8, 2.88), (0.52, 0.4, 0.24)))
    gape = s_poly([(0.35, 3.3), (2.9, 3.66), (2.9, 2.95), (1.6, 3.05)], (1, 2))
    c.add("Body", blob(U(0.12, D(0.08, head, gape), jaw), 5200))
    # contrast toe (the snout tip) and heel (the back of the head)
    c.add("ToePatch", blob(I(0.05, grow(head, 0.035), lambda P: 1.95 - P[:, 1], lambda P: 3.52 - P[:, 2]), 700),
          blob(I(0.05, grow(head, 0.04), s_ball((0, -1.0, 3.7), 0.72), lambda P: -(head(P) + 0.35)), 700))
    c.add("Mouth", blob(I(0.05, U(0.1, s_ball((0, 0.95, 3.18), (0.5, 0.95, 0.12)), s_ball((0, 0.5, 3.3), (0.6, 0.35, 0.28)))), 500))
    for s in (-1, 1):
        for i, y in enumerate((0.95, 1.3, 1.65, 2.0)):
            x = s * (0.55 - 0.03 * i)
            c.add("Teeth", cone(0.115, 0.34, 7).rot(rx=180).at((x, y + 0.1, 3.5 + 0.035 * i)))
            if i < 3:
                c.add("Teeth", cone(0.1, 0.28, 7).at((x * 0.88, y + 0.2, 3.1 - 0.03 * i)))
        c.add("Teeth", cone(0.11, 0.32, 7).rot(rx=180).at((0.2 * s, 2.38, 3.6)))
        c.add("Scutes", ball((0.2 * s, 2.32, 4.12), (0.13, 0.13, 0.1), 10))
    for z in (1.42, 2.02, 2.6):
        back, front = (project_radial(leg, polar(a), z)[0][1] for a in (270, 90))
        r, y = (front - back) / 2, (front + back) / 2
        c.add("Stripes", lathe([(r - 0.08, -0.13), (r + 0.03, -0.14), (r + 0.06, -0.08), (r + 0.06, 0.08), (r + 0.03, 0.14), (r - 0.08, 0.13)], 32,
                               closed=True, crease=False).at((0, y, z)))
    # ribbed cuff around the bottom
    c.add("Stripes", lathe([(0.8, 0.45), (0.98, 0.42), (1.02, 0.55), (1.0, 0.85), (0.9, 0.95), (0.78, 0.9)], 48, closed=True,
                           crease=False, wobble=lambda t, z: 1 + 0.035 * np.cos(16 * t)).move(0, -0.36, 0))
    c.eyes(0.48, 0.32, 4.45, 0.44, (-0.12, 1, 0.05), pupil=26, iris=(255, 206, 60), lid="Body", lid_dir=(0.15, -0.65, 0.8), lid_angle=88)
    for i, (y, z, r) in enumerate([(-0.75, 4.35, 0.2), (-1.08, 3.75, 0.24), (-1.12, 3.1, 0.24), (-1.12, 2.45, 0.24), (-1.18, 1.8, 0.24), (-1.2, 1.2, 0.2)]):
        c.add("Scutes", cone(r, 0.42, 8).scale(0.55, 1, 1).aim((0, -1, 0.25 if i else 0.9)).at((0, y + 0.1, z)))
    c.add("Legs", blob(s_path([(0, -0.8, 0.75), (0.1, -1.6, 0.5), (0.5, -2.2, 0.35), (1.1, -2.4, 0.4)], [0.5, 0.36, 0.22, 0.08], 14), 700))
    c.add("Legs", blob(U(0.14, s_seg((0.62, -0.2, 0.75), (0.8, 0.0, 0.25), 0.34, 0.27), webbed_foot((0.82, 0.0, 0), 0.72, 0.62, T=0.15)), 800).both())
    arm = s_path([(0.65, 0.05, 2.35), (1.1, 0.4, 2.1), (1.0, 0.85, 2.25)], [0.17, 0.14, 0.12], 8)
    hand = [s_seg((1.0, 0.85, 2.25), (1.0 + dx, 1.12, 2.35 + dz), 0.1, 0.06) for dx, dz in ((-0.16, 0.05), (0.02, 0.14), (0.16, 0.0))]
    c.add("Legs", blob(U(0.08, arm, *hand), 500).both())


@character()
def BananurseKevin(c):
    c.part("Body", (255, 214, 48))
    c.part("Tips", (104, 72, 36))
    c.part("Peel", (255, 236, 130))
    c.part("Hat", (250, 252, 255), FABRIC)
    c.part("Cross", (235, 48, 60))
    c.part("Mouth", (110, 24, 40))
    c.part("Tongue", (255, 126, 146))
    c.part("Stethoscope", (52, 66, 92))
    c.part("Steel", (196, 206, 216), METAL)
    c.part("Serum", (255, 92, 200), NEON)
    c.part("Shoes", (244, 248, 252))
    path = [(0, -0.35, 0.75), (0, 0.22, 1.7), (0, 0.32, 2.8), (0, 0.0, 3.9), (0, -0.55, 4.75)]
    core = s_path(path, [0.42, 0.88, 0.98, 0.86, 0.36], 18)
    C = catmull(path, 40)

    def body(P):  # soft five-sided cross-section
        a = np.arctan2(P[:, 1] - np.interp(P[:, 2], C[:, 2], C[:, 1]), P[:, 0])
        return core(P) - 0.045 * np.cos(5 * (a - math.pi / 2))

    c.add("Body", blob(body, 3600))
    c.add("Tips", tube([(0, -0.5, 4.7), (0, -0.82, 5.05), (0, -1.0, 5.42)], [0.3, 0.19, 0.22], 7, 7), ball((0, -0.42, 0.42), (0.3, 0.3, 0.2), 12))
    # half-peeled skirt
    for a, s in ((35, 1.0), (145, 1.0), (215, 0.9), (325, 0.9), (270, 1.05)):
        d, o = polar(a), vec(0, 0.1, 0)
        c.add("Peel", tube([o + d * 0.86 + [0, 0, 1.75], o + d * 1.25 + [0, 0, 1.72], o + d * 1.62 * s + [0, 0, 1.25], o + d * 1.72 * s + [0, 0, 0.75]],
                           [0.4, 0.44, 0.36, 0.08], 10, 10, up=d, flat=0.24))
    # nurse hat
    hat = I(0.08, s_poly([(-0.72, 4.42), (0.72, 4.42), (0.98, 5.3), (0.5, 5.48), (0, 5.52), (-0.5, 5.48), (-0.98, 5.3)]),
            s_rot(s_slab(1, 0.05, 0.42), rx=-8, about=(0, 0.2, 4.4)))
    c.add("Hat", blob(U(0.06, hat, s_box((0, -0.12, 4.5), (1.62, 1.0, 0.36), 0.15)), 1000))
    c.add("Cross", rbox((0.52, 0.16, 0.17), 0.04, 2, (0, 0.54, 4.98)), rbox((0.17, 0.162, 0.52), 0.04, 2, (0, 0.54, 4.98)))
    c.eye((0.42, 0.95, 3.62), 0.42, (-0.1, 1, 0.05), pupil=30, iris=(80, 170, 235), lid="Body", lid_dir=(0.15, -0.4, 0.95), lid_angle=70)
    c.eye((-0.42, 0.95, 3.62), 0.46, (0.12, 1, 0.0), pupil=26, iris=(80, 170, 235), lid="Body", lid_dir=(-0.15, -0.6, 0.9), lid_angle=70)
    m2 = smile2(0, 3.02, 0.5, 0.3, 0.3, 0.6)
    c.add("Mouth", blob(skin(body, m2, 0.03), 520))
    c.add("Tongue", blob(skin(body, I(0.03, grow(m2, -0.03), s_ell2(0.08, 2.52, 0.26, 0.2)), 0.07), 260))
    # stethoscope
    neck = [on(body, x, 2.75 - 0.62 * (1 - (x / 0.78) ** 2)) + [0, 0.05, 0] for x in np.linspace(-0.78, 0.78, 9)]
    c.add("Stethoscope", tube([(-0.95, -0.1, 3.0), *neck, (0.95, -0.1, 3.0)], 0.065, 30, 7))
    e = neck[4]
    c.add("Stethoscope", tube([e, e + [0.05, 0.12, -0.25], e + [0.12, 0.1, -0.5]], 0.06, 8, 7))
    c.add("Steel", cylinder(0.2, 0.12, 18, 0.03).aim((0, 1, 0.1)).at(e + [0.12, 0.06, -0.6]))
    # one hand on the hip, the other holding an enormous syringe
    c.add("Body", tube([(0.85, 0.2, 2.6), (1.45, 0.2, 2.75), (1.65, 0.7, 3.05)], [0.15, 0.12, 0.13], 9, 9),
          tube([(-0.85, 0.2, 2.6), (-1.5, 0.15, 2.4), (-1.15, 0.55, 1.95)], [0.15, 0.12, 0.12], 9, 9))
    c.add("Shoes", ball((1.68, 0.78, 3.15), 0.26, 14), ball((-1.08, 0.62, 1.95), 0.22, 12))
    hold = lambda m: m.rot(ry=14).at((1.72, 0.98, 3.2))
    c.add("Serum", hold(cylinder(0.27, 0.9, 18, 0.05)))
    c.add("Steel", *[hold(m) for m in (
        cylinder(0.31, 0.12, 18, 0.03).move(0, 0, -0.08), cylinder(0.31, 0.12, 18, 0.03).move(0, 0, 0.86),
        cylinder(0.07, 0.4, 10, 0.02).move(0, 0, -0.45), cylinder(0.22, 0.09, 16, 0.03).move(0, 0, -0.5),
        cylinder(0.12, 0.2, 12, 0.03).move(0, 0, 0.95), cone(0.045, 0.75, 8, 0.3).move(0, 0, 1.1))])
    c.add("Body", tube([(0.32, -0.05, 0.95), (0.42, 0.05, 0.4)], [0.17, 0.14], 5, 10).both())
    up, sole = shoe((0.45, 0.0, 0), 0.78)
    c.add("Shoes", blob(up, 420).both())
    c.add("Cross", blob(sole, 300).both())


@character()
def PigeonBriefcase(c):
    c.part("Body", (136, 78, 42))
    c.part("Trim", (84, 46, 28))
    c.part("Brass", (244, 190, 72), METAL)
    c.part("Feathers", (146, 158, 178))
    c.part("Bars", (64, 70, 90))
    c.part("Neck", (62, 172, 140))
    c.part("Collar", (150, 90, 190))
    c.part("Beak", (74, 72, 82))
    c.part("Cere", (246, 240, 236))
    c.part("Feet", (240, 104, 104))
    c.part("Tie", (220, 48, 62), FABRIC)
    c.part("Paper", (252, 250, 240))
    zc = 2.05
    c.add("Body", rbox((2.9, 1.15, 2.1), 0.22, 4, (0, 0, zc)))
    c.add("Trim", rbox((2.98, 0.2, 2.18), 0.09, 3, (0, 0, zc)))
    for x in (-0.95, 0.95):
        c.add("Trim", rbox((0.26, 1.24, 2.17), 0.07, 2, (x, 0, zc)))
        c.add("Brass", rbox((0.4, 0.14, 0.34), 0.05, 2, (x, 0.65, zc + 0.52)), rbox((0.2, 0.12, 0.2), 0.04, 2, (x, 0.74, zc + 0.46)))
        c.add("Trim", tube([(x, 0, 3.05), (x * 1.03, 0, 3.4), (x * 0.74, 0.0, 3.62)], 0.12, 8, 8))
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (-1, 1):
                c.add("Brass", ball((x * 1.31, y * 0.44, zc + z * 0.91), 0.23, 10))
    # papers bursting out of the lid seam
    c.add("Paper", box((0.7, 0.03, 0.8)).rot(ry=-24).at((-1.15, 0.13, 3.08)), box((0.6, 0.03, 0.75)).rot(ry=20).at((1.2, -0.13, 3.05)))
    neck = s_path([(0, -0.05, 3.0), (0, 0.0, 3.6), (0, 0.08, 4.2)], [0.62, 0.5, 0.46], 10)
    c.add("Neck", blob(I(0.04, neck, s_slab(2, 2.9, 4.15)), 1200))
    c.add("Collar", lathe([(0.5, 3.02), (0.68, 2.98), (0.76, 3.1), (0.72, 3.24), (0.5, 3.3)], 30, closed=True, crease=False,
                          wobble=lambda t, z: 1 + 0.05 * np.cos(10 * t)))
    c.add("Feathers", blob(U(0.2, s_ball((0, 0.12, 4.45), (0.66, 0.68, 0.6)), s_ball((0, 0.4, 4.32), 0.45)), 1300))
    c.add("Feathers", *[tube([(x * 0.4, 0.05, 5.0), (x, -0.12, 5.2), (x * 1.8, -0.35, 5.28)], [0.09, 0.07, 0.03], 6, 6) for x in (-0.14, 0, 0.14)])
    c.add("Beak", blob(s_path([(0, 0.7, 4.32), (0, 1.15, 4.28), (0, 1.36, 4.08)], [0.2, 0.15, 0.05], 8), 360),
          blob(s_path([(0, 0.7, 4.12), (0, 1.1, 4.02)], [0.15, 0.06], 5), 200))
    c.add("Cere", ball((0.11, 0.92, 4.47), (0.13, 0.17, 0.11), 12).both())
    c.eye((0.52, 0.42, 4.6), 0.35, (0.55, 1, 0.25), pupil=22, iris=(255, 128, 30))
    c.eye((-0.52, 0.42, 4.6), 0.35, (-0.5, 1, -0.3), pupil=22, iris=(255, 128, 30))
    # wings: stacked feather lobes, hands-on-hips attitude
    lobes = [s_ball((1.62, -0.05, 2.65), (0.24, 0.52, 0.55))]
    for i, (y, z) in enumerate([(0.35, 1.6), (-0.1, 1.3), (-0.6, 1.2)]):
        lobes.append(s_seg((1.66, 0.12 - 0.12 * i, 2.55), (1.95 + 0.05 * i, y, z), 0.27, 0.17))
    wing = U(0.09, *lobes)
    c.add("Feathers", blob(wing, 1500).both())
    for lo, hi in ((1.52, 1.68), (1.95, 2.12)):
        c.add("Bars", blob(I(0.03, grow(wing, 0.045), s_slab(2, lo, hi)), 460).both())
    for x in (-0.55, 0, 0.55):
        c.add("Feathers" if x else "Bars", tube([(x * 0.5, -0.5, 1.6), (x * 0.9, -1.1, 1.75), (x * 1.3, -1.75, 2.0)], [0.2, 0.27, 0.16], 8, 8, flat=0.35))
    hang = lambda poly, h: extrude(poly, h, 0.04).rot(rx=90, rz=180)
    c.add("Tie", hang([(-0.17, 0.16), (0.17, 0.16), (0.11, -0.16), (-0.11, -0.16)], 0.16).at((0, 0.62, 2.98)),
          hang([(-0.11, 0.6), (0.11, 0.6), (0.27, -0.5), (0, -0.82), (-0.27, -0.5)], 0.12).at((0, 0.6, 2.25)))
    foot = U(0.05, s_seg((0.62, 0, 1.1), (0.62, 0.0, 0.18), 0.12, 0.1), s_seg((0.62, 0, 0.13), (0.62, -0.45, 0.09), 0.1, 0.07),
             *[s_seg((0.62, 0, 0.14), (0.62 + dx, dy, 0.09), 0.11, 0.075) for dx, dy in ((-0.38, 0.6), (0, 0.78), (0.38, 0.6))])
    c.add("Feet", blob(foot, 800).both())


# --------------------------------------------------------------------------------------------
# Rare
# --------------------------------------------------------------------------------------------
@character()
def Noodlephant(c):
    c.part("Body", (150, 164, 190))
    c.part("EarPink", (246, 164, 176))
    c.part("Bowl", (214, 44, 48))
    c.part("BowlTrim", (252, 246, 232))
    c.part("Broth", (226, 132, 48))
    c.part("Noodles", (255, 222, 126))
    c.part("EggWhite", (255, 253, 246))
    c.part("Yolk", (255, 160, 36))
    c.part("Greens", (76, 178, 78))
    c.part("Chopsticks", (150, 92, 52), WOOD)
    prof = smooth_profile([(0, 0.85), (0.9, 0.86), (1.55, 1.25), (1.95, 1.95), (2.02, 2.3)], 14)
    c.add("Bowl", lathe([*prof, (1.9, 2.3), (1.8, 1.95), (1.6, 1.8), (0, 1.8)], 40, crease=False))
    c.add("BowlTrim", torus(1.96, 0.1, 40, 8).move(0, 0, 2.3), torus(1.0, 0.11, 32, 8).move(0, 0, 0.88))
    c.add("BowlTrim", loop([polar(15 * i, *((1.93, 1.72), (1.99, 2.06))[i % 2]) for i in range(24)], 0.045, 96, 6))  # zig-zag border
    c.add("Broth", cylinder(1.86, 0.2, 40, 0.03).move(0, 0, 1.92))
    head = U(0.35, s_ball((0, -0.05, 3.45), (1.12, 0.98, 1.05)), s_ball((0, -0.25, 2.4), (1.05, 0.95, 0.8)), s_mirror(s_ball((0.42, 0.55, 3.05), 0.42)))
    c.add("Body", blob(head, 2300))
    turn = lambda f: s_rot(f, rz=18, about=(1.0, -0.3, 3.5))
    c.add("Body", blob(I(0.16, turn(s_ball((1.75, -0.35, 3.5), (0.95, 0.5, 1.05))), turn(s_slab(1, -0.5, -0.22))), 1000).both())
    c.add("EarPink", blob(I(0.08, turn(s_ball((1.78, -0.35, 3.48), (0.7, 0.5, 0.8))), turn(s_slab(1, -0.4, -0.17))), 600).both())
    # trunk: a twisted bundle of noodles that curls up at the end
    trunk = catmull([(0, 0.85, 3.2), (0, 1.55, 3.05), (0, 2.0, 2.55), (0, 2.45, 2.2), (0, 2.95, 2.45), (0, 2.95, 2.95)], 40)
    T, N, B = g._frames(trunk, (1, 0, 0))
    s = np.linspace(0, 1, 40)
    for k in range(7):
        a = k / 6 * TAU + s * 7
        r = 0 * s if k == 6 else 0.27 - 0.1 * s
        P = trunk + (np.cos(a) * r)[:, None] * N + (np.sin(a) * r)[:, None] * B
        if k < 6:  # frayed end
            P[-6:] += np.linspace(0, 0.16, 6)[:, None] * (math.cos(a[-1]) * N[-1] + math.sin(a[-1]) * B[-1])
        c.add("Noodles", tube(P, [0.15, 0.13, 0.1], 26, 7, cap=1))
    # noodles in the broth, a few slopping over the rim
    rng = np.random.default_rng(7)
    for k in range(9):
        A = k / 9 * TAU + 0.2 + np.linspace(0, 1.5, 6)
        R = 1.5 + 0.22 * np.sin(np.arange(6) * 1.9 + k)
        c.add("Noodles", tube(np.column_stack([R * np.cos(A), R * np.sin(A), 2.13 + 0.09 * rng.random(6)]), 0.1, 14, 6, cap=1))
    for a, L in ((32, 1.2), (126, 0.9), (141, 1.35), (246, 1.0)):
        d = polar(a)
        c.add("Noodles", tube([d * 1.5 + [0, 0, 2.15], d * 1.95 + [0, 0, 2.47], d * 2.13 + [0, 0, 2.1], d * (2.13 - 0.12 * L) + [0, 0, 2.35 - L]], 0.1, 12, 6, cap=1))
    # toppings: half an egg, fish cake with a pink swirl, spring onion rings
    c.add("EggWhite", blob(I(0.06, s_ball((1.2, 1.05, 2.3), (0.46, 0.4, 0.36)), lambda P: P[:, 2] - 2.42), 360))
    c.add("Yolk", ball((1.2, 1.05, 2.4), (0.23, 0.21, 0.12), 14))
    c.add("EggWhite", cylinder(0.4, 0.13, 20, 0.04).rot(rx=-38, rz=20).at((-1.25, 1.0, 2.3)))
    swirl = [(math.cos(t) * t * 0.042, math.sin(t) * t * 0.042, 0.14) for t in np.linspace(0.6, 7, 12)]
    c.add("EarPink", tube(swirl, 0.035, 26, 5, cap=1).rot(rx=-38, rz=20).at((-1.25, 1.0, 2.3)))
    for x, y in ((0.75, 1.5), (-0.6, 1.55), (1.6, 0.3), (-1.6, 0.35), (0.95, -1.35), (-1.0, -1.3)):
        c.add("Greens", torus(0.12, 0.045, 12, 6).rot(rx=20 * x, ry=15).at((x, y, 2.28)))
    c.add("BowlTrim", tube([(0.42, 0.8, 2.95), (0.6, 1.2, 2.75), (0.62, 1.5, 2.95)], [0.13, 0.1, 0.03], 8, 8).both())  # tusks
    for x, r in ((0.35, 13), (0.7, 20)):
        c.add("Chopsticks", cylinder(0.075, 2.2, 8, 0.02, 0.055).rot(ry=r, rx=14).at((x, -0.45, 3.7)))
    c.eyes(0.46, 0.68, 3.75, 0.42, (-0.08, 1, -0.12), pupil=30, iris=(120, 82, 52), lid="Body", lid_dir=(0.3, -0.35, 0.95), lid_angle=66)
    for y in (0.55, -0.65):
        c.add("Body", cylinder(0.42, 1.0, 18, 0.1, 0.46).at((0.8, y, 0)).both())
        for d in (-0.22, 0, 0.22):
            c.add("BowlTrim", ball((0.8 + d, y + 0.38 - abs(d) * 0.4, 0.12), (0.1, 0.07, 0.11), 8).both())
    c.add("Body", tube([(0, -1.4, 1.35), (0.1, -2.0, 1.45), (0.25, -2.35, 1.1)], [0.1, 0.07, 0.06], 8, 7), ball((0.27, -2.38, 1.02), (0.12, 0.12, 0.18), 10))


@character()
def ToiletTurtle(c):
    c.part("Body", (104, 186, 92))
    c.part("Belly", (236, 222, 150))
    c.part("Porcelain", (244, 248, 252))
    c.part("Seat", (146, 214, 232))
    c.part("Water", (70, 180, 250), NEON)
    c.part("Chrome", (200, 210, 220), METAL)
    c.part("Mouth", (110, 30, 46))
    c.part("Paper", (255, 252, 244), FABRIC)
    c.part("Tube", (190, 146, 100))
    torso = U(0.4, s_ball((0, -0.1, 1.25), (1.35, 1.6, 0.62)), s_path([(0, 1.1, 1.4), (0, 1.7, 1.95), (0, 1.85, 2.6)], [0.55, 0.48, 0.5], 8))
    head = U(0.25, s_ball((0, 1.95, 2.95), (0.82, 0.85, 0.7)), s_ball((0, 2.35, 2.72), (0.68, 0.6, 0.42)))
    legs = s_mirror(U(0.2, s_seg((1.0, 0.95, 1.1), (1.35, 1.2, 0.35), 0.42, 0.4), s_seg((1.0, -1.1, 1.1), (1.3, -1.3, 0.35), 0.42, 0.4)))
    legs = I(0.1, legs, lambda P: -P[:, 2])
    body = U(0.25, torso, head, legs, s_seg((0, -1.5, 1.2), (0, -2.1, 0.95), 0.25, 0.08))
    c.add("Body", blob(body, 5000))
    c.add("Belly", blob(skin(body, s_ell2(0, 1.35, 0.72, 0.62), 0.04), 500))
    for y in (1.52, -1.0):
        for d in (-0.24, 0, 0.24):
            c.add("Belly", ball((1.37 + d, y + 0.08 - abs(d) * 0.4, 0.14), (0.12, 0.12, 0.13), 9).both())
    # the shell: toilet bowl, seat, water, tank, open lid, flush lever
    c.add("Porcelain", lathe([(0, 1.35), (1.1, 1.38), (1.25, 1.55), (1.16, 1.75), (1.22, 2.05), (1.5, 2.45), (1.56, 2.62), (1.5, 2.72), (1.18, 2.72),
                              (1.08, 2.5), (0.7, 2.15), (0, 2.05)], 36, crease=False).scale(0.95, 1.08, 1).move(0, -0.25))
    c.add("Seat", torus(1.3, 0.2, 36, 8, 0.5).scale(0.95, 1.08, 1).move(0, -0.25, 2.8))
    c.add("Water", cylinder(1.0, 0.1, 28, 0.03).scale(0.95, 1.08, 1).move(0, -0.25, 2.36))
    c.add("Porcelain", rbox((2.3, 0.85, 1.55), 0.16, 3, (0, -1.95, 3.25)), rbox((2.5, 1.02, 0.26), 0.11, 3, (0, -1.95, 4.12)))
    c.add("Seat", cylinder(1.36, 0.17, 32, 0.06).scale(0.95, 1.08, 1).rot(rx=80).at((0, -1.32, 4.1)))
    c.add("Chrome", ball((0.8, -1.5, 3.72), 0.13, 12), tube([(0.8, -1.42, 3.72), (0.55, -1.36, 3.7), (0.3, -1.36, 3.62)], [0.06, 0.08], 6, 8),
          cylinder(0.24, 0.1, 18, 0.03).at((0, -1.95, 4.24)))
    c.add("Chrome", *[ball((1.17, -0.3 + dy, 1.62), 0.11, 9).both() for dy in (-0.5, 0.5)])
    # loo roll worn as a hat, one end trailing
    wear = lambda m: m.rot(ry=-12).at((0.1, 1.8, 3.55))
    c.add("Paper", wear(lathe([(0.17, 0), (0.44, 0), (0.46, 0.03), (0.46, 0.57), (0.44, 0.6), (0.17, 0.6)], 28, closed=True)))
    c.add("Tube", wear(lathe([(0.12, -0.02), (0.18, -0.02), (0.18, 0.62), (0.12, 0.62)], 20, closed=True)))
    c.add("Paper", tube([(-0.4, 1.8, 4.05), (-0.62, 1.8, 3.9), (-0.95, 1.75, 3.4), (-0.95, 1.7, 2.8), (-1.15, 1.75, 2.3)], 0.24, 16, 8, up=(1, 0, 0), flat=0.1, cap=1))
    c.eyes(0.42, 2.45, 3.3, 0.4, (-0.1, 1, 0.1), pupil=27, lid="Body", lid_dir=(0.1, -0.35, 0.95), lid_angle=80)
    c.add("Mouth", blob(skin(body, smile2(0, 2.8, 0.46, 0.24, 0.28, 0.5), 0.03), 600))
    c.add("Mouth", ball((0.13, 2.95, 2.86), 0.045, 6).both())


@character()
def CactoBoxer(c):
    c.part("Body", (66, 164, 84))
    c.part("Spines", (250, 240, 190))
    c.part("Gloves", (226, 36, 48))
    c.part("Cuffs", (250, 250, 250))
    c.part("Flower", (255, 104, 176))
    c.part("Shorts", (40, 76, 200), FABRIC)
    c.part("Gold", (255, 200, 60), METAL)
    c.part("Mouth", (92, 20, 34))
    c.part("Mouthguard", (120, 226, 255))
    c.part("Brows", (24, 78, 44))
    ribs = 12
    core = s_path([(0, 0, 1.45), (0, 0, 2.4), (0, 0, 3.35)], [0.98, 1.08, 1.0], 6)

    def body(P):
        a = np.arctan2(P[:, 1], P[:, 0])
        return core(P) - 0.075 * np.cos(ribs * a) * np.clip(np.hypot(P[:, 0], P[:, 1]) / 0.6, 0, 1)

    c.add("Body", blob(body, 4600))
    for k in range(ribs):
        d = polar(k * 360 / ribs)
        for z, r, tilt in ((2.25, 1.12, 0.1), (2.75, 1.12, 0.1), (3.25, 1.12, 0.1), (3.75, 1.0, 0.5), (4.12, 0.7, 1.2)):
            if d[1] > 0.45 and 2.3 < z < 4.0:
                continue  # keep the face clear
            for t in (-0.35, 0.35):
                c.add("Spines", cone(0.035, 0.3, 4, 0.2).aim(d + [0, 0, tilt] + t * vec(-d[1], d[0], 0.6)).at(d * (r - 0.03) + [0, 0, z]))
    for k in range(6):
        c.add("Flower", ball((0, 0.3, 0), (0.17, 0.27, 0.07), 10).rot(rx=28).rot(rz=60 * k).at((0.3, 0.1, 4.42)))
    c.add("Gold", ball((0.3, 0.1, 4.47), (0.16, 0.16, 0.13), 12))
    # guard up: one glove forward, one cocked back
    for s, el, gl in ((1, (1.9, 0.35, 2.35), (1.55, 1.25, 3.05)), (-1, (1.95, 0.1, 2.4), (1.95, 0.8, 3.65))):
        el, gl = vec(*el), vec(*gl)
        d = unit(gl - el)
        bits = [("Body", tube([(0.9, 0, 2.6), (1.45, 0.1, 2.35), el, el * 0.4 + gl * 0.6 + [0.05, -0.05, -0.05], gl], [0.36, 0.36, 0.35, 0.31], 16, 20,
                              wobble=lambda t, a: 1 + 0.07 * np.cos(8 * a))),
                ("Gloves", blob(U(0.2, s_ball(gl + d * 0.35, 0.6), s_ball(gl + d * 0.55 + [0, 0.2, 0], 0.5),
                                  s_seg(gl + d * 0.2 + [-0.42, 0.1, 0.1], gl + d * 0.6 + [-0.5, 0.2, 0.15], 0.2)), 800)),
                ("Cuffs", cylinder(0.43, 0.36, 22, 0.1, 0.47).aim(d).at(gl - d * 0.32))]
        bits += [("Spines", cone(0.035, 0.26, 4, 0.2).aim(v).at(el + unit(v) * 0.32)) for v in ((1, 0, -0.4), (0.8, 0, 0.7), (0.3, -1, 0), (0.5, 0.2, -1))]
        for n, m in bits:
            c.add(n, m if s > 0 else m.mirror())
    # shorts, champion belt, boots
    c.add("Shorts", blob(U(0.12, I(0.08, grow(core, 0.13), s_slab(2, 0.5, 1.75)),
                           s_mirror(I(0.06, s_seg((0.5, 0, 1.3), (0.6, 0.05, 0.6), 0.5, 0.58), s_slab(2, 0.62, 1.6)))), 1500))
    c.add("Cuffs", lathe([(1.1, 1.66), (1.22, 1.66), (1.24, 1.8), (1.22, 1.96), (1.1, 1.96)], 36, closed=True, crease=False))
    c.add("Gold", cylinder(0.42, 0.14, 24, 0.05).aim((0, 1, 0)).at((0, 1.17, 1.8)), rbox((0.3, 0.12, 0.32), 0.04, 2).rot(rz=-27).at((0.56, 1.08, 1.8)).both())
    c.add("Gloves", star(0.27, 0.12, 0.1, 5, 0.03).aim((0, 1, 0)).at((0, 1.27, 1.8)))
    c.add("Body", tube([(0.58, 0.0, 0.8), (0.6, 0.05, 0.35)], 0.3, 4, 12).both())
    up, sole = shoe((0.62, -0.05, 0), 0.98)
    c.add("Gloves", blob(up, 480).both())
    c.add("Cuffs", blob(sole, 300).both())
    # fierce brows, gritted mouthguard grin
    c.eyes(0.4, 0.86, 3.35, 0.42, (-0.12, 1, 0), pupil=26, lid="Body", lid_dir=(-0.35, -0.2, 0.95), lid_angle=62)
    c.add("Brows", tube([(0.1, 1.28, 3.62), (0.45, 1.22, 3.82), (0.86, 0.92, 4.0)], [0.1, 0.14, 0.07], 8, 8).both())
    m2 = smile2(0, 2.8, 0.55, 0.36, 0.08, 0.6)
    c.add("Mouth", blob(skin(body, m2, 0.05), 640))
    c.add("Mouthguard", blob(skin(body, grow(m2, -0.07), 0.1), 480))


# --------------------------------------------------------------------------------------------
# Epic
# --------------------------------------------------------------------------------------------
def waffle_plate(c, R, T=0.2, cells=5):
    """Round waffle in the X/Z plane as one SDF: disc with a rim and a real grid of pockets."""
    c = np.asarray(c, float)
    p = 2 * R / cells

    def f(P):
        q = P - c
        r = np.hypot(q[:, 0], q[:, 2])
        u = np.abs((q[:, 0] / p + 0.5) % 1 - 0.5) * p
        v = np.abs((q[:, 2] / p + 0.5) % 1 - 0.5) * p
        pocket = np.maximum(np.maximum(u, v) - p * 0.33, r - R * 0.86)  # negative inside a pocket
        dent = np.clip(-pocket / (p * 0.12), 0, 1) * T * 0.5
        dr, dy = r - (R - T * 0.4), np.abs(q[:, 1]) - T * 0.5 + dent
        return np.hypot(np.maximum(dr, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dr, dy), 0) - T * 0.4

    return f


@character()
def SirWafflesaurus(c):
    c.part("Body", (222, 146, 62))
    c.part("Waffle", (244, 184, 92))
    c.part("Butter", (255, 232, 104))
    c.part("Syrup", (112, 50, 18))
    c.part("Belly", (255, 222, 156))
    c.part("Mouth", (150, 34, 50))
    c.part("Teeth", (255, 253, 240))
    c.part("Fork", (204, 212, 222), METAL)
    c.part("Gems", (255, 60, 96), NEON)
    torso = s_path([(0, -0.35, 1.45), (0, 0.0, 2.1), (0, 0.15, 2.9)], [0.95, 0.88, 0.6], 8)
    head = U(0.3, s_ball((0, 0.3, 3.55), (0.86, 0.85, 0.72)), s_ball((0, 1.1, 3.5), (0.72, 0.85, 0.5)), s_ball((0, 1.05, 3.12), (0.62, 0.75, 0.3)))
    tail = s_path([(0, -0.8, 1.35), (0, -1.6, 0.95), (0.25, -2.3, 0.7), (0.8, -2.75, 0.85)], [0.75, 0.5, 0.3, 0.1], 14)
    legs = s_mirror(U(0.2, s_ball((0.85, -0.2, 1.2), (0.52, 0.65, 0.68)), s_seg((0.92, -0.25, 0.8), (0.95, -0.1, 0.25), 0.36, 0.28),
                      s_ball((0.95, 0.2, 0.2), (0.4, 0.62, 0.22))))
    base = U(0.3, torso, head, tail, I(0.06, legs, lambda P: -P[:, 2]))

    def body(P):  # waffle-iron pockets pressed into the flanks
        p = 0.42
        u = np.abs((P[:, 1] / p) % 1 - 0.5) * 2
        v = np.abs((P[:, 2] / p) % 1 - 0.5) * 2
        press = np.clip((0.62 - np.maximum(u, v)) * 5, 0, 1)
        side = np.clip((np.abs(P[:, 0]) - 0.45) * 4, 0, 1) * np.clip((2.75 - P[:, 2]) * 3, 0, 1) * np.clip((P[:, 2] - 0.7) * 3, 0, 1)
        return base(P) + 0.09 * press * side

    c.add("Body", blob(body, 6000))
    c.add("Belly", blob(skin(base, s_ell2(0, 1.95, 0.6, 0.85), 0.05), 420))
    c.add("Belly", *[ball((0.95 + d, 0.72 - abs(d) * 0.5, 0.13), (0.12, 0.17, 0.12), 8).both() for d in (-0.24, 0, 0.24)])
    # round waffle neck frill, tilted back
    c.add("Waffle", blob(s_rot(waffle_plate((0, -0.3, 3.75), 1.4, 0.28, 5), rx=8, about=(0, -0.3, 3.75)), 3400))
    c.add("Syrup", blob(U(0.12, s_ball((0.0, 1.35, 3.98), (0.42, 0.42, 0.1)), s_seg((0.38, 1.3, 3.95), (0.68, 1.35, 3.55), 0.1, 0.09), s_ball((0.7, 1.36, 3.42), 0.12),
                          s_seg((-0.3, 1.45, 3.95), (-0.62, 1.55, 3.7), 0.09, 0.09), s_seg((0.1, 1.6, 3.95), (0.12, 1.95, 3.6), 0.1, 0.09)), 560))
    # butter crown, already melting
    c.add("Butter", lathe([(0.42, 0), (0.62, 0), (0.66, 0.1), (0.62, 0.34), (0.5, 0.36), (0.42, 0.3)], 32, closed=True, crease=False).at((0, 0.25, 4.15)))
    for k in range(6):
        d = polar(60 * k + 90)
        p = d * 0.56 + [0, 0.25, 4.42]
        c.add("Butter", cone(0.21, 0.5, 8).at(p), ball(p + [0, 0, 0.52], 0.085, 8))
        c.add("Gems", ball(d * 0.65 + [0, 0.25, 4.32], 0.075, 8))
    c.add("Butter", blob(U(0.1, s_ball((0.3, 0.85, 4.18), (0.2, 0.12, 0.14)), s_seg((0.3, 0.9, 4.15), (0.32, 1.02, 3.95), 0.09, 0.1)), 160))
    c.eyes(0.5, 0.72, 3.92, 0.38, (-0.05, 1, 0.0), pupil=27, iris=(120, 200, 80), lid="Body", lid_dir=(-0.3, -0.35, 0.9), lid_angle=68)
    c.add("Mouth", blob(skin(base, smile2(0, 3.42, 0.6, 0.12, 0.12, 0.5), 0.02), 360))
    c.add("Teeth", *teeth_row((-0.45, -0.22, 0, 0.22, 0.45), base, 3.38, 0.085, 0.22))
    c.add("Mouth", ball((0.24, 1.82, 3.72), (0.07, 0.08, 0.06), 8).both())
    # tiny arms, one of them wielding a fork lance
    c.add("Body", tube([(0.6, 0.35, 2.6), (0.95, 0.7, 2.45), (0.95, 1.0, 2.6)], [0.17, 0.13, 0.13], 8, 9).both())
    fk = [cylinder(0.075, 2.5, 10, 0.03).move(0, 0, -1.2), rbox((0.62, 0.12, 0.2), 0.05, 2, (0, 0, 1.38))]
    fk += [tube([(x, 0, 1.4), (x, 0.04, 1.75), (x, -0.02, 2.05)], [0.065, 0.06, 0.035], 5, 7) for x in (-0.25, 0, 0.25)]
    c.add("Fork", *[m.rot(ry=10, rx=-8).at((1.0, 1.08, 2.62)) for m in fk])


@character()
def MicrowaveMoose(c):
    c.part("Body", (206, 212, 220))
    c.part("Fur", (124, 78, 48))
    c.part("Muzzle", (172, 118, 78))
    c.part("Antlers", (232, 200, 150))
    c.part("Door", (44, 48, 60))
    c.part("Window", (255, 176, 64), NEON)
    c.part("Display", (70, 255, 150), NEON)
    c.part("Buttons", (246, 248, 250))
    c.part("Hooves", (48, 36, 34))
    c.part("Cord", (34, 34, 42))
    zc = 2.75
    c.add("Body", rbox((3.2, 1.9, 2.0), 0.2, 4, (0, -0.1, zc)))
    c.add("Door", rbox((2.2, 0.16, 1.72), 0.07, 3, (0.4, 0.88, zc)))
    c.add("Window", rbox((1.78, 0.1, 1.3), 0.045, 2, (0.4, 0.95, zc)))
    c.add("Body", tube([(-0.62, 0.95, zc - 0.6), (-0.62, 1.16, zc - 0.5), (-0.62, 1.16, zc + 0.5), (-0.62, 0.95, zc + 0.6)], 0.075, 12, 8))
    c.add("Door", rbox((0.62, 0.1, 0.3), 0.04, 2, (-1.15, 0.86, zc + 0.62)))
    # seven-segment clock; seen from the front +X is on the left, so digits run towards -X
    digits = {"2": "abged", "3": "abgcd", "4": "fgbc"}
    pos = {"a": (0, 1, 1), "b": (-1, 0.5, 0), "c": (-1, -0.5, 0), "d": (0, -1, 1), "e": (1, -0.5, 0), "f": (1, 0.5, 0), "g": (0, 0, 1)}
    for ch, cx in (("3", 0.2), ("4", -0.03), ("2", -0.2)):
        for s in digits[ch]:
            x, z, flat = pos[s]
            c.add("Display", box((0.1, 0.03, 0.026) if flat else (0.026, 0.03, 0.09), (-1.15 + cx + x * 0.05, 0.92, zc + 0.62 + z * 0.1)))
    c.add("Display", *[rbox((0.03, 0.03, 0.03), 0.01, 1, (-1.065, 0.92, zc + 0.62 + d)) for d in (-0.04, 0.05)])
    for r in range(3):
        for k in range(3):
            c.add("Buttons", rbox((0.14, 0.1, 0.12), 0.03, 1, (-1.15 + (k - 1) * 0.19, 0.88, zc + 0.24 - r * 0.2)))
    c.add("Window", cylinder(0.2, 0.12, 18, 0.04).aim((0, 1, 0)).at((-1.15, 0.84, zc - 0.62)))
    c.add("Door", *[box((0.05, 0.9, 0.07), (1.6, -0.3, zc + z)).both() for z in (0.1, 0.3, 0.5)])  # vents
    # eyes on the window, moose muzzle over the bottom edge
    for s in (1, -1):
        c.eye((0.4 + s * 0.42, 1.0, zc + 0.36), 0.42, (-0.12 * s, 1, -0.05), pupil=28, lid="Fur", lid_dir=(0.1 * s, -0.25, 1), lid_angle=66)
    mz = U(0.3, s_ball((0.4, 1.25, zc - 0.5), (0.66, 0.5, 0.36)), s_ball((0.4, 1.55, zc - 0.68), (0.78, 0.45, 0.42)))
    c.add("Muzzle", blob(mz, 900))
    c.add("Hooves", *[ball(on(mz, 0.4 + s * 0.3, zc - 0.48) - [0, 0.03, 0], (0.13, 0.07, 0.09), 10) for s in (1, -1)])
    c.add("Hooves", grin_line(mz, 0.4, zc - 0.76, 0.42, 0.12))
    c.add("Fur", blob(U(0.1, *[s_seg((0.4 + x, 1.25, zc - 0.95), (0.4 + x * 1.2, 1.3, zc - 1.35 - (0.2 if x == 0 else 0)), 0.16, 0.05) for x in (-0.2, 0, 0.2)]), 260))
    # fur tuft, ears, palmate antlers
    c.add("Fur", blob(U(0.12, *[s_seg((x, 0.1, zc + 0.95), (x * 1.7 + 0.1, 0.25, zc + 1.42 - abs(x) * 0.5), 0.22, 0.05) for x in (-0.4, -0.15, 0.12, 0.38)]), 420))
    c.add("Fur", tube([(1.35, 0.1, zc + 0.75), (1.85, 0.15, zc + 0.8), (2.25, 0.2, zc + 0.62)], [0.14, 0.24, 0.07], 8, 9, flat=0.5).both())
    pc = vec(2.05, -0.15, zc + 1.72)
    palm = [s_path([(0.85, -0.15, zc + 0.9), (1.2, -0.15, zc + 1.3), (1.7, -0.15, zc + 1.45)], [0.17, 0.17, 0.2], 6), s_ball(pc, (0.72, 0.17, 0.42)),
            s_seg((1.3, -0.1, zc + 1.35), (1.25, 0.45, zc + 1.75), 0.13, 0.06)]
    for x, z in ((1.35, 2.3), (1.8, 2.55), (2.35, 2.55), (2.8, 2.3), (3.02, 1.85)):
        tip = vec(x, 0.0, zc + z)
        palm.append(s_seg((pc + tip) / 2, tip, 0.17, 0.08))
    c.add("Antlers", blob(U(0.16, *palm), 1300).both())
    for x, y in ((1.05, 0.45), (1.05, -0.65)):
        c.add("Fur", tube([(x, y, 1.9), (x * 1.04, y, 1.2), (x, y + 0.03, 0.4)], [0.33, 0.2, 0.18], 8, 10).both(), ball((x * 1.04, y, 1.1), 0.24, 10).both())
        c.add("Hooves", cylinder(0.29, 0.42, 14, 0.07, 0.21).at((x, y + 0.05, 0)).both())
    # power cord tail with a plug
    end, d = vec(0.35, -2.2, 2.65), vec(0.7, -0.4, 0.6)
    c.add("Cord", tube([(0, -1.0, 2.2), (0.1, -1.5, 2.3), (0.5, -1.85, 1.9), (0.2, -2.05, 1.5), (-0.3, -1.9, 1.75), (-0.1, -2.0, 2.3), end], 0.075, 36, 7),
          cylinder(0.17, 0.36, 12, 0.05, 0.13).aim(d).at(end))
    c.add("Body", *[box((0.05, 0.1, 0.24), (x, 0, 0.46)).aim(d).at(end) for x in (-0.07, 0.07)])


@character()
def DiscoShrimp(c):
    c.part("Body", (255, 132, 104))
    c.part("Bands", (255, 196, 168))
    c.part("BallCore", (60, 62, 84), METAL)
    c.part("TileSilver", (226, 234, 246), METAL)
    c.part("TilePink", (255, 84, 200), NEON)
    c.part("TileCyan", (80, 226, 255), NEON)
    c.part("Sneakers", (250, 250, 252))
    c.part("Soles", (90, 60, 230))
    c.part("Mouth", (96, 20, 60))
    path = [(0, 0.35, 3.3), (0, 0.05, 2.75), (0, -0.4, 2.1), (0, -0.55, 1.45), (0, -1.0, 0.95), (0, -1.65, 0.95), (0, -2.05, 1.4)]
    rad = [0.62, 0.86, 0.9, 0.78, 0.6, 0.42, 0.26]
    # overlapping shell plates: the radius swells, then steps in at every segment
    c.add("Body", tube(path, rad, 64, 22, wobble=lambda s, th: 1.07 - 0.17 * ((s * 8.0) % 1.0) ** 2.2))
    C = catmull(path, 65)
    T, N, B = g._frames(C, (0, 0, 1))
    for i in range(8, 60, 8):
        R = np.interp(i / 64, np.linspace(0, 1, 7), rad)
        c.add("Bands", torus(R * 1.04, 0.065, 28, 6).aim(T[i]).at(C[i]))
    for a in (-55, -20, 20, 55):  # tail fan
        d = vec(math.sin(math.radians(a)), -0.35, math.cos(math.radians(a)))
        p = vec(0, -2.1, 1.5)
        c.add("Body" if abs(a) > 30 else "Bands", tube([p, p + d * 0.5, p + d], [0.12, 0.3, 0.16], 8, 9, up=(0, 1, 0.3), flat=0.3))
    # disco ball head made of separate mirror tiles
    hc, R, rows = vec(0, 0.45, 4.15), 0.98, 13
    c.add("BallCore", ball(hc, R * 0.95, 28))
    rng = np.random.default_rng(3)
    sph = lambda p, t: polar(p, math.cos(math.radians(t)), math.sin(math.radians(t)))
    for i in range(rows):
        t0, t1 = (-90 + 180 * (i + e) / rows for e in (0.07, 0.93))
        n = max(4, round(24 * math.cos(math.radians((t0 + t1) / 2))))
        for j in range(n):
            p0, p1 = (360 * (j + e) / n + 13 * (i % 2) for e in (0.07, 0.93))
            q = np.array([sph(p0, t0), sph(p1, t0), sph(p1, t1), sph(p0, t1)])
            tile = Mesh(np.vstack([q * R * 0.93, q * R]) + hc, [[4, 5, 6, 7], [0, 3, 2, 1], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]])
            u = rng.random()
            c.add("TileSilver" if u < 0.7 else "TilePink" if u < 0.85 else "TileCyan", tile)
    c.add("BallCore", cylinder(0.24, 0.24, 16, 0.05).at(hc + [0, 0, R * 0.93]), torus(0.11, 0.035, 14, 6).rot(rx=90).at(hc + [0, 0, R + 0.32]))
    c.eyes(0.45, 1.42, 4.35, 0.42, (-0.12, 1, 0.05), pupil=29, iris=(130, 90, 255), lid="Body", lid_dir=(0.2, -0.4, 0.95), lid_angle=70)
    c.add("Mouth", blob(s_path([(-0.38, 1.28, 3.78), (0, 1.36, 3.62), (0.38, 1.28, 3.78)], 0.085, 8), 260))
    c.add("Body", tube([(0.3, 1.3, 3.6), (0.7, 1.9, 3.7), (1.35, 1.9, 4.4), (1.75, 1.4, 4.75)], [0.07, 0.055, 0.03], 18, 6).both())  # feelers
    # arms striking a pose, each ending in a pincer
    c.add("Body", tube([(0.65, 0.3, 2.8), (1.3, 0.4, 2.9), (1.7, 0.45, 3.65)], [0.16, 0.12, 0.13], 10, 9),
          tube([(-0.65, 0.3, 2.8), (-1.3, 0.35, 2.45), (-1.75, 0.6, 1.95)], [0.16, 0.12, 0.13], 10, 9))
    for p, d in ((vec(1.72, 0.45, 3.72), unit((0.15, 0, 1))), (vec(-1.8, 0.62, 1.88), unit((-0.7, 0.3, -0.7)))):
        side = unit(np.cross(d, (0, 1, 0)))
        c.add("Body", tube([p, p + d * 0.25 + side * 0.18, p + d * 0.55 + side * 0.08], [0.13, 0.12, 0.05], 7, 8),
              tube([p, p + d * 0.22 - side * 0.16, p + d * 0.42 - side * 0.05], [0.12, 0.09, 0.04], 7, 8))
    for z, y in ((2.35, 0.45), (1.95, 0.3)):
        c.add("Bands", tube([(0.4, y - 0.1, z), (0.62, y + 0.25, z - 0.1), (0.5, y + 0.45, z - 0.35)], [0.1, 0.07, 0.04], 7, 7).both())
    # legs and sneakers
    c.add("Body", tube([(0.42, -0.4, 1.5), (0.62, -0.1, 1.0), (0.62, -0.25, 0.5)], [0.2, 0.14, 0.13], 8, 9).both())
    up, sole = shoe((0.64, -0.25, 0), 1.25)
    c.add("Sneakers", blob(up, 620).both())
    c.add("Soles", blob(sole, 420).both())
    for k in range(3):
        y, z = 0.16 * k, 0.66 - 0.05 * k
        c.add("Soles", tube([(0.46, y, z), (0.64, y + 0.03, z + 0.08), (0.82, y, z)], 0.035, 6, 5, cap=1).both())


# --------------------------------------------------------------------------------------------
# Legendary
# --------------------------------------------------------------------------------------------
@character()
def BlenderBull(c):
    c.part("Body", (112, 56, 40))
    c.part("Muzzle", (236, 178, 150))
    c.part("Horns", (250, 236, 204))
    c.part("Base", (228, 48, 56))
    c.part("Chrome", (206, 214, 224), METAL)
    c.part("Smoothie", (255, 120, 170))
    c.part("Jar", (198, 236, 250), GLASS, 0.35)
    c.part("Fruit", (255, 206, 60))
    c.part("Hooves", (40, 32, 36))
    c.part("Lights", (120, 255, 120), NEON)
    # motor base = hips
    c.add("Base", lathe(smooth_profile([(0, 1.0), (0.95, 1.02), (1.12, 1.2), (1.08, 1.55), (0.86, 1.85), (0, 1.88)], 16), 32, crease=False))
    c.add("Chrome", lathe([(0.6, 1.8), (0.93, 1.8), (0.96, 1.88), (0.93, 2.0), (0.6, 2.0)], 32, closed=True, crease=False),
          cylinder(0.25, 0.14, 20, 0.04).aim((0, 1, 0.12)).at((0, 1.05, 1.42)))
    c.add("Base", rbox((0.07, 0.08, 0.36), 0.025, 2).at((0, 1.2, 1.44)))
    c.add("Lights", *[ball((x, math.sqrt(1.1**2 - x * x) - 0.01, 1.42), 0.085, 9).both() for x in (0.48, 0.72)])
    # jar: the smoothie fills it, so it reads the same whether or not glass renders transparent
    jar_r = lambda z: 0.9 + (z - 2.1) / 1.1 * 0.27
    c.add("Smoothie", lathe([(0, 1.95), (0.8, 1.95), (0.9, 2.1), (1.17, 3.2), (1.12, 3.28), (0, 3.3)], 32, crease=False))
    c.add("Jar", lathe([(1.16, 3.2), (1.24, 3.2), (1.3, 3.62), (1.2, 3.64), (1.12, 3.6)], 32, closed=True, crease=False))
    for k in range(6):
        d = polar(60 * k + 30)
        c.add("Jar", tube([d * 0.86 + [0, 0, 2.05], d * 1.03 + [0, 0, 2.65], d * 1.2 + [0, 0, 3.25]], 0.075, 8, 8))
    for i in range(4):  # measuring marks
        z = 2.25 + 0.25 * i
        c.add("Chrome", box((0.34 if i % 2 else 0.22, 0.05, 0.05)).at((0.0, jar_r(z), z)))
    for a, z in ((60, 2.55), (118, 2.9), (72, 2.98), (200, 2.7), (320, 2.6), (265, 2.9)):
        c.add("Fruit", ball(polar(a, jar_r(z) - 0.05, z), 0.16, 10))
    c.add("Chrome", lathe([(1.0, 3.56), (1.32, 3.56), (1.36, 3.68), (1.3, 3.8), (1.0, 3.82)], 32, closed=True, crease=False))
    # bull head as the lid
    c.add("Body", blob(U(0.15, U(0.3, s_ball((0, 0.0, 4.2), (0.92, 0.85, 0.72)), s_ball((0, 0.55, 4.05), (0.68, 0.65, 0.55))), s_ball((0, 0, 3.8), (1.1, 1.0, 0.25))), 2200))
    mz = U(0.2, s_ball((0, 1.05, 3.92), (0.66, 0.45, 0.4)), s_mirror(s_ball((0.3, 1.2, 3.98), 0.3)))
    c.add("Muzzle", blob(mz, 800))
    c.add("Hooves", ball(on(mz, 0.3, 4.05) - [0, 0.04, 0], (0.12, 0.08, 0.09), 9).both())
    c.add("Hooves", grin_line(mz, 0, 3.76, 0.4, 0.1))
    c.add("Chrome", torus(0.2, 0.05, 22, 7).rot(rx=78).at((0, 1.5, 3.82)))
    c.eyes(0.4, 0.72, 4.5, 0.36, (-0.15, 1, 0), pupil=26, iris=(230, 60, 40), lid="Body", lid_dir=(-0.45, -0.1, 0.9), lid_angle=66)
    c.add("Horns", tube([(0.6, -0.05, 4.6), (1.25, 0.0, 4.75), (1.65, 0.15, 5.1), (1.6, 0.3, 5.6)], [0.27, 0.24, 0.16, 0.04], 16, 12).both())
    c.add("Body", tube([(0.75, -0.05, 4.3), (1.2, 0.0, 4.2), (1.5, 0.1, 4.0)], [0.12, 0.22, 0.06], 8, 9, flat=0.5).both())
    c.add("Hooves", blob(U(0.12, *[s_seg((x, 0.1, 4.8), (x * 1.5, 0.45, 5.05 - abs(x) * 0.4), 0.2, 0.05) for x in (-0.28, 0, 0.28)]), 300))
    # flexing arms, sturdy legs, tufted tail
    arm = U(0.14, s_ball((1.42, 0, 3.05), (0.48, 0.46, 0.44)), s_seg((1.5, 0, 3.0), (2.15, 0.1, 2.75), 0.3, 0.26), s_ball((1.85, 0.05, 3.0), (0.36, 0.3, 0.32)),
            s_seg((2.15, 0.1, 2.75), (2.05, 0.4, 3.55), 0.28, 0.2))
    c.add("Body", blob(arm, 1000).both())
    c.add("Hooves", cylinder(0.24, 0.42, 14, 0.08, 0.31).aim((-0.1, 0.3, 0.9)).at((2.05, 0.38, 3.5)).both())
    c.add("Body", tube([(0.62, 0, 1.2), (0.78, 0.12, 0.8), (0.8, -0.02, 0.35)], [0.42, 0.33, 0.24], 8, 12).both())
    c.add("Hooves", cylinder(0.36, 0.42, 16, 0.08, 0.27).at((0.8, 0.03, 0)).both())
    c.add("Body", tube([(0, -1.0, 1.35), (0.15, -1.6, 1.6), (0.5, -1.95, 1.2), (0.75, -2.15, 1.55)], [0.09, 0.07], 16, 7))
    c.add("Hooves", ball((0, 0, 0.18), (0.14, 0.14, 0.28), 10).aim((0.3, -0.3, 0.8)).at((0.75, -2.15, 1.5)))


@character()
def PizzaPterodactyl(c):
    c.part("Body", (226, 96, 58))
    c.part("Belly", (255, 208, 140))
    c.part("Crust", (206, 134, 64))
    c.part("Cheese", (255, 206, 70))
    c.part("Pepperoni", (196, 40, 40))
    c.part("Olives", (52, 58, 48))
    c.part("Basil", (70, 164, 64))
    c.part("Beak", (255, 176, 58))
    c.part("Mouth", (120, 26, 44))
    c.part("Claws", (70, 44, 40))
    torso = s_path([(0, -0.15, 1.35), (0, 0.0, 2.2), (0, 0.1, 3.05), (0, 0.25, 3.7)], [0.62, 0.8, 0.55, 0.42], 12)
    head = U(0.25, s_ball((0, 0.35, 4.05), (0.68, 0.7, 0.6)), s_path([(0, -0.1, 4.3), (0, -0.7, 4.75), (0, -1.25, 5.25)], [0.4, 0.26, 0.09], 8))
    legs = s_mirror(U(0.1, s_seg((0.4, -0.1, 1.2), (0.55, 0.05, 0.75), 0.36, 0.2), s_seg((0.55, 0.05, 0.75), (0.55, -0.1, 0.2), 0.17, 0.13)))
    c.add("Body", blob(U(0.2, torso, head, legs, s_path([(0, -0.5, 1.3), (0, -1.15, 1.0), (0, -1.6, 1.15)], [0.35, 0.18, 0.07], 8)), 4200))
    c.add("Belly", blob(skin(torso, s_ell2(0, 2.15, 0.52, 0.85), 0.04), 460))
    c.add("Beak", blob(s_path([(0, 0.8, 4.05), (0, 1.6, 3.98), (0, 2.45, 3.72)], [0.4, 0.26, 0.06], 10), 560),
          blob(s_path([(0, 0.7, 3.72), (0, 1.35, 3.5), (0, 2.0, 3.42)], [0.27, 0.17, 0.05], 8), 340))
    c.add("Mouth", blob(s_path([(0, 0.7, 3.88), (0, 1.3, 3.72), (0, 1.75, 3.6)], [0.26, 0.17, 0.05], 6), 260))
    c.add("Mouth", ball((0.13, 1.75, 4.1), (0.05, 0.09, 0.045), 7).both())
    c.eyes(0.42, 0.72, 4.36, 0.38, (0.02, 1, -0.05), pupil=26, iris=(80, 190, 110), lid="Body", lid_dir=(0.2, -0.4, 0.9), lid_angle=72)
    # wing = whole pizza slice: crust along the arm, cheesy point hanging down, swept slightly back
    sh, tip, low = vec(0.45, 0, 3.05), vec(3.2, 0, 4.05), vec(2.05, 0, 0.75)
    sweep = lambda x: -0.09 * max(0.0, x - 0.5)
    drips = [s_seg((x, 0, z), (x, 0, z - L), 0.11, 0.1) for x, z, L in ((1.0, 2.3, 0.3), (1.45, 1.7, 0.38), (2.45, 1.85, 0.42), (2.82, 2.75, 0.35), (2.05, 0.85, 0.22))]
    slab = U(0.12, I(0.12, grow(s_poly([(sh[0], sh[2]), (tip[0], tip[2]), (low[0], low[2])]), 0.02), s_slab(1, -0.11, 0.11)), *drips)
    c.add("Cheese", blob(lambda P: slab(P + np.outer(0.09 * np.maximum(P[:, 0] - 0.5, 0), [0, 1, 0])), 1900).both())
    pts = [sh + (tip - sh) * t + [0, 0, 0.12 + 0.1 * math.sin(t * math.pi)] for t in np.linspace(0, 1, 7)]
    pts = [p + [0, sweep(p[0]), 0] for p in pts]
    c.add("Crust", tube(pts, [0.24, 0.3, 0.3, 0.31, 0.27], 22, 12, wobble=lambda s, a: 1 + 0.05 * math.sin(s * 34)).both())
    for x, z, r in ((1.35, 2.75, 0.27), (2.05, 3.05, 0.29), (2.65, 3.2, 0.24), (1.9, 2.2, 0.27), (2.38, 2.45, 0.23), (2.0, 1.45, 0.22)):
        for s in (1, -1):  # toppings on both faces
            c.add("Pepperoni", cylinder(r, 0.09, 14, 0.03, steps=1).aim((0, s, 0)).at((x, sweep(x) + s * 0.1, z)).both())
    for x, z in ((1.65, 2.62), (2.4, 2.8), (2.2, 1.85)):
        c.add("Olives", torus(0.1, 0.045, 12, 6).rot(rx=90).at((x, sweep(x) + 0.13, z)).both())
    for x, z, a in ((1.05, 2.98, 30), (2.85, 3.55, -40), (1.7, 1.75, 60)):
        c.add("Basil", ball((0, 0, 0), (0.17, 0.035, 0.09), 9).rot(ry=a).at((x, sweep(x) + 0.14, z)).both())
    for k in (0.8, 0.87, 0.94):  # wing claws over the crust
        p = sh + (tip - sh) * k + [0, 0, 0.3]
        c.add("Claws", tube([p, p + [0.05, 0.2, 0.2], p + [0.08, 0.38, 0.1]], [0.08, 0.07, 0.02], 6, 6).both())
    c.add("Beak", blob(U(0.05, *[s_seg((0.55, -0.1, 0.14), (0.55 + dx, dy, 0.1), 0.13, 0.09) for dx, dy in ((-0.35, 0.5), (0, 0.65), (0.35, 0.5), (0, -0.5))]), 420).both())
    # chef neckerchief
    c.add("Basil", torus(0.5, 0.12, 24, 8).rot(rx=-12).at((0, 0.18, 3.42)), extrude([(-0.4, 0.2), (0.4, 0.2), (0, -0.5)], 0.12, 0.04).rot(rx=90, rz=180).at((0, 0.6, 3.2)))


# --------------------------------------------------------------------------------------------
# Mythic
# --------------------------------------------------------------------------------------------
@character()
def GrandpaRocket(c):
    c.part("Body", (238, 240, 244))
    c.part("Red", (222, 52, 52))
    c.part("Skin", (246, 196, 160))
    c.part("Beard", (252, 252, 252), FABRIC)
    c.part("Spectacles", (240, 186, 66), METAL)
    c.part("Mouth", (110, 30, 40))
    c.part("Cane", (120, 70, 38), WOOD)
    c.part("Slippers", (96, 72, 160), FABRIC)
    c.part("Flame", (255, 150, 30), NEON)
    c.part("Pompoms", (52, 120, 210), FABRIC)
    hull = smooth_profile([(0, 0.95), (0.62, 0.98), (0.92, 1.4), (1.12, 2.2), (1.1, 3.0), (0.9, 3.75), (0, 3.8)], 26)
    c.add("Body", lathe(hull, 36, crease=False))
    rad = lambda z: float(np.interp(z, hull[:-1, 1], hull[:-1, 0]))
    c.add("Red", lathe(smooth_profile([(0, 3.68), (0.99, 3.68), (0.95, 3.86), (0.7, 4.3), (0.32, 4.72), (0, 4.95)], 18), 32, crease=False), ball((0, 0, 5.0), 0.14, 12))
    r = rad(1.42)
    c.add("Red", lathe([(r - 0.1, 1.33), (r + 0.02, 1.32), (r + 0.09, 1.42), (r + 0.06, 1.52), (r - 0.1, 1.52)], 36, closed=True, crease=False))
    c.add("Spectacles", *[ball(polar(30 * k + 15, rad(3.58), 3.58), 0.05, 6) for k in range(12)])  # rivets
    # nozzle and flame
    c.add("Spectacles", lathe([(0.3, 0.9), (0.5, 0.7), (0.56, 0.72), (0.4, 1.02), (0.3, 0.98)], 24, closed=True))
    c.add("Flame", lathe(smooth_profile([(0, 0.12), (0.1, 0.25), (0.36, 0.55), (0.42, 0.75), (0, 0.95)], 12), 16, crease=False, wobble=lambda t, z: 1 + 0.12 * np.cos(5 * t)))
    # the fins are his legs, wearing slippers
    fin = blob(I(0.1, s_poly([(0.75, 2.05), (1.15, 1.85), (1.75, 0.95), (1.78, 0.25), (1.35, 0.25), (1.2, 0.8), (0.72, 1.1)]), s_slab(1, -0.13, 0.13)), 620)
    for a in (-22, 202, 270):
        c.add("Red", fin.rot(rz=a))
        p = polar(a, 1.56)
        c.add("Slippers", blob(I(0.08, s_ball(p + [0, 0.25, 0.08], (0.34, 0.62, 0.42)), s_slab(2, 0, 3)), 380))
        c.add("Pompoms", ball(p + [0, 0.62, 0.42], 0.12, 9))
    # face in the porthole
    f = s_path([(0, 0, 1.6), (0, 0, 2.6), (0, 0, 3.4)], [0.95, 1.13, 1.0], 8)
    c.add("Skin", blob(skin(f, s_ell2(0, 2.93, 0.86, 0.66), 0.05, 0.2, 0.08), 900), ball((0, 1.36, 2.84), (0.25, 0.27, 0.23), 16))
    c.eyes(0.42, 1.0, 3.12, 0.33, (-0.12, 1, -0.02), pupil=26, iris=(90, 150, 210), lid="Skin", lid_dir=(0.35, -0.1, 0.95), lid_angle=72)
    c.add("Spectacles", torus(0.4, 0.05, 28, 7).rot(rx=90).rot(rz=-10).at((0.45, 1.3, 3.08)).both(),
          tube([(0.83, 1.22, 3.12), (1.08, 0.7, 3.16), (1.12, 0.1, 3.14)], 0.045, 8, 6).both(), tube([(-0.1, 1.38, 3.12), (0, 1.42, 3.17), (0.1, 1.38, 3.12)], 0.045, 5, 6))
    c.add("Beard", tube([(0.12, 1.32, 3.56), (0.45, 1.3, 3.74), (0.86, 1.0, 3.6)], [0.1, 0.16, 0.06], 8, 8).both())
    # mustache over a big wavy beard
    c.add("Beard", tube([(0.04, 1.42, 2.62), (0.38, 1.44, 2.6), (0.75, 1.25, 2.52), (0.98, 1.12, 2.72)], [0.14, 0.2, 0.13, 0.04], 14, 10).both())
    locks = [s_ball((0, 0.85, 2.2), (0.85, 0.5, 0.5))]
    for x, L in ((-0.72, 0.45), (-0.45, 0.85), (-0.16, 1.1), (0.16, 1.15), (0.45, 0.8), (0.72, 0.5)):
        locks.append(s_path([(x, 1.05 - x * x * 0.3, 2.25), (x * 0.95, 1.32 - x * x * 0.3, 2.0 - L * 0.4), (x * 0.65 + 0.06, 1.2 - x * x * 0.2, 2.05 - L)], [0.25, 0.23, 0.05], 8))
    c.add("Beard", blob(D(0.06, U(0.08, *locks), s_ball((0, 1.5, 2.4), (0.27, 0.35, 0.13))), 2000))
    c.add("Mouth", ball((0, 1.18, 2.4), (0.26, 0.12, 0.13), 14))
    # arms: walking stick and a wave
    c.add("Body", tube([(-1.0, 0.1, 2.4), (-1.55, 0.35, 2.05), (-1.7, 0.95, 2.1)], [0.2, 0.16, 0.16], 10, 10), tube([(1.0, 0.1, 2.4), (1.65, 0.2, 2.45), (1.85, 0.35, 3.1)], [0.2, 0.16, 0.16], 10, 10))
    palm = vec(1.87, 0.38, 3.25)
    c.add("Skin", blob(U(0.09, s_ball((-1.72, 1.05, 2.12), 0.24), s_ball((-1.6, 1.1, 2.29), 0.11)), 300),
          blob(U(0.06, s_ball(palm, (0.22, 0.14, 0.22)), *[s_seg(palm, palm + [dx, 0.02, dz], 0.09, 0.075) for dx, dz in ((-0.32, 0.12), (-0.14, 0.38), (0.05, 0.42), (0.22, 0.34))]), 480))
    c.add("Cane", tube([(-1.72, 1.1, 0.06), (-1.72, 1.1, 1.2), (-1.72, 1.1, 2.25), (-1.72, 1.2, 2.6), (-1.72, 1.45, 2.68), (-1.72, 1.62, 2.45)], 0.085, 26, 9))
    c.add("Slippers", cylinder(0.12, 0.14, 12, 0.03).at((-1.72, 1.1, 0)))


@character()
def OctoDJ(c):
    c.part("Body", (146, 78, 224))
    c.part("Suckers", (255, 170, 214))
    c.part("Headphones", (30, 32, 44))
    c.part("Pads", (255, 72, 120))
    c.part("Deck", (42, 46, 62))
    c.part("Vinyl", (16, 16, 20))
    c.part("Chrome", (208, 216, 226), METAL)
    c.part("NeonCyan", (60, 255, 220), NEON)
    c.part("NeonPink", (255, 60, 200), NEON)
    c.part("Mouth", (76, 16, 60))
    head = U(0.4, s_ball((0, -0.45, 3.75), (1.25, 1.2, 1.2)), s_ball((0, -0.35, 2.75), (0.95, 0.85, 0.7)), s_ball((0, -0.2, 1.9), (0.85, 0.75, 0.6)))
    c.add("Body", blob(head, 2600))
    sucker = lambda p, n, r=0.09: ball((0, 0, 0), (r, r, r * 0.45), 8).aim(n).at(p)
    # six tentacles on the floor
    for k, a in enumerate((152, 202, 248, 292, 338, 28)):
        d = polar(a)
        sd = vec(-d[1], d[0], 0) * (1 if k % 2 else -1)
        o = vec(0, -0.2, 0)
        P = [o + d * 0.35 + [0, 0, 1.75], o + d * 0.95 + [0, 0, 1.0], o + d * 1.45 + [0, 0, 0.3], o + d * 2.05 + sd * 0.25 + [0, 0, 0.2], o + d * 2.3 + sd * 0.7 + [0, 0, 0.5]]
        rr = [0.46, 0.38, 0.28, 0.2, 0.07]
        c.add("Body", tube(P, rr, 18, 11))
        Q = catmull(P, 30)
        for i in (11, 14, 17, 26):
            n = unit(d + [0, 0, 0.5])
            c.add("Suckers", sucker(Q[i] + n * np.interp(i / 29, np.linspace(0, 1, 5), rr) * 0.97, n))
    # DJ booth: two decks, mixer, neon equaliser
    c.add("Deck", rbox((3.7, 1.15, 0.36), 0.1, 3, (0, 1.4, 1.72)), rbox((3.3, 0.8, 1.45), 0.12, 3, (0, 1.4, 0.8)), rbox((3.5, 0.95, 0.16), 0.06, 2, (0, 1.4, 0.08)))
    for s in (1, -1):
        p = vec(s * 1.12, 1.4, 1.9)
        c.add("Chrome", cylinder(0.56, 0.06, 28, 0.02).at(p))
        c.add("Vinyl", lathe([(0, 0.05), (0.52, 0.05), (0.52, 0.1), (0.4, 0.1), (0.385, 0.09), (0.37, 0.1), (0.3, 0.1), (0.285, 0.09), (0.27, 0.1), (0, 0.1)], 32).at(p))
        c.add("NeonCyan" if s > 0 else "NeonPink", cylinder(0.17, 0.05, 20, 0.015).at(p + [0, 0, 0.09]))
        c.add("Chrome", tube([p + [s * 0.56, -0.35, 0.12], p + [s * 0.5, 0.1, 0.17], p + [s * 0.3, 0.2, 0.13]], 0.035, 8, 6))
    for i in range(3):
        c.add("Chrome", box((0.05, 0.6, 0.03), (-0.28 + 0.28 * i, 1.35, 1.91)))
        c.add("NeonPink", rbox((0.15, 0.1, 0.1), 0.03, 2, (-0.28 + 0.28 * i, 1.2 + 0.15 * ((i * 2) % 3), 1.95)))
    for i, n in enumerate((2, 4, 5, 3, 6, 5, 3, 4, 2)):
        for k in range(n):
            c.add("NeonCyan" if k < 4 else "NeonPink", box((0.24, 0.07, 0.12), ((i - 4) * 0.32, 1.81, 0.36 + k * 0.19)))
    # one tentacle scratches the record, one waves in the air
    c.add("Body", tube([(0.75, 0.1, 2.2), (1.65, 0.3, 2.45), (1.75, 1.0, 2.6), (1.25, 1.35, 2.16)], [0.36, 0.27, 0.19, 0.12], 18, 11),
          tube([(-0.75, 0.0, 2.2), (-1.6, 0.15, 2.1), (-2.15, 0.3, 2.8), (-2.0, 0.4, 3.6), (-2.3, 0.45, 4.05)], [0.36, 0.28, 0.2, 0.15, 0.07], 20, 11))
    for x, y, z in ((-2.0, 0.47, 2.62), (-2.12, 0.5, 2.9), (-2.1, 0.53, 3.2), (-2.02, 0.54, 3.5)):
        c.add("Suckers", sucker((x, y, z), (0.2, 1, 0), 0.085))
    # headphones
    arc = [(math.cos(t) * 1.38, -0.45, 3.65 + math.sin(t) * 1.42) for t in np.linspace(0, math.pi, 11)]
    c.add("Headphones", tube(arc, 0.17, 30, 10, up=(0, 1, 0), flat=1.7))
    side = lambda m, x: m.aim((1, 0, 0)).at((x, -0.4, 3.6)).both()
    c.add("Headphones", side(cylinder(0.62, 0.3, 26, 0.1), 1.28))
    c.add("Pads", side(torus(0.46, 0.17, 26, 8), 1.24))
    c.add("NeonCyan", side(torus(0.36, 0.05, 24, 6), 1.59))
    c.add("NeonPink", side(star(0.24, 0.11, 0.06, 5, 0.015), 1.56))
    c.eyes(0.52, 0.42, 3.55, 0.5, (-0.08, 1, -0.12), pupil=27, iris=(255, 206, 60), lid="Body", lid_dir=(0.15, -0.05, 1), lid_angle=78)
    m2 = smile2(0.05, 2.9, 0.5, 0.24, 0.25, 0.6)
    c.add("Mouth", blob(skin(head, m2, 0.03), 460))
    c.add("Suckers", blob(skin(head, I(0.03, grow(m2, -0.04), s_ell2(0.12, 2.5, 0.24, 0.16)), 0.07), 200))
    for x, z, r in ((0.55, 4.55, 0.16), (0.2, 4.72, 0.1), (-0.65, 4.4, 0.12)):  # forehead spots
        p = on(head, x, z)
        c.add("Suckers", ball((0, 0, 0), (r, r, 0.04), 12).aim(grad(head, p[None])[0]).at(p))


# --------------------------------------------------------------------------------------------
# Cosmic
# --------------------------------------------------------------------------------------------
@character(COSMIC_HEIGHT)
def GalaxyHamster(c):
    c.part("Body", (72, 48, 150))
    c.part("Belly", (196, 164, 255))
    c.part("Pink", (255, 130, 200))
    c.part("Ring", (255, 190, 90))
    c.part("RingGlow", (80, 240, 255), NEON)
    c.part("Stars", (255, 244, 170), NEON)
    c.part("Planet", (60, 190, 220))
    c.part("Land", (90, 220, 120))
    c.part("Mouth", (60, 14, 60))
    c.part("Teeth", (255, 255, 250))
    torso = U(0.7, s_ball((0, 0, 1.85), (1.75, 1.6, 1.6)), s_ball((0, 0.12, 3.45), (1.42, 1.3, 1.15)), s_mirror(s_ball((0.85, 0.72, 3.1), 0.68)))
    ears = s_mirror(D(0.1, s_ball((0.95, -0.05, 4.5), (0.52, 0.28, 0.55)), s_ball((0.98, 0.3, 4.52), (0.34, 0.26, 0.38))))
    feet = s_mirror(U(0.12, *[s_seg((0.85, 0.9, 0.25), (0.85 + d, 1.75 - abs(d) * 0.4, 0.2), 0.27, 0.17) for d in (-0.26, 0, 0.26)]))
    tuft = U(0.1, s_seg((0, 0.1, 4.5), (0.1, 0.35, 4.98), 0.2, 0.05), s_seg((-0.1, 0.1, 4.5), (-0.28, 0.3, 4.85), 0.18, 0.05))
    body = U(0.18, torso, ears, I(0.05, feet, lambda P: 0.02 - P[:, 2]), tuft, s_ball((0, -1.6, 1.0), 0.3))
    c.add("Body", blob(body, 5600))
    c.add("Belly", blob(skin(torso, s_ell2(0, 1.75, 1.12, 1.18), 0.05), 760),
          blob(skin(torso, U(0.2, s_ell2(0.36, 3.0, 0.46, 0.36), s_ell2(-0.36, 3.0, 0.46, 0.36)), 0.05), 460))
    c.add("Pink", ball((0.97, 0.06, 4.52), (0.36, 0.14, 0.4), 16).both(), ball((0, 1.62, 3.4), (0.17, 0.13, 0.12), 14))
    # glowing spiral galaxy on the tummy
    tf = grow(torso, 0.07)
    for arm in (0, math.pi):
        P = [on(tf, 0.17 * t * math.cos(t + arm), 1.8 + 0.16 * t * math.sin(t + arm)) for t in np.linspace(0.3, 4.6, 14)]
        c.add("RingGlow", tube(P, [0.1, 0.085, 0.03], 26, 6))
    c.add("Stars", ball(on(tf, 0, 1.8), (0.2, 0.09, 0.2), 12))
    # starfield in the fur
    rng = np.random.default_rng(11)
    n = 0
    while n < 34:
        d, z = polar(rng.uniform(0, 360)), rng.uniform(0.6, 4.3)
        if d[1] > 0.35 or 1.75 < z < 2.6:
            continue
        p, nrm = project_radial(body, d, z)
        c.add("Stars", star(0.17, 0.07, 0.07, 4, 0.015).aim(nrm).at(p - nrm * 0.02) if n % 4 == 0 else ball(p, rng.uniform(0.035, 0.075), 6))
        n += 1
    p = on(torso, 0, 4.12)
    c.add("Stars", star(0.32, 0.14, 0.12, 5, 0.03).aim(grad(torso, p[None])[0]).at(p - [0, 0.02, 0]))
    # tilted planet ring with little moons
    tilt = lambda m: m.rot(ry=13, rx=9).at((0, 0, 2.15))
    c.add("Ring", tilt(lathe([(2.2, -0.05), (2.62, -0.06), (2.66, 0), (2.62, 0.06), (2.2, 0.05), (2.16, 0)], 60, closed=True, crease=False)))
    c.add("RingGlow", tilt(lathe([(2.74, -0.04), (2.86, -0.04), (2.88, 0), (2.86, 0.04), (2.74, 0.04), (2.72, 0)], 60, closed=True, crease=False)))
    for a, r in ((40, 0.2), (155, 0.14), (250, 0.25), (320, 0.12)):
        c.add("Belly", tilt(ball(polar(a, 2.8, 0.02), r, 12)))
    # snack: a small planet held in both paws
    pc = vec(0, 1.95, 2.42)
    c.add("Planet", ball(pc, 0.44, 20))
    for v, r in (((0.3, 1, 0.3), 26), ((-0.6, 0.8, -0.2), 22), ((0.2, 0.6, 1), 24), ((0.8, 0.5, -0.4), 20)):
        c.add("Land", cap_shell(pc, 0.44, v, r, 0.05, 10, 2))
    paw = U(0.1, s_path([(1.25, 0.85, 2.5), (0.95, 1.5, 2.3), (0.5, 1.9, 2.32)], [0.34, 0.26, 0.2], 8),
            *[s_seg((0.52, 1.88, 2.32), (0.36, 2.15 - 0.05 * i, 2.18 + 0.16 * i), 0.11, 0.07) for i in range(3)])
    c.add("Body", blob(paw, 620).both())
    c.eyes(0.56, 1.13, 3.68, 0.44, (-0.06, 1, 0.02), pupil=34, iris=(130, 90, 255))
    c.add("Mouth", blob(skin(torso, smile2(0, 3.18, 0.26, 0.13, 0.25, 0.7), 0.09), 320))
    c.add("Teeth", rbox((0.13, 0.09, 0.19), 0.03, 2, (0.07, on(torso, 0, 3.08)[1] + 0.09, 3.04)).both())


@character(COSMIC_HEIGHT)
def TheFinalSkibble(c):
    c.part("Body", (128, 40, 190))
    c.part("Glow", (90, 255, 190), NEON)
    c.part("Crown", (255, 200, 50), METAL)
    c.part("Gems", (255, 50, 110), NEON)
    c.part("Mouth", (44, 6, 40))
    c.part("Tongue", (255, 90, 150))
    c.part("Teeth", (255, 250, 226))
    lumps = [s_ball((0, 0, 1.35), (1.75, 1.45, 1.35)), s_ball((0.1, -0.05, 2.75), (1.32, 1.15, 1.2)), s_ball((0, 0, 3.6), (0.95, 0.88, 0.75))]
    for k in range(11):  # puddle skirt
        d = polar(k * 360 / 11 + 9)
        lumps.append(s_seg(d * 1.1 + [0, 0, 0.45], d * (2.05 + 0.1 * ((k * 7) % 5)) + [0, 0, 0.2], 0.42, 0.2))
    for x, y, z, r in ((1.35, 0.3, 2.2, 0.45), (-1.4, 0.2, 2.6, 0.38), (-1.2, -0.6, 1.7, 0.5), (0.9, -0.8, 3.0, 0.42), (0.2, -1.2, 2.0, 0.5)):
        lumps.append(s_ball((x, y, z), r))
    core = I(0.06, U(0.42, *lumps), lambda P: -P[:, 2])
    # a cavern of a mouth, really cut into the body
    m2 = s_poly([(-1.0, 2.12), (-0.55, 1.98), (0, 1.92), (0.55, 1.98), (1.0, 2.12), (0.98, 1.6), (0.62, 1.05), (0, 0.86), (-0.62, 1.05), (-0.98, 1.6)])
    c.add("Body", blob(D(0.14, core, I(0.1, grow(m2, 0.02), lambda P: 0.75 - P[:, 1])), 6000))
    c.add("Mouth", blob(I(0.05, grow(m2, 0.12), s_slab(1, 0.55, 0.86)), 420))
    c.add("Tongue", blob(s_path([(0.1, 0.8, 1.15), (0.15, 1.35, 1.12), (0.25, 1.85, 0.8), (0.3, 1.95, 0.35)], [0.34, 0.36, 0.33, 0.24], 12), 620))
    for x, L in zip(np.linspace(-0.82, 0.82, 7), (0.36, 0.5, 0.34, 0.42, 0.32, 0.55, 0.38)):
        c.add("Teeth", cone(0.13, L, 8).rot(rx=184).at((x, front_y(core, x, 2.12) - 0.2, 2.1 - 0.12 * (1 - (x / 0.9) ** 2))))
    for x, L in ((-0.62, 0.4), (-0.3, 0.3), (0.55, 0.38), (0.78, 0.28)):
        c.add("Teeth", cone(0.12, L, 8).at((x, front_y(core, x, 1.1) - 0.24, 1.02 + 0.55 * max(0, abs(x) - 0.45))))
    # many eyes, no two alike
    green, gold, orange = ("IrisGreen", (90, 255, 190)), ("IrisGold", (255, 200, 60)), ("IrisOrange", (255, 120, 60))
    for x, z, R, pupil, iris, look, lid in (
            (0.02, 3.02, 0.6, 28, green, (0, 1, -0.05), 66), (0.85, 2.62, 0.36, 26, gold, (0.3, 1, 0.1), 60), (-0.85, 2.72, 0.42, 24, gold, (-0.1, 1, -0.2), 66),
            (0.6, 3.72, 0.27, 28, orange, (0.1, 1, 0.35), 0), (-0.55, 3.72, 0.23, 26, orange, (0.3, 1, 0.1), 0),
            (1.35, 1.95, 0.27, 26, None, (0.6, 1, 0), 0), (-1.42, 1.85, 0.3, 28, None, (-0.5, 1, 0.2), 62)):
        p = on(core, x, z)
        p = p - unit(grad(core, p[None])[0]) * R * 0.25
        kw = dict(iris_part=iris[0], iris=iris[1]) if iris else {}
        c.eye(p, R, look, pupil=pupil, lid="Body" if lid else None, lid_dir=(0.15 * np.sign(x), -0.15, 1), lid_angle=lid, segs=18 if R > 0.3 else 14, **kw)
    for s, tip, R in ((1, (2.05, 0.35, 3.75), 0.32), (-1, (-1.95, 0.3, 3.95), 0.27)):  # eyes on stalks
        c.add("Body", tube([(s * 0.85, 0, 2.95), (s * 1.6, 0.1, 3.0), tip], [0.26, 0.17, 0.15], 10, 10))
        c.eye(tip, R, (-0.25 * s, 1, -0.1), pupil=27, lid="Body", lid_dir=(0, -0.6, 0.7), lid_angle=85, segs=16)
    # glowing spots
    for a, z, r in ((200, 1.2, 0.2), (235, 2.3, 0.16), (290, 1.5, 0.24), (320, 2.7, 0.14), (345, 1.0, 0.17), (262, 3.1, 0.18), (178, 2.0, 0.13), (30, 0.75, 0.16), (150, 0.7, 0.18), (122, 0.55, 0.1)):
        p, nrm = project_radial(core, polar(a), z)
        c.add("Glow", ball((0, 0, 0), (r, r, r * 0.35), 12).aim(nrm).at(p))
    # crown, slightly askew
    wear = lambda m: m.rot(ry=-7, rx=-4).at((0, -0.02, 4.12))
    c.add("Crown", wear(lathe([(0.62, 0), (0.82, 0), (0.87, 0.07), (0.82, 0.15), (0.84, 0.36), (0.88, 0.42), (0.83, 0.5), (0.7, 0.5), (0.62, 0.42)], 40, closed=True, crease=False)))
    for k in range(7):
        d, h = polar(k * 360 / 7 + 90), 0.58 if k % 2 else 0.8
        c.add("Crown", wear(cone(0.25, h, 8).at(d * 0.75 + [0, 0, 0.42])), wear(ball(d * 0.75 + [0, 0, 0.44 + h], 0.1, 9)))
        c.add("Gems", wear(ball((0, 0, 0), (0.12, 0.12, 0.07), 10).aim(d).at(d * 0.85 + [0, 0, 0.27])))
    # slime droplets on thin strings
    for x, y, z, r in ((2.35, -0.4, 1.7, 0.22), (-2.3, -0.3, 1.5, 0.18)):
        s = np.sign(x)
        c.add("Body", tube([(s * 1.2, y, z - 0.35), (s * 1.8, y, z - 0.25), (x, y, z)], [0.2, 0.07, 0.1], 9, 8))
        c.add("Glow", ball((x, y, z), r, 12))
