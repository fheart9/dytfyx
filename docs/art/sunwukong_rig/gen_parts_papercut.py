"""萌仙镇妖塔 · 孙悟空【剪纸拆件】部件生成器 v2（纯标准库）。
画风：套色剪纸——深褐剪口边 + 纸白分界线 + 平涂色块 + 真镂空刻孔（alpha=0 露背景）。
配色：金甲红袍（朱红、鎏金、猴毛金、虎皮靴），不是纯红剪影。
尺寸与轴心严格沿用 hero_rig.gd：body 84x100@(42,98)、head 92x92@(46,84)、arm 70x26@(6,13)、weapon 132x18@(34,9)。
"""
import os, zlib, struct, math

OUTPUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pc_out")
os.makedirs(OUTPUT_DIR, exist_ok=True)
SS = 4


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w * SS, h * SS
        self.px = bytearray(self.w * self.h * 4)

    def blend(self, x, y, r, g, b, a):
        if x < 0 or y < 0 or x >= self.w or y >= self.h or a <= 0:
            return
        r, g, b = r / 255.0, g / 255.0, b / 255.0
        if a > 1.0:
            a = a / 255.0
        i = (y * self.w + x) * 4
        da = self.px[i + 3] / 255.0
        oa = a + da * (1 - a)
        if oa <= 0:
            return
        for k, c in enumerate((r, g, b)):
            dc = self.px[i + k] / 255.0
            self.px[i + k] = max(0, min(255, int(round(((c * a + dc * da * (1 - a)) / oa) * 255))))
        self.px[i + 3] = max(0, min(255, int(round(oa * 255))))

    def _scan(self, pts):
        p = [(x * SS, y * SS) for x, y in pts]
        ys = [y for _, y in p]
        y0, y1 = int(min(ys)), int(max(ys)) + 1
        n = len(p)
        for y in range(max(0, y0), min(self.h, y1)):
            sy = y + 0.5
            xs = []
            for i in range(n):
                x1, y1_ = p[i]
                x2, y2 = p[(i + 1) % n]
                if (y1_ <= sy < y2) or (y2 <= sy < y1_):
                    xs.append(x1 + (sy - y1_) * (x2 - x1) / (y2 - y1_))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                yield y, xs[i], xs[i + 1]

    def poly(self, pts, color):
        r, g, b, a = color
        for y, xa, xb in self._scan(pts):
            for x in range(max(0, int(xa)), min(self.w, int(xb) + 1)):
                if xa <= x + 0.5 <= xb:
                    self.blend(x, y, r, g, b, a)

    def cut(self, pts):
        for y, xa, xb in self._scan(pts):
            for x in range(max(0, int(xa)), min(self.w, int(xb) + 1)):
                if xa <= x + 0.5 <= xb:
                    i = (y * self.w + x) * 4
                    self.px[i] = self.px[i + 1] = self.px[i + 2] = self.px[i + 3] = 0

    def ellipse(self, cx, cy, rx, ry, color):
        cx, cy, rx, ry = cx * SS, cy * SS, rx * SS, ry * SS
        r, g, b, a = color
        for y in range(max(0, int(cy - ry) - 2), min(self.h, int(cy + ry) + 3)):
            for x in range(max(0, int(cx - rx) - 2), min(self.w, int(cx + rx) + 3)):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                if (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0:
                    self.blend(x, y, r, g, b, a)

    def rrect(self, x0, y0, x1, y1, rad, color):
        rad = max(0.4, min(rad, abs(x1 - x0) / 2, abs(y1 - y0) / 2))
        self.poly([(x0 + rad, y0), (x1 - rad, y0), (x1, y0 + rad), (x1, y1 - rad),
                   (x1 - rad, y1), (x0 + rad, y1), (x0, y1 - rad), (x0, y0 + rad)], color)
        for cx, cy in ((x0 + rad, y0 + rad), (x1 - rad, y0 + rad), (x0 + rad, y1 - rad), (x1 - rad, y1 - rad)):
            self.ellipse(cx, cy, rad, rad, color)

    def downsample(self):
        w, h = self.w // SS, self.h // SS
        out = bytearray(w * h * 4)
        for y in range(h):
            for x in range(w):
                rs = gs = bs = as_ = 0
                for dy in range(SS):
                    base = ((y * SS + dy) * self.w + x * SS) * 4
                    for dx in range(SS):
                        i = base + dx * 4
                        a = self.px[i + 3]
                        rs += self.px[i] * a
                        gs += self.px[i + 1] * a
                        bs += self.px[i + 2] * a
                        as_ += a
                o = (y * w + x) * 4
                if as_ == 0:
                    continue
                out[o] = int(rs / as_)
                out[o + 1] = int(gs / as_)
                out[o + 2] = int(bs / as_)
                out[o + 3] = int(as_ / (SS * SS))
        return w, h, out


def write_png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(px[y * w * 4:(y + 1) * w * 4]) for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# ---------------- 配色 ----------------
RED = (212, 58, 46, 255)
RED_D = (162, 32, 30, 255)
RED_L = (235, 92, 70, 255)
GOLD = (236, 184, 72, 255)
GOLD_L = (252, 219, 132, 255)
GOLD_D = (172, 118, 34, 255)
FUR = (240, 186, 68, 255)
FUR_D = (198, 142, 36, 255)
SKIN = (255, 226, 200, 255)
SKIN_D = (232, 178, 146, 255)
EYE = (48, 35, 26, 255)
WHITE = (255, 255, 255, 255)
BOOT = (148, 96, 54, 255)
BOOT_D = (104, 64, 34, 255)
FEATHER = (62, 158, 180, 255)
FEATHER_D = (34, 114, 136, 255)
RIM = (84, 36, 26, 255)
CREAM = (255, 246, 231, 255)


def jitter(pts, amp, seed=7):
    out = []
    for i, (x, y) in enumerate(pts):
        s = (i * 1103515245 + seed * 12345) & 0x7fffffff
        dx = ((s >> 8) % 200 / 100.0 - 1.0) * amp
        dy = ((s >> 16) % 200 / 100.0 - 1.0) * amp
        out.append((x + dx, y + dy))
    return out


def centroid(pts):
    return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)


