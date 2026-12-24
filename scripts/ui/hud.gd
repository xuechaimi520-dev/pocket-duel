class_name FightHud
extends Control
## 每个小屏内的 HUD：己方血条在左、对方在右，各自朝向自己玩家。
## 另外负责菜单、选角色、选地图三个界面（每个小屏按"我是谁"画自己的光标），
## 以及首页按 C 唤出的连招表（每个小屏各画一份，× 在各自屏幕的右上角）。

const COL_P1 := Color("e24a3c")
const COL_P2 := Color("3a7be0")
const COL_BG := Color(0.07, 0.07, 0.1, 0.85)
const COL_ENERGY := Color("f6c84c")
const COL_PANEL := Color(0.08, 0.09, 0.13, 0.94)

## 小屏逻辑尺寸（main.gd 的 VIEW_SIZE）
const VIEW_W := 560.0
const VIEW_H := 350.0
## 连招表：整屏铺满，右上角 × 关闭
const SHEET_MARGIN := 6.0
const SHEET_CLOSE_SIZE := 30.0
const SHEET_CLOSE_RECT := Rect2(VIEW_W - SHEET_MARGIN - 8.0 - SHEET_CLOSE_SIZE,
	SHEET_MARGIN + 8.0, SHEET_CLOSE_SIZE, SHEET_CLOSE_SIZE)
const COL_SHEET_BG := Color(0.045, 0.05, 0.075, 0.97)
const COL_SHEET_FRAME := Color(0.32, 0.58, 0.92, 0.95)
const COL_SHEET_HEAD := Color("ffd24a")
const COL_SHEET_KEY := Color("8fd0ff")
const COL_SHEET_BODY := Color(0.90, 0.93, 1.0, 0.94)
const COL_SHEET_NOTE := Color(1, 1, 1, 0.55)
const COL_CLOSE_BG := Color(0.34, 0.12, 0.13, 0.96)
const COL_CLOSE_HOT := Color(0.82, 0.24, 0.22, 1.0)

var world: FightWorld
var me_idx := 0
var font: Font
var logo: Texture2D
## 指针是否压在本屏连招表的 × 上（由 main 写入，用来高亮）
var close_hover := false
var _sheets := {}
var _bgs := {}
var _portraits := {}


## 连招表右上角 × 的矩形（小屏坐标，560x350）
static func sheet_close_rect() -> Rect2:
	return SHEET_CLOSE_RECT



func _ready() -> void:
	font = UiKit.font()
	if ResourceLoader.exists("res://art/title/logo.png"):
		logo = load("res://art/title/logo.png")
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _col(idx: int) -> Color:
	return COL_P1 if idx == 0 else COL_P2


func _name(idx: int) -> String:
	if idx == 1 and world.mode == 1:
		return "电脑 " + world.fighters[1].display_name()
	return world.fighters[idx].display_name()


func _sheet(cid: String) -> Texture2D:
	if not _sheets.has(cid):
		_sheets[cid] = load(Roster.CHARS[cid]["sheet"])
	return _sheets[cid]


func _bg(sid: String) -> Texture2D:
	if not _bgs.has(sid):
		_bgs[sid] = load(StageData.STAGES[sid]["bg"])
	return _bgs[sid]


## 选人卡片里的头像：art/chars/<id>/portrait.png（苍雷 / 赤焰是生图立绘，奶蛙是图集第 0 帧放大）
func _portrait(cid: String) -> Texture2D:
	if not _portraits.has(cid):
		var path := "res://art/chars/%s/portrait.png" % cid
		_portraits[cid] = load(path) if ResourceLoader.exists(path) else null
	return _portraits[cid]


