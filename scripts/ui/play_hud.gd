class_name PlayHud
extends Control
## 单人闯关（新手教学）的 HUD（1920×1080 设计稿坐标，叠在 1280×720 的战斗画面上）：
##   - 左上：关卡名 / 1P 血条 / 教学进度点 / 返回关卡树
##   - 右上：对手（Boss）名字与血条
##   - 顶部中间：连招胶囊（开课时在屏幕正中，玩家点击后缩成条停到顶部）
##   - 底部：半透明触控摇杆 + A/B/C/D 键
##   - 通关结算面板：解锁提示 + 下一关 / 返回关卡树
## 只负责画和做补间，状态机与输入都在 StagePlay。

const ST_PROMPT := 0
const ST_DOCK := 1
const ST_BATTLE := 2
const ST_DONE := 3
const ST_CLEAR := 4

const C_BIG_W := 900.0
const C_BIG_H := 324.0
const C_BIG_CENTER := Vector2(960.0, 500.0)
const C_SMALL_W := 680.0
const C_SMALL_H := 84.0
const C_SMALL_CENTER := Vector2(960.0, 62.0)
const BACK_RECT := Rect2(40.0, 162.0, 184.0, 44.0)
const JOY_CENTER := Vector2(214.0, 928.0)
const JOY_RADIUS := 100.0
const BTN_CENTER := Vector2(1706.0, 926.0)
const BTN_RADIUS := 58.0
const BTN_OFFSETS := {
	"a": Vector2(92.0, 0.0), "b": Vector2(0.0, 92.0), "c": Vector2(-92.0, 0.0), "d": Vector2(0.0, -92.0),
}

## StagePlay 实例（不写类型避免 class_name 循环引用）
var play
var font: Font
var bold: FontVariation
var _t := 0.0
var _cap_morph := 0.0
var _dim := 0.0
var _controls_alpha := 0.0
var _result_alpha := 0.0
var _cap_done := false
var _cap_accent := Color("63e6e2")
var _cap_tween: Tween
var _toast_text := ""
var _toast_color := Color.WHITE
var _toast_alpha := 0.0
var _toast_tween: Tween


func _ready() -> void:
	font = UiKit.font()
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.9
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


# ------------------------------------------------------------ 对外接口
func reset_prompt() -> void:
	_kill_tween(_cap_tween)
	_kill_tween(_toast_tween)
	_cap_tween = null
	_toast_tween = null
	_cap_morph = 0.0
	_dim = 0.42
	_controls_alpha = 0.0
	_result_alpha = 0.0
	_toast_alpha = 0.0
	_toast_text = ""
	_cap_done = false
	_cap_accent = _lesson_accent()


func dock_capsule(on_done: Callable) -> void:
	_kill_tween(_cap_tween)
	_cap_tween = create_tween()
	_cap_tween.set_parallel(true)
	_cap_tween.tween_property(self, "_cap_morph", 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cap_tween.tween_property(self, "_dim", 0.0, 0.26)
	_cap_tween.tween_property(self, "_controls_alpha", 1.0, 0.38).set_delay(0.18)
	_cap_tween.chain().tween_callback(on_done)


func flash_done() -> void:
	_cap_done = true
	_cap_accent = Color("7be495")


func set_toast(text: String, color: Color) -> void:
	_kill_tween(_toast_tween)
	_toast_text = text
	_toast_color = color
	_toast_alpha = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.9)
	_toast_tween.tween_property(self, "_toast_alpha", 0.0, 0.3)


func show_result() -> void:
	_kill_tween(_toast_tween)
	_toast_alpha = 0.0
	_result_alpha = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "_result_alpha", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_controls_alpha", 0.0, 0.22)


func capsule_rect() -> Rect2:
	var raw := clampf(_cap_morph, 0.0, 1.0)
	var t := raw * raw * (3.0 - 2.0 * raw)
	var w := lerpf(C_BIG_W, C_SMALL_W, t)
	var h := lerpf(C_BIG_H, C_SMALL_H, t)
	var c := C_BIG_CENTER.lerp(C_SMALL_CENTER, t)
	return Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h)


