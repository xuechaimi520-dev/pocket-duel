# -*- coding: utf-8 -*-
"""
根据 art/chars/<id>/source.png 生成 64x64 格斗角色帧图集（sheet.png）、
选人头像（portrait.png）与动画配置（config.json）。

后续重绘某角色源图后，只需替换对应 art/chars/<id>/source.png，
再执行：
    python tools/build_custom_chars.py
    python tools/gen_roster.py
即可无缝更新该角色的全部动作帧、头像与名册。
"""
import json
import math
import os
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
COLS = 6
FRAME = 64
FEET_ROW = 60

CUSTOM_CHARS = {
    "p4": {
        "name": "唐展",
        "accent": "4ca87a",
        "perk": "冷静反击",
        "perk_desc": "COUNTER 伤害提升至 1.45 倍并额外回能",
        "target_h": 52,
        "remove_inner_cream": True,
        "body_w": 22,
        "body_h": 132,
        "crouch_h": 92,
        "special_fx": "wave",
        "special_sfx": "wave",
        "special_dur": 0.56,
        "special_a0": 0.16,
        "proj_y": -88,
        "proj_scale": 3.0,
        "fx_color": (96, 232, 255),
        "fx_core": (235, 252, 255),
        "style": "phone",
    },
    "p5": {
        "name": "哈基米",
        "accent": "f29a38",
        "perk": "猫步连抓",
        "perk_desc": "移速 +10%，三连击起附加额外抓伤",
        "target_h": 48,
        "remove_inner_cream": True,
        "body_w": 24,
        "body_h": 124,
        "crouch_h": 86,
        "special_fx": "sound",
        "special_sfx": "wave",
        "special_dur": 0.58,
        "special_a0": 0.16,
        "proj_y": -82,
        "proj_scale": 3.6,
        "fx_color": (255, 190, 64),
        "fx_core": (255, 248, 210),
        "style": "claw",
    },
    "p6": {
        "name": "咕咕嘎嘎",
        "accent": "ff8ab4",
        "perk": "萌娃充能",
        "perk_desc": "娇小难中，命中与受击回能提高 50%",
        "target_h": 44,
        "remove_inner_cream": False,
        "body_w": 20,
        "body_h": 112,
        "crouch_h": 78,
        "special_fx": "sound",
        "special_sfx": "laugh",
        "special_dur": 0.72,
        "special_a0": 0.22,
        "proj_y": -76,
        "proj_scale": 3.8,
        "fx_color": (255, 146, 196),
        "fx_core": (255, 245, 250),
        "style": "sonic",
    },
    "p7": {
        "name": "睡衣灭霸",
        "accent": "a865e8",
        "perk": "重装霸主",
        "perk_desc": "重招伤害 +2.5，格挡更稳，浣熊强力援护",
        "target_h": 58,
        "remove_inner_cream": True,
        "body_w": 28,
        "body_h": 146,
        "crouch_h": 104,
        "special_fx": "wave",
        "special_sfx": "wave",
        "special_dur": 0.62,
        "special_a0": 0.18,
        "proj_y": -94,
        "proj_scale": 3.3,
        "fx_color": (196, 112, 255),
        "fx_core": (255, 224, 130),
        "style": "titan",
    },
}

