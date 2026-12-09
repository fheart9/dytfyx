"""GUI 点击标定工具（Windows 桌面 / seed_computer_use）

背景（务必先读）：本机逻辑屏幕 1707x1067（2560x1600 物理屏 @150%），
点击库 cu.screenshot() 返回的图是 1821x1138（逻辑尺寸 x1.0667），
而对话里展示给模型的图会被重新渲染成 2000x1125（16:9），宽高比与真实屏不同。
=> 绝不能凭"看图估算比例"点击，必须走本工具：先在截图坐标系里量出像素，
   再由截图真实尺寸换算成 0-1000 的相对坐标。

在 computer_use_tool 的 cu 代码块里这样用：

    exec(open(r"D:\\Projects\\dytfyx\\tools\\gui\\gui.py", encoding="utf-8").read())

    shot("now")                        # 截图 + 打印真实像素尺寸与换算公式
    zoom("btn", 300, 900, 700, 1100)   # 在截图像素坐标系里裁切并放大 3 倍，落盘供查看
    click_px(430, 1020)                # 用截图像素坐标点击（内部重拍一帧确认尺寸再换算）
    click_px(430, 1020, verify=True)   # 点击后重拍一帧，落盘 after.png 供核对

所有产物落在 D:\\Projects\\dytfyx\\_shots\\gui\\
"""
import os
import struct

import seed_computer_use as cu

SHOT_DIR = r"D:\Projects\dytfyx\_shots\gui"


def _ensure_dir():
    if not os.path.isdir(SHOT_DIR):
        os.makedirs(SHOT_DIR, exist_ok=True)


def _grab():
    """抓一帧，返回 (png_bytes, w, h, path)。"""
    _ensure_dir()
    raw = cu.screenshot()
    data = bytes(raw) if isinstance(raw, (bytes, bytearray)) else raw.tobytes()
    w, h = struct.unpack(">II", data[16:24])
    return data, w, h


def shot(name="screen"):
    """截图落盘并打印真实像素尺寸与换算公式。返回 (w, h)。"""
    data, w, h = _grab()
    path = os.path.join(SHOT_DIR, name + ".png")
    with open(path, "wb") as f:
        f.write(data)
    print("SHOT %s %dx%d  rel_x=px*1000/%d  rel_y=py*1000/%d" % (path, w, h, w, h))
    return w, h


def zoom(name, x0, y0, x1, y1, k=3, mark=None):
    """按截图像素裁切并放大，便于读出按钮的精确像素框。
    x0,y0,x1,y1 是截图坐标系里的左上/右下像素；mark=(px,py) 可画十字校验点。
    返回保存路径；查看时：裁切图里的 (cx,cy) 对应截图坐标 (x0+cx/k, y0+cy/k)。
    """
    from PIL import Image, ImageDraw
    data, w, h = _grab()
    src_path = os.path.join(SHOT_DIR, name + "_src.png")
    with open(src_path, "wb") as f:
        f.write(data)
    x0, y0 = max(0, int(x0)), max(0, int(y0))
    x1, y1 = min(w, int(x1)), min(h, int(y1))
    img = Image.open(src_path).convert("RGB").crop((x0, y0, x1, y1))
    img = img.resize(((x1 - x0) * k, (y1 - y0) * k), Image.NEAREST)
    if mark is not None:
        mx, my = int((mark[0] - x0) * k), int((mark[1] - y0) * k)
        d = ImageDraw.Draw(img)
        d.line([(mx - 30, my), (mx + 30, my)], fill=(255, 0, 0), width=2)
        d.line([(mx, my - 30), (mx, my + 30)], fill=(255, 0, 0), width=2)
    out = os.path.join(SHOT_DIR, name + ".png")
    img.save(out)
    print("ZOOM %s crop=(%d,%d)-(%d,%d) k=%d  => 截图px = (%d + cx/%d, %d + cy/%d)"
          % (out, x0, y0, x1, y1, k, x0, k, y0, k))
    return out


def _rel(px, py, w, h):
    rx = int(round(px * 1000.0 / w))
    ry = int(round(py * 1000.0 / h))
    return max(0, min(1000, rx)), max(0, min(1000, ry))


def click_px(px, py, verify=False, note=""):
    """用截图像素坐标点击：先重拍一帧拿到当前真实尺寸，再换算 0-1000。
    px,py 必须来自同分辨率下的 shot()/zoom() 读数。
    """
    data, w, h = _grab()
    rx, ry = _rel(px, py, w, h)
    cu.click(rx, ry)
    print("CLICK px=(%d,%d) on %dx%d -> rel=(%d,%d) %s" % (px, py, w, h, rx, ry, note))
    if verify:
        import time
        time.sleep(1.2)
        return shot("after")
    return (w, h)


def click_rel(rx, ry, note=""):
    """已知相对坐标（0-1000）时直接点，仅用于整屏比例位置，不用于小按钮。"""
    cu.click(int(rx), int(ry))
    print("CLICK rel=(%d,%d) %s" % (int(rx), int(ry), note))