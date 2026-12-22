"""Tiny numpy rasteriser and PNG writer: previews the characters without Blender."""
import math
import struct
import zlib

import numpy as np

import rot_geo as g


def write_png(path, img):
    """img: (h, w, 3) floats 0..1, already in display (sRGB) values."""
    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = np.hstack([np.zeros((h, 1), np.uint8), a.reshape(h, -1)]).tobytes()
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                 + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def sheet(images, cols=4):
    h, w, _ = images[0].shape
    rows = math.ceil(len(images) / cols)
    out = np.zeros((rows * h, cols * w, 3))
    for i, im in enumerate(images):
        r, c = divmod(i, cols)
        out[r * h : (r + 1) * h, c * w : (c + 1) * w] = im
    return out


def corner_normals(m, angle=42):
    T, N = m.triangles(), None
    crease = np.concatenate([m.crease, m.crease[m.F[:, 3] >= 0]])
    N = np.cross(m.V[T[:, 1]] - m.V[T[:, 0]], m.V[T[:, 2]] - m.V[T[:, 0]])
    U = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    ci = T.ravel()
    cf = np.repeat(np.arange(len(T)), 3)
    o = np.argsort(ci, kind="stable")
    start = np.searchsorted(ci[o], np.arange(len(m.V)))
    val = np.bincount(ci, minlength=len(m.V))
    out = np.zeros((len(ci), 3))
    cos = math.cos(math.radians(angle))
    for j in range(val.max()):
        ok = j < val[ci]
        f = cf[o[np.minimum(start[ci] + j, len(ci) - 1)]]
        use = ok & (~crease[cf] | ((U[f] * U[cf]).sum(1) > cos))
        out += N[f] * use[:, None]
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)
    return out.reshape(-1, 3, 3)


def render(parts, size=360, yaw=-28, pitch=10, bg=(0.80, 0.86, 0.93)):
    """parts: [(Mesh, (r,g,b) 0..255, material name)]. yaw=0 looks at the face, 180 at the back."""
    # rotate the model so that the camera sits on +Y looking to -Y
    R = g.rot_matrix(rx=pitch) @ g.rot_matrix(rz=yaw)
    allv = np.vstack([p[0].V for p in parts]) @ R.T
    lo, hi = allv.min(0), allv.max(0)
    sc = size * 0.92 / max(hi[0] - lo[0], hi[2] - lo[2])
    cx, cz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
    zb = np.full((size, size), -1e9)
    img = np.ones((size, size, 3)) * np.asarray(bg)
    L1, L2 = g.unit((0.45, 0.65, 0.75)), g.unit((-0.8, 0.3, 0.2))
    H = g.unit(L1 + g.vec(0, 1, 0))
    for m, col, mat, *_ in parts:
        V = m.V @ R.T
        T = m.triangles()
        N = corner_normals(m) @ R.T
        # screen x is mirrored: looking along -Y, +X is on the left
        X = size / 2 - (V[:, 0] - cx) * sc
        Y = size / 2 - (V[:, 2] - cz) * sc
        base = (np.asarray(col) / 255.0) ** 2.2
        for t, nn in zip(T, N):
            x, y, d = X[t], Y[t], V[t, 1]
            ar = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
            if ar >= -1e-9:  # back face (screen y points down, so front faces are clockwise)
                continue
            x0, x1 = max(int(x.min()), 0), min(int(x.max()) + 1, size - 1)
            y0, y1 = max(int(y.min()), 0), min(int(y.max()) + 1, size - 1)
            px, py = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            b = ((x[2] - x[1]) * (py - y[1]) - (y[2] - y[1]) * (px - x[1])) / ar
            c = ((x[0] - x[2]) * (py - y[2]) - (y[0] - y[2]) * (px - x[2])) / ar
            w = np.stack([b, c, 1 - b - c], -1)
            ok = (w >= -1e-6).all(-1)
            if not ok.any():
                continue
            z = w @ d
            sub = zb[y0 : y1 + 1, x0 : x1 + 1]
            ok &= z > sub
            if not ok.any():
                continue
            sub[ok] = z[ok]
            n = w[ok] @ nn
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            if mat == "Neon":
                c3 = np.tile(base, (len(n), 1)) * 1.05
            else:
                dif = 0.8 * np.maximum(n @ L1, 0) + 0.2 * np.maximum(n @ L2, 0) + 0.38 + 0.16 * n[:, 2]
                sp = np.maximum(n @ H, 0) ** (60 if mat in ("Glass", "Metal") else 25)
                k = {"Glass": 0.6, "Metal": 0.5, "Fabric": 0.0, "Wood": 0.05}.get(mat, 0.12)
                c3 = base * dif[:, None] + (sp * k)[:, None]
            img[y0 : y1 + 1, x0 : x1 + 1][ok] = np.clip(c3, 0, 1) ** (1 / 2.2)
    return img
