"""萌仙镇妖塔 · 孙悟空【剪纸拆件】部件生成器 v4（纯标准库）。
画风对齐 GDD 12 章《战斗角色美术规范 v1.0》：
  深墨描边 #241A2A（宽约角色身高 2%）→ 奶白分界线 → 平涂色块，另加真镂空刻孔。
  2 头身、斜侧朝玩家（脸中线偏 0.06 头半径、远侧肩甲 92%、远侧耳 90%）、脚下青色光环。
尺寸与轴心严格沿用 hero_rig.gd：
  body 84x100@(42,98)、head 92x92@(46,84)、arm 70x26@(6,13)、weapon 132x18@(34,9)。
"""
import os, zlib, struct, math

OUTPUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "v4_out")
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
        aa = a / 255.0 if a > 1.0 else a
        i = (y * self.w + x) * 4
        da = self.px[i + 3] / 255.0
        oa = aa + da * (1 - aa)
        if oa <= 0:
            return
        for k, c in enumerate((r, g, b)):
            dc = self.px[i + k] / 255.0
            self.px[i + k] = max(0, min(255, int(round(((c * aa + dc * da * (1 - aa)) / oa) * 255))))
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

    def ring(self, cx, cy, rx, ry, thick, color):
        """椭圆光环：先铺外圈，再把内圈刻掉（露出后面已画的东西会一起被刻，故只能用在底层）。"""
        self.ellipse(cx, cy, rx, ry, color)
        self.cut_ellipse(cx, cy, max(0.2, rx - thick), max(0.2, ry - thick))

    def cut_ellipse(self, cx, cy, rx, ry):
        cx, cy, rx, ry = cx * SS, cy * SS, rx * SS, ry * SS
        for y in range(max(0, int(cy - ry) - 2), min(self.h, int(cy + ry) + 3)):
            for x in range(max(0, int(cx - rx) - 2), min(self.w, int(cx + rx) + 3)):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                if (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0:
                    i = (y * self.w + x) * 4
                    self.px[i] = self.px[i + 1] = self.px[i + 2] = self.px[i + 3] = 0

    def rrect(self, x0, y0, x1, y1, rad, color):
        rad = max(0.4, min(rad, abs(x1 - x0) / 2, abs(y1 - y0) / 2))
        self.poly([(x0 + rad, y0), (x1 - rad, y0), (x1, y0 + rad), (x1, y1 - rad),
                   (x1 - rad, y1), (x0 - rad * 0 + rad, y1), (x0, y1 - rad), (x0, y0 + rad)], color)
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


# ---------------- 配色（GDD 12.2） ----------------
INK = (36, 26, 42, 255)
INK_SOFT = (60, 44, 66, 255)
GOLD = (255, 198, 74, 255)
GOLD_L = (255, 232, 152, 255)
GOLD_D = (216, 148, 46, 255)
RED = (240, 84, 72, 255)
RED_D = (198, 56, 52, 255)
FUR = (238, 178, 106, 255)
FUR_D = (200, 134, 68, 255)
SKIN = (255, 228, 196, 255)
SKIN_D = (236, 194, 164, 255)
BLUSH = (255, 150, 158, 150)
TEAL = (86, 208, 216, 255)
TEAL_L = (168, 240, 246, 255)
TEAL_D = (44, 148, 168, 255)
WHITE = (255, 253, 246, 255)
BOOT = (92, 70, 108, 255)
BOOT_L = (255, 253, 246, 255)
GLOW = (120, 226, 238, 55)
GLOW_LINE = (86, 208, 216, 165)
SHADOW = (40, 26, 46, 60)

LINE = 2.45      # 描边宽（设计单位；0.84 缩放下约 2px，对齐 GDD 12.1「描边 2% 屏高」）
JIT = 0.22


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


def paper(c, pts, fill, grow=LINE, seed=7, cream=True, rim=INK):
    """剪纸三层：墨色剪口边 → 奶白分界线 → 平涂色块。grow 直接用像素宽度，比按比例放大稳定。"""
    cx, cy = centroid(pts)
    per = 0.0
    for i in range(len(pts)):
        x1, y1 = pts[i]
        x2, y2 = pts[(i + 1) % len(pts)]
        per += math.hypot(x2 - x1, y2 - y1)
    k = grow / max(1.0, per) * len(pts)  # 小图约等于外扩 1px
    k = min(k, 0.10)

    def sc(kk):
        return [(cx + (x - cx) * (1 + kk), cy + (y - cy) * (1 + kk)) for x, y in pts]
    c.poly(jitter(sc(k), JIT, seed), rim)
    if cream:
        c.poly(jitter(sc(k * 0.45), JIT * 0.7, seed + 2), WHITE)
    c.poly(jitter(pts, JIT * 0.8, seed + 1), fill)


def paper_rrect(c, x0, y0, x1, y1, rad, fill, grow=LINE, seed=3, cream=True, rim=INK):
    c.rrect(x0 - grow, y0 - grow, x1 + grow, y1 + grow, rad + grow * 0.8, rim)
    if cream:
        c.rrect(x0 - grow * 0.45, y0 - grow * 0.45, x1 + grow * 0.45, y1 + grow * 0.45, rad + grow * 0.4, WHITE)
    c.rrect(x0, y0, x1, y1, rad, fill)


def saw(x_from, x_to, y, depth, teeth):
    pts = []
    step = (x_to - x_from) / teeth
    for i in range(teeth):
        a = x_from + i * step
        pts.append((a, y))
        pts.append((a + step * 0.5, y - depth))
    pts.append((x_to, y))
    return pts


def bez(p0, p1, p2, t):
    x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
    y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
    return x, y


# ---------------- 身体 ----------------
def make_body():
    W, H = 84, 100
    c = Canvas(W, H)

    # 脚下光环（最底层，之后的部件压在上面）
    c.ellipse(42, 95.5, 33, 7.2, GLOW)
    for rx, ry in ((33.0, 7.2), (25.6, 5.4)):
        prev = None
        for i in range(72):
            a = math.pi * 2 * i / 72
            p = (42 + math.cos(a) * rx, 95.5 + math.sin(a) * ry)
            if prev is not None:
                c.poly([(prev[0], prev[1] - 0.55), (p[0], p[1] - 0.55),
                        (p[0], p[1] + 0.55), (prev[0], prev[1] + 0.55)], GLOW_LINE)
            prev = p

    # 披风：整片暗红纸垫后层，向远侧（右）甩出
    cape = [(31, 23), (55, 23), (66, 44), (67, 74)] + saw(67, 27, 74, 5.2, 6) + [(24, 46)]
    paper(c, cape, RED_D, LINE, seed=11, cream=False)
    c.cut([(30, 48), (36, 47), (37, 53), (31, 55)])
    c.cut([(56, 48), (50, 47), (49, 53), (55, 55)])

    # 战靴（奶白鞋头）
    for x0, s, wk in ((26, 21, 0.92), (44, 23, 1.0)):
        bw = 12.4 * wk
        paper_rrect(c, x0, 62, x0 + bw, 93, 4.6, BOOT, LINE, seed=s)
        c.rrect(x0 + 0.3, 85.0, x0 + bw - 0.3, 92.4, 4.0, BOOT_L)
        c.rrect(x0 + 0.6, 84.2, x0 + bw - 0.6, 86.6, 1.2, INK_SOFT)
        c.rrect(x0 + 1.4, 62.4, x0 + bw - 1.4, 67.6, 2.2, GOLD)

    # 虎皮战裙：红底 + 金压边 + 虎纹
    skirt = [(22.5, 49), (61.5, 49), (64, 64)] + saw(64, 20, 64, 3.6, 7)
    paper(c, skirt, RED, LINE, seed=31)
    for sx in (26.5, 36.5, 46.5, 56.5):
        c.poly([(sx, 52), (sx + 3.4, 51.4), (sx + 3.0, 61.4), (sx - 0.4, 61.9)], FUR_D)
    c.poly([(22, 61.6), (64, 61.6), (64.4, 63.8), (21.6, 63.8)], GOLD)
    c.poly([(22.4, 49), (61.6, 49), (62, 51.6), (22, 51.6)], GOLD_L)

    # 躯干
    torso = [(26, 25), (58, 25), (60.5, 39), (59.5, 50), (24.5, 50), (23.5, 39)]
    paper(c, torso, RED, LINE, seed=41)
    c.poly([(52, 26), (58, 26), (60.5, 39), (59.5, 49), (54, 49)], RED_D)
    c.poly([(27.4, 26), (34, 26), (33.4, 33), (27, 33)], (255, 138, 124, 255))

    # 护心镜 + 云纹
    c.ellipse(41, 38.5, 8.2, 8.6, INK)
    c.ellipse(41, 38.5, 7.1, 7.5, WHITE)
    c.ellipse(41, 38.5, 6.2, 6.6, GOLD)
    c.ellipse(41.4, 37.4, 4.4, 4.6, GOLD_L)
    c.cut([(41, 35.3), (43.2, 38.5), (41, 41.7), (38.8, 38.5)])

    # 腰带
    c.rrect(22.6, 45.6, 61.4, 51.4, 2.2, INK)
    c.rrect(23.6, 46.4, 60.4, 50.6, 1.8, GOLD_D)
    c.rrect(36.6, 45.9, 46.4, 51.2, 1.6, GOLD_L)
    c.cut([(41.5, 47.4), (43.0, 48.5), (41.5, 49.6), (40.0, 48.5)])

    # 肩甲：近侧（左）贴肩，远侧（右）缩 92% 表示斜侧
    c.ellipse(25.0, 29.5, 9.6, 7.6, INK)
    c.ellipse(25.0, 29.5, 8.4, 6.5, WHITE)
    c.ellipse(25.0, 29.5, 7.5, 5.7, GOLD)
    c.ellipse(24.0, 28.2, 4.0, 2.6, GOLD_L)
    c.cut([(20.6, 32.2), (29.4, 32.2), (28.6, 33.6), (21.4, 33.6)])
    c.ellipse(57.5, 29.5, 8.6, 6.9, INK)
    c.ellipse(57.5, 29.5, 7.5, 5.9, WHITE)
    c.ellipse(57.5, 29.5, 6.7, 5.2, GOLD_D)
    c.ellipse(56.7, 28.4, 3.4, 2.2, GOLD)
    c.cut([(53.9, 32.0), (61.1, 32.0), (60.4, 33.2), (54.6, 33.2)])

    # 颈口
    c.rrect(35.4, 19.4, 47.4, 27.6, 2.6, INK)
    c.rrect(36.4, 20.4, 46.4, 26.8, 2.2, SKIN_D)
    return c, (42, 98)


# ---------------- 头 ----------------
def make_head():
    W, H = 92, 92
    c = Canvas(W, H)
    cx, cy = 44.0, 56.0     # 脸中线偏左 0.06 头半径 → 斜侧朝玩家
    r = 25.0

    def feathers():
        """雉鸡翎：从头后冠座升起的两支羽，远侧更长更外撇（配合斜侧）。画在猴毛之后、脸之前。"""
        for p0, p1, p2, wb in (
            ((cx - 6.0, cy - 13.0), (cx - 17.0, cy - 26.0), (cx - 12.0, cy - 42.0), 4.6),
            ((cx + 6.0, cy - 13.0), (cx + 19.0, cy - 24.0), (cx + 24.0, cy - 38.0), 4.9),
        ):
            spine = []
            for i in range(20):
                k = i / 19.0
                x, y = bez(p0, p1, p2, k)
                spine.append((x, y, wb * (1 - k) ** 0.72 + 0.45))
            for i in range(1, len(spine)):
                x1, y1, w1 = spine[i - 1]
                x2, y2, w2 = spine[i]
                c.poly([(x1, y1 - w1 - 0.85), (x2, y2 - w2 - 0.85),
                        (x2, y2 + w2 + 0.85), (x1, y1 + w1 + 0.85)], INK)
            for i in range(1, len(spine)):
                x1, y1, w1 = spine[i - 1]
                x2, y2, w2 = spine[i]
                c.poly([(x1, y1 - w1), (x2, y2 - w2), (x2, y2 + w2), (x1, y1 + w1)], TEAL)
            for i in range(1, len(spine)):
                x1, y1, w1 = spine[i - 1]
                x2, y2, w2 = spine[i]
                c.poly([(x1, y1 - w1 * 0.6), (x2, y2 - w2 * 0.6),
                        (x2, y2 + w2 * 0.15), (x1, y1 + w1 * 0.15)], TEAL_L)

    # 耳朵：近侧全尺寸，远侧 90%
    c.ellipse(cx - 22.0, cy + 3.0, 7.6, 8.6, INK)
    c.ellipse(cx - 22.0, cy + 3.0, 6.5, 7.5, WHITE)
    c.ellipse(cx - 22.0, cy + 3.0, 5.8, 6.7, FUR)
    c.ellipse(cx - 22.4, cy + 3.4, 3.0, 3.6, SKIN_D)
    c.ellipse(cx + 21.6, cy + 3.0, 6.8, 7.7, INK)
    c.ellipse(cx + 21.6, cy + 3.0, 5.9, 6.8, WHITE)
    c.ellipse(cx + 21.6, cy + 3.0, 5.2, 6.0, FUR_D)
    c.ellipse(cx + 21.4, cy + 3.4, 2.7, 3.2, SKIN_D)

    # 猴毛锯齿外圈
    def spikes(rr, n, amp, phase):
        pts = []
        for i in range(n * 2):
            a = math.pi * 2 * i / (n * 2) + phase
            rr2 = rr * (1.0 + (amp if i % 2 == 0 else -amp * 0.4))
            pts.append((cx + math.cos(a) * rr2, cy + math.sin(a) * rr2))
        return pts
    c.poly(spikes(r + 1.4, 11, 0.085, 0.0), INK)
    c.poly(spikes(r * 0.98 + 0.9, 11, 0.085, 0.08), WHITE)
    c.poly(spikes(r * 0.94, 11, 0.085, 0.14), FUR)
    c.poly(spikes(r * 0.72, 11, 0.05, 0.22), FUR_D)

    feathers()

    # 桃心脸
    c.ellipse(cx + 0.8, cy + 2.4, 18.0, 16.8, INK)
    c.ellipse(cx + 0.8, cy + 2.4, 16.9, 15.7, WHITE)
    c.ellipse(cx + 0.8, cy + 2.4, 16.1, 14.9, SKIN)
    c.ellipse(cx + 0.8, cy + 9.0, 11.6, 7.6, (255, 240, 222, 255))

    # 腮红（近侧脸颊）
    c.ellipse(cx - 9.6, cy + 9.6, 4.4, 2.8, BLUSH)

    # 眉（细、略上扬）
    c.poly([(cx - 13.0, cy - 8.4), (cx - 4.4, cy - 9.4), (cx - 4.6, cy - 7.4), (cx - 12.6, cy - 6.8)], FUR_D)
    c.poly([(cx + 4.4, cy - 9.4), (cx + 13.0, cy - 8.4), (cx + 12.6, cy - 6.8), (cx + 4.6, cy - 7.4)], FUR_D)

    # 大眼（描边 + 眼白 + 瞳孔 + 高光）
    for ex in (cx - 7.6, cx + 7.6):
        c.ellipse(ex, cy + 2.6, 5.6, 6.4, INK)
        c.ellipse(ex, cy + 2.8, 4.5, 5.2, WHITE)
        c.ellipse(ex + 0.3, cy + 3.2, 3.5, 4.1, INK)
        c.ellipse(ex + 0.6, cy + 4.0, 1.6, 1.9, (255, 253, 246, 255))
        c.ellipse(ex - 1.2, cy + 0.9, 1.0, 1.1, (255, 253, 246, 220))

    # 鼻 / 嘴
    c.ellipse(cx + 0.8, cy + 8.2, 1.7, 1.2, SKIN_D)
    c.poly([(cx - 3.6, cy + 11.6), (cx + 3.6, cy + 11.6), (cx + 2.4, cy + 13.4),
            (cx - 2.4, cy + 13.4)], (176, 62, 58, 255))

    # 紧箍
    c.rrect(cx - 19.6, cy - 18.6, cx + 19.6, cy - 12.4, 2.6, INK)
    c.rrect(cx - 18.6, cy - 17.8, cx + 18.6, cy - 13.2, 2.2, WHITE)
    c.rrect(cx - 18.0, cy - 17.4, cx + 18.0, cy - 13.6, 2.0, GOLD)
    c.rrect(cx - 18.0, cy - 17.4, cx + 18.0, cy - 15.6, 1.1, GOLD_L)

    # 宝冠三点
    for dx, hh in ((-9.0, 3.4), (0.0, 5.0), (9.0, 3.4)):
        c.poly([(cx + dx - 3.0, cy - 17.2), (cx + dx, cy - 17.2 - hh), (cx + dx + 3.0, cy - 17.2)], INK)
    for dx, hh in ((-9.0, 2.6), (0.0, 4.0), (9.0, 2.6)):
        c.poly([(cx + dx - 1.9, cy - 17.2), (cx + dx, cy - 17.2 - hh), (cx + dx + 1.9, cy - 17.2)], GOLD_L)
    c.ellipse(cx, cy - 15.4, 4.6, 3.6, INK)
    c.ellipse(cx, cy - 15.4, 3.7, 2.8, GOLD_L)
    c.cut([(cx, cy - 17.4), (cx + 1.6, cy - 15.4), (cx, cy - 13.4), (cx - 1.6, cy - 15.4)])
    return c, (46, 84)


# ---------------- 手臂（缩短版：拳心距肩轴心 24，握点才能压到腰侧） ----------------
def make_arm():
    W, H = 44, 26
    c = Canvas(W, H)
    # 袖
    paper_rrect(c, 2.4, 7.4, 20.0, 18.6, 5.0, RED, LINE, seed=71)
    c.rrect(3.4, 8.0, 19.0, 11.4, 3.0, (255, 138, 124, 255))
    c.cut([(8.6, 13.2), (13.6, 12.2), (14.2, 15.0), (9.0, 15.8)])
    # 护腕
    paper_rrect(c, 17.6, 5.4, 28.4, 21.2, 4.0, GOLD, LINE, seed=73)
    c.rrect(18.8, 6.6, 27.2, 10.6, 2.2, GOLD_L)
    c.rrect(19.6, 14.2, 26.6, 19.2, 1.8, GOLD_D)
    # 拳头（拳心 x=30.4 → 距肩轴心 6 = 24.4 设计单位）
    c.ellipse(30.4, 13.0, 7.8, 8.0, INK)
    c.ellipse(30.4, 13.0, 6.7, 6.9, WHITE)
    c.ellipse(30.4, 13.0, 6.0, 6.2, SKIN)
    c.ellipse(28.8, 11.2, 2.6, 2.1, SKIN_D)
    c.poly([(27.4, 16.6), (33.4, 16.2), (33.0, 18.0), (27.8, 18.3)], SKIN_D)
    return c, (6, 13)


# ---------------- 金箍棒（设计 132 长 22 粗 ≈ 1.08 倍身高，竖握，握点在下 1/4） ----------------
## 长度口径来自《荣耀仙灵》实测：武器总长 ≈ 1.1~1.2 倍身高、握点距棒尾约 26%~28%、
## 与竖直夹角 ≤12°、棒尖高出头顶 0.15~0.25 倍身高（见 GDD 12.1 对标表）。
def make_weapon():
    W, H = 132, 22
    c = Canvas(W, H)
    paper_rrect(c, 1.8, 6.4, 130.2, 16.6, 4.0, GOLD, LINE, seed=81)
    c.rrect(4.2, 8.0, 127.8, 10.6, 1.4, GOLD_L)
    c.rrect(4.2, 12.6, 127.8, 14.4, 1.2, GOLD_D)
    # 两端红箍
    for x0, s in ((0.8, 6), (118.6, 9)):
        paper_rrect(c, x0, 4.4, x0 + 12.6, 18.6, 4.0, RED, LINE, seed=s)
        c.rrect(x0 + 2.0, 6.2, x0 + 10.6, 9.6, 1.6, (255, 138, 124, 255))
        c.cut([(x0 + 5.0, 11.6), (x0 + 8.2, 11.6), (x0 + 8.2, 15.4), (x0 + 5.0, 15.4)])
    # 镂空刻孔
    for xx in (44.0, 58.0, 72.0, 86.0, 100.0):
        c.cut([(xx, 8.6), (xx + 2.0, 8.6), (xx + 2.0, 14.4), (xx, 14.4)])
    # 握把（落在拳心处；轴心 34 → 棒尾侧 34、棒尖侧 98，比例 26% : 74%）
    c.rrect(28.4, 5.2, 40.2, 17.8, 2.6, INK)
    c.rrect(29.6, 6.4, 39.0, 16.6, 2.2, GOLD_L)
    c.rrect(31.2, 8.0, 37.4, 15.0, 1.4, GOLD_D)
    return c, (34, 11)


# ---------------- 远侧手（左手：短前臂 + 拳，攥在棒身上） ----------------
def make_arm_b():
    W, H = 42, 26
    c = Canvas(W, H)
    # 袖子（与近侧手同款红衣，短一截：远侧手只露袖口与拳，避免远看像多出一根木棍）
    paper_rrect(c, 2.0, 7.4, 24.0, 18.6, 5.0, RED, LINE, seed=91)
    c.rrect(3.2, 8.4, 23.0, 11.6, 2.4, (255, 138, 124, 255))
    c.cut([(9.0, 13.2), (13.6, 12.4), (14.2, 14.8), (9.4, 15.6)])
    # 护腕
    paper_rrect(c, 22.4, 5.4, 31.4, 20.6, 4.0, GOLD, LINE, seed=93)
    c.rrect(23.4, 6.6, 30.4, 10.2, 2.0, GOLD_L)
    # 拳
    c.ellipse(34.6, 13.0, 7.6, 7.6, INK)
    c.ellipse(34.6, 13.0, 6.5, 6.5, WHITE)
    c.ellipse(34.6, 13.0, 5.8, 5.8, SKIN)
    for xx in (31.8, 34.6, 37.4):
        c.ellipse(xx, 10.0, 1.5, 1.3, INK)
        c.ellipse(xx, 10.2, 1.1, 0.9, SKIN)
    c.poly([(31.8, 16.0), (37.6, 15.6), (37.2, 17.2), (32.2, 17.6)], SKIN_D)
    return c, (34, 13)


# ---------------- 握拳（盖在棒上，做出「手握住」的层次） ----------------
def make_fist():
    W, H = 26, 26
    c = Canvas(W, H)
    # 拳背
    c.rrect(4.6, 6.0, 21.4, 20.4, 6.2, INK)
    c.rrect(5.6, 7.0, 20.4, 19.4, 5.6, WHITE)
    c.rrect(6.2, 7.6, 19.8, 18.8, 5.2, SKIN)
    # 四个指节
    for i, xx in enumerate((8.2, 11.8, 15.4, 18.6)):
        c.ellipse(xx, 9.4, 1.9, 1.7, INK)
        c.ellipse(xx, 9.6, 1.4, 1.2, SKIN)
    # 拇指
    c.ellipse(7.4, 15.6, 3.2, 2.4, INK)
    c.ellipse(7.6, 15.6, 2.6, 1.8, SKIN_D)
    # 掌心暗部
    c.poly([(8.2, 17.6), (18.4, 17.2), (18.0, 19.2), (8.6, 19.6)], SKIN_D)
    return c, (13, 13)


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
build("fist", make_fist)
build("arm_b", make_arm_b)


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


def composite(scale=4, bg=(214, 236, 246, 255), out="_preview.png"):
    W, H = 4 * 150, 4 * 208
    img = Img(W, H, bg)
    feet = (4 * 52, 4 * 190)
    img.paste(PARTS["body"], feet, 0.0, scale)
    img.paste(PARTS["head"], (feet[0], feet[1] - 68 * scale), 0.0, scale)
    shoulder = (feet[0] + 21 * scale, feet[1] - 60 * scale)
    arm_rot = -0.75
    img.paste(PARTS["arm"], shoulder, arm_rot, scale)
    hx = shoulder[0] + 50 * scale * math.cos(arm_rot)
    hy = shoulder[1] + 50 * scale * math.sin(arm_rot)
    wpn_rot = arm_rot - 0.55
    img.paste(PARTS["weapon"], (hx, hy), wpn_rot, scale)
    img.paste(PARTS["fist"], (hx, hy), wpn_rot, scale)
    bx = hx - 13 * scale * math.cos(wpn_rot)
    by = hy - 13 * scale * math.sin(wpn_rot)
    img.paste(PARTS["arm_b"], (bx, by), wpn_rot + 0.62, scale)
    write_png(os.path.join(OUTPUT_DIR, out), W, H, img.px)
    print("preview", out, "ok")


def sheet(scale=4, out="_sheet.png"):
    order = ["body", "head", "arm", "weapon", "arm_b"]
    pad = 12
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


