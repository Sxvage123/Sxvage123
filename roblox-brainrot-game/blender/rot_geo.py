"""Pure numpy geometry kit for the Rot Rush characters. No bpy, so it is testable anywhere.

Space: Blender space. Z up, characters face +Y, character's right hand is +X. 1 unit = 1 stud.

Two ways to make a shape:
  * parametric: ball, rbox, lathe, tube, cap, cone, ...   -> Mesh
  * implicit (metaball style): SDF functions blended with U/D/I, polygonised by blob(f, tris=N) -> Mesh
Every generator must return closed, outward-facing geometry; check_mesh() enforces it.
"""
import math

import numpy as np

TAU = math.tau


# Global tessellation factor. make() lowers it until a character fits its triangle budget.
_detail = 1.0


def set_detail(q):
    global _detail
    _detail = q


def lod(n, least):
    """Segment count n scaled so that triangle counts follow _detail roughly linearly."""
    return max(min(least, n), int(round(n * math.sqrt(_detail))))


def vec(*a):
    return np.array(a, dtype=float)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot_matrix(rx=0, ry=0, rz=0):
    """Degrees, applied X then Y then Z."""
    ax, ay, az = (math.radians(a) for a in (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(ax), math.sin(ax), math.cos(ay), math.sin(ay), math.cos(az), math.sin(az)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Z @ Y @ X


def align_matrix(direction, up=(0, 0, 1)):
    """Rotation taking local +Z to direction (local +Y stays as close to `up` as possible)."""
    z = unit(direction)
    up = np.asarray(up, float)
    if abs(z @ unit(up)) > 0.999:
        up = vec(0, 1, 0) if abs(z[1]) < 0.9 else vec(1, 0, 0)
    x = unit(np.cross(up, z))
    return np.column_stack([x, np.cross(z, x), z])


# --------------------------------------------------------------------------------------------
# Mesh container
# --------------------------------------------------------------------------------------------
class Mesh:
    """V: (n,3) float. F: (m,4) int, triangles have -1 in the last column.
    crease: (m,) bool, True where hard edges should be detected by angle (False = always smooth)."""

    def __init__(self, V, F, crease=True):
        self.V = np.asarray(V, float).reshape(-1, 3)
        self.F = np.asarray(F, int).reshape(-1, 4)
        self.crease = np.broadcast_to(np.asarray(crease, bool), (len(self.F),)).copy()

    @property
    def tris(self):
        return int(len(self.F) + (self.F[:, 3] >= 0).sum())

    def triangles(self):
        q = self.F[self.F[:, 3] >= 0]
        return np.vstack([self.F[:, :3], q[:, [0, 2, 3]]])

    def faces(self):
        return [tuple(f[:3]) if f[3] < 0 else tuple(f) for f in self.F.tolist()]

    def flipped(self):
        F = self.F.copy()
        t = F[:, 3] < 0
        F[t] = F[t][:, [0, 2, 1, 3]]
        F[~t] = F[~t][:, [0, 3, 2, 1]]
        return Mesh(self.V, F, self.crease)

    def apply(self, M, t=(0, 0, 0)):
        M = np.asarray(M, float)
        m = Mesh(self.V @ M.T + np.asarray(t, float), self.F, self.crease)
        return m.flipped() if np.linalg.det(M) < 0 else m

    def move(self, x=0, y=0, z=0):
        return self.apply(np.eye(3), (x, y, z))

    def at(self, p):
        return self.apply(np.eye(3), p)

    def rot(self, rx=0, ry=0, rz=0, about=(0, 0, 0)):
        a = np.asarray(about, float)
        R = rot_matrix(rx, ry, rz)
        return self.apply(R, a - R @ a)

    def scale(self, x, y=None, z=None, about=(0, 0, 0)):
        y = x if y is None else y
        z = x if z is None else z
        a = np.asarray(about, float)
        return self.apply(np.diag([x, y, z]), a - a * [x, y, z])

    def aim(self, direction, up=(0, 0, 1)):
        return self.apply(align_matrix(direction, up))

    def mirror(self):
        return self.scale(-1, 1, 1)

    def both(self):
        """This plus its mirror image across x=0."""
        return join([self, self.mirror()])

    def __add__(self, other):
        return join([self, other])


def join(meshes):
    V, F, C, n = [], [], [], 0
    for m in meshes:
        f = m.F.copy()
        f[f >= 0] += n
        V.append(m.V)
        F.append(f)
        C.append(m.crease)
        n += len(m.V)
    return Mesh(np.vstack(V), np.vstack(F), np.concatenate(C))


def weld(m, eps=1e-6):
    """Merge coincident vertices and drop collapsed faces."""
    _, first, inv = np.unique(np.round(m.V / eps).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    F, C = [], []
    for f, c in zip(m.F.tolist(), m.crease.tolist()):
        ids = []
        for i in f:
            if i >= 0 and int(inv[i]) not in ids:
                ids.append(int(inv[i]))
        if len(ids) >= 3:
            F.append(ids + [-1] * (4 - len(ids)))
            C.append(c)
    return Mesh(m.V[first], F, C)


# --------------------------------------------------------------------------------------------
# Parametric shapes
# --------------------------------------------------------------------------------------------
def _skin(rings, closed=False, cap0=None, cap1=None, crease=True):
    """Skin equal-length rings (each counter-clockwise seen from the end). cap0/cap1: pole points."""
    n = len(rings[0])
    V = [np.asarray(r) for r in rings]
    F = []
    j = np.arange(n)
    k = (j + 1) % n
    R = len(rings)
    for i in range(R if closed else R - 1):
        a, b = i * n, ((i + 1) % R) * n
        F.append(np.column_stack([a + j, a + k, b + k, b + j]))
    base = R * n
    if not closed:
        V.append(np.asarray([cap0, cap1], float))
        l = (R - 1) * n
        neg = np.full(n, -1)
        F.append(np.column_stack([k, j, np.full(n, base), neg]))
        F.append(np.column_stack([l + j, l + k, np.full(n, base + 1), neg]))
    return Mesh(np.vstack(V), np.vstack(F), crease)


def lathe(profile, segs=24, closed=False, crease=True, wobble=None):
    """Revolve [(r, z), ...] around Z. An open profile goes bottom to top along the OUTSIDE and
    must start and end at r=0. closed=True joins the ends (ring shapes; list them outside
    going up, inside going down). wobble(theta, z) multiplies the radius."""
    p = np.asarray(profile, float)
    th = np.arange(segs) / segs * TAU
    body = p if closed else p[1:-1]
    if not closed:
        assert abs(p[0][0]) < 1e-9 and abs(p[-1][0]) < 1e-9, "open lathe must start/end on the axis"
    rings = []
    for r, z in body:
        rr = r * (wobble(th, z) if wobble else 1.0)
        rings.append(np.column_stack([rr * np.cos(th), rr * np.sin(th), np.full(segs, z)]))
    if closed:
        return _skin(rings, closed=True, crease=crease)
    return _skin(rings, cap0=(0, 0, p[0][1]), cap1=(0, 0, p[-1][1]), crease=crease)


def smooth_profile(points, n=24):
    """Catmull-Rom resample of a lathe profile (keeps the end points)."""
    q = catmull(np.asarray(points, float), n)
    q[:, 0] = np.maximum(q[:, 0], 0)
    q[0], q[-1] = points[0], points[-1]
    return q


def ball(c=(0, 0, 0), r=1.0, segs=20, rings=None):
    """Sphere, or ellipsoid when r is a 3-tuple."""
    r = np.broadcast_to(np.asarray(r, float), (3,))
    segs = lod(segs, 6)
    rings = rings or max(4, segs // 2 + 1)
    a = np.linspace(-math.pi / 2, math.pi / 2, rings + 1)
    prof = [(math.cos(t), math.sin(t)) for t in a]
    prof[0], prof[-1] = (0, -1), (0, 1)
    return lathe(prof, segs, crease=False).scale(*r).at(c)


def torus(R, r, segs=32, sides=10, squash=1.0):
    segs, sides = lod(segs, 10), lod(sides, 5)
    a = np.arange(sides) / sides * TAU
    return lathe([(R + r * math.cos(t), r * squash * math.sin(t)) for t in a], segs, closed=True, crease=False)


def cylinder(r, h, segs=24, bevel=0.04, r2=None, steps=2):
    """Bevelled cylinder/cone frustum from z=0 to z=h."""
    r2 = r if r2 is None else r2
    segs, steps = lod(segs, 8), steps if _detail > 0.9 else 1
    b = min(bevel, h * 0.45, max(r, r2) * 0.9)
    prof = [(0, 0)]
    for i in range(steps + 1):
        t = i / steps * math.pi / 2
        prof.append((r - b + b * math.sin(t), b - b * math.cos(t)))
    for i in range(steps + 1):
        t = i / steps * math.pi / 2
        prof.append((r2 - b + b * math.cos(t), h - b + b * math.sin(t)))
    prof.append((0, h))
    return lathe(prof, segs)


def cone(r, h, segs=10, tip=0.15):
    """Rounded spike from z=0 to z=h."""
    return lathe([(0, 0), (r, 0), (r * 0.6, h * 0.45), (r * tip, h * 0.95), (0, h)], segs, crease=False)


def rbox(size, r=0.1, seg=2, c=(0, 0, 0)):
    """Rounded box centred on c with full dimensions `size`."""
    b = np.asarray(size, float) / 2
    seg = lod(seg, 1) if seg < 3 else lod(seg, 2)
    r = min(r, b.min() * 0.98)
    t = [math.tan(i / (2 * seg) * math.pi / 2) for i in range(2 * seg + 1)] if seg > 1 else [0, 1]
    t = np.array([x for x in t if x <= 1.0000001])

    def axis(h):
        out = (h - r) + r * t
        return np.concatenate([-out[::-1], out])

    ax = [axis(h) for h in b]
    parts = []
    for d in range(3):
        u, v = (d + 1) % 3, (d + 2) % 3
        gu, gv = np.meshgrid(ax[u], ax[v], indexing="ij")
        nu, nv = gu.shape
        for s in (-1, 1):
            P = np.zeros((nu * nv, 3))
            P[:, u], P[:, v], P[:, d] = gu.ravel(), gv.ravel(), s * b[d]
            i, j = (a.ravel() for a in np.meshgrid(np.arange(nu - 1), np.arange(nv - 1), indexing="ij"))
            q = np.column_stack([i * nv + j, (i + 1) * nv + j, (i + 1) * nv + j + 1, i * nv + j + 1])
            parts.append(Mesh(P, q if s > 0 else q[:, ::-1]))
    m = weld(join(parts), 1e-7)
    inner = np.clip(m.V, -(b - r), b - r)
    d = m.V - inner
    m.V = inner + d / np.linalg.norm(d, axis=1, keepdims=True) * r
    return m.at(c)


def box(size, c=(0, 0, 0)):
    """Plain 12-triangle box for details too small to need rounding."""
    x, y, z = np.asarray(size, float) / 2
    V = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    return Mesh(V, [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]).at(c)


def catmull(P, n):
    P = np.asarray(P, float)
    if len(P) == 2:
        t = np.linspace(0, 1, n)[:, None]
        return P[0] * (1 - t) + P[1] * t
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    u = np.linspace(0, len(P) - 1, n)
    i = np.minimum(u.astype(int), len(P) - 2)
    t = (u - i)[:, None]
    a, b, c, d = Q[i], Q[i + 1], Q[i + 2], Q[i + 3]
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3)


def _frames(C, up, closed=False):
    T = (np.roll(C, -1, 0) - np.roll(C, 1, 0)) if closed else np.gradient(C, axis=0)
    T = T / np.linalg.norm(T, axis=1, keepdims=True)
    up = np.asarray(up, float)
    if abs(T[0] @ unit(up)) > 0.98:
        up = vec(1, 0, 0) if abs(T[0][0]) < 0.9 else vec(0, 1, 0)
    N = [unit(up - T[0] * (up @ T[0]))]
    for i in range(1, len(C)):
        v = N[-1] - T[i] * (N[-1] @ T[i])
        N.append(unit(v))
    N = np.array(N)
    return T, N, np.cross(T, N)


def tube(points, radius, n=16, sides=10, up=(0, 0, 1), flat=1.0, cap=2, smooth=True, wobble=None):
    """Swept tube through control points with domed ends.
    radius: number, or a list interpolated along the path. flat: thickness ratio along `up`.
    wobble(s, theta) multiplies the radius (s is 0..1 along the path)."""
    if not wobble:
        n, sides = lod(n, 4), lod(sides, 5)
    C = catmull(points, n) if smooth else np.asarray(points, float)
    n = len(C)
    s = np.linspace(0, 1, n)
    rad = np.atleast_1d(np.asarray(radius, float))
    R = np.interp(s, np.linspace(0, 1, len(rad)), rad) if len(rad) > 1 else np.full(n, rad[0])
    T, N, B = _frames(C, up)
    th = np.arange(sides) / sides * TAU

    def ring(c, r, i):
        w = wobble(s[i], th) if wobble else np.ones(sides)
        return c + (r * w * np.cos(th))[:, None] * B[i] * 1.0 + (-r * flat * w * np.sin(th))[:, None] * N[i]

    rings = []
    k = min(flat, 1.0)
    for j in range(cap, 0, -1):
        a = j / (cap + 1) * math.pi / 2
        rings.append(ring(C[0] - T[0] * R[0] * k * math.sin(a), R[0] * math.cos(a), 0))
    rings += [ring(C[i], R[i], i) for i in range(n)]
    for j in range(1, cap + 1):
        a = j / (cap + 1) * math.pi / 2
        rings.append(ring(C[-1] + T[-1] * R[-1] * k * math.sin(a), R[-1] * math.cos(a), n - 1))
    dome = k if cap else 0
    m = _skin(rings, cap0=C[0] - T[0] * R[0] * dome, cap1=C[-1] + T[-1] * R[-1] * dome, crease=False)
    return outward(m)


def loop(points, radius, n=48, sides=8, up=(0, 0, 1)):
    """Closed tube through control points."""
    P = np.asarray(points, float)
    sides = lod(sides, 5)
    ext = np.vstack([P[-2:], P, P[:3]])
    full = catmull(ext, (len(ext) - 1) * 16 + 1)
    C = full[32 : 32 + len(P) * 16]
    C = C[np.linspace(0, len(C), n, endpoint=False).astype(int)]
    T, N, B = _frames(C, up, closed=True)
    # spread the leftover twist so the seam closes
    v = N[-1] - T[0] * (N[-1] @ T[0])
    ang = math.atan2(v @ B[0], v @ N[0])
    th = np.arange(sides) / sides * TAU
    rings = []
    for i in range(n):
        a = th - ang * i / (n - 1) * -1.0
        rings.append(C[i] + radius * (np.cos(a)[:, None] * N[i] - np.sin(a)[:, None] * B[i]))
    return outward(_skin(rings, closed=True, crease=False))


def cap_shell(c, R, direction, alpha, lift=0.03, segs=20, rings=5, sink=0.12, edge=0.5):
    """Lens hugging a sphere (centre c, radius R): pupils, irises, eyelids. alpha: half angle in
    degrees, lift: height above the sphere relative to R, sink: how far it goes under."""
    a = math.radians(alpha)
    segs, rings = lod(segs, 8), lod(rings, 1)
    top, low = R * (1 + lift), R * (1 - sink)
    prof = [(0, low * math.cos(a))]
    prof.append((low * math.sin(a), low * math.cos(a)))
    for i in range(rings + 1):
        t = a * (1 - i / rings)
        r = top if i else R * (1 + lift * edge)
        prof.append((r * math.sin(t), r * math.cos(t)))
    prof[-1] = (0, top)
    return lathe(prof, segs, crease=False).aim(direction).at(c)


def extrude(poly, h, bevel=0.0):
    """Extrude a STAR-SHAPED (about its centroid) polygon, z from 0 to h, with a chamfer."""
    p = np.asarray(poly, float)
    x, y = p[:, 0], p[:, 1]
    if (x * np.roll(y, -1) - y * np.roll(x, -1)).sum() < 0:
        p = p[::-1]
    c = p.mean(0)

    def ring(k, z):
        q = c + (p - c) * k
        return np.column_stack([q, np.full(len(q), z)])

    k = 1 - bevel / np.linalg.norm(p - c, axis=1).mean()
    rings = [ring(k, 0), ring(1, bevel), ring(1, h - bevel), ring(k, h)] if bevel else [ring(1, 0), ring(1, h)]
    return _skin(rings, cap0=(*c, 0), cap1=(*c, h))


def star(R, r, h, n=5, bevel=0.04):
    a = np.arange(2 * n) / (2 * n) * TAU + math.pi / 2
    rad = np.where(np.arange(2 * n) % 2 == 0, R, r)
    return extrude(np.column_stack([rad * np.cos(a), rad * np.sin(a)]), h, bevel)


# --------------------------------------------------------------------------------------------
# Signed distance functions: f(P[n,3]) -> d[n], negative inside
# --------------------------------------------------------------------------------------------
def s_ball(c, r):
    c, r = np.asarray(c, float), np.asarray(r, float)
    if r.ndim == 0:
        return lambda P: np.linalg.norm(P - c, axis=1) - r

    def f(P):
        q = P - c
        k0 = np.linalg.norm(q / r, axis=1)
        k1 = np.linalg.norm(q / (r * r), axis=1)
        return np.where(k1 > 1e-9, k0 * (k0 - 1) / np.maximum(k1, 1e-9), -r.min())

    return f


def s_seg(a, b, ra, rb=None):
    """Capsule with a radius that changes from ra to rb."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    rb = ra if rb is None else rb

    def f(P):
        ab = b - a
        t = np.clip((P - a) @ ab / (ab @ ab), 0, 1)
        return np.linalg.norm(P - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)

    return f


def s_path(points, radius, n=14, smooth=True):
    """Tube through control points with varying radius."""
    C = catmull(points, n) if smooth else np.asarray(points, float)
    rad = np.atleast_1d(np.asarray(radius, float))
    R = np.interp(np.linspace(0, 1, len(C)), np.linspace(0, 1, len(rad)), rad)
    segs = [s_seg(C[i], C[i + 1], R[i], R[i + 1]) for i in range(len(C) - 1)]
    return lambda P: np.min([s(P) for s in segs], axis=0)


def s_box(c, size, r=0.1):
    c, h = np.asarray(c, float), np.asarray(size, float) / 2 - r

    def f(P):
        q = np.abs(P - c) - h
        return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r

    return f


def s_poly(points, axes=(0, 2)):
    """Infinite prism over a simple polygon in the given plane (default X/Z, i.e. seen from the front)."""
    p = np.asarray(points, float)

    def f(P):
        q = P[:, axes]
        d = np.full(len(q), np.inf)
        inside = np.zeros(len(q), bool)
        for i in range(len(p)):
            a, b = p[i], p[i - 1]
            e, w = b - a, q - a
            t = np.clip(w @ e / (e @ e), 0, 1)
            d = np.minimum(d, ((w - t[:, None] * e) ** 2).sum(1))
            cross = (a[1] > q[:, 1]) != (b[1] > q[:, 1])
            with np.errstate(divide="ignore", invalid="ignore"):
                xs = a[0] + (q[:, 1] - a[1]) * (e[0]) / (e[1] if e[1] else np.inf)
            inside ^= cross & (q[:, 0] < xs)
        return np.sqrt(d) * np.where(inside, -1, 1)

    return f


def s_slab(axis, lo, hi):
    return lambda P: np.abs(P[:, axis] - (lo + hi) / 2) - (hi - lo) / 2


def s_ell2(x, z, rx, rz, rot=0):
    """Infinite elliptical prism along Y."""
    a = math.radians(rot)
    ca, sa = math.cos(a), math.sin(a)

    def f(P):
        u, v = P[:, 0] - x, P[:, 2] - z
        q = np.column_stack([(u * ca + v * sa) / rx, (-u * sa + v * ca) / rz])
        k = np.linalg.norm(q, axis=1)
        k1 = np.linalg.norm(q / [rx, rz], axis=1)
        return np.where(k1 > 1e-9, k * (k - 1) / np.maximum(k1, 1e-9), -min(rx, rz))

    return f


def U(k, *fs):
    """Smooth union (metaball style blend of width k)."""

    def f(P):
        d = fs[0](P)
        for g in fs[1:]:
            e = g(P)
            h = np.maximum(k - np.abs(d - e), 0) / k
            d = np.minimum(d, e) - h * h * k * 0.25
        return d

    return f


def I(k, *fs):
    """Smooth intersection."""
    u = U(k, *[(lambda g: lambda P: -g(P))(g) for g in fs])
    return lambda P: -u(P)


def D(k, a, *bs):
    """a minus every b, with a filleted edge of width k."""
    return I(k, a, *[(lambda g: lambda P: -g(P))(g) for g in bs])


def grow(f, r):
    return lambda P: f(P) - r


def s_rot(f, rx=0, ry=0, rz=0, about=(0, 0, 0)):
    R, a = rot_matrix(rx, ry, rz), np.asarray(about, float)
    return lambda P: f((P - a) @ R + a)


def s_mirror(f):
    """Symmetric across x=0; model the +X side."""
    return lambda P: f(np.column_stack([np.abs(P[:, 0]), P[:, 1:]]))


def skin(body, shape, lift=0.03, deep=0.35, k=0.03):
    """A slab lying on the +Y side of an SDF body, cut to a front-view 2D shape (bellies, mouths).
    `deep` is buried inside the body; keep it well above the mesh resolution or the slab tears."""
    front = lambda P: 0.02 - P[:, 1]  # keep only y > 0
    return I(k, shape, grow(body, lift), lambda P: -(body(P) + deep), front)


def grad(f, P, e=1e-3):
    E = np.eye(3) * e
    return np.column_stack([(f(P + E[i]) - f(P - E[i])) / (2 * e) for i in range(3)])


def front_y(f, x, z, y0=6.0, y1=-6.0, n=600):
    """Y of the first surface hit coming from the front at (x, z)."""
    y = np.linspace(y0, y1, n)
    d = f(np.column_stack([np.full(n, float(x)), y, np.full(n, float(z))]))
    hit = np.nonzero(d < 0)[0]
    if not len(hit):
        raise ValueError(f"front_y: nothing at x={x} z={z}")
    i = hit[0]
    return float(y[i] if i == 0 else y[i - 1] + (y[i] - y[i - 1]) * d[i - 1] / (d[i - 1] - d[i]))


def on(f, x, z):
    return vec(x, front_y(f, x, z), z)


def _dual_table():
    """For each of the 256 inside/outside corner patterns: which surface patch each of the 12 cell
    edges belongs to. One vertex per patch (instead of one per cell) keeps the mesh manifold."""
    corner = lambda o: o[0] * 4 + o[1] * 2 + o[2]
    edges = []  # (axis, corner a, corner b)
    for a in range(3):
        for o in np.ndindex(2, 2, 2):
            if o[a] == 0:
                q = list(o)
                q[a] = 1
                edges.append((a, corner(o), corner(q)))
    eid = {frozenset(e[1:]): i for i, e in enumerate(edges)}
    faces = []
    for a in range(3):
        u, v = (a + 1) % 3, (a + 2) % 3
        for side in (0, 1):
            ring = []
            for du, dv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                o = [0, 0, 0]
                o[a], o[u], o[v] = side, du, dv
                ring.append(corner(o))
            faces.append(ring)
    table, count = np.full((256, 12), -1), np.zeros(256, int)
    for cfg in range(256):
        ins = [cfg >> i & 1 for i in range(8)]
        parent = {i: i for i, (_, p, q) in enumerate(edges) if ins[p] != ins[q]}

        def find(i):
            while parent[i] != i:
                i = parent[i]
            return i

        for ring in faces:
            cut = [eid[frozenset((ring[i], ring[(i + 1) % 4]))] for i in range(4)]
            live = [e for e in cut if e in parent]
            if len(live) == 2:
                parent[find(live[0])] = find(live[1])
            elif len(live) == 4:  # ambiguous face: keep the two inside corners apart
                for i in range(4):
                    if ins[ring[i]]:
                        parent[find(cut[i - 1])] = find(cut[i])
        roots = sorted({find(i) for i in parent})
        count[cfg] = len(roots)
        for i in parent:
            table[cfg, i] = roots.index(find(i))
    return edges, table, count


_EDGES, _PATCH, _NPATCH = _dual_table()


def _surface_nets(f, lo, hi, h):
    n = np.ceil((hi - lo) / h).astype(int) + 1
    ax = [lo[i] + np.arange(n[i]) * h for i in range(3)]
    G = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
    d = np.concatenate([f(G[i : i + 200000]) for i in range(0, len(G), 200000)]).reshape(n)
    d = np.where(d == 0, 1e-9, d)
    s = d < 0
    cn = n - 1
    off = np.array(list(np.ndindex(2, 2, 2)))
    cfg = np.zeros(cn, int)
    for i, o in enumerate(off):
        cfg |= s[o[0] : o[0] + cn[0], o[1] : o[1] + cn[1], o[2] : o[2] + cn[2]].astype(int) << i
    act = (cfg > 0) & (cfg < 255)
    cell = np.argwhere(act)
    ccfg = cfg[act]
    first = np.concatenate([[0], np.cumsum(_NPATCH[ccfg])])
    base = np.full(cn, -1)
    base[act] = first[:-1]
    acc, cnt = np.zeros((first[-1], 3)), np.zeros(first[-1])
    lookup = {}
    for e, (a, p, q) in enumerate(_EDGES):
        lookup[(a, tuple(np.delete(off[p], a)))] = e
        k = _PATCH[ccfg, e]
        on_ = k >= 0
        c = cell[on_]
        d0, d1 = d[tuple((c + off[p]).T)], d[tuple((c + off[q]).T)]
        pos = c + off[p] + np.eye(3)[a] * (d0 / (d0 - d1))[:, None]
        v = first[:-1][on_] + k[on_]
        np.add.at(acc, v, pos)
        np.add.at(cnt, v, 1)
    V = lo + acc / cnt[:, None] * h
    F = []
    for a in range(3):
        u, v = (a + 1) % 3, (a + 2) % 3
        A = np.moveaxis(np.moveaxis(s, a, 0)[:-1], 0, a)
        B = np.moveaxis(np.moveaxis(s, a, 0)[1:], 0, a)
        e = np.argwhere(A != B)
        e = e[(e[:, u] > 0) & (e[:, v] > 0) & (e[:, u] < cn[u]) & (e[:, v] < cn[v])]
        ins = A[tuple(e.T)]

        def vert(du, dv):  # vertex of the cell at -du,-dv that owns this grid edge
            c = e.copy()
            c[:, u] -= du
            c[:, v] -= dv
            local = {u: du, v: dv}
            ed = lookup[(a, tuple(local[i] for i in range(3) if i != a))]
            t = tuple(c.T)
            return base[t] + _PATCH[cfg[t], ed]

        q = np.column_stack([vert(1, 1), vert(0, 1), vert(0, 0), vert(1, 0)])
        q[~ins] = q[~ins][:, ::-1]
        F.append(q)
    return Mesh(V, np.vstack(F), False)


def _project(f, V, h, steps=3):
    for _ in range(steps):
        g = grad(f, V)
        g2 = np.maximum((g * g).sum(1), 0.05)
        s = (f(V) / g2)[:, None] * g
        l = np.linalg.norm(s, axis=1, keepdims=True)
        V = V - s * np.minimum(1, 0.5 * h / np.maximum(l, 1e-12))
    return V


def blob(f, tris=2500, bound=5.0, relax=3):
    """Polygonise an SDF with roughly `tris` triangles, relax the mesh and snap it to the surface."""
    tris *= _detail
    c = 0.25
    ax = np.arange(-bound, bound + c, c)
    G = np.stack(np.meshgrid(ax, ax, ax, indexing="ij"), -1).reshape(-1, 3)
    near = np.concatenate([np.abs(f(G[i : i + 200000])) < c * 1.2 for i in range(0, len(G), 200000)])
    if not near.any():
        raise ValueError("blob: empty shape")
    lo, hi = G[near].min(0) - c, G[near].max(0) + c
    h = max((hi - lo).max() / 40, 0.02)
    m = None
    for _ in range(4):
        # odd offset keeps symmetric shapes from landing exactly on grid nodes
        m = _surface_nets(f, lo - h * 1.37, hi + h * 1.63, h)
        ratio = m.tris / tris
        if 0.93 < ratio < 1.03:
            break
        h *= math.sqrt(ratio / 0.98)
    # a very thin feature can still tie a rare knot in the mesh; shifting the grid unties it
    for shift in (0.0, 0.31, 0.17, 0.43, 0.07):
        if shift:
            m = _surface_nets(f, lo - h * (1.37 + shift), hi + h * 1.63, h)
        out = drop_crumbs(_relax(f, m, h, relax))
        if not check_mesh(out):
            break
    return out


def _relax(f, m, h, relax):
    e = np.vstack([m.F[:, [0, 1]], m.F[:, [1, 2]], m.F[:, [2, 3]], m.F[:, [3, 0]]])
    V = _project(f, m.V, h)
    for _ in range(relax):
        acc, cnt = np.zeros_like(V), np.zeros(len(V))
        np.add.at(acc, e[:, 0], V[e[:, 1]])
        np.add.at(acc, e[:, 1], V[e[:, 0]])
        np.add.at(cnt, e[:, 0], 1)
        np.add.at(cnt, e[:, 1], 1)
        V = _project(f, V * 0.4 + acc / cnt[:, None] * 0.6, h, 2)
    m.V = V
    return m


# --------------------------------------------------------------------------------------------
# Checks and normals
# --------------------------------------------------------------------------------------------
def components(m):
    """Component label per vertex."""
    lab = np.arange(len(m.V))
    T = m.F.copy()
    T[T[:, 3] < 0, 3] = T[T[:, 3] < 0, 0]
    while True:
        lo = lab[T].min(1)
        new = lab.copy()
        for i in range(4):
            np.minimum.at(new, T[:, i], lo)
        new = new[new]
        if (new == lab).all():
            return lab
        lab = new


def volumes(m):
    """{component label: signed volume}; positive means normals point outwards."""
    T = m.triangles()
    a, b, c = m.V[T[:, 0]], m.V[T[:, 1]], m.V[T[:, 2]]
    v = np.einsum("ij,ij->i", a, np.cross(b, c)) / 6
    lab = components(m)[T[:, 0]]
    ids, inv = np.unique(lab, return_inverse=True)
    return dict(zip(ids.tolist(), np.bincount(inv.reshape(-1), v).tolist()))


def drop_crumbs(m, frac=0.004):
    """Remove stray fragments far smaller than the largest piece."""
    vol = volumes(m)
    keep = [k for k, v in vol.items() if v > max(vol.values()) * frac]
    if len(keep) == len(vol):
        return m
    ok = np.isin(components(m), keep)
    F = m.F[ok[m.F[:, 0]]]
    new = np.append(np.cumsum(ok) - 1, -1)  # index -1 (no vertex) maps to itself
    return Mesh(m.V[ok], new[F], m.crease[ok[m.F[:, 0]]])


def outward(m):
    return m.flipped() if sum(volumes(m).values()) < 0 else m


def edge_table(m):
    """Directed edges as (a, b, face)."""
    quad = m.F[:, 3] >= 0
    i = np.arange(len(m.F))
    F = m.F
    last = np.where(quad, F[:, 3], F[:, 2])
    return np.vstack([
        np.column_stack([F[:, 0], F[:, 1], i]),
        np.column_stack([F[:, 1], F[:, 2], i]),
        np.column_stack([F[quad, 2], F[quad, 3], i[quad]]),
        np.column_stack([last, F[:, 0], i]),
    ])


def check_mesh(m):
    """List of problems (empty = closed, consistently wound, outward, no loose or degenerate bits)."""
    bad = []
    if not np.isfinite(m.V).all():
        return ["non-finite vertices"]
    used = np.zeros(len(m.V), bool)
    used[m.F[m.F >= 0]] = True
    if not used.all():
        bad.append(f"{(~used).sum()} loose vertices")
    E = edge_table(m)
    n = len(m.V)
    fwd, cnt = np.unique(E[:, 0] * n + E[:, 1], return_counts=True)
    if (cnt > 1).any():
        bad.append(f"{(cnt > 1).sum()} non-manifold or flipped edges")
    if len(np.setdiff1d(fwd, np.unique(E[:, 1] * n + E[:, 0]))):
        bad.append("open boundary edges")
    neg = [v for v in volumes(m).values() if v <= 1e-9]
    if neg:
        bad.append(f"{len(neg)} inside-out or flat pieces")
    T = m.triangles()
    ar = np.linalg.norm(np.cross(m.V[T[:, 1]] - m.V[T[:, 0]], m.V[T[:, 2]] - m.V[T[:, 0]]), axis=1) / 2
    if (ar < 1e-9).any():
        bad.append(f"{(ar < 1e-9).sum()} degenerate triangles")
    return bad


def face_normals(m):
    F = m.F
    d = np.where(F[:, 3] >= 0, F[:, 3], F[:, 0])
    N = np.cross(m.V[F[:, 2]] - m.V[F[:, 0]], m.V[d] - m.V[F[:, 1]])
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def sharp_edges(m, angle=42):
    """Set of (lo, hi) vertex pairs that should be shaded hard."""
    E = edge_table(m)
    N = face_normals(m)
    key = np.minimum(E[:, 0], E[:, 1]) * len(m.V) + np.maximum(E[:, 0], E[:, 1])
    o = np.argsort(key, kind="stable")
    k = key[o]
    i = np.nonzero(k[1:] == k[:-1])[0]
    f, g = E[o[i], 2], E[o[i + 1], 2]
    s = m.crease[f] & m.crease[g] & ((N[f] * N[g]).sum(1) < math.cos(math.radians(angle)))
    ks = k[i][s]
    return set(zip((ks // len(m.V)).tolist(), (ks % len(m.V)).tolist()))