def paper(c, pts, fill, grow=0.05, seed=7, cream=True, rim=RIM):
    """套色剪纸：深色剪口边 → 纸白分界线 → 平涂色块。"""
    cx, cy = centroid(pts)

    def sc(k):
        return [(cx + (x - cx) * (1 + k), cy + (y - cy) * (1 + k)) for x, y in pts]
    c.poly(jitter(sc(grow), 0.40, seed), rim)
    if cream:
        c.poly(jitter(sc(grow * 0.52), 0.25, seed + 2), CREAM)
    c.poly(jitter(pts, 0.30, seed + 1), fill)


def paper_rrect(c, x0, y0, x1, y1, rad, fill, grow=1.5, seed=3, cream=True, rim=RIM):
    c.rrect(x0 - grow, y0 - grow, x1 + grow, y1 + grow, rad + grow * 0.8, rim)
    if cream:
        c.rrect(x0 - grow * 0.45, y0 - grow * 0.45, x1 + grow * 0.45, y1 + grow * 0.45, rad + grow * 0.4, CREAM)
    c.rrect(x0, y0, x1, y1, rad, fill)


def saw(x_from, x_to, y, depth, teeth):
    """锯齿下摆，从 x_from 到 x_to。"""
    pts = []
    step = (x_to - x_from) / teeth
    for i in range(teeth):
        a = x_from + i * step
        pts.append((a, y))
        pts.append((a + step * 0.5, y - depth))
    pts.append((x_to, y))
    return pts