func _draw() -> void:
	if world == null or world.fighters.size() < 2:
		return
	var me: Fighter = world.fighters[me_idx]
	var op: Fighter = world.fighters[1 - me_idx]
	var w := size.x
	if world.arcade and world.phase not in [FightWorld.Phase.MENU, FightWorld.Phase.SELECT_CHAR, FightWorld.Phase.SELECT_MAP]:
		_arcade_hud()
		return
	if world.arcade and world.phase == FightWorld.Phase.MENU:
		draw_rect(Rect2(0,0,w,360),Color("080c1b"))
		draw_set_transform(Vector2(40,5))
		_draw_menu(560)
		if world.combo_sheet_open:
			_draw_combo_sheet(560)
		return

	if world.phase == FightWorld.Phase.SELECT_CHAR:
		_draw_char_select(w)
		return
	if world.phase == FightWorld.Phase.SELECT_MAP:
		_draw_map_select(w)
		return

	# 血条
	_bar(Rect2(10, 10, 250, 20), me.hp / Fighter.MAX_HP, _col(me_idx), 2.0, false)
	_bar(Rect2(w - 260, 12, 250, 14), op.hp / Fighter.MAX_HP, _col(1 - me_idx), 1.0, true)
	# 能量
	var er := Rect2(10, 34, 150, 8)
	draw_rect(er, COL_BG)
	var full := me.energy >= Fighter.MAX_ENERGY
	var ec := COL_ENERGY if not full else Color(1.0, 0.95, 0.6).lerp(Color.WHITE, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015))
	draw_rect(Rect2(er.position, Vector2(er.size.x * me.energy / Fighter.MAX_ENERGY, er.size.y)), ec)
	draw_rect(er, Color(1, 1, 1, 0.7), false, 1.0)
	if full:
		_text(Vector2(166, 43), "C 技能!", 12, HORIZONTAL_ALIGNMENT_LEFT, 120, COL_ENERGY)
	# 名字
	_text(Vector2(10, 58), _name(me_idx), 12, HORIZONTAL_ALIGNMENT_LEFT, 200, Color.WHITE)
	_text(Vector2(w - 260, 58), _name(1 - me_idx), 12, HORIZONTAL_ALIGNMENT_RIGHT, 250, Color.WHITE)
	# 回合灯
	for i in (0 if world.survival or world.practice else 2):
		var on_me := i < int(world.wins[me_idx])
		var on_op := i < int(world.wins[1 - me_idx])
		draw_circle(Vector2(232 - i * 14, 53), 5.0, Color("ffd24a") if on_me else Color(1, 1, 1, 0.25))
		draw_circle(Vector2(w - 232 + i * 14, 53), 5.0, Color("ffd24a") if on_op else Color(1, 1, 1, 0.25))
	# 计时
	if world.phase != FightWorld.Phase.MENU:
		var t := "∞" if world.practice else str(int(ceil(world.timer)))
		var tc := Color.WHITE if world.timer > 10.0 else Color("ff5a4a")
		draw_rect(Rect2(w * 0.5 - 26, 6, 52, 30), COL_BG)
		_text(Vector2(w * 0.5 - 26, 29), t, 22, HORIZONTAL_ALIGNMENT_CENTER, 52, tc)
		_text(Vector2(w * 0.5 - 90, 52), StageData.STAGES[world.last_round_map]["name"],
			12, HORIZONTAL_ALIGNMENT_CENTER, 180, Color(1, 1, 1, 0.75))

	# 连击 / 招式名 / COUNTER：己方在左，对手在右
	_draw_combo(Vector2(12, 100), me, HORIZONTAL_ALIGNMENT_LEFT)
	_draw_combo(Vector2(w - 212, 100), op, HORIZONTAL_ALIGNMENT_RIGHT)

	if world.survival:
		_text_shadow(Vector2(0,78),"擂台  %d 连胜   /   纪录 %d" % [world.streak,Campaign.survival_best],12,HORIZONTAL_ALIGNMENT_CENTER,w,COL_ENERGY)
		if world.phase == FightWorld.Phase.MATCH_END:
			_text_shadow(Vector2(0,240),"最高连击 %d    完美防御 %d" % [world.best_chain[0],world.perfects[0]],14,HORIZONTAL_ALIGNMENT_CENTER,w,Color.WHITE)
	# 中央消息
	if world.message != "":
		_text_shadow(Vector2(0, 168), world.message, 38, HORIZONTAL_ALIGNMENT_CENTER, w, Color("fff2c8"))
	if world.sub_message != "":
		_text_shadow(Vector2(0, 204), world.sub_message, 17, HORIZONTAL_ALIGNMENT_CENTER, w, Color.WHITE)

	if world.phase == FightWorld.Phase.MENU:
		_draw_menu(w)
		if world.combo_sheet_open:
			_draw_combo_sheet(w)