func back_rect() -> Rect2:
	return BACK_RECT


func result_buttons() -> Array:
	if play == null:
		return []
	var ids := StageTreeData.ids()
	var i := ids.find(String(play.stage_id))
	var p := Rect2(470.0, 236.0, 980.0, 610.0)
	var bw := 404.0
	var bh := 72.0
	var gap := 32.0
	var x0 := p.position.x + (p.size.x - (bw * 2.0 + gap)) * 0.5
	var y0 := p.position.y + p.size.y - 118.0
	var out: Array = []
	if i >= 0 and i + 1 < ids.size():
		var nid := String(ids[i + 1])
		var nname := String(StageTreeData.config(nid)["name"])
		out.append({"id": "next", "label": "下一关：%s ▸" % nname, "rect": Rect2(x0, y0, bw, bh), "primary": true})
		out.append({"id": "tree", "label": "返回关卡树", "rect": Rect2(x0 + bw + gap, y0, bw, bh), "primary": false})
	else:
		out.append({"id": "tree", "label": "返回关卡树", "rect": Rect2(x0, y0, bw, bh), "primary": true})
		out.append({"id": "replay", "label": "再挑战一次", "rect": Rect2(x0 + bw + gap, y0, bw, bh), "primary": false})
	return out


# ------------------------------------------------------------ 绘制入口
func _draw() -> void:
	if play == null:
		return
	var st := int(play.state)
	if _dim > 0.001:
		draw_rect(Rect2(0.0, 0.0, 1920.0, 1080.0), Color(0.02, 0.03, 0.07, _dim))
	_draw_top_bar()
	if _controls_alpha > 0.01 and st != ST_CLEAR:
		_draw_controls(_controls_alpha)
	if play.lesson != null and not play.lesson.is_empty():
		_draw_capsule()
	_draw_toast()
	if _result_alpha > 0.001:
		_draw_result(_result_alpha)


# ------------------------------------------------------------ 顶部状态栏
func _draw_top_bar() -> void:
	var stage_id := String(play.stage_id)
	var cfg := StageTreeData.config(stage_id)
	var stage_name := String(StageData.STAGES.get(stage_id, {}).get("name", stage_id))
	var lname := String(play.stage_cfg.get("name", ""))
	_draw_str(Vector2(40.0, 40.0), "第 %d 关 · %s「%s」" % [int(cfg.get("chapter", 1)), stage_name, lname],
		26, Color("ffd24a"), HORIZONTAL_ALIGNMENT_LEFT, -1.0, bold, true)

	var p: Fighter = play.player
	if p != null:
		_draw_str(Vector2(40.0, 78.0), "1P  %s" % p.display_name(), 28, Color(1, 1, 1, 0.96),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, bold, true)
		var pcol := _player_color()
		var bar_r := Rect2(40.0, 90.0, 430.0, 26.0)
		_draw_hp_bar(bar_r, p.hp / Fighter.MAX_HP, pcol, "%d / %d" % [int(ceil(p.hp)), int(Fighter.MAX_HP)], false)

		# 教学进度点
		var total: int = play.lessons.size()
		var cur: int = int(play.lesson_idx)
		_draw_str(Vector2(40.0, 141.0), "教学", 20, Color(0.75, 0.82, 0.95, 0.8), HORIZONTAL_ALIGNMENT_LEFT, -1.0, null, true)
		for i in total:
			var dc := Vector2(100.0 + i * 28.0, 134.0)
			if i < cur or (i == cur and _cap_done):
				draw_circle(dc, 9.0, Color("7be495"))
			elif i == cur:
				draw_circle(dc, 10.0, Color("ffd24a"))
				draw_arc(dc, 13.0, 0.0, TAU, 24, Color(1, 1, 1, 0.55), 2.0, true)
			else:
				draw_circle(dc, 8.0, Color(0.16, 0.2, 0.32, 0.95))
				draw_arc(dc, 8.0, 0.0, TAU, 20, Color(1, 1, 1, 0.28), 2.0, true)

	# 返回按钮
	var br := BACK_RECT
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.10, 0.13, 0.24, 0.9)
	bsb.set_corner_radius_all(22)
	bsb.set_border_width_all(2)
	bsb.border_color = Color(1, 1, 1, 0.26)
	draw_style_box(bsb, br)
	_draw_str(Vector2(br.position.x, br.position.y + 30.0), "‹ 返回关卡树", 21, Color(1, 1, 1, 0.88),
		HORIZONTAL_ALIGNMENT_CENTER, br.size.x, null, true)

	# 对手
	var e: Fighter = play.enemy
	if e != null and e.visible:
		var tag := String(play.enemy_tag)
		var nm := e.display_name()
		if tag != "":
			nm += " · " + tag
		_draw_str(Vector2(1450.0, 78.0), nm, 28, Color(1, 1, 1, 0.96), HORIZONTAL_ALIGNMENT_RIGHT, 430.0, bold, true)
		var ecol := _enemy_color()
		var ebar := Rect2(1450.0, 90.0, 430.0, 26.0)
		_draw_hp_bar(ebar, e.hp / maxf(1.0, float(play.enemy_max_hp)), ecol,
			"%d / %d" % [int(ceil(maxf(0.0, e.hp))), int(play.enemy_max_hp)], true)