# 30 帧布局（6 列 × 5 行），完整覆盖 Fighter 全部 22 个动画名
ANIM_MAP = {
    "idle": {"frames": [0, 1], "fps": 3, "loop": True},
    "run": {"frames": [2, 3, 4, 3], "fps": 12, "loop": True},
    "jump": {"frames": [5], "fps": 1, "loop": True},
    "fall": {"frames": [6], "fps": 1, "loop": True},
    "crouch": {"frames": [7], "fps": 1, "loop": True},
    "block": {"frames": [8], "fps": 1, "loop": True},
    "crouchblock": {"frames": [9], "fps": 1, "loop": True},
    "hit": {"frames": [10, 11], "fps": 8, "loop": True},
    "launch": {"frames": [12, 13], "fps": 8, "loop": True},
    "ko": {"frames": [14], "fps": 1, "loop": True},
    "win": {"frames": [15, 16], "fps": 4, "loop": True},
    "light1": {"frames": [17, 18], "fps": 16, "loop": False},
    "light2": {"frames": [18, 19], "fps": 16, "loop": False},
    "light3": {"frames": [20, 21], "fps": 16, "loop": False},
    "heavy": {"frames": [20, 21, 22], "fps": 10, "loop": False},
    "sweep": {"frames": [7, 23], "fps": 14, "loop": False},
    "air": {"frames": [5, 24], "fps": 14, "loop": False},
    "upper": {"frames": [7, 25], "fps": 14, "loop": False},
    "spin": {"frames": [20, 26, 27, 26], "fps": 16, "loop": True},
    "dashkick": {"frames": [2, 24], "fps": 14, "loop": False},
    "special": {"frames": [28, 29], "fps": 12, "loop": True},
    "cast": {"frames": [29], "fps": 12, "loop": False},
}