# ------------------------------------------------------------ 连招表（首页按 C 唤出，每块小屏各一份）
func _draw_combo_sheet(w: float) -> void:
	var p := Rect2(SHEET_MARGIN, SHEET_MARGIN, w - SHEET_MARGIN * 2.0, VIEW_H - SHEET_MARGIN * 2.0)
	draw_rect(Rect2(0, 0, w, VIEW_H), Color(0.02, 0.02, 0.05, 0.86))
	draw_rect(p, COL_SHEET_BG)
	draw_rect(Rect2(p.position, Vector2(p.size.x, 3.0)), COL_SHEET_FRAME)
	draw_rect(p, COL_SHEET_FRAME, false, 2.0)

	_text_shadow(Vector2(18, 31), "连招表", 19, HORIZONTAL_ALIGNMENT_LEFT, 120, Color("fff2c8"))
	_text(Vector2(100, 30), "出招 · 克制 · 进阶", 11, HORIZONTAL_ALIGNMENT_LEFT, 200, COL_SHEET_NOTE)
	_draw_sheet_close()

	var lx := 18.0
	var rx := 288.0
	var y := 52.0
	# ---- 左栏
	_sheet_head(lx, y, "基础操作")
	y += 19.0
	y = _sheet_row(lx, y, 62.0, "1P", "A/D 移动 · W 跳 · S 蹲")
	y = _sheet_row(lx, y, 62.0, "", "J 轻拳 · K 重踢 · L 必杀 · I 防御")
	y = _sheet_row(lx, y, 62.0, "2P", "←/→ 移动 · ↑ 跳 · ↓ 蹲")
	y = _sheet_row(lx, y, 62.0, "", "数字 1/2/3/5 = A/B/C/D")
	y += 7.0
	_sheet_head(lx, y, "地面招式")
	y += 19.0
	y = _sheet_row(lx, y, 62.0, "A", "轻拳（中段）· 连按三连")
	y = _sheet_row(lx, y, 62.0, "B", "重踢（中段 · 击飞）")
	y = _sheet_row(lx, y, 62.0, "连段中 B", "派生重踢")
	y += 7.0
	_sheet_head(lx, y, "下段 · 破站立防御")
	y += 19.0
	y = _sheet_row(lx, y, 62.0, "↓ + A", "扫堂腿")
	y = _sheet_row(lx, y, 62.0, "↓ + B", "下段重踢（起手慢）")
	y += 7.0
	_sheet_head(lx, y, "空中 · 破下蹲防御")
	y += 19.0
	y = _sheet_row(lx, y, 62.0, "空中 A", "空中飞踢（上段）")
	_sheet_row(lx, y, 62.0, "空中 B", "空中重踢（上段 · 击飞）")

	# ---- 右栏
	y = 52.0
	_sheet_head(rx, y, "搓招（站在地上）")
	y += 19.0
	y = _sheet_row(rx, y, 66.0, "↓+前+A", "升龙拳（起身击飞）")
	y = _sheet_row(rx, y, 66.0, "↓+前+B", "旋风腿（三段突进）")
	y = _sheet_row(rx, y, 66.0, "↓+后+B", "突进踢（快速前冲）")
	y = _sheet_row(rx, y, 66.0, "↓+后+A", "气弹（耗 30 能量）")
	y = _sheet_note(rx, y, "前 / 后 = 按下 ↓ 时的朝向")
	y += 7.0
	_sheet_head(rx, y, "防御克制")
	y += 19.0
	y = _sheet_row(rx, y, 66.0, "站立防御", "挡中上段 · 被下段破")
	y = _sheet_row(rx, y, 66.0, "下蹲防御", "↓+D 挡中下段 · 被上段破")
	y += 7.0
	_sheet_head(rx, y, "进阶机制")
	y += 19.0
	y = _sheet_row(rx, y, 66.0, "COUNTER", "前摇命中 · 伤害 ×1.25")
	y = _sheet_row(rx, y, 66.0, "连击", "硬直中连中 · 伤害递减")
	y = _sheet_row(rx, y, 66.0, "取消", "命中后可接 A / B")
	y = _sheet_row(rx, y, 66.0, "必杀", "C 键 · 需能量满")
	_sheet_row(rx, y, 66.0, "朝向", "招式朝最后推的方向")

	_text(Vector2(0, VIEW_H - 14.0), "按 C 关闭 · 或点右上角 ×", 11,
		HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.45))


func _draw_sheet_close() -> void:
	var cr := SHEET_CLOSE_RECT
	draw_rect(cr, COL_CLOSE_HOT if close_hover else COL_CLOSE_BG)
	draw_rect(cr, Color(1, 1, 1, 0.9 if close_hover else 0.5), false, 1.5)
	var pad := 9.0
	var a := cr.position + Vector2(pad, pad)
	var b := cr.end - Vector2(pad, pad)
	var c := Color.WHITE if close_hover else Color(1, 1, 1, 0.92)
	draw_line(a, b, c, 2.5, true)
	draw_line(Vector2(b.x, a.y), Vector2(a.x, b.y), c, 2.5, true)


