# -*- coding: utf-8 -*-
"""
生成可选角色名册（7 名）：
  p1 奶蛙     —— 现有外部图集（art/chars/p1/config.json）
  p2 苍雷     —— 现有图集（art/chars/p2/sheet.png，参数与 char_frames.gd 一致）
  p3 赤焰     —— 按原型红衣道服风格程序生成
  p4 唐展     —— 像素自定义角色（由 build_custom_chars.py 生成）
  p5 哈基米   —— 像素自定义角色（由 build_custom_chars.py 生成）
  p6 咕咕嘎嘎 —— 像素自定义角色（由 build_custom_chars.py 生成）
  p7 睡衣灭霸 —— 像素自定义角色（由 build_custom_chars.py 生成）

输出 art/chars/<id>/sheet.png + config.json，以及 scripts/fight/roster.gd
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import gen_char_frames as G  # noqa: E402

NEW = {
    "p3": dict(
        name="赤焰", accent="e24a3c",
        pal=dict(skin=(244, 196, 156), skin_d=(204, 148, 110),
                 gi=(220, 62, 52), gi_d=(150, 32, 44),
                 belt=(52, 44, 48), hair=(48, 34, 44), band=(236, 74, 52),
                 outline=(34, 18, 28), glow=(255, 190, 80)),
        special_fx="wave", special_sfx="wave",
    ),
}

BASE_CFG = dict(
    cols=5, frame=[64, 64], feet_offset=[0, -28], scale=3.0,
    body_w=17, body_h=126, crouch_h=84,
    special_dur=0.55, special_a0=0.16, proj_y=-84, proj_scale=3.0,
)

P2_CFG = dict(BASE_CFG, name="苍雷", accent="3a7be0",
              special_fx="wave", special_sfx="wave")

## 奶蛙（外部图集）如果没有某个招式的专用帧，用现有帧拼一个兜底动画。
## 现在 build_frog_sheet.py 已经为奶蛙画了全套专用帧（sweep / air / upper / spin / dashkick …），
## 这里只会补上真正缺失的动画名，不会覆盖专用帧。
P1_EXTRA = {
    "sweep": {"frames": [10, 5], "fps": 14, "loop": False},
    "air": {"frames": [3, 5], "fps": 14, "loop": False},
    "upper": {"frames": [4, 3], "fps": 14, "loop": False},
    "spin": {"frames": [5, 3, 5], "fps": 16, "loop": True},
}


def build_new(cid):
    info = NEW[cid]
    G.PALETTES[cid] = info["pal"]
    sheet, mapping = G.build_sheet(cid)
    cfg = dict(BASE_CFG)
    cfg["name"] = info["name"]
    cfg["accent"] = info["accent"]
    cfg["special_fx"] = info["special_fx"]
    cfg["special_sfx"] = info["special_sfx"]
    cfg["anims"] = mapping
    with open(os.path.join(ROOT, "art", "chars", cid, "config.json"), "w", encoding="utf-8") as f:
        json.dump(cfg, f, ensure_ascii=False, indent=2)
    return cfg, sheet


def mapping_from_anims():
    """按 gen_char_frames.ANIMS 的顺序推算帧号映射（不重画图集）。"""
    mapping, idx = {}, 0
    for anim, fps, loop, poses in G.ANIMS:
        ids = list(range(idx, idx + len(poses)))
        idx += len(poses)
        mapping[anim] = dict(frames=ids, fps=fps, loop=loop)
    return mapping


def gd(v):
    return G._gd_value(v)


def gd_char(cid, cfg, anims):
    s = "\t\"%s\": {\n" % cid
    s += '\t\t"id": "%s",\n' % cid
    s += '\t\t"name": "%s",\n' % cfg["name"]
    s += '\t\t"accent": Color("%s"),\n' % cfg.get("accent", "ffffff")
    s += '\t\t"sheet": "res://art/chars/%s/sheet.png",\n' % cid
    s += '\t\t"cols": %s,\n' % gd(cfg["cols"])
    s += '\t\t"frame": Vector2i(%d, %d),\n' % (cfg["frame"][0], cfg["frame"][1])
    s += '\t\t"feet": Vector2(%s, %s),\n' % (gd(float(cfg["feet_offset"][0])), gd(float(cfg["feet_offset"][1])))
    for k in ("scale", "body_w", "body_h", "crouch_h", "special_dur", "special_a0", "proj_y", "proj_scale"):
        s += '\t\t"%s": %s,\n' % (k, gd(float(cfg[k])))
    for k in ("special_fx", "special_sfx"):
        s += '\t\t"%s": "%s",\n' % (k, cfg[k])
    for k in ("perk", "perk_desc"):
        if cfg.get(k):
            s += '\t\t"%s": "%s",\n' % (k, cfg[k])
    if cfg.get("flip_frames"):
        # 图集里朝左画的帧（显示时翻转方向与朝向相反）
        s += '\t\t"flip_frames": %s,\n' % json.dumps([int(v) for v in cfg["flip_frames"]])
    s += '\t\t"anims": %s,\n' % G._gd_anims(anims, "\t\t\t")
    return s + "\t}"


def main():
    cfgs = {}
    with open(os.path.join(ROOT, "art", "chars", "p1", "config.json"), encoding="utf-8") as f:
        p1 = json.load(f)
    p1.setdefault("accent", "8fd06a")
    for k, v in P1_EXTRA.items():
        p1["anims"].setdefault(k, v)
    with open(os.path.join(ROOT, "art", "chars", "p1", "config.json"), "w", encoding="utf-8") as f:
        json.dump(p1, f, ensure_ascii=False, indent=2)
    cfgs["p1"] = p1
    p1.setdefault("perk", "坚守")
    p1.setdefault("perk_desc", "格挡减伤，降低后退距离")
    # p2 与 p3 一样是程序生成：每次都按当前姿势表重画图集与动画映射
    cfg = dict(P2_CFG)
    cfg["perk"] = "疾行"
    cfg["perk_desc"] = "移速 +14%，冲刺冷却更短"
    _, mapping = G.build_sheet("p2")
    cfg["anims"] = mapping
    p2_path = os.path.join(ROOT, "art", "chars", "p2", "config.json")
    with open(p2_path, "w", encoding="utf-8") as f:
        json.dump(cfg, f, ensure_ascii=False, indent=2)
    cfgs["p2"] = cfg
    for cid in NEW:
        cfg, _ = build_new(cid)
        cfg["perk"] = "燃拳"
        cfg["perk_desc"] = "连击后强化下一次重踢"
        with open(os.path.join(ROOT, "art", "chars", cid, "config.json"), "w", encoding="utf-8") as f:
            json.dump(cfg, f, ensure_ascii=False, indent=2)
        cfgs[cid] = cfg

    order = ["p1", "p2", "p3"]
    for cid in ("p4", "p5", "p6", "p7"):
        cfg_path = os.path.join(ROOT, "art", "chars", cid, "config.json")
        if os.path.exists(cfg_path):
            with open(cfg_path, encoding="utf-8") as f:
                cfgs[cid] = json.load(f)
            order.append(cid)

    out = ["# 本文件由 tools/gen_roster.py 自动生成，请勿手改",
           "class_name Roster", "",
           "## 可选角色名册：id → 图集 + 动画映射 + 体型参数",
           "",
           "const ORDER := %s" % json.dumps(order), "",
           "const CHARS := {"]
    for cid in order:
        out.append(gd_char(cid, cfgs[cid], cfgs[cid]["anims"]) + ",")
    out.append("}")
    path = os.path.join(ROOT, "scripts", "fight", "roster.gd")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")
    print("roster:", ", ".join("%s=%s" % (c, cfgs[c]["name"]) for c in cfgs))
    print("wrote", path)


if __name__ == "__main__":
    main()