# ---------------- 身体 ----------------
def make_body():
    W, H = 84, 100
    c = Canvas(W, H)

    # 披风：整片红纸垫在后层，下摆锯齿，形成"色纸叠层"
    cape = [(30, 27), (54, 27), (63, 46), (61, 76)] + saw(61, 23, 76, 5.0, 6) + [(23, 46)]
    paper(c, cape, RED_D, 0.035, seed=11, cream=False)
    c.cut([(26, 50), (31, 49), (32, 55), (27, 57)])       # 披风刻孔
    c.cut([(57, 50), (52, 49), (51, 55), (56, 57)])
    c.cut([(29, 63), (34, 62), (35, 67), (30, 69)])

    # 靴子（先画，让战裙压在上面）
    for x0, s in ((25, 21), (45, 23)):
        paper_rrect(c, x0, 64, x0 + 13, 95, 4.5, BOOT, 1.3, seed=s)
        c.rrect(x0 + 0.6, 87.0, x0 + 12.4, 94.6, 4, BOOT_D)
        c.rrect(x0 + 1.4, 64.4, x0 + 11.6, 70.0, 2.4, GOLD_D)
        c.cut([(x0 + 4.2, 76.0), (x0 + 8.8, 76.0), (x0 + 8.8, 80.4), (x0 + 4.2, 80.4)])

    # 战裙：上窄下宽 + 锯齿，金腰边
    skirt = [(24, 52), (60, 52), (63, 67)] + saw(63, 21, 67, 4.0, 6)
    paper(c, skirt, RED, 0.04, seed=31)
    c.poly([(23, 52), (61, 52), (61.5, 57), (22.5, 57)], GOLD)
    c.poly([(23, 57), (61.5, 57), (61.5, 58.6), (22.5, 58.6)], GOLD_D)
    for cx0 in (31, 47):
        c.cut([(cx0, 60.4), (cx0 + 5.2, 59.8), (cx0 + 5.6, 63.6), (cx0 + 0.5, 64.6)])

    # 躯干
    torso = [(26, 27), (58, 27), (61, 40), (60, 54), (24, 54), (23, 40)]
    paper(c, torso, RED, 0.045, seed=41)
    c.poly([(26, 27), (58, 27), (59, 32), (25, 32)], RED_L)

    # 胸甲 + 护心镜
    plate = [(30, 30), (54, 30), (56, 45), (53, 51), (31, 51), (28, 45)]
    paper(c, plate, GOLD, 0.05, seed=51)
    c.poly([(31.5, 32), (52.5, 32), (53.4, 37), (30.6, 37)], GOLD_L)
    c.ellipse(42, 45, 7.0, 7.0, GOLD_D)
    c.ellipse(42, 45, 5.4, 5.4, GOLD_L)
    c.cut([(42, 42.7), (44.2, 45), (42, 47.3), (39.8, 45)])

    # 腰带
    c.rrect(23.2, 49.4, 60.8, 55.4, 2.4, RIM)
    c.rrect(24.2, 50.2, 59.8, 54.6, 2, GOLD_D)
    c.rrect(37.4, 49.6, 46.6, 55.2, 1.8, GOLD_L)
    c.cut([(42, 51.2), (43.6, 52.4), (42, 53.6), (40.4, 52.4)])

    # 肩甲：贴在肩线，不再顶到头顶
    for sx, s in ((22, 61), (62, 63)):
        c.ellipse(sx, 33.5, 8.0, 6.6, RIM)
        c.ellipse(sx, 33.5, 6.9, 5.5, CREAM)
        c.ellipse(sx, 33.5, 6.1, 4.8, GOLD)
        c.ellipse(sx - 1.2, 32.1, 3.2, 2.2, GOLD_L)
        c.cut([(sx - 4.6, 35.6), (sx + 4.6, 35.6), (sx + 3.6, 37.2), (sx - 3.6, 37.2)])

    # 颈口
    c.rrect(36, 21, 48, 29, 2.6, RIM)
    c.rrect(37, 22, 47, 28, 2.2, SKIN_D)
    return c, (42, 98)