## 小节标题（返回不变，y 由调用方推进）
func _sheet_head(x: float, y: float, txt: String) -> void:
	draw_rect(Rect2(x, y - 11.0, 3.0, 13.0), COL_SHEET_FRAME)
	_text(Vector2(x + 8.0, y), txt, 13, HORIZONTAL_ALIGNMENT_LEFT, 240, COL_SHEET_HEAD)


## 一行「按键 → 说明」，返回下一行的 y
func _sheet_row(x: float, y: float, kw: float, key: String, desc: String) -> float:
	if key != "":
		_text(Vector2(x, y), key, 12, HORIZONTAL_ALIGNMENT_LEFT, kw, COL_SHEET_KEY)
	_text(Vector2(x + kw, y), desc, 12, HORIZONTAL_ALIGNMENT_LEFT, 250.0 - kw, COL_SHEET_BODY)
	return y + 15.0


## 一行灰色小字注释
func _sheet_note(x: float, y: float, txt: String) -> float:
	_text(Vector2(x, y), txt, 11, HORIZONTAL_ALIGNMENT_LEFT, 250.0, COL_SHEET_NOTE)
	return y + 15.0


func _draw_menu(w: float) -> void:
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0.03, 0.03, 0.06, 0.72))
	if logo != null:
		var lw := 250.0
		var lh := lw * float(logo.get_height()) / float(logo.get_width())
		draw_texture_rect(logo, Rect2((w - lw) * 0.5, 4, lw, lh), false)
	var y := 150.0
	for i in 4:
		var line: String = ["J    /    双人对战", "K    /    人机对战", "C    /    查看招式表", "F    /    切换双屏方向"][i] if world.arcade else ["A    双人对战", "B    人机对战", "C    查看招式表", "D    翻转 2P 画面"][i]
		_menu_line(Vector2(0,y+26*i+4), line, 16, Color("ffdc67") if i == 0 else Color("a2dcfa"))
	_menu_line(Vector2(0,269),"1P    WASD  移动    J  轻拳    K  重踢    L  必杀    I  防御",12,Color.WHITE)
	_menu_line(Vector2(0,291),"2P    方向键移动     数字  1 / 2 / 3 / 5    或小键盘",12,Color.WHITE)
	_menu_line(Vector2(0,325),"T  训练     TAB  视角     ESC  首页" if world.arcade else "点击中央暂停键可返回首页",12,Color("81f0d0"))


func _draw_combo(pos: Vector2, f: Fighter, align: int) -> void:
	if f.parry_flash > 0.0:
		_text_shadow(pos, "完美防御", 19, align, 200, Color("ffdb67"))
		_text(pos+Vector2(0,17), "PERFECT   +15", 11, align, 200, Color("fff5b8"))
		return
	if f.combo >= 2 and f.combo_timer > 0.0:
		_text_shadow(pos, "%d 连击" % f.combo, 24, align, 200, Color("ffd24a"))
		_text(Vector2(pos.x, pos.y + 18), "%d 伤害" % int(round(f.combo_dmg)), 12, align, 200, Color(1, 1, 1, 0.85))
	if f.move_timer > 0.0 and f.move_name != "":
		_text(Vector2(pos.x, pos.y + 36), f.move_name, 14, align, 200, Color("8fd0ff"))
	if f.counter_timer > 0.0:
		_text_shadow(Vector2(pos.x, pos.y + 58), "COUNTER!", 18, align, 200, Color("ff6a4a"))


func _menu_line(pos: Vector2, txt: String, fsize: int, col: Color) -> void:
	_text_shadow(pos, txt, fsize, HORIZONTAL_ALIGNMENT_CENTER, size.x, col)


# ------------------------------------------------------------ 选角色
static func card_rect(width:float,idx:int,character:bool) -> Rect2:
	if not character:
		var pitch := 178.0
		var card_width := 168.0
		var start := (width - (pitch * 2.0 + card_width)) * 0.5
		return Rect2(start + idx * pitch, 72.0, card_width, 150.0)
	var total := Roster.ORDER.size()
	if total <= 4:
		var cw0 := 150.0
		var gap0 := 16.0
		var x0 := (width - (cw0 * total + gap0 * (total - 1))) * 0.5
		return Rect2(x0 + idx * (cw0 + gap0), 54.0, cw0, 142.0)
	var top_n := ceili(float(total) * 0.5)
	var row := 0 if idx < top_n else 1
	var col := idx if row == 0 else idx - top_n
	var row_count := top_n if row == 0 else total - top_n
	var cw := 116.0
	var ch := 90.0
	var gx := 12.0
	var gy := 10.0
	var row_w := row_count * cw + (row_count - 1) * gx
	var sx := (width - row_w) * 0.5
	return Rect2(sx + col * (cw + gx), 48.0 + row * (ch + gy), cw, ch)