func _player_color() -> Color:
	var p: Fighter = play.player
	var acc: Color = Roster.CHARS.get(p.char_id, {}).get("accent", Color("8fd06a"))
	return acc.lightened(0.12)


func _enemy_color() -> Color:
	var espec: Dictionary = play.lesson.get("enemy", {})
	var col: Color = espec.get("accent", Color("d96a6a"))
	return col.lightened(0.06)


func _draw_hp_bar(r: Rect2, ratio: float, col: Color, label: String, align_right: bool) -> void:
	var outer := StyleBoxFlat.new()
	outer.bg_color = Color(0.05, 0.06, 0.10, 0.88)
	outer.set_corner_radius_all(9)
	outer.set_border_width_all(2)
	outer.border_color = Color(1, 1, 1, 0.55)
	outer.shadow_color = Color(0, 0, 0, 0.4)
	outer.shadow_size = 6
	draw_style_box(outer, r.grow(3.0))
	var rr := clampf(ratio, 0.0, 1.0)
	if rr > 0.0:
		var w := r.size.x * rr
		var fr := Rect2(r.position.x + (r.size.x - w) if align_right else r.position.x, r.position.y, w, r.size.y)
		var fc := col
		if rr < 0.3:
			fc = col.lerp(Color("e24a3c"), 0.55)
		var sb := StyleBoxFlat.new()
		sb.bg_color = fc
		sb.set_corner_radius_all(7)
		draw_style_box(sb, fr)
		var gl := StyleBoxFlat.new()
		gl.bg_color = Color(1, 1, 1, 0.18)
		gl.set_corner_radius_all(4)
		draw_style_box(gl, Rect2(fr.position.x + 2.0, fr.position.y + 2.0, maxf(0.0, fr.size.x - 4.0), fr.size.y * 0.36))
	_draw_str(Vector2(r.position.x, r.position.y + 19.0), label, 17, Color(1, 1, 1, 0.96),
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x, bold, true)


# ------------------------------------------------------------ 连招胶囊
func _lesson_accent() -> Color:
	if play == null or play.lesson == null or play.lesson.is_empty():
		return Color("63e6e2")
	var espec: Dictionary = play.lesson.get("enemy", {})
	if String(play.lesson.get("kind", "")) == "boss":
		return espec.get("accent", Color("63e6e2"))
	return Color("63e6e2")