def cutout_rgba(im_rgb: Image.Image, remove_inner_cream: bool = True) -> Image.Image:
    """从暖米色纯底源图提取干净的透明角色图，并去掉地面淡阴影与腿间封闭米色块。"""
    arr = np.array(im_rgb.convert("RGB"), dtype=np.int16)
    h, w, _ = arr.shape
    bg = arr[5, 5]
    diff = np.abs(arr - bg).sum(axis=2)
    is_cream = diff < 36
    cmax = arr.max(axis=2)
    cmin = arr.min(axis=2)
    is_warm_shadow = (
        (arr[:, :, 0] > 165)
        & (arr[:, :, 1] > 155)
        & (arr[:, :, 2] > 140)
        & ((arr[:, :, 0] - arr[:, :, 2]) >= -8)
        & ((arr[:, :, 0] - arr[:, :, 2]) < 48)
        & (np.abs(arr[:, :, 0] - arr[:, :, 1]) < 24)
    )
    is_gray_shadow = (cmin > 120) & ((cmax - cmin) < 18)
    mask_bg = is_cream | is_warm_shadow | is_gray_shadow

    visited = np.zeros((h, w), dtype=bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if mask_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if mask_bg[y, x] and not visited[y, x]:
                visited[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and mask_bg[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    if remove_inner_cream:
        y_start = int(h * 0.55)
        seen2 = visited.copy()
        for y in range(y_start, h):
            for x in range(w):
                if is_cream[y, x] and not seen2[y, x]:
                    comp = []
                    qq = deque([(y, x)])
                    seen2[y, x] = True
                    while qq:
                        cy, cx = qq.popleft()
                        comp.append((cy, cx))
                        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                            if y_start <= ny < h and 0 <= nx < w and not seen2[ny, nx] and mask_bg[ny, nx]:
                                seen2[ny, nx] = True
                                qq.append((ny, nx))
                    if len(comp) >= 200:
                        for cy, cx in comp:
                            visited[cy, cx] = True

    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = arr.astype(np.uint8)
    rgba[:, :, 3] = np.where(visited, 0, 255).astype(np.uint8)
    ys, xs = np.where(rgba[:, :, 3] > 0)
    return Image.fromarray(rgba[ys.min(): ys.max() + 1, xs.min(): xs.max() + 1], "RGBA")


def to_base_sprite(crop: Image.Image, target_h: int) -> Image.Image:
    cw, ch = crop.size
    scale = min(float(target_h) / ch, float(FRAME - 6) / cw)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    return crop.resize((nw, nh), Image.Resampling.NEAREST)


def place_sprite(
    sprite: Image.Image,
    dx: int = 0,
    dy: int = 0,
    sx: float = 1.0,
    sy: float = 1.0,
    angle: float = 0.0,
    shear_x: float = 0.0,
    flip_h: bool = False,
    bright: float = 1.0,
    tint=None,
    align_bottom: int = FEET_ROW,
) -> Image.Image:
    im = sprite.copy()
    if flip_h:
        im = im.transpose(Image.FLIP_LEFT_RIGHT)
    if sx != 1.0 or sy != 1.0:
        nw = max(4, int(round(im.width * sx)))
        nh = max(4, int(round(im.height * sy)))
        im = im.resize((nw, nh), Image.Resampling.NEAREST)
    if abs(shear_x) > 1e-3:
        pad_x = int(abs(shear_x) * im.height) + 4
        tmp = Image.new("RGBA", (im.width + pad_x * 2, im.height), (0, 0, 0, 0))
        tmp.paste(im, (pad_x, 0), im)
        # 脚底固定，顶部横向倾斜（营造前冲/后仰动势）
        h = tmp.height
        coeffs = (1.0, shear_x, -shear_x * h, 0.0, 1.0, 0.0)
        im = tmp.transform(tmp.size, Image.Transform.AFFINE, coeffs, Image.Resampling.NEAREST)
    if abs(angle) > 1e-3:
        im = im.rotate(angle, resample=Image.Resampling.NEAREST, expand=True)
    # 裁紧非透明区域便于精确脚底对齐
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    if bright != 1.0:
        rgb = ImageEnhance.Brightness(im.convert("RGB")).enhance(bright)
        im = Image.merge("RGBA", (*rgb.split(), im.split()[3]))
    if tint is not None:
        arr = np.array(im, dtype=np.float32)
        alpha = arr[:, :, 3] > 0
        tr, tg, tb, strength = tint
        arr[alpha, 0] = np.clip(arr[alpha, 0] * (1 - strength) + tr * strength, 0, 255)
        arr[alpha, 1] = np.clip(arr[alpha, 1] * (1 - strength) + tg * strength, 0, 255)
        arr[alpha, 2] = np.clip(arr[alpha, 2] * (1 - strength) + tb * strength, 0, 255)
        im = Image.fromarray(arr.astype(np.uint8), "RGBA")

    canvas = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
    ox = (FRAME - im.width) // 2 + dx
    oy = align_bottom - im.height + dy
    # 允许超出顶部时稍微往下压，防止头被切掉
    if oy < 1:
        oy = 1
    if ox < 0:
        ox = 0
    if ox + im.width > FRAME:
        ox = FRAME - im.width
    canvas.alpha_composite(im, (ox, oy))
    return canvas


def draw_aura(canvas: Image.Image, color, core, thickness: int = 1):
    """给角色轮廓外围画 1px 像素发光描边（用于必杀蓄力/释放）。"""
    arr = np.array(canvas)
    solid = arr[:, :, 3] > 128
    h, w = solid.shape
    ring = np.zeros_like(solid)
    for dy in range(-thickness, thickness + 1):
        for dx in range(-thickness, thickness + 1):
            if dx == 0 and dy == 0:
                continue
            shifted = np.zeros_like(solid)
            sy0 = max(0, -dy)
            sy1 = min(h, h - dy)
            sx0 = max(0, -dx)
            sx1 = min(w, w - dx)
            shifted[sy0 + dy: sy1 + dy, sx0 + dx: sx1 + dx] = solid[sy0:sy1, sx0:sx1]
            ring |= shifted
    ring &= ~solid
    out = arr.copy()
    out[ring, 0] = color[0]
    out[ring, 1] = color[1]
    out[ring, 2] = color[2]
    out[ring, 3] = 230
    return Image.fromarray(out, "RGBA")


def add_strike_fx(canvas: Image.Image, kind: str, color, core, style: str):
    """在攻击帧前景叠加干净的像素挥击弧线、抓痕、盾光、尘土或冲击星。"""
    d = ImageDraw.Draw(canvas, "RGBA")
    c_main = (*color, 240)
    c_core = (*core, 255)
    c_dark = (24, 20, 36, 220)

    if kind == "guard":
        # 前方蓝色/主题色像素护盾弧
        d.arc([38, 16, 61, 56], start=-70, end=70, fill=c_dark, width=4)
        d.arc([39, 17, 60, 55], start=-68, end=68, fill=(110, 210, 255, 230), width=2)
        d.line([(54, 24), (56, 36), (54, 48)], fill=(235, 250, 255, 255), width=1)
    elif kind == "crouch_guard":
        d.arc([38, 28, 61, 59], start=-70, end=70, fill=c_dark, width=4)
        d.arc([39, 29, 60, 58], start=-68, end=68, fill=(110, 210, 255, 230), width=2)
    elif kind == "hit_stars":
        for px, py in ((16, 16), (48, 14), (20, 28)):
            d.line([(px - 3, py), (px + 3, py)], fill=c_core, width=1)
            d.line([(px, py - 3), (px, py + 3)], fill=c_core, width=1)
    elif kind == "ko_stars":
        for px, py in ((22, 26), (34, 22), (46, 27)):
            d.rectangle([px - 1, py - 1, px + 1, py + 1], fill=(255, 224, 96, 255))
            d.point((px - 2, py), fill=(255, 250, 220, 255))
            d.point((px + 2, py), fill=(255, 250, 220, 255))
    elif kind == "win_spark":
        for px, py in ((10, 14), (54, 12), (14, 30), (52, 26)):
            d.line([(px - 3, py), (px + 3, py)], fill=(255, 232, 110, 255), width=1)
            d.line([(px, py - 3), (px, py + 3)], fill=(255, 232, 110, 255), width=1)
            d.point((px, py), fill=(255, 255, 255, 255))
    elif kind == "jab":
        # 轻拳前冲弧线 / 爪痕
        if style == "claw":
            for off in (-4, 0, 4):
                d.line([(44, 28 + off), (61, 25 + off)], fill=c_main, width=2)
                d.line([(48, 28 + off), (60, 26 + off)], fill=c_core, width=1)
        else:
            d.line([(40, 32), (61, 32)], fill=c_main, width=3)
            d.line([(45, 32), (62, 32)], fill=c_core, width=1)
            d.arc([48, 22, 62, 42], start=-55, end=55, fill=c_main, width=3)
            d.arc([50, 24, 61, 40], start=-45, end=45, fill=c_core, width=1)
    elif kind == "cross":
        if style == "claw":
            for off in (-5, 0, 5):
                d.line([(40, 24 + off), (62, 34 + off)], fill=c_main, width=2)
                d.line([(46, 26 + off), (61, 33 + off)], fill=c_core, width=1)
        else:
            d.arc([32, 14, 62, 46], start=-55, end=55, fill=c_main, width=4)
            d.arc([35, 17, 61, 43], start=-45, end=45, fill=c_core, width=2)
    elif kind == "heavy":
        if style == "claw":
            for off in (-6, 0, 6):
                d.line([(34, 14 + off), (62, 42 + off)], fill=c_dark, width=4)
                d.line([(35, 14 + off), (62, 41 + off)], fill=c_main, width=2)
                d.line([(42, 20 + off), (61, 39 + off)], fill=c_core, width=1)
        elif style == "titan":
            d.arc([22, 6, 63, 52], start=-75, end=70, fill=c_dark, width=7)
            d.arc([24, 8, 62, 50], start=-72, end=66, fill=c_main, width=5)
            d.arc([28, 12, 60, 46], start=-60, end=55, fill=c_core, width=2)
        else:
            d.arc([26, 8, 63, 52], start=-70, end=65, fill=c_dark, width=6)
            d.arc([28, 10, 62, 50], start=-68, end=62, fill=c_main, width=4)
            d.arc([32, 14, 60, 46], start=-55, end=50, fill=c_core, width=2)
    elif kind == "sweep":
        # 低段扫腿横扫弧
        d.arc([24, 44, 63, 62], start=-25, end=45, fill=c_dark, width=5)
        d.arc([26, 46, 62, 61], start=-20, end=40, fill=c_main, width=3)
        d.line([(36, 56), (62, 54)], fill=c_core, width=2)
    elif kind == "air":
        # 空中飞踢斜向速度线
        for off in (-6, 0, 6):
            d.line([(34, 24 + off), (61, 42 + off)], fill=c_main, width=2)
        d.line([(40, 28), (62, 43)], fill=c_core, width=2)
    elif kind == "upper":
        # 升龙拳上升弧光
        d.arc([28, 2, 60, 52], start=-90, end=30, fill=c_dark, width=6)
        d.arc([30, 4, 59, 50], start=-88, end=25, fill=c_main, width=4)
        d.arc([33, 7, 57, 47], start=-80, end=15, fill=c_core, width=2)
    elif kind == "spin":
        # 旋风腿双环风压
        d.arc([4, 22, 60, 44], start=0, end=350, fill=c_main, width=2)
        d.arc([8, 28, 56, 48], start=30, end=320, fill=c_core, width=1)
    elif kind == "special_charge":
        # 蓄力能量星环
        d.ellipse([10, 12, 54, 56], outline=c_main, width=2)
        for ang in range(0, 360, 45):
            r1, r2 = 22, 28
            x1 = 32 + int(math.cos(math.radians(ang)) * r1)
            y1 = 34 + int(math.sin(math.radians(ang)) * r1)
            x2 = 32 + int(math.cos(math.radians(ang)) * r2)
            y2 = 34 + int(math.sin(math.radians(ang)) * r2)
            d.line([(x1, y1), (x2, y2)], fill=c_core, width=1)
    elif kind == "special_fire":
        # 必杀释放：前方爆发波纹/能量球
        if style == "phone":
            # 手机数据流光束发射波纹
            d.arc([40, 14, 63, 48], start=-65, end=65, fill=c_dark, width=5)
            d.arc([42, 16, 62, 46], start=-62, end=62, fill=c_main, width=3)
            d.arc([46, 20, 61, 42], start=-55, end=55, fill=c_core, width=2)
            for py in (23, 30, 37):
                d.line([(46, py), (62, py)], fill=c_core, width=1)
        elif style in ("claw", "sonic"):
            # 声波/哈气多重扩散弧
            d.arc([38, 12, 63, 46], start=-65, end=65, fill=c_main, width=3)
            d.arc([44, 18, 63, 40], start=-60, end=60, fill=c_core, width=2)
            d.arc([30, 8, 58, 50], start=-55, end=55, fill=c_main, width=2)
        else:
            # 泰坦+浣熊紫金能量炮口
            d.ellipse([44, 20, 62, 42], fill=c_main, outline=c_dark)
            d.ellipse([48, 24, 59, 38], fill=c_core)


def build_frames(base: Image.Image, spec: dict) -> list[Image.Image]:
    col = spec["fx_color"]
    core = spec["fx_core"]
    style = spec["style"]
    frames = []

    # 0: idle 1 (标准站姿)
    frames.append(place_sprite(base))
    # 1: idle 2 (轻微呼吸下沉)
    frames.append(place_sprite(base, sx=1.03, sy=0.96, dy=0))

    # 2..4: run (3 个奔跑阶段，循环 [2, 3, 4, 3])
    frames.append(place_sprite(base, dx=2, dy=-2, sx=1.02, sy=0.98, shear_x=-0.16))
    frames.append(place_sprite(base, dx=0, dy=0, sx=1.04, sy=0.95, shear_x=-0.08))
    frames.append(place_sprite(base, dx=3, dy=-3, sx=0.98, sy=1.04, shear_x=-0.20))

    # 5: jump (上升拉长)
    frames.append(place_sprite(base, dy=-5, sx=0.94, sy=1.08, angle=4))
    # 6: fall (下落微倾)
    frames.append(place_sprite(base, dy=-3, sx=1.04, sy=0.95, angle=-8))

    # 7: crouch (下蹲压缩)
    frames.append(place_sprite(base, sx=1.10, sy=0.78))

    # 8: block (站立防御 + 前方护盾弧)
    f8 = place_sprite(base, dx=-3, sx=0.97, sy=0.98, shear_x=0.10)
    add_strike_fx(f8, "guard", col, core, style)
    frames.append(f8)

    # 9: crouchblock (下蹲防御 + 低位护盾弧)
    f9 = place_sprite(base, dx=-3, sx=1.08, sy=0.78, shear_x=0.08)
    add_strike_fx(f9, "crouch_guard", col, core, style)
    frames.append(f9)

    # 10..11: hit (后仰受击 + 受击星花)
    f10 = place_sprite(base, dx=-4, shear_x=0.22, bright=1.22, tint=(255, 120, 120, 0.25))
    add_strike_fx(f10, "hit_stars", col, core, style)
    frames.append(f10)
    frames.append(place_sprite(base, dx=-6, dy=-1, angle=14, bright=1.08))

    # 12..13: launch (浮空翻滚)
    frames.append(place_sprite(base, dx=-3, dy=-6, angle=34))
    frames.append(place_sprite(base, dx=-2, dy=-4, angle=68))

    # 14: ko (倒地横躺 + 眩晕星)
    f14 = place_sprite(base, angle=90, align_bottom=FEET_ROW)
    add_strike_fx(f14, "ko_stars", col, core, style)
    frames.append(f14)

    # 15..16: win (胜利欢呼跳 + 星光)
    f15 = place_sprite(base, dy=-4, sx=0.96, sy=1.06, bright=1.08)
    add_strike_fx(f15, "win_spark", col, core, style)
    frames.append(f15)
    f16 = place_sprite(base, dy=0, sx=1.04, sy=0.96, bright=1.04)
    add_strike_fx(f16, "win_spark", col, core, style)
    frames.append(f16)

    # 17: light1 前摇蓄力
    frames.append(place_sprite(base, dx=-3, sx=0.96, sy=0.98, shear_x=0.12))
    # 18: light1 出手直拳
    f18 = place_sprite(base, dx=5, sx=1.06, sy=0.97, shear_x=-0.16)
    add_strike_fx(f18, "jab", col, core, style)
    frames.append(f18)
    # 19: light2 连续摆拳
    f19 = place_sprite(base, dx=6, sx=1.08, sy=0.95, shear_x=-0.22)
    add_strike_fx(f19, "cross", col, core, style)
    frames.append(f19)

    # 20: heavy/light3 蓄力蹲
    frames.append(place_sprite(base, dx=-5, sx=1.06, sy=0.88, shear_x=0.18))
    # 21: light3 / heavy 中段发力
    f21 = place_sprite(base, dx=4, dy=-2, sx=1.04, sy=1.02, shear_x=-0.20)
    add_strike_fx(f21, "cross", col, core, style)
    frames.append(f21)
    # 22: heavy 终结重击
    f22 = place_sprite(base, dx=7, dy=-1, sx=1.10, sy=0.98, shear_x=-0.28, bright=1.12)
    add_strike_fx(f22, "heavy", col, core, style)
    frames.append(f22)

    # 23: sweep 扫堂腿
    f23 = place_sprite(base, dx=6, sx=1.16, sy=0.72, shear_x=-0.28)
    add_strike_fx(f23, "sweep", col, core, style)
    frames.append(f23)

    # 24: air / dashkick 飞踢突进
    f24 = place_sprite(base, dx=6, dy=-4, sx=1.08, sy=0.92, angle=-18)
    add_strike_fx(f24, "air", col, core, style)
    frames.append(f24)

    # 25: upper 升龙拳
    f25 = place_sprite(base, dx=4, dy=-6, sx=0.94, sy=1.12, angle=-10, bright=1.10)
    add_strike_fx(f25, "upper", col, core, style)
    frames.append(f25)

    # 26..27: spin 旋风腿旋转
    f26 = place_sprite(base, dx=3, dy=-3, sx=1.08, sy=0.96, angle=-12)
    add_strike_fx(f26, "spin", col, core, style)
    frames.append(f26)
    f27 = place_sprite(base, dx=3, dy=-3, sx=1.08, sy=0.96, angle=12, flip_h=True)
    add_strike_fx(f27, "spin", col, core, style)
    frames.append(f27)

    # 28: special 蓄力光环
    f28 = place_sprite(base, dx=-2, sx=1.04, sy=0.94, bright=1.18)
    f28 = draw_aura(f28, col, core, thickness=1)
    add_strike_fx(f28, "special_charge", col, core, style)
    frames.append(f28)

    # 29: special / cast 必杀释放
    f29 = place_sprite(base, dx=5, sx=1.06, sy=1.02, shear_x=-0.16, bright=1.22)
    f29 = draw_aura(f29, col, core, thickness=1)
    add_strike_fx(f29, "special_fire", col, core, style)
    frames.append(f29)

    assert len(frames) == 30
    return frames


def build_portrait(crop: Image.Image) -> Image.Image:
    """生成 128x128 居中清晰的透明选人头像。"""
    out = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    scale = min(116.0 / crop.width, 116.0 / crop.height)
    nw = max(1, int(round(crop.width * scale)))
    nh = max(1, int(round(crop.height * scale)))
    # 先高保真缩放（像素源图用 NEAREST 保持块状像素感）
    resized = crop.resize((nw, nh), Image.Resampling.NEAREST)
    ox = (128 - nw) // 2
    oy = (128 - nh) // 2
    out.alpha_composite(resized, (ox, oy))
    return out


def build_one(cid: str, spec: dict) -> None:
    char_dir = ROOT / "art" / "chars" / cid
    src_path = char_dir / "source.png"
    if not src_path.exists():
        raise FileNotFoundError(f"Missing source art: {src_path}")

    crop = cutout_rgba(Image.open(src_path), remove_inner_cream=spec["remove_inner_cream"])
    base = to_base_sprite(crop, spec["target_h"])
    frames = build_frames(base, spec)

    rows = math.ceil(len(frames) / COLS)
    sheet = Image.new("RGBA", (COLS * FRAME, rows * FRAME), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        r, c = divmod(i, COLS)
        sheet.paste(fr, (c * FRAME, r * FRAME), fr)

    sheet.save(char_dir / "sheet.png")
    build_portrait(crop).save(char_dir / "portrait.png")

    cfg = {
        "name": spec["name"],
        "accent": spec["accent"],
        "perk": spec["perk"],
        "perk_desc": spec["perk_desc"],
        "cols": COLS,
        "frame": [FRAME, FRAME],
        "feet_offset": [0, -28],
        "scale": 3.0,
        "body_w": spec["body_w"],
        "body_h": spec["body_h"],
        "crouch_h": spec["crouch_h"],
        "special_fx": spec["special_fx"],
        "special_sfx": spec["special_sfx"],
        "special_dur": spec["special_dur"],
        "special_a0": spec["special_a0"],
        "proj_y": spec["proj_y"],
        "proj_scale": spec["proj_scale"],
        "anims": ANIM_MAP,
    }
    (char_dir / "config.json").write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"[ok] {cid} ({spec['name']}): sheet={sheet.size}, portrait=128x128")


def main() -> None:
    for cid, spec in CUSTOM_CHARS.items():
        build_one(cid, spec)


if __name__ == "__main__":
    main()