func _draw_char_select(w: float) -> void:
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0.04, 0.05, 0.08, 0.9))
	_text_shadow(Vector2(0, 24), "选择角色", 20, HORIZONTAL_ALIGNMENT_CENTER, w, Color("fff2c8"))
	_text(Vector2(0, 40), ("训练场   /   全角色试用" if world.practice else ("生存擂台    /    挑选你的守擂者" if world.survival else "新角色已全解锁   ·   闯关额外解锁苍雷与赤焰")), 11, HORIZONTAL_ALIGNMENT_CENTER, w, _col(me_idx))

	var ids: Array = Roster.ORDER
	var n := ids.size()
	var unlocked: Array = world.roster_pool()
	for i in n:
		var cid := String(ids[i])
		var cfg: Dictionary = Roster.CHARS[cid]
		var r := card_rect(w, i, true)
		var cw := r.size.x
		var is_unlocked: bool = unlocked.has(cid)
		var mine: bool = world.sel_char[me_idx] == cid
		var theirs: bool = world.sel_char[1 - me_idx] == cid
		var accent: Color = cfg["accent"]
		draw_rect(r, COL_PANEL)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 3.0)), accent if is_unlocked else Color(accent.r, accent.g, accent.b, 0.35))
		var pside := 54.0 if n > 4 else 90.0
		var box := Rect2(r.position.x + (cw - pside) * 0.5, r.position.y + 6.0, pside, pside)
		var pt := _portrait(cid)
		var tint_col := Color.WHITE if is_unlocked else Color(0.32, 0.37, 0.5, 1.0)
		if pt != null:
			draw_texture_rect(pt, box, false, tint_col)
		else:
			var fsize: Vector2i = cfg["frame"]
			draw_texture_rect_region(_sheet(cid), box, Rect2(0, 0, fsize.x, fsize.y), tint_col)
		_text(Vector2(r.position.x, r.position.y + (73.0 if n > 4 else 118.0)), String(cfg["name"]),
			13 if n > 4 else 16, HORIZONTAL_ALIGNMENT_CENTER, cw, Color.WHITE if is_unlocked else Color(0.62, 0.68, 0.8))
		if is_unlocked:
			_text(Vector2(r.position.x, r.position.y + (86.0 if n > 4 else 134.0)), _tag(mine, theirs), 10 if n > 4 else 11,
				HORIZONTAL_ALIGNMENT_CENTER, cw, _col(me_idx) if mine else (_col(1 - me_idx) if theirs else Color(1, 1, 1, 0.55)))
			if mine and theirs:
				draw_rect(r.grow(3.0), _col(0), false, 2.0)
				draw_rect(r.grow(1.0), _col(1), false, 2.0)
			elif mine:
				draw_rect(r.grow(2.5), _col(me_idx), false, 2.5)
			elif theirs:
				draw_rect(r.grow(1.5), _col(1 - me_idx), false, 1.5)
		else:
			draw_rect(Rect2(r.position.x + 1.0, r.position.y + 3.0, r.size.x - 2.0, r.size.y - 4.0), Color(0.04, 0.05, 0.1, 0.45))
			_text(Vector2(r.position.x, r.position.y + (86.0 if n > 4 else 134.0)), UnlockData.unlock_hint(cid), 9 if n > 4 else 10,
				HORIZONTAL_ALIGNMENT_CENTER, cw, Color(1, 0.74, 0.36, 0.95))

	# 当前双方选中角色的专属被动说明栏
	var pw := minf(248.0, (w - 44.0) * 0.5)
	var pgap := 14.0
	var px0 := (w - (pw * 2.0 + pgap)) * 0.5
	for side in 2:
		var idx_p := me_idx if side == 0 else (1 - me_idx)
		var scid := String(world.sel_char[idx_p])
		var scfg: Dictionary = Roster.CHARS.get(scid, {})
		var bx := px0 + side * (pw + pgap)
		var br := Rect2(bx, 246.0, pw, 42.0)
		var scol: Color = scfg.get("accent", _col(idx_p))
		draw_rect(br, Color("141d34"))
		draw_rect(Rect2(br.position, Vector2(3.0, br.size.y)), _col(idx_p))
		var ptitle := "%dP %s · %s" % [idx_p + 1, String(scfg.get("name", scid)), String(scfg.get("perk", ""))]
		_text(Vector2(bx + 10.0, 263.0), ptitle, 12, HORIZONTAL_ALIGNMENT_LEFT, pw - 16.0, scol)
		_text(Vector2(bx + 10.0, 281.0), String(scfg.get("perk_desc", "")), 10, HORIZONTAL_ALIGNMENT_LEFT, pw - 16.0, Color("d6dff7"))

	_text(Vector2(0, 304.0), ("点击卡片或左右选择    轻拳确认    重踢撤销" if world.arcade else "左右选择     A 确认     B 撤销"), 12, HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.85))
	_text(Vector2(0, 320.0), _lock_line(), 11, HORIZONTAL_ALIGNMENT_CENTER, w, Color("ffd24a"))
	_text(Vector2(0, 336.0), "1P   A / D 选择   J 确认   K 撤销      2P   ← / → 选择   数字 1 确认   2 撤销",
		10, HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.5))