func _draw_capsule() -> void:
	var raw := clampf(_cap_morph, 0.0, 1.0)
	var t := raw * raw * (3.0 - 2.0 * raw)
	var rect := capsule_rect()
	var w := rect.size.x
	var h := rect.size.y
	var c := rect.get_center()
	var accent := _cap_accent
	if t < 0.7:
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(accent.r, accent.g, accent.b, 0.11 * (1.0 - t))
		glow.set_corner_radius_all(int(h * 0.5) + 14)
		glow.set_border_width_all(0)
		draw_style_box(glow, Rect2(rect.position - Vector2(14, 14), rect.size + Vector2(28, 28)))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.065, 0.13, 0.97)
	sb.set_corner_radius_all(int(h * 0.5))
	sb.set_border_width_all(3)
	sb.border_color = accent
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	draw_style_box(sb, rect)
	var a_big := clampf(1.0 - raw * 1.7, 0.0, 1.0)
	if a_big > 0.01:
		var sc := minf(w / C_BIG_W, h / C_BIG_H)
		draw_set_transform(Vector2(c.x - C_BIG_W * 0.5 * sc, c.y - C_BIG_H * 0.5 * sc), 0.0, Vector2(sc, sc))
		_draw_capsule_big(a_big)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var a_small := clampf((raw - 0.40) / 0.45, 0.0, 1.0)
	if a_small > 0.01:
		draw_set_transform(rect.position, 0.0, Vector2.ONE)
		_draw_capsule_small(w, h, a_small)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_capsule_big(a: float) -> void:
	var lesson: Dictionary = play.lesson
	var accent := _cap_accent
	# 左上角：教学进度
	var chip := Rect2(36.0, 24.0, 176.0, 42.0)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.12, 0.17, 0.30, 0.95 * a)
	csb.set_corner_radius_all(21)
	csb.set_border_width_all(2)
	csb.border_color = _a(accent, 0.9 * a)
	draw_style_box(csb, chip)
	_draw_str(Vector2(chip.position.x, chip.position.y + 29.0), "教学 %d / %d" % [int(play.lesson_idx) + 1, play.lessons.size()],
		22, _a(accent, a), HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, bold)
	# 右上角：对手信息
	var espec: Dictionary = lesson.get("enemy", {})
	var opp := "%s  ·  HP %d" % [String(espec.get("name", "")), int(espec.get("hp", 0))]
	if espec.has("tag"):
		opp = "BOSS  " + opp + "  ·  " + String(espec["tag"])
	else:
		opp = "对手  " + opp
	_draw_str(Vector2(C_BIG_W - 36.0 - 560.0, 52.0), opp, 22, _a(Color(0.82, 0.88, 1.0), 0.92 * a),
		HORIZONTAL_ALIGNMENT_RIGHT, 560.0)
	# 标题
	var title := String(lesson.get("title", ""))
	var ts := 46
	var ttw := bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	if ttw > 820.0:
		ts = int(ts * 820.0 / ttw)
	_draw_str(Vector2(38.0, 116.0), title, ts, _a(Color(1, 1, 1), a), HORIZONTAL_ALIGNMENT_LEFT, -1.0, bold, true)
	# 按键
	var toks: Array = lesson.get("tokens", [])
	var joiner := String(lesson.get("joiner", "+"))
	var tsc := 1.0
	var tw := _tokens_w(toks, joiner, tsc)
	if tw > 820.0:
		tsc = maxf(0.55, 820.0 / tw)
	_draw_tokens(toks, joiner, Vector2(40.0, 172.0), tsc, a)
	# 描述
	var desc := String(lesson.get("desc", ""))
	draw_multiline_string(font, Vector2(40.0, 232.0), desc, HORIZONTAL_ALIGNMENT_LEFT, 820.0, 23, 2,
		_a(Color(0.86, 0.90, 0.98), 0.93 * a))
	# 底部：目标 + 闪烁提示
	_draw_str(Vector2(40.0, 300.0), "目标  " + String(lesson.get("goal_text", "")), 21, _a(Color("ffd24a"), a),
		HORIZONTAL_ALIGNMENT_LEFT, 470.0, bold, true)
	var pulse := 0.62 + 0.38 * sin(_t * 5.0)
	_draw_str(Vector2(C_BIG_W - 40.0 - 420.0, 302.0), "点击胶囊 开始 ▸", 24, Color(accent.r, accent.g, accent.b, pulse * a),
		HORIZONTAL_ALIGNMENT_RIGHT, 420.0, bold, true)


