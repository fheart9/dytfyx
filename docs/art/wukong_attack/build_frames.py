# -*- coding: utf-8 -*-
"""把 7 张 AI 序列帧抠成透明底并统一画布/身高，直接产出 Godot 可用的 assets/heroes/wukong_frames/wk_00..06.png"""
import os
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
PROJ = r"D:\Projects\dytfyx"
OUT = os.path.join(PROJ, "assets", "heroes", "wukong_frames")
CHK = os.path.join(HERE, "check")
os.makedirs(OUT, exist_ok=True)
os.makedirs(CHK, exist_ok=True)

CANVAS = 1024
FEET_Y = 880      # 脚底（法阵圆心）落在这条线上
TARGET_H = 620    # 角色统一高度

# 第 1 张(720x1280)是上一轮出的旧图，画风/尺度与后 6 帧不一致，用它当待机帧会带接缝
# 待机帧改用第 7 张（站定，棒横身前），首尾能无缝循环
ORDER = [6, 1, 2, 3, 4, 5, 6]


def matte(path):
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(np.float32)
    h, w, _ = a.shape
    # 背景是上下两段纯色 + 中间分界带。逐行背景取最右 10 列的中位数：
    # 右侧在所有帧都没特效（第 4 帧的金色弧光在左侧，会顶到画面边缘）
    row_bg = np.median(a[:, -10:, :], axis=1)
    # 分界带那几行背景值处在两段之间，单行比较会留一条横线，上下 ±5 行一起算取最小值
    d = np.full((h, w), 1e9, np.float32)
    for off in range(-5, 6):
        bg = np.roll(row_bg, off, axis=0)
        dd = np.sqrt(((a - bg[:, None, :]) ** 2).sum(axis=2))
        np.minimum(d, dd, out=d)

    alpha = np.clip((d - 10.0) / 26.0, 0, 1)
    m = alpha > 0.5
    m = ndimage.binary_closing(m, np.ones((5, 5)))
    m = ndimage.binary_opening(m, np.ones((3, 3)))
    lab, n = ndimage.label(m)
    if n:
        sizes = ndimage.sum(m, lab, range(1, n + 1))
        big = sizes.max()
        keep = np.zeros_like(m)
        for i, s in enumerate(sizes, start=1):
            if s > big * 0.03:       # 保留主体 + 分离的棒端/火星等
                keep |= (lab == i)
        m = ndimage.binary_fill_holes(keep)
    m &= (d > 16.0)                   # 被"夹住"的背景判回背景
    up = np.roll(d, 4, axis=0) < 12   # 分界带接缝（上下 4px 都是背景）
    dn = np.roll(d, -4, axis=0) < 12
    m &= ~(up & dn)
    vcount = ndimage.uniform_filter(m.astype(np.float32), size=(7, 1)) * 7.0
    m &= vcount > 6.2                 # 再粗一点的接缝（<=6px 薄片）
    m = ndimage.binary_closing(m, np.ones((3, 3)))

    alpha = alpha * m.astype(np.float32)
    alpha = np.asarray(Image.fromarray((alpha * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(0.8))).astype(np.float32) / 255.0
    return Image.fromarray(np.dstack([a, alpha * 255]).astype(np.uint8), "RGBA")


def place(img):
    arr = np.asarray(img)
    ys, xs = np.where(arr[..., 3] > 18)
    H = ys.max() - ys.min()
    s = TARGET_H / float(H)
    new = img.resize((max(1, int(img.width * s)), max(1, int(img.height * s))), Image.LANCZOS)
    a2 = np.asarray(new)[..., 3] > 18
    ys2, xs2 = np.where(a2)
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    ox = CANVAS // 2 - (xs2.min() + xs2.max()) // 2
    oy = FEET_Y - ys2.max()
    canvas.alpha_composite(new, (ox, oy))
    return canvas


frames = []
for src in ORDER:
    frames.append(place(matte(os.path.join(SRC, f"f{src}.png"))))

for i, f in enumerate(frames):
    f.save(os.path.join(OUT, f"wk_{i:02d}.png"))

sheet = Image.new("RGBA", (CANVAS * len(frames), CANVAS), (0, 0, 0, 0))
for i, f in enumerate(frames):
    sheet.alpha_composite(f, (CANVAS * i, 0))
sheet.save(os.path.join(CHK, "sprite_sheet.png"))

# 棋盘底检查图
tile = 320
grid = Image.new("RGB", (tile * len(frames), tile))
for i, f in enumerate(frames):
    yy, xx = np.indices((tile, tile))
    arrp = np.empty((tile, tile, 3), np.uint8)
    arrp[:] = (205, 205, 205)
    arrp[(((xx // 16) + (yy // 16)) % 2 == 0)] = (248, 248, 248)
    bg = Image.fromarray(arrp).convert("RGBA")
    bg.alpha_composite(f.resize((tile, tile), Image.LANCZOS))
    grid.paste(bg.convert("RGB"), (i * tile, 0))
grid.save(os.path.join(CHK, "strip.png"))

print("frames:", len(frames), "->", OUT)