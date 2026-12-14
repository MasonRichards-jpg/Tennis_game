"""Bakes a high-poly racket OBJ into a light, game-ready OBJ for the held racket.

  python tools/bake_racket.py <source.obj> <out.obj> [cell_mm]

- Re-orients it: handle butt at the origin, racket along +Y, string face pointing +Z (meters).
  That's the convention entities/racket/racket.tscn expects.
- Simplifies the frame by vertex clustering (cell_mm grid, default 4 mm).
- Replaces the (very dense) string meshes with simple crossing string strips.
Only numpy is needed.
"""
import sys
import numpy as np

src, dst = sys.argv[1], sys.argv[2]
cell = (float(sys.argv[3]) if len(sys.argv) > 3 else 4.0) / 1000.0

V = []
faces = []  # (object name, material, [vertex indices])
obj = mat = None
with open(src) as f:
    for line in f:
        if line.startswith("v "):
            V.append(line.split()[1:4])
        elif line.startswith("f "):
            faces.append((obj, mat, [int(p.split("/")[0]) - 1 for p in line.split()[1:]]))
        elif line.startswith("o "):
            obj = line.split()[1]
        elif line.startswith("usemtl "):
            mat = line.split()[1]
V = np.array(V, dtype=np.float64)
is_string = lambda o: o.lower().startswith("string")

# --- Orientation -----------------------------------------------------------------------------
frame_idx = np.unique(np.concatenate([np.array(fv) for o, m, fv in faces if not is_string(o)]))
string_idx = np.unique(np.concatenate([np.array(fv) for o, m, fv in faces if is_string(o)]))
center = V.mean(0)
c = V - center
w, vec = np.linalg.eigh(np.cov(c.T))
normal = vec[:, 0]                       # thinnest direction = face normal
axis = vec[:, 2]                         # longest direction = along the racket
head = V[string_idx].mean(0)
if np.dot(head - center, axis) < 0:      # +Y points from handle to head
    axis = -axis
if normal[2] < 0:
    normal = -normal
x = np.cross(axis, normal)
R = np.stack([x, axis, normal])          # rows: new X, Y, Z
P = (V - center) @ R.T
P[:, 1] -= P[frame_idx, 1].min()         # butt of the handle at y = 0
P[:, 0] -= P[frame_idx, 0].mean()
P[:, 2] -= P[frame_idx, 2].mean()
print("racket length %.3f m, width %.3f m" % (np.ptp(P[frame_idx, 1]), np.ptp(P[frame_idx, 0])))

# --- Frame: vertex clustering ----------------------------------------------------------------
keys = np.floor(P / cell).astype(np.int64)
uniq, cluster = np.unique(keys, axis=0, return_inverse=True)
cluster = cluster.reshape(-1)
sums = np.zeros((len(uniq), 3)); np.add.at(sums, cluster, P)
counts = np.bincount(cluster, minlength=len(uniq))[:, None]
CV = sums / np.maximum(counts, 1)

out_faces = {}
seen = set()
for o, m, fv in faces:
    if is_string(o):
        continue
    for i in range(1, len(fv) - 1):      # fan-triangulate
        t = (cluster[fv[0]], cluster[fv[i]], cluster[fv[i + 1]])
        if len(set(t)) < 3:
            continue
        k = tuple(sorted(t)) + (m,)
        if k in seen:
            continue
        seen.add(k)
        out_faces.setdefault(m, []).append(t)
used = sorted({v for tris in out_faces.values() for t in tris for v in t})
remap = {v: i for i, v in enumerate(used)}
verts = [CV[v] for v in used]

# --- Strings: crossing strips clipped to the string bed's ellipse --------------------------
S = P[string_idx]
cx, cy = (S[:, 0].max() + S[:, 0].min()) / 2, (S[:, 1].max() + S[:, 1].min()) / 2
ax, ay = np.ptp(S[:, 0]) / 2 * 0.97, np.ptp(S[:, 1]) / 2 * 0.97
string_tris = []
half_w = 0.0011
def strip(a, b, z):
    base = len(verts)
    d = b - a; d /= np.linalg.norm(d); n = np.array([-d[1], d[0]]) * half_w
    for p in (a - n, a + n, b + n, b - n):
        verts.append(np.array([p[0], p[1], z]))
    string_tris.extend([(base, base + 1, base + 2), (base, base + 2, base + 3)])
def chord(along_y, t):  # t in -1..1 across the ellipse
    s = np.sqrt(max(0.0, 1 - t * t))
    if along_y:
        x0 = cx + t * ax; return np.array([x0, cy - s * ay]), np.array([x0, cy + s * ay])
    y0 = cy + t * ay; return np.array([cx - s * ax, y0]), np.array([cx + s * ax, y0])
for t in np.linspace(-0.92, 0.92, 16):   # mains
    a, b = chord(True, t); strip(a, b, 0.0006); strip(a, b, -0.0006)
for t in np.linspace(-0.94, 0.94, 19):   # crosses
    a, b = chord(False, t); strip(a, b, 0.0012); strip(a, b, -0.0012)

# --- Write OBJ + MTL ------------------------------------------------------------------------
colors = {"Iron": (0.75, 0.75, 0.78), "Plastic": (0.1, 0.12, 0.14), "Rubber": (0.05, 0.05, 0.05), "String": (0.95, 0.95, 0.9)}
mtl = dst[:-4] + ".mtl"
with open(mtl, "w") as f:
    for name, (r, g, b) in colors.items():
        f.write("newmtl %s\nKd %.3f %.3f %.3f\n\n" % (name, r, g, b))
with open(dst, "w") as f:
    f.write("# baked by tools/bake_racket.py\nmtllib %s\n" % mtl.replace("\\", "/").split("/")[-1])
    for v in verts:
        f.write("v %.5f %.5f %.5f\n" % tuple(v))
    for m, tris in out_faces.items():
        f.write("usemtl %s\n" % m)
        for t in tris:
            f.write("f %d %d %d\n" % tuple(remap[v] + 1 for v in t))
    f.write("usemtl String\n")
    for t in string_tris:
        f.write("f %d %d %d\n" % tuple(v + 1 for v in t))
print("wrote %s: %d verts, %d frame tris, %d string tris" % (dst, len(verts), sum(len(t) for t in out_faces.values()), len(string_tris)))