func _draw_capsule_small(w: float, h: float, a: float) -> void:
	var lesson: Dictionary = play.lesson
	var accent := _cap_accent
	var toks: Array = lesson.get("tokens", [])
	var joiner := String(lesson.get("joiner", "+"))
	var title := String(lesson.get("title", ""))
	var ts := 28
	var ttw := bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
	var sc := 0.72
	var tw := _tokens_w(toks, joiner, sc)
	var avail := w - 56.0 - 116.0 - 18.0
	if tw + ttw > avail:
		var k := clampf(avail / maxf(1.0, tw + ttw), 0.45, 1.0)
		sc *= k
		ts = int(maxf(20.0, ts * k))
		ttw = bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x
		tw = _tokens_w(toks, joiner, sc)
	var cy := h * 0.5
	_draw_tokens(toks, joiner, Vector2(30.0, cy), sc, a)
	_draw_str(Vector2(30.0 + tw + 18.0, cy + ts * 0.36), title, ts, _a(Color(1, 1, 1), a),
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, bold, true)
	if _cap_done:
		_draw_str(Vector2(w - 28.0 - 110.0, cy + 8.0), "✔ 掌握", 22, _a(Color("7be495"), a),
			HORIZONTAL_ALIGNMENT_RIGHT, 110.0, bold)
	else:
		_draw_str(Vector2(w - 28.0 - 90.0, cy + 8.0), "%d/%d" % [int(play.lesson_idx) + 1, play.lessons.size()],
			21, _a(Color(0.75, 0.82, 0.95, 0.82), a), HORIZONTAL_ALIGNMENT_RIGHT, 90.0, bold)


# ------------------------------------------------------------ 按键小图标
func _is_btn(tok: String) -> bool:
	return tok in ["A", "B", "C", "D"]


func _is_arrow(tok: String) -> bool:
	return tok in ["↓", "↑", "←", "→"]