func _tag(mine: bool, theirs: bool) -> String:
	var s := ""
	if not mine and not theirs:
		return ""
	if mine:
		s += "%dP" % (me_idx + 1)
		if world.locked[me_idx]:
			s += " ✔"
	if theirs:
		if s != "":
			s += " / "
		s += "%dP" % (2 - me_idx)
		if world.locked[1 - me_idx]:
			s += " ✔"
	return s


func _lock_line() -> String:
	if world.mode == 1:
		return ("电脑准备中…" if not world.locked[1] else "电脑已就绪，等待 1P 确认")
	var a := "已确认" if world.locked[0] else "选择中"
	var b := "已确认" if world.locked[1] else "选择中"
	return "1P %s    2P %s" % [a, b]


# ------------------------------------------------------------ 选地图
func _draw_map_select(w: float) -> void:
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0.04, 0.05, 0.08, 0.9))
	_text_shadow(Vector2(0, 34), "选择地图", 24, HORIZONTAL_ALIGNMENT_CENTER, w, Color("fff2c8"))
	_text(Vector2(0, 54), ("训练场" if world.practice else "双方各选一张地图"), 13, HORIZONTAL_ALIGNMENT_CENTER, w, _col(me_idx))

	var ids: Array = StageData.ORDER
	var n := ids.size()
	var cw := 168.0
	for i in n:
		var sid := String(ids[i])
		var st: Dictionary = StageData.STAGES[sid]
		var r := card_rect(w,i,false)
		var mine: bool = world.sel_map[me_idx] == sid
		var theirs: bool = world.sel_map[1 - me_idx] == sid
		var accent: Color = st["accent"]
		draw_rect(r, COL_PANEL)
		var tex := _bg(sid)
		var th := Rect2(r.position.x + 6.0, r.position.y + 6.0, cw - 12.0, 82.0)
		# 缩略图取背景中间偏下的一块（地面与台阶所在）
		var sw := float(tex.get_width()) * 0.5
		var sh := sw * th.size.y / th.size.x
		draw_texture_rect_region(tex, th, Rect2((tex.get_width() - sw) * 0.5, tex.get_height() * 0.55 - sh * 0.5, sw, sh))
		draw_rect(th, accent, false, 1.5)
		_text(Vector2(r.position.x, r.position.y + 108.0), String(st["name"]),
			17, HORIZONTAL_ALIGNMENT_CENTER, cw, Color.WHITE)
		_text(Vector2(r.position.x, r.position.y + 126.0), String(st["blurb"]),
			11, HORIZONTAL_ALIGNMENT_CENTER, cw, Color(1, 1, 1, 0.65))
		_text(Vector2(r.position.x, r.position.y + 144.0), _tag(mine, theirs),
			12, HORIZONTAL_ALIGNMENT_CENTER, cw, _col(me_idx) if mine else _col(1 - me_idx))
		if mine and theirs:
			draw_rect(r.grow(4.0), _col(0), false, 2.0)
			draw_rect(r.grow(1.0), _col(1), false, 2.0)
		elif mine:
			draw_rect(r.grow(3.0), _col(me_idx), false, 3.0)
		elif theirs:
			draw_rect(r.grow(2.0), _col(1 - me_idx), false, 1.5)
	_text(Vector2(0, 252.0), ("点击卡片或左右选择    轻拳确认    重踢撤销" if world.arcade else "左右选择     A 确认     B 撤销"), 14, HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.8))
	# 回合地图顺序预览
	var a := String(world.sel_map[0])
	var b := String(world.sel_map[1])
	var na := String(StageData.STAGES[a]["name"])
	var nb := String(StageData.STAGES[b]["name"])
	var line := ""
	if world.survival:
		line = "起始擂台  /  " + na + "     每胜一场轮换场地"
	elif world.practice:
		line = "练习场地  /  " + na
	elif a == b:
		line = "双方同图：三局都在「%s」" % na
	else:
		line = "第1局 %s（1P）  第2局 %s（2P）  第3局 随机" % [na, nb]
	_text(Vector2(0, 278.0), line, 14, HORIZONTAL_ALIGNMENT_CENTER, w, Color("ffd24a"))
	_text(Vector2(0, 302.0), _lock_line(), 13, HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.8))
	_text(Vector2(0, 326.0), "1P   A / D 选择   J 确认   K 撤销      2P   ← / → 选择   数字 1 确认   2 撤销",
		11, HORIZONTAL_ALIGNMENT_CENTER, w, Color(1, 1, 1, 0.5))


func _bar(r: Rect2, ratio: float, col: Color, border: float, anchor_right: bool) -> void:
	draw_rect(r.grow(2.0), COL_BG)
	var fill := r
	fill.size.x = r.size.x * clampf(ratio, 0.0, 1.0)
	if anchor_right:
		fill.position.x = r.end.x - fill.size.x
	draw_rect(fill, col)
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, r.size.y * 0.35)), Color(1, 1, 1, 0.22))
	draw_rect(r.grow(2.0), Color(1, 1, 1, 0.75), false, border)


func _text(pos: Vector2, txt: String, fsize: int, align: int, width: float, col: Color) -> void:
	draw_string(font, pos, txt, align, width, fsize, col)


func _text_shadow(pos: Vector2, txt: String, fsize: int, align: int, width: float, col: Color) -> void:
	draw_string(font, pos + Vector2(2, 2), txt, align, width, fsize, Color(0, 0, 0, 0.85))
	draw_string(font, pos, txt, align, width, fsize, col)

func _plate(x:float,y:float,w:float,h:float,c:Color,slant:=7.0) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x+slant,y),Vector2(x+w,y),Vector2(x+w-slant,y+h),Vector2(x,y+h)]),c)


func _arcade_hud() -> void:
	var gold := Color("ffda61")
	var dark := Color("080e21ed")
	var players := world.fighters
	if players[0].char_id == players[1].char_id and world.phase in [FightWorld.Phase.FIGHT,FightWorld.Phase.INTRO]:
		for i in 2:
			var f: Fighter = players[i]
			var feet := f.get_global_transform_with_canvas().origin * 0.5
			var y := clampf(feet.y + 9,83,329)
			var px := clampf(feet.x,20,620)
			var col := Color("ff6678") if i == 0 else Color("61daff")
			_plate(px-15,y,30,14,dark,3)
			_text(Vector2(px-16,y+11),"%dP"%(i+1),10,HORIZONTAL_ALIGNMENT_CENTER,32,col)
	var time_left := str(ceili(world.timer)) if not world.practice else "∞"
	for i in 2:
		var f: Fighter = players[i]
		var left := i == 0
		var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
		var x := 16.0 if left else 368.0
		var tint := Color("ff5970") if left else Color("42caff")
		_plate(x-5,10,266,39,dark)
		_plate(x,14,256,13,Color("492d42"))
		var life := 256.0 * clampf(f.hp/100.0,0,1)
		if life > 0:
			var start := x if left else x+256-life
			_plate(start,14,life,13,tint,minf(7,life*0.45))
			_plate(start+1,14,life-1,3,Color(1,1,1,0.40),minf(2,life*.3))
		for j in range(1,10):
			draw_line(Vector2(x+25.6*j,14),Vector2(x+25.6*j-5,27),Color("220f3255"),1)
		_text(Vector2(x+6,42),("%dP   " % (i+1))+_name(i),11,align,244,Color.WHITE)
		for j in (0 if world.survival or world.practice else 2):
			var pt := Vector2(x+(240-j*14 if left else 16+j*14),37)
			draw_circle(pt,4.0,gold if j<world.wins[i] else Color("4d5572"))
		var ex := x if left else x+127
		_plate(ex,53,129,7,dark,4)
		var energy_width := f.energy*1.25
		if energy_width>0:
			_plate(ex+2+(0 if left else 125-energy_width),54,energy_width,5,gold if f.energy>=100 else Color("7dfde1"),minf(3,energy_width*.3))
		var status := "必杀就绪" if f.energy >= 100 else ("蓄火" if f.burn_ready else "")
		if status != "":
			_text_shadow(Vector2(x+137 if left else x+4,61),status,10,align,112,gold)
		_draw_combo(Vector2(x,93),f,align)
		if f.parry_flash>0.27:
			draw_rect(Rect2(0 if left else 635,0,5,360),Color(gold,0.9))
	_plate(282,9,76,41,dark,6)
	_text(Vector2(282,38),time_left,26,HORIZONTAL_ALIGNMENT_CENTER,76,gold if world.timer<=10 else Color.WHITE)
	_text_shadow(Vector2(235,65),"ROUND  %02d" % world.round_no if not world.practice else "训练",10,HORIZONTAL_ALIGNMENT_CENTER,170,Color.WHITE)
	if world.finisher and world.phase == FightWorld.Phase.FIGHT and world.hitstop > 0 and not Campaign.reduced_motion:
		for i in 18:
			var v := Vector2.from_angle(float(i)*TAU/18)
			draw_line(Vector2(320,180)+v*165, Vector2(320,180)+v*380, Color("ffdf6e85"), 2.0)
		_text_shadow(Vector2(0,112),"K.O.",32,HORIZONTAL_ALIGNMENT_CENTER,640,gold)
	var hint := "1P    WASD   J K L I                TAB   视角       ESC   暂停                2P    方向键   1 2 3 5"
	if world.survival:
		hint = "生存擂台      %d 连胜       /       最高纪录   %d        平局守擂失败" % [world.streak,Campaign.survival_best]
	elif world.practice:
		hint = "练习    /    无限能量       G   对手：" + ("站立防御" if world.practice_guard else "静止") + "       R   重置       ESC   暂停"
	draw_rect(Rect2(0,338,640,22),Color("070a1fdc"))
	_text(Vector2(0,353),hint,10,HORIZONTAL_ALIGNMENT_CENTER,640,Color("d2e0ff"))
	if world.message == "":
		return
	var finish := world.phase == FightWorld.Phase.ROUND_END
	var result := world.phase == FightWorld.Phase.MATCH_END
	var y := 157.0
	if result:
		draw_rect(Rect2(0,74,640,249),Color("05091bf0"))
		y = 146
	elif finish:
		y = 165
		var span := minf(world.phase_time * 6.0,1.0)
		var width := 520.0*span
		if width>40:
			_plate((640-width)*0.5,111,width,77,Color("0c0d21d9"),25.0)
			_plate((640-width)*0.5,111,width,3,gold,2.0)
		if world.finisher:
			_text_shadow(Vector2(0,103),"FINISH   /   决胜一击",14,HORIZONTAL_ALIGNMENT_CENTER,640,gold)
	var title := world.message
	if result and not world.survival:
		title = ("1P" if world.wins[0]>world.wins[1] else ("CPU" if world.mode==1 else "2P")) + "   胜利"
	_text_shadow(Vector2(0,y),title,42 if finish else 34,HORIZONTAL_ALIGNMENT_CENTER,640,gold)
	if result:
		_text(Vector2(0,187),("最高连胜    %d" % Campaign.survival_best if world.survival else "回合     %d     :     %d" % world.wins),20,HORIZONTAL_ALIGNMENT_CENTER,640,Color.WHITE)
		for i in 2:
			_text(Vector2(i*300+20,230),"%s     连击纪录  %d     完美防御  %d" % [("电脑" if i == 1 and world.mode == 1 else str(i+1)+"P"),world.best_chain[i],world.perfects[i]],12,HORIZONTAL_ALIGNMENT_CENTER,300,Color("baddff"))
		_text(Vector2(0,285),("J   再挑战         K   返回首页" if world.survival else "J   再来一局         K   返回大厅"),14,HORIZONTAL_ALIGNMENT_CENTER,640,gold)
	else:
		_text_shadow(Vector2(0,y+22),world.sub_message,14,HORIZONTAL_ALIGNMENT_CENTER,640,Color.WHITE)