# ---------------- 头 ----------------
def make_head():
    W, H = 92, 92
    c = Canvas(W, H)
    cx, cy = 46, 55

    # 雉鸡翎
    for sign in (-1, 1):
        spine = []
        for t in range(0, 19):
            k = t / 18.0
            spine.append((cx + sign * (4 + 27 * k ** 0.95) + sign * 3.0 * math.sin(k * 3.2),
                          cy - 21 - 34 * k + 5.0 * k * k))
        for i in range(len(spine) - 1):
            x1, y1 = spine[i]
            x2, y2 = spine[i + 1]
            w1 = 3.5 * (1 - i / 18.0) ** 0.85 + 0.5
            c.poly([(x1, y1 - w1 - 0.7), (x2, y2 - w1 * 0.8 - 0.6),
                    (x2, y2 + w1 * 0.8 + 0.6), (x1, y1 + w1 + 0.7)], RIM)
        for i in range(len(spine) - 1):
            x1, y1 = spine[i]
            x2, y2 = spine[i + 1]
            w1 = 2.2 * (1 - i / 18.0) ** 0.85 + 0.3
            c.poly([(x1, y1 - w1), (x2, y2 - w1 * 0.8), (x2, y2 + w1 * 0.8), (x1, y1 + w1)],
                   FEATHER_D if i % 6 == 5 else FEATHER)

    # 耳朵
    for ex in (cx - 22.5, cx + 22.5):
        c.ellipse(ex, cy + 3, 8.0, 9.0, RIM)
        c.ellipse(ex, cy + 3, 6.8, 7.8, CREAM)
        c.ellipse(ex, cy + 3, 6.0, 7.0, FUR)
        c.ellipse(ex, cy + 3.5, 3.2, 3.8, SKIN_D)

    # 猴毛锯齿外圈
    def spikes(r, n, amp, phase):
        pts = []
        for i in range(n * 2):
            a = math.pi * 2 * i / (n * 2) + phase
            rr = r * (1.0 + (amp if i % 2 == 0 else -amp * 0.35))
            pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
        return pts
    c.poly(spikes(24.6, 11, 0.095, 0.0), RIM)
    c.poly(spikes(23.2, 11, 0.095, 0.10), FUR)
    c.poly(spikes(19.4, 11, 0.045, 0.20), FUR_D)

    # 脸盘
    c.ellipse(cx, cy + 2, 18.4, 17.2, RIM)
    c.ellipse(cx, cy + 2, 17.2, 16.0, CREAM)
    c.ellipse(cx, cy + 2, 16.4, 15.2, SKIN)
    c.ellipse(cx, cy + 8.5, 11.8, 8.0, (255, 240, 222, 255))

    # 眉 / 眼
    c.rrect(cx - 13.6, cy - 6.0, cx - 3.4, cy - 3.4, 1.1, FUR_D)
    c.rrect(cx + 3.4, cy - 6.0, cx + 13.6, cy - 3.4, 1.1, FUR_D)
    for ex in (cx - 7.8, cx + 7.8):
        c.ellipse(ex, cy + 3.4, 4.7, 5.5, RIM)
        c.ellipse(ex, cy + 3.4, 3.8, 4.6, EYE)
        c.ellipse(ex - 0.9, cy + 1.7, 1.5, 1.8, WHITE)

    # 鼻 / 嘴
    c.ellipse(cx, cy + 8.6, 1.9, 1.4, SKIN_D)
    c.poly([(cx - 4.2, cy + 12.2), (cx + 4.2, cy + 12.2), (cx, cy + 14.2)], (168, 62, 54, 255))

    # 金箍
    c.rrect(cx - 20.0, cy - 16.6, cx + 20.0, cy - 10.2, 2.6, RIM)
    c.rrect(cx - 19.0, cy - 15.8, cx + 19.0, cy - 11.0, 2.2, CREAM)
    c.rrect(cx - 18.4, cy - 15.4, cx + 18.4, cy - 11.4, 2.0, GOLD)
    c.rrect(cx - 18.4, cy - 15.4, cx + 18.4, cy - 13.6, 1.2, GOLD_L)
    c.ellipse(cx, cy - 13.4, 5.2, 4.4, RIM)
    c.ellipse(cx, cy - 13.4, 4.2, 3.4, GOLD_L)
    c.cut([(cx, cy - 15.6), (cx + 1.8, cy - 13.4), (cx, cy - 11.2), (cx - 1.8, cy - 13.4)])
    return c, (cx, 84)


# ---------------- 手臂 ----------------
def make_arm():
    W, H = 70, 26
    c = Canvas(W, H)
    paper_rrect(c, 3.5, 8.0, 36.0, 19.0, 5.0, RED, 1.4, seed=71)
    c.rrect(4.4, 8.6, 35.0, 11.8, 3.4, RED_L)
    c.cut([(12, 13.6), (18, 12.6), (18.8, 15.6), (12.6, 16.2)])
    paper_rrect(c, 31.5, 6.0, 42.5, 21.0, 3.8, GOLD, 1.3, seed=73)
    c.rrect(33.2, 7.4, 40.8, 12.4, 2.4, GOLD_L)
    c.rrect(34.4, 15.2, 40.0, 19.6, 1.8, GOLD_D)
    # 手
    c.ellipse(50.5, 13.2, 7.6, 7.8, RIM)
    c.ellipse(50.5, 13.2, 6.5, 6.7, CREAM)
    c.ellipse(50.5, 13.2, 5.8, 6.0, SKIN)
    c.ellipse(48.9, 11.5, 2.7, 2.3, SKIN_D)
    return c, (6, 13)


# ---------------- 金箍棒 ----------------
def make_weapon():
    W, H = 132, 18
    c = Canvas(W, H)
    paper_rrect(c, 2, 6.0, 130, 12.0, 3.0, GOLD, 1.3, seed=81)
    c.rrect(4.2, 7.0, 127.8, 9.0, 1.2, GOLD_L)
    c.rrect(4.2, 10.4, 127.8, 11.4, 1.0, GOLD_D)
    for x0, s in ((1.6, 6), (114.4, 9)):
        paper_rrect(c, x0, 4.4, x0 + 15.4, 13.6, 3.2, RED, 1.2, seed=s)
        c.rrect(x0 + 2.4, 5.8, x0 + 13.0, 8.4, 1.4, RED_L)
        c.cut([(x0 + 6.0, 9.6), (x0 + 9.4, 9.6), (x0 + 9.4, 12.0), (x0 + 6.0, 12.0)])
    # 棒身刻缝
    c.cut([(58, 7.4), (59.6, 7.4), (59.6, 10.8), (58, 10.8)])
    c.cut([(72, 7.4), (73.6, 7.4), (73.6, 10.8), (72, 10.8)])
    # 握把缠绳
    c.rrect(29.0, 5.0, 38.0, 13.2, 2.2, RIM)
    c.rrect(29.8, 5.8, 37.2, 12.4, 1.8, GOLD_L)
    c.rrect(31.0, 7.0, 36.0, 11.2, 1.2, GOLD_D)
    return c, (34, 9)