func _token_w(tok: String, sc: float) -> float:
	if _is_btn(tok) or _is_arrow(tok):
		return 54.0 * sc
	var fs := int(round(22.0 * sc))
	return bold.get_string_size(tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 28.0 * sc


func _joiner_w(joiner: String, sc: float) -> float:
	return 30.0 * sc


func _tokens_w(toks: Array, joiner: String, sc: float) -> float:
	var w := 0.0
	for i in toks.size():
		if i > 0:
			w += _joiner_w(joiner, sc)
		w += _token_w(String(toks[i]), sc)
	return w


func _draw_tokens(toks: Array, joiner: String, origin: Vector2, sc: float, a: float) -> void:
	var x := origin.x
	for i in toks.size():
		if i > 0:
			var jw := _joiner_w(joiner, sc)
			_draw_str(Vector2(x, origin.y + 10.0 * sc), joiner, int(round(28.0 * sc)),
				Color(0.62, 0.70, 0.86, 0.9 * a), HORIZONTAL_ALIGNMENT_CENTER, jw, bold)
			x += jw
		var tok := String(toks[i])
		_draw_token(tok, Vector2(x, origin.y), sc, a)
		x += _token_w(tok, sc)


func _draw_token(tok: String, left_cy: Vector2, sc: float, a: float) -> void:
	if _is_btn(tok):
		var r := 27.0 * sc
		var c := Vector2(left_cy.x + r, left_cy.y)
		var col: Color = PocketConsole.BTN_COLORS[tok.to_lower()]
		draw_circle(c + Vector2(0.0, 3.0 * sc), r + 2.0 * sc, Color(0, 0, 0, 0.4 * a))
		draw_circle(c, r + 1.5 * sc, Color(0.02, 0.02, 0.04, 0.9 * a))
		draw_circle(c, r, Color(col.r, col.g, col.b, col.a * a))
		draw_arc(c, r - 2.5 * sc, PI * 1.05, PI * 1.65, 12, Color(1, 1, 1, 0.38 * a), 3.0 * sc, true)
		var fs := int(round(28.0 * sc))
		var tw := bold.get_string_size(tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(bold, Vector2(c.x - tw * 0.5, c.y + fs * 0.36), tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	elif _is_arrow(tok):
		var s := 50.0 * sc
		var rr := Rect2(left_cy.x + 1.0 * sc, left_cy.y - s * 0.5, s, s)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.13, 0.24, 0.98 * a)
		sb.set_corner_radius_all(int(13.0 * sc))
		sb.set_border_width_all(2)
		sb.border_color = Color(0.55, 0.72, 1.0, 0.9 * a)
		draw_style_box(sb, rr)
		var fs := int(round(32.0 * sc))
		var tw := bold.get_string_size(tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(bold, Vector2(rr.position.x + rr.size.x * 0.5 - tw * 0.5, rr.position.y + rr.size.y * 0.5 + fs * 0.34),
			tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	else:
		var fs := int(round(22.0 * sc))
		var tw := bold.get_string_size(tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w := tw + 28.0 * sc
		var h := 50.0 * sc
		var rr := Rect2(left_cy.x, left_cy.y - h * 0.5, w, h)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.13, 0.24, 0.98 * a)
		sb.set_corner_radius_all(int(14.0 * sc))
		sb.set_border_width_all(2)
		sb.border_color = _a(_cap_accent, 0.75 * a)
		draw_style_box(sb, rr)
		draw_string(bold, Vector2(rr.position.x + w * 0.5 - tw * 0.5, rr.position.y + h * 0.5 + fs * 0.36),
			tok, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))


# ------------------------------------------------------------ 触控摇杆与按键
func _draw_controls(a: float) -> void:
	var jc := JOY_CENTER
	draw_circle(jc + Vector2(0.0, 6.0), JOY_RADIUS + 2.0, Color(0, 0, 0, 0.32 * a))
	draw_circle(jc, JOY_RADIUS, Color(0.04, 0.06, 0.12, 0.48 * a))
	draw_arc(jc, JOY_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.30 * a), 4.0, true)
	for dv in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(jc + dv * (JOY_RADIUS - 20.0), jc + dv * (JOY_RADIUS - 7.0), Color(1, 1, 1, 0.34 * a), 3.0, true)
	var svec := Vector2.ZERO
	if play != null:
		svec = play.touch_stick_vec
	var knob := jc + svec * (JOY_RADIUS * 0.55)
	draw_circle(knob + Vector2(0.0, 5.0), 46.0, Color(0, 0, 0, 0.35 * a))
	draw_circle(knob, 44.0, Color(0.86, 0.91, 1.0, 0.46 * a))
	draw_arc(knob, 44.0, 0.0, TAU, 36, Color(1, 1, 1, 0.55 * a), 3.0, true)
	_draw_str(Vector2(jc.x - 140.0, jc.y + JOY_RADIUS + 36.0), "摇杆 移动 / 跳 / 蹲", 20, Color(1, 1, 1, 0.55 * a),
		HORIZONTAL_ALIGNMENT_CENTER, 280.0, null, true)
	for n in ["a", "b", "c", "d"]:
		var p: Vector2 = BTN_CENTER + BTN_OFFSETS[n]
		var down: bool = bool(play.touch_btn_down.get(n, false))
		var col: Color = PocketConsole.BTN_COLORS[n]
		var r := BTN_RADIUS - (4.0 if down else 0.0)
		draw_circle(p + Vector2(0.0, 6.0), r + 3.0, Color(0, 0, 0, 0.4 * a))
		if down:
			draw_circle(p, r, Color(col.r * 0.72, col.g * 0.72, col.b * 0.72, a))
		else:
			draw_circle(p, r, Color(col.r, col.g, col.b, 0.9 * a))
		draw_arc(p, r - 3.0, 0.0, TAU, 40, Color(1, 1, 1, 0.35 * a), 3.0, true)
		var key: String = String(n).to_upper()
		var fs := 32
		var tw := bold.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(bold, Vector2(p.x - tw * 0.5, p.y + 11.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	_draw_str(Vector2(BTN_CENTER.x - 220.0, BTN_CENTER.y + 186.0), "A 轻拳 · B 重踢 · C 必杀 · D 防御", 19,
		Color(1, 1, 1, 0.5 * a), HORIZONTAL_ALIGNMENT_CENTER, 440.0, null, true)
	_draw_str(Vector2(560.0, 1054.0), "摇杆 移动/跳/蹲    ·    A 轻拳  ·  B 重踢  ·  C 必杀  ·  D 防御", 21,
		Color(1, 1, 1, 0.42 * a), HORIZONTAL_ALIGNMENT_CENTER, 800.0, null, true)


# ------------------------------------------------------------ 提示气泡
func _draw_toast() -> void:
	if _toast_alpha <= 0.01 or _toast_text == "":
		return
	var fs := 40
	var tw := bold.get_string_size(_toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + 100.0
	var h := 84.0
	var r := Rect2(960.0 - w * 0.5, 560.0, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.13, 0.93 * _toast_alpha)
	sb.set_corner_radius_all(42)
	sb.set_border_width_all(3)
	sb.border_color = Color(_toast_color.r, _toast_color.g, _toast_color.b, 0.95 * _toast_alpha)
	sb.shadow_color = Color(0, 0, 0, 0.4 * _toast_alpha)
	sb.shadow_size = 16
	draw_style_box(sb, r)
	draw_string(bold, Vector2(r.position.x, r.position.y + 54.0), _toast_text, HORIZONTAL_ALIGNMENT_CENTER, w, fs,
		Color(_toast_color.r, _toast_color.g, _toast_color.b, _toast_alpha))


# ------------------------------------------------------------ 通关结算
func _draw_result(a: float) -> void:
	draw_rect(Rect2(0.0, 0.0, 1920.0, 1080.0), Color(0.02, 0.03, 0.07, 0.78 * a))
	var p := Rect2(470.0, 236.0, 980.0, 610.0)
	var stage_id := String(play.stage_id)
	var cfg := StageTreeData.config(stage_id)
	var gold := Color("ffd24a")
	var accent: Color = cfg.get("accent", Color("63e6e2"))
	var pan := StyleBoxFlat.new()
	pan.bg_color = Color(0.07, 0.09, 0.17, 0.98 * a)
	pan.set_corner_radius_all(34)
	pan.set_border_width_all(4)
	pan.border_color = _a(gold, 0.95 * a)
	pan.shadow_color = Color(0, 0, 0, 0.5 * a)
	pan.shadow_size = 28
	draw_style_box(pan, p)
	_draw_str(Vector2(p.position.x, p.position.y + 100.0), "关卡通关！", 64, _a(gold, a),
		HORIZONTAL_ALIGNMENT_CENTER, p.size.x, bold, true)
	var stage_name := String(StageData.STAGES.get(stage_id, {}).get("name", stage_id))
	_draw_str(Vector2(p.position.x, p.position.y + 154.0), "第 %d 关 · %s「%s」" % [int(cfg.get("chapter", 1)), stage_name, String(play.stage_cfg.get("name", ""))],
		30, _a(Color(1, 1, 1), 0.95 * a), HORIZONTAL_ALIGNMENT_CENTER, p.size.x, bold, true)
	draw_rect(Rect2(p.position.x + p.size.x * 0.5 - 50.0, p.position.y + 174.0, 100.0, 5.0), _a(gold, a))
	var boss_name := String(play.lesson.get("enemy", {}).get("name", ""))
	_draw_str(Vector2(p.position.x, p.position.y + 218.0),
		"完成 %d / %d 节教学  ·  击败 Boss「%s」" % [play.lessons.size(), play.lessons.size(), boss_name],
		24, _a(Color(0.80, 0.86, 0.98), 0.9 * a), HORIZONTAL_ALIGNMENT_CENTER, p.size.x)
	_draw_str(Vector2(p.position.x, p.position.y + 272.0), "关卡战绩与解锁奖励", 27, Color(accent.r, accent.g, accent.b, a),
		HORIZONTAL_ALIGNMENT_CENTER, p.size.x, bold, true)

	var unlocks: Array = UnlockData.stage_unlocks(stage_id)
	var row_y := p.position.y + 296.0
	var row_h := 56.0
	var row_gap := 12.0
	var row_x := p.position.x + 100.0
	var row_w := p.size.x - 200.0
	for ent in unlocks:
		var e: Dictionary = ent
		var kind := String(e.get("kind", "fighter"))
		var cid := String(e.get("id", ""))
		var r := Rect2(row_x, row_y, row_w, row_h)
		var ecol := UnlockData.accent_of(cid)
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(0.10, 0.13, 0.25, 0.96 * a)
		rsb.set_corner_radius_all(16)
		rsb.set_border_width_all(2)
		rsb.border_color = _a(ecol, 0.75 * a)
		draw_style_box(rsb, r)
		draw_rect(Rect2(r.position.x + 4.0, r.position.y + 12.0, 6.0, r.size.y - 24.0), _a(ecol, a))
		var nm := UnlockData.display_name(cid)
		if kind == "boss":
			nm = "击败首领  " + nm
		else:
			nm = "新角色  " + nm
		_draw_str(Vector2(r.position.x + 28.0, r.position.y + 37.0), nm, 26, _a(Color(1, 1, 1), a),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, bold, true)
		var nm_w := bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var hint := "守关者战绩 · 不可选用" if kind == "boss" else UnlockData.unlock_hint(cid) + " · 已可上场"
		_draw_str(Vector2(r.position.x + 28.0 + nm_w + 20.0, r.position.y + 36.0), hint, 20,
			_a(Color(0.76, 0.83, 0.96), 0.82 * a), HORIZONTAL_ALIGNMENT_LEFT, -1.0)
		var pill := Rect2(r.position.x + r.size.x - 128.0, r.position.y + 13.0, 106.0, 30.0)
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(ecol.r, ecol.g, ecol.b, (0.9 if kind != "boss" else 0.55) * a)
		psb.set_corner_radius_all(15)
		draw_style_box(psb, pill)
		_draw_str(Vector2(pill.position.x, pill.position.y + 22.0), "可用" if kind != "boss" else "已胜", 19,
			Color(0.06, 0.08, 0.14, a), HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, bold)
		row_y += row_h + row_gap

	_draw_str(Vector2(p.position.x, p.position.y + 474.0), "在自由训练中可试用全部三名格斗家。", 19,
		_a(Color(1, 1, 1), 0.5 * a), HORIZONTAL_ALIGNMENT_CENTER, p.size.x)

	for b in result_buttons():
		var br: Rect2 = b["rect"]
		var primary := bool(b.get("primary", false))
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(20)
		sb.set_border_width_all(2)
		if primary:
			sb.bg_color = _a(gold, a)
			sb.border_color = _a(Color(1, 1, 1), 0.45 * a)
		else:
			sb.bg_color = Color(0.13, 0.17, 0.32, 0.96 * a)
			sb.border_color = Color(0.45, 0.58, 0.9, 0.8 * a)
		sb.shadow_color = Color(0, 0, 0, 0.35 * a)
		sb.shadow_size = 10
		draw_style_box(sb, br)
		_draw_str(Vector2(br.position.x, br.position.y + 47.0), String(b["label"]), 28,
			Color(0.08, 0.10, 0.18, a) if primary else Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, br.size.x, bold)


# ------------------------------------------------------------ 小工具
func _draw_str(pos: Vector2, txt: String, fs: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT,
		width: float = -1.0, f: Font = null, shadow: bool = false) -> void:
	var fnt: Font = f if f != null else font
	if shadow:
		draw_string(fnt, pos + Vector2(0.0, 3.0), txt, align, width, fs, Color(0, 0, 0, 0.6 * col.a))
	draw_string(fnt, pos, txt, align, width, fs, col)


func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


func _kill_tween(tw: Tween) -> void:
	if tw != null and tw.is_valid():
		tw.kill()