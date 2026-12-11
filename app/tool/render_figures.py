"""Ilustraciones 3D de la app (boxeo y bird dog), renderizadas con un modelo 3D propio.

El cuerpo se modela con formas 3D suaves (cápsulas y elipsoides unidas con "smooth union"),
se ilumina con luz principal, relleno, contraluz y oclusión ambiental, y proyecta sombra suave.
Todo es código propio: no usa imágenes de terceros.

Uso (desde la carpeta app):
    python -I tool/render_figures.py            # todas las posturas
    python -I tool/render_figures.py jab bird_dog_end --preview salida.png

Genera assets/exercises/figures/<postura>.png (con coleta) y <postura>_m.png (pelo corto).
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path('assets/exercises/figures')
W, H = 480, 480  # salida
SS = 1.6  # supermuestreo (antialias)

# ---------- utilidades vectoriales ----------

def v(*a):
    return np.array(a, dtype=np.float64)


def norm(a):
    return a / np.linalg.norm(a)


def rot_y(vec, deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    x, y, z = vec
    return v(c * x + s * z, y, -s * x + c * z)


def ik(a, t, l1, l2, pole):
    """Articulación media (codo/rodilla) de una cadena de dos huesos."""
    d = t - a
    dist = min(np.linalg.norm(d), (l1 + l2) * 0.999)
    dirv = norm(d)
    t = a + dirv * dist
    x = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(l1 * l1 - x * x, 0.0))
    p = pole - dirv * np.dot(pole, dirv)
    p = norm(p) if np.linalg.norm(p) > 1e-6 else v(0, 1, 0)
    return a + dirv * x + p * h, t


# ---------- materiales ----------

MAT = {
    'skin': (0.89, 0.66, 0.52),
    'top': (0.50, 0.32, 0.84),
    'legs': (0.24, 0.15, 0.40),
    'shoe': (0.96, 0.95, 0.99),
    'sole': (0.62, 0.45, 0.95),
    'hair': (0.17, 0.11, 0.16),
    'glove': (0.90, 0.27, 0.32),
    'mat': (0.80, 0.72, 0.95),
}

# ---------- primitivas SDF (vectorizadas sobre p: (N,3)) ----------

class Capsule:
    def __init__(self, a, b, r1, r2, mat):
        self.a, self.b, self.r1, self.r2, self.mat = a, b, r1, r2, mat

    def sdf(self, p):
        ba = self.b - self.a
        pa = p - self.a
        t = np.clip(pa @ ba / (ba @ ba), 0, 1)
        r = self.r1 + (self.r2 - self.r1) * t
        return np.linalg.norm(pa - t[:, None] * ba, axis=1) - r

    def bounds(self):
        r = max(self.r1, self.r2)
        return np.minimum(self.a, self.b) - r, np.maximum(self.a, self.b) + r


class Ellipsoid:
    def __init__(self, c, radii, frame, mat):
        # frame: matriz 3x3 con los ejes locales (filas: lateral, arriba, frente)
        self.c, self.r, self.f, self.mat = c, np.array(radii), frame, mat

    def sdf(self, p):
        q = (p - self.c) @ self.f.T
        k0 = np.linalg.norm(q / self.r, axis=1)
        k1 = np.linalg.norm(q / (self.r * self.r), axis=1)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-9)

    def bounds(self):
        m = self.r.max()
        return self.c - m, self.c + m


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


# ---------- modelo del cuerpo ----------

def body(pose, hair='ponytail'):
    """Devuelve la lista de primitivas a partir de una postura (posiciones de manos y pies)."""
    up = v(0, 1, 0)
    yaw = pose.get('yaw', 0)
    fwd = rot_y(v(1, 0, 0), yaw)
    right = np.cross(fwd, up)
    lean, side = math.radians(pose.get('lean', 0)), math.radians(pose.get('side', 0))
    spine = norm(up * math.cos(lean) + fwd * math.sin(lean) + right * math.sin(side))
    if 'spine' in pose:
        spine = norm(v(*pose['spine']))
    # Ejes del tronco: lateral (derecha), arriba (columna), frente.
    front = norm(np.cross(spine, right))
    right = norm(np.cross(front, spine))
    frame = np.stack([right, spine, front])

    P = v(*pose['pelvis'])
    prims = []
    ell = lambda c, r, m: prims.append(Ellipsoid(c, r, frame, m))
    cap = lambda a, b, r1, r2, m: prims.append(Capsule(a, b, r1, r2, m))

    # Tronco
    ell(P, (0.165, 0.12, 0.115), 'legs')
    ell(P + spine * 0.19, (0.125, 0.12, 0.095), 'skin')
    chest = P + spine * 0.36
    ell(chest, (0.165, 0.15, 0.11), 'top')
    ell(chest + front * 0.055 - spine * 0.03, (0.13, 0.075, 0.07), 'top')
    sh_c = P + spine * 0.47
    neck = P + spine * 0.55
    cap(sh_c, neck + spine * 0.05, 0.05, 0.045, 'skin')
    head_c = P + spine * 0.69 + front * 0.015 + v(*pose.get('head', (0, 0, 0)))
    hf = np.stack([right, norm(head_c - neck), norm(np.cross(norm(head_c - neck), right))])
    prims.append(Ellipsoid(head_c, (0.088, 0.112, 0.1), hf, 'skin'))
    hup, hfr = hf[1], hf[2]
    # Pelo
    prims.append(Ellipsoid(head_c + hup * 0.03 - hfr * 0.035, (0.094, 0.1, 0.092), hf, 'hair'))
    if hair == 'ponytail':
        base = head_c + hup * 0.05 - hfr * 0.1
        cap(base, base - hfr * 0.07 - hup * 0.17, 0.04, 0.022, 'hair')
        prims.append(Ellipsoid(base, (0.045, 0.045, 0.045), hf, 'hair'))
    # Rostro mínimo: la nariz sugiere la dirección de la cabeza.
    for s_ in (-1, 1):
        eye = head_c + hfr * 0.082 + hup * 0.012 + hf[0] * s_ * 0.034
        prims.append(Ellipsoid(eye, (0.011, 0.014, 0.008), hf, 'hair'))
    cap(head_c + hfr * 0.09 + hup * 0.0, head_c + hfr * 0.105 - hup * 0.02, 0.014, 0.012, 'skin')

    # Brazos
    gloves = pose.get('gloves', False)
    for s, key in ((-1, 'l'), (1, 'r')):
        sh = sh_c + right * s * 0.175 - spine * 0.015
        cap(sh_c + right * s * 0.09, sh, 0.06, 0.055, 'skin')  # hombro
        cap(sh_c + right * s * 0.08 + front * 0.02, chest + right * s * 0.1 + front * 0.06, 0.018, 0.018, 'top')  # tirante
        hand = v(*pose[key + 'hand'])
        pole = v(*pose.get(key + 'elbow', (0, -1, 0)))
        elbow, hand = ik(sh, hand, 0.28, 0.27, pole)
        cap(sh, elbow, 0.056, 0.044, 'skin')
        cap(elbow, hand, 0.044, 0.034, 'skin')
        if gloves:
            g = norm(hand - elbow)
            prims.append(Ellipsoid(hand + g * 0.05, (0.07, 0.07, 0.07), frame, 'glove'))
            cap(hand - g * 0.02, hand + g * 0.01, 0.05, 0.055, 'glove')
        else:
            g = norm(hand - elbow)
            prims.append(Ellipsoid(hand + g * 0.04, (0.04, 0.05, 0.035), frame, 'skin'))

    # Piernas
    for s, key in ((-1, 'l'), (1, 'r')):
        hip = P + right * s * 0.09 - spine * 0.04
        ankle = v(*pose[key + 'foot'])
        pole = v(*pose.get(key + 'knee', tuple(fwd)))
        knee, ankle = ik(hip, ankle, 0.44, 0.43, pole)
        cap(hip, knee, 0.098, 0.064, 'legs')
        cap(knee + (ankle - knee) * 0.12, knee + (ankle - knee) * 0.45, 0.06, 0.056, 'legs')
        cap(knee, ankle, 0.06, 0.042, 'legs')
        toe_dir = norm(v(*pose.get(key + 'toe', tuple(fwd))))
        heel = ankle - toe_dir * 0.035 + v(0, -0.035, 0)
        toe = ankle + toe_dir * 0.15 + v(0, -0.05, 0) * (1 if pose.get(key + 'flat', True) else 0)
        cap(heel, toe, 0.045, 0.036, 'shoe')
        cap(heel - v(0, 0.025, 0), toe - v(0, 0.02, 0), 0.03, 0.026, 'sole')
    return prims


# ---------- render ----------

def scene_sdf(prims, p, k=0.035):
    ds = np.stack([pr.sdf(p) for pr in prims])
    d = ds[0]
    for i in range(1, len(ds)):
        d = smin(d, ds[i], k)
    return d, ds


def render(prims, cam_dir, center, scale, floor_mat=False):
    w, h = int(W * SS), int(H * SS)
    cdir = norm(cam_dir)
    fwd = -cdir
    rgt = norm(np.cross(fwd, v(0, 1, 0)))
    upv = np.cross(rgt, fwd)
    xs = (np.arange(w) - w / 2 + 0.5) / w * scale
    ys = (h / 2 - np.arange(h) - 0.5) / h * scale
    X, Y = np.meshgrid(xs, ys)
    ro = center + cdir * 4 + X.reshape(-1, 1) * rgt + Y.reshape(-1, 1) * upv
    n = ro.shape[0]

    # Límites de la figura para no marchar rayos vacíos.
    lo = np.min([pr.bounds()[0] for pr in prims], axis=0) - 0.05
    hi = np.max([pr.bounds()[1] for pr in prims], axis=0) + 0.05
    inv = 1 / np.where(np.abs(fwd) < 1e-9, 1e-9, fwd)
    t0 = (lo - ro) * inv
    t1 = (hi - ro) * inv
    tmin = np.max(np.minimum(t0, t1), axis=1)
    tmax = np.min(np.maximum(t0, t1), axis=1)
    hitbox = tmax > np.maximum(tmin, 0)

    t = np.maximum(tmin, 0)
    hit = np.zeros(n, bool)
    active = np.where(hitbox)[0]
    for _ in range(90):
        if active.size == 0:
            break
        p = ro[active] + fwd * t[active, None]
        d, _ = scene_sdf(prims, p)
        t[active] += d * 0.9
        done = d < 0.0008
        hit[active[done]] = True
        gone = t[active] > tmax[active]
        active = active[~done & ~gone]

    light = norm(cdir * 0.55 + v(0, 0.85, 0) - rgt * 0.45)
    # Fondo: degradado lila y suelo con sombra suave.
    bg_top, bg_bot = np.array((0.985, 0.975, 1.0)), np.array((0.93, 0.905, 0.985))
    yy = np.repeat(np.linspace(0, 1, h), w)
    col = bg_top * (1 - yy[:, None]) + bg_bot * yy[:, None]

    # Suelo (y = 0)
    with np.errstate(divide='ignore', invalid='ignore'):
        tf = -ro[:, 1] / fwd[1]
    fl = (tf > 0) & ~hit
    if fwd[1] < 0:
        fp = ro + fwd * tf[:, None]
        idx = np.where(fl)[0]
        near = np.linalg.norm((fp[idx] - np.array([center[0], 0, center[2]]))[:, [0, 2]], axis=1)
        sel = idx[near < 1.6]
        sh = np.ones(sel.size)
        if sel.size:
            q = fp[sel] + v(0, 0.002, 0)
            tt = np.full(sel.size, 0.02)
            act = np.arange(sel.size)
            for _ in range(48):
                if act.size == 0:
                    break
                p = q[act] + light * tt[act, None]
                d, _ = scene_sdf(prims, p)
                sh[act] = np.minimum(sh[act], np.clip(9 * d / tt[act], 0, 1))
                tt[act] += np.clip(d, 0.01, 0.12)
                act = act[(d > 0.0005) & (tt[act] < 2.5)]
            # Oclusión de contacto debajo de la figura
            p = fp[sel] + v(0, 0.04, 0)
            d, _ = scene_sdf(prims, p)
            ao = np.clip(0.55 + d * 6, 0.55, 1)
            fade = np.clip(1 - near[near < 1.6] / 1.6, 0, 1)
            shade = 1 - (1 - sh * ao) * 0.32 * fade
            base = col[sel]
            if floor_mat:
                mz = np.abs(fp[sel][:, 2] - center[2]) < 0.32
                mx = np.abs(fp[sel][:, 0] - center[0]) < 1.0
                m = mz & mx
                base = np.where(m[:, None], np.array(MAT['mat']) * 0.55 + base * 0.45, base)
            col[sel] = base * shade[:, None]

    idx = np.where(hit)[0]
    if idx.size:
        p = ro[idx] + fwd * t[idx, None]
        e = 0.0012
        nrm = np.zeros_like(p)
        for a in range(3):
            o = np.zeros(3)
            o[a] = e
            nrm[:, a] = scene_sdf(prims, p + o)[0] - scene_sdf(prims, p - o)[0]
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
        # Color mezclado suavemente entre piezas cercanas.
        _, ds = scene_sdf(prims, p)
        wgt = np.exp(-(ds - ds.min(axis=0)) / 0.006)
        mats = np.array([MAT[pr.mat] for pr in prims])
        base = (wgt.T @ mats) / wgt.sum(axis=0)[:, None]
        # Iluminación
        dif = np.clip(nrm @ light, 0, 1)
        # Sombra propia suave
        sh = np.ones(idx.size)
        tt = np.full(idx.size, 0.02)
        act = np.arange(idx.size)
        q = p + nrm * 0.004
        for _ in range(32):
            if act.size == 0:
                break
            d, _ = scene_sdf(prims, q[act] + light * tt[act, None])
            sh[act] = np.minimum(sh[act], np.clip(10 * d / tt[act], 0, 1))
            tt[act] += np.clip(d, 0.008, 0.1)
            act = act[(d > 0.0005) & (tt[act] < 1.5)]
        ao = np.ones(idx.size)
        for i, s in enumerate((0.02, 0.05, 0.09)):
            d, _ = scene_sdf(prims, p + nrm * s)
            ao -= (s - d) * (1.6 / (i + 1))
        ao = np.clip(ao, 0.35, 1)
        fill = np.clip(nrm @ norm(v(0.6, 0.2, 0.7)), 0, 1)
        sky = 0.5 + 0.5 * nrm[:, 1]
        rim = np.clip(1 - np.abs(nrm @ cdir), 0, 1) ** 3
        halfv = norm(light + cdir)
        spec = np.clip(nrm @ halfv, 0, 1) ** 40
        lit = (base * (0.95 * dif[:, None] * (0.35 + 0.65 * sh[:, None])
                       + 0.25 * fill[:, None] * np.array((0.9, 0.88, 1.0))
                       + 0.28 * sky[:, None] * np.array((0.92, 0.9, 1.0)) * ao[:, None])
               + 0.35 * rim[:, None] * np.array((0.75, 0.62, 1.0)) * ao[:, None]
               + 0.12 * spec[:, None] * sh[:, None])
        col[idx] = np.clip(lit, 0, 1) ** (1 / 1.15)

    img = (np.clip(col, 0, 1).reshape(h, w, 3) * 255).astype(np.uint8)
    return Image.fromarray(img).resize((W, H), Image.LANCZOS)


# ---------- posturas ----------

# Boxeo, guardia de diestra (pie y mano izquierdos delante). La figura mira hacia +x;
# su izquierda es -z (lejos de la cámara), su derecha +z.

def boxer(**over):
    p = dict(
        pelvis=(0.0, 0.86, 0.0), yaw=-28, lean=6, gloves=True,
        lfoot=(0.30, 0.085, -0.13), rfoot=(-0.24, 0.085, 0.14),
        ltoe=(1, 0, -0.2), rtoe=(0.75, 0, 0.66),
        lknee=(1, 0, -0.2), rknee=(1, 0, 0.4),
        lhand=(0.40, 1.44, -0.09), rhand=(0.25, 1.41, 0.10),
        lelbow=(0, -1, -0.3), relbow=(0, -1, 0.3),
    )
    p.update(over)
    return p


POSES = {
    'guardia': boxer(),
    'guardia_paso': boxer(pelvis=(0.12, 0.85, 0.0), lfoot=(0.46, 0.085, -0.13), rfoot=(-0.14, 0.09, 0.14),
                          lhand=(0.52, 1.43, -0.09), rhand=(0.37, 1.40, 0.10)),
    'jab': boxer(pelvis=(0.03, 0.86, 0.0), yaw=-36, lean=9, lhand=(0.84, 1.42, -0.10), lelbow=(0, -0.4, -1),
                 rhand=(0.27, 1.41, 0.10)),
    'directo': boxer(pelvis=(0.06, 0.85, 0.0), yaw=10, lean=10, rfoot=(-0.22, 0.12, 0.14), rflat=False,
                     rtoe=(0.95, -0.25, 0.25), rknee=(1, 0, -0.1),
                     rhand=(0.84, 1.40, 0.0), relbow=(0, -0.4, 1), lhand=(0.40, 1.44, -0.14)),
    'gancho': boxer(yaw=24, lean=6, lhand=(0.50, 1.37, 0.24), lelbow=(0.3, 0.25, -1),
                    rhand=(0.27, 1.41, 0.12)),
    'uppercut': boxer(pelvis=(0.03, 0.79, 0.0), yaw=14, lean=8, rhand=(0.50, 1.33, 0.04), relbow=(0.2, -1, 0.3),
                      lhand=(0.40, 1.38, -0.12)),
    'esquiva': boxer(pelvis=(0.0, 0.79, 0.0), yaw=-26, lean=12, side=-12, lhand=(0.36, 1.31, -0.16),
                     rhand=(0.22, 1.28, 0.02)),
    # Bird dog: cuadrupedia de perfil (mira hacia +x).
    'bird_dog_start': dict(
        pelvis=(-0.28, 0.56, 0.0), spine=(1, 0.06, 0), head=(0.03, 0.09, 0.0),
        lhand=(0.32, 0.06, -0.15), rhand=(0.32, 0.06, 0.15), lelbow=(-1, 0, 0), relbow=(-1, 0, 0),
        lfoot=(-0.72, 0.07, -0.1), rfoot=(-0.72, 0.07, 0.1), lknee=(0, -1, 0), rknee=(0, -1, 0),
        ltoe=(-0.2, -1, 0), rtoe=(-0.2, -1, 0),
    ),
    'bird_dog_end': dict(
        pelvis=(-0.28, 0.56, 0.0), spine=(1, 0.06, 0), head=(0.03, 0.09, 0.0),
        lhand=(0.32, 0.06, -0.15), rhand=(0.88, 0.66, 0.13), lelbow=(-1, 0, 0), relbow=(0, 1, 0),
        lfoot=(-1.15, 0.58, -0.1), rfoot=(-0.72, 0.07, 0.1), lknee=(0, -1, 0), rknee=(0, -1, 0),
        ltoe=(-0.3, -1, 0), rtoe=(-0.2, -1, 0),
    ),
}


def view(name):
    if name.startswith('bird_dog'):
        return v(0.25, 0.3, 1.0), v(-0.12, 0.45, 0.0), 2.25, True
    return v(0.75, 0.22, 1.0), v(0.26, 0.9, 0.0), 1.95, False


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    preview = sys.argv[sys.argv.index('--preview') + 1] if '--preview' in sys.argv else None
    if preview:
        args = [a for a in args if a != preview]
    names = args or list(POSES)
    OUT.mkdir(parents=True, exist_ok=True)
    tiles = []
    for name in names:
        cam, center, scale, mat = view(name)
        if preview:
            tiles.append(render(body(POSES[name], 'ponytail'), cam, center, scale, floor_mat=mat))
            continue
        for hair, suffix in (('ponytail', ''), ('short', '_m')):
            img = render(body(POSES[name], hair), cam, center, scale, floor_mat=mat)
            img.save(OUT / f'{name}{suffix}.png', optimize=True)
            print('ok', name + suffix)
    if preview:
        sheet = Image.new('RGB', (W * min(4, len(tiles)), H * math.ceil(len(tiles) / 4)), 'white')
        for i, im in enumerate(tiles):
            sheet.paste(im, ((i % 4) * W, (i // 4) * H))
        sheet.save(preview)
        print('preview', preview)


if __name__ == '__main__':
    main()