PARTS = {}


def build(name, fn):
    canvas, pivot = fn()
    w, h, px = canvas.downsample()
    path = os.path.join(OUTPUT_DIR, name + ".png")
    write_png(path, w, h, px)
    PARTS[name] = {"w": w, "h": h, "pivot": pivot, "px": px}
    print("wrote", path, w, h, "pivot", pivot)


build("body", make_body)
build("head", make_head)
build("arm", make_arm)
build("weapon", make_weapon)


class Img:
    def __init__(self, w, h, bg):
        self.w, self.h = w, h
        self.px = bytearray(w * h * 4)
        for y in range(h):
            for x in range(w):
                i = (y * w + x) * 4
                self.px[i:i + 4] = bytes(bg)

    def blend(self, x, y, r, g, b, a):
        if x < 0 or y < 0 or x >= self.w or y >= self.h or a <= 0:
            return
        i = (y * self.w + x) * 4
        da = self.px[i + 3] / 255.0
        oa = a / 255.0 + da * (1 - a / 255.0)
        if oa <= 0:
            return
        for k, c in enumerate((r, g, b)):
            dc = self.px[i + k] / 255.0
            self.px[i + k] = max(0, min(255, int(round(((c / 255.0 * (a / 255.0) + dc * da * (1 - a / 255.0)) / oa) * 255))))
        self.px[i + 3] = 255

    def paste(self, d, anchor, rot=0.0, scale=3):
        px0, py0 = d["pivot"]
        cr, sr = math.cos(rot), math.sin(rot)
        for y in range(d["h"]):
            for x in range(d["w"]):
                i = (y * d["w"] + x) * 4
                a = d["px"][i + 3]
                if a == 0:
                    continue
                dx, dy = (x - px0) * scale, (y - py0) * scale
                gx = anchor[0] + dx * cr - dy * sr
                gy = anchor[1] + dx * sr + dy * cr
                for oy in range(scale):
                    for ox in range(scale):
                        self.blend(int(gx) + ox, int(gy) + oy,
                                   d["px"][i], d["px"][i + 1], d["px"][i + 2], a)


def composite(scale=3, bg=(34, 38, 52, 255), out="_preview.png"):
    W, H = 480, 380
    img = Img(W, H, bg)
    feet = (200, 340)
    img.paste(PARTS["body"], feet, 0.0, scale)
    img.paste(PARTS["head"], (feet[0], feet[1] - 68 * scale), 0.0, scale)
    shoulder = (feet[0] + 21 * scale, feet[1] - 60 * scale)
    arm_rot = -0.42
    img.paste(PARTS["arm"], shoulder, arm_rot, scale)
    hx = shoulder[0] + 50 * scale * math.cos(arm_rot)
    hy = shoulder[1] + 50 * scale * math.sin(arm_rot)
    img.paste(PARTS["weapon"], (hx, hy), arm_rot, scale)
    write_png(os.path.join(OUTPUT_DIR, out), W, H, img.px)
    print("preview", out, "ok")


def sheet(scale=4, out="_sheet.png"):
    order = ["body", "head", "arm", "weapon"]
    pad = 10
    total_w = sum(PARTS[n]["w"] * scale + pad for n in order) + pad
    total_h = max(PARTS[n]["h"] for n in order) * scale + pad * 2
    img = Img(total_w, total_h, (238, 234, 224, 255))
    x_cursor = pad
    for n in order:
        d = PARTS[n]
        for y in range(d["h"]):
            for x in range(d["w"]):
                i = (y * d["w"] + x) * 4
                a = d["px"][i + 3]
                if a == 0:
                    continue
                for oy in range(scale):
                    for ox in range(scale):
                        img.blend(x_cursor + x * scale + ox, pad + y * scale + oy,
                                  d["px"][i], d["px"][i + 1], d["px"][i + 2], a)
        x_cursor += d["w"] * scale + pad
    write_png(os.path.join(OUTPUT_DIR, out), total_w, total_h, img.px)
    print("sheet", out, total_w, total_h)


composite()
sheet()