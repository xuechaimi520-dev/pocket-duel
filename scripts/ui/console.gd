class_name PocketConsole
extends Control
## 一台复古掌机：外壳 + 小屏 + 摇杆 + 4 键，并负责把触点路由到 PlayerInput。
## flipped = true 时整体旋转 180°（面对面时 2P 使用），摇杆方向会自动换算到世界方向。

const BTN_NAMES := ["a", "b", "c", "d"]
const BTN_COLORS := {
	"a": Color("e24a3c"), "b": Color("f2b632"), "c": Color("3a9be0"), "d": Color("4fb85a"),
}
const BTN_OFFSETS := {
	"a": Vector2(66, 0), "b": Vector2(0, 66), "c": Vector2(-66, 0), "d": Vector2(0, -66),
}

var fighter: Fighter
var player_index := 0
var flipped := false
var input: PlayerInput
var screen_tex: Texture2D

var touches := {}
var stick_center := Vector2.ZERO
var stick_radius := 76.0
var stick_knob := Vector2.ZERO
var btn_center := Vector2.ZERO
var btn_radius := 40.0
var btn_pos := {}
var btn_down := {"a": false, "b": false, "c": false, "d": false}
var screen_rect := Rect2()

var _screen: TextureRect
var _glass: Control
var _shell: StyleBoxFlat
var _bezel: StyleBoxFlat
var _font: Font
var _last_size := Vector2.ZERO


func _ready() -> void:
	_font = UiKit.font()
	_shell = StyleBoxFlat.new()
	_shell.set_corner_radius_all(30)
	_shell.set_border_width_all(3)
	_shell.border_color = Color(0, 0, 0, 0.5)
	_shell.shadow_color = Color(0, 0, 0, 0.4)
	_shell.shadow_size = 8
	_shell.shadow_offset = Vector2(0, 4)
	_bezel = StyleBoxFlat.new()
	_bezel.set_corner_radius_all(14)
	_bezel.set_border_width_all(3)
	_bezel.bg_color = Color("23252d")

	_screen = TextureRect.new()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)

	_glass = Control.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.draw.connect(_draw_glass)
	add_child(_glass)
	_layout()


func _process(_delta: float) -> void:
	if size != _last_size or _screen.texture != screen_tex:
		if screen_tex != null:
			_screen.texture = screen_tex
		_layout()
	rotation = PI if flipped else 0.0
	if visible:
		queue_redraw()


func _accent() -> Color:
	return Color("e24a3c") if player_index == 0 else Color("3a7be0")


func _layout() -> void:
	_last_size = size
	var w := size.x
	var h := size.y
	var sw := minf(w - 56.0, 580.0)
	var sh := sw * 350.0 / 560.0
	screen_rect = Rect2((w - sw) * 0.5, 34.0, sw, sh)
	stick_radius = clampf(minf(w, h) * 0.105, 54.0, 80.0)
	stick_center = Vector2(clampf(w * 0.21, stick_radius + 34.0, 210.0), h - stick_radius - 78.0)
	btn_radius = clampf(minf(w, h) * 0.055, 30.0, 42.0)
	btn_center = Vector2(w - clampf(w * 0.24, 160.0, 250.0), h - btn_radius - 96.0)
	for n in BTN_NAMES:
		btn_pos[n] = btn_center + BTN_OFFSETS[n] * (btn_radius / 40.0)
	_screen.position = screen_rect.position
	_screen.size = screen_rect.size
	_glass.position = screen_rect.position
	_glass.size = screen_rect.size
	pivot_offset = size * 0.5
	queue_redraw()


# ------------------------------------------------------------ 触控路由
## 屏幕坐标（560x350 的小屏空间）← 全局坐标；点在屏幕外时返回 (-1, -1)
func to_screen(gpos: Vector2) -> Vector2:
	var lpos := get_global_transform_with_canvas().affine_inverse() * gpos
	if not screen_rect.has_point(lpos):
		return Vector2(-1.0, -1.0)
	return (lpos - screen_rect.position) / screen_rect.size * Vector2(FightHud.VIEW_W, FightHud.VIEW_H)


## 小屏坐标（560x350）→ 全局坐标（给调试脚本模拟点击用）
func screen_to_global(spos: Vector2) -> Vector2:
	var lpos := screen_rect.position + spos / Vector2(FightHud.VIEW_W, FightHud.VIEW_H) * screen_rect.size
	return get_global_transform_with_canvas() * lpos


func on_touch(idx: int, gpos: Vector2, pressed: bool) -> bool:
	var lpos := get_global_transform_with_canvas().affine_inverse() * gpos
	if pressed:
		if touches.has(idx):
			return true
		var target := _hit(lpos)
		if UiKit.debug_touch:
			print("[console %d] local=%s target=%s" % [player_index, str(lpos), target])
		if target == "":
			return false
		touches[idx] = target
		input.touch_active = true
		if target == "stick":
			_update_stick(lpos)
		else:
			_press(target)
		queue_redraw()
		return true
	if not touches.has(idx):
		return false
	var t: String = touches[idx]
	if t == "stick":
		stick_knob = Vector2.ZERO
		input.move_x = 0.0
		input.up = false
		input.down = false
	elif t != "":
		_release(t)
	touches.erase(idx)
	input.touch_active = touches.size() > 0
	queue_redraw()
	return true


func on_drag(idx: int, gpos: Vector2) -> void:
	if not touches.has(idx):
		return
	var lpos := get_global_transform_with_canvas().affine_inverse() * gpos
	var t: String = touches[idx]
	if t == "stick":
		_update_stick(lpos)
		queue_redraw()
	elif t != "":
		if lpos.distance_to(btn_pos[t]) > btn_radius * 1.35:
			_release(t)
			touches[idx] = ""
			queue_redraw()


func _hit(lpos: Vector2) -> String:
	if lpos.distance_to(stick_center) <= stick_radius * 1.45:
		return "stick"
	for n in BTN_NAMES:
		if lpos.distance_to(btn_pos[n]) <= btn_radius * 1.2:
			return n
	return ""


func _update_stick(lpos: Vector2) -> void:
	var v := (lpos - stick_center) / stick_radius
	if v.length() > 1.0:
		v = v.normalized()
	stick_knob = v * stick_radius * 0.55
	# 掌机整体旋转 180° 后，局部坐标就是该玩家自己的视角坐标；
	# 小屏内容同样旋转 180°，所以玩家视角与世界坐标方向一致，无需换算。
	var wv := v
	input.move_x = wv.x if absf(wv.x) > 0.28 else 0.0
	var was_up := input.up
	input.up = wv.y < -0.55
	input.down = wv.y > 0.55
	if input.up and not was_up:
		input.tap("up")


func _press(n: String) -> void:
	btn_down[n] = true
	input.set_btn(n, true)
	input.tap(n)


func _release(n: String) -> void:
	btn_down[n] = false
	input.set_btn(n, false)


# ------------------------------------------------------------ 绘制
func _draw() -> void:
	var w := size.x
	var h := size.y
	_shell.bg_color = Color("e3dfd2") if player_index == 0 else Color("303956")
	_shell.border_color = Color("aaa894") if player_index == 0 else Color("535f84")
	draw_style_box(_shell, Rect2(8, 6, w - 16, h - 14))
	# 顶部高光
	draw_rect(Rect2(30, 14, w - 60, 6), Color(1, 1, 1, 0.12))

	# 屏幕边框
	_bezel.border_color = _accent()
	var bez := screen_rect.grow(16.0)
	draw_style_box(_bezel, bez)
	draw_rect(screen_rect.grow(3.0), Color.BLACK)
	# 装饰条 + 文字
	draw_rect(Rect2(bez.position.x + 8, bez.end.y + 10, bez.size.x - 16, 5), _accent())
	var label := "POCKET DUEL"
	var glow := fighter != null and fighter.energy >= Fighter.MAX_ENERGY
	var signal_col := Color("ff384e") if fighter!=null and fighter.hp<25.0 else Color("4ee5ba")
	var led_x := w * 0.5
	for i in 6:
		draw_rect(Rect2(led_x-36+i*12,bez.end.y+28,8,9),
			signal_col if fighter!=null and fighter.hp>i*100.0/6.0 else Color("13182966"))
	if fighter != null and fighter.parry_flash > 0:
		draw_rect(bez.grow(2),Color("ffcf65"),false,4)
	for side in [-1,1]:
		var px:float = w*0.5+side*43
		draw_line(Vector2(px,h-120),Vector2(px+side*22,h-146),Color("1719324f"),5)
	draw_string(_font, Vector2(bez.position.x + 10, bez.end.y + 40), label,
		HORIZONTAL_ALIGNMENT_LEFT, 260, 18, Color(0.12, 0.12, 0.16, 0.9) if player_index == 0 else Color(0.85, 0.88, 0.95, 0.9))
	draw_string(_font, Vector2(bez.end.x - 120, bez.end.y + 40), "%dP" % (player_index + 1),
		HORIZONTAL_ALIGNMENT_RIGHT, 110, 22, _accent())

	# 摇杆
	draw_circle(stick_center + Vector2(0, 4), stick_radius, Color(0, 0, 0, 0.35))
	draw_circle(stick_center, stick_radius, Color("2a2c35"))
	draw_arc(stick_center, stick_radius - 2.0, 0.0, TAU, 48, Color(1, 1, 1, 0.12), 2.0)
	var movement := stick_knob
	if not input.touch_active:
		movement = Vector2(input.move_x,float(input.down)-float(input.up)).limit_length()*stick_radius*.48
	var knob := stick_center + movement
	draw_circle(knob + Vector2(0, 3), stick_radius * 0.52, Color(0, 0, 0, 0.4))
	draw_circle(knob, stick_radius * 0.52, Color("4a4e5c"))
	draw_circle(knob + Vector2(-stick_radius * 0.12, -stick_radius * 0.14), stick_radius * 0.26, Color(1, 1, 1, 0.16))

	# 按键
	for n in BTN_NAMES:
		var p: Vector2 = btn_pos[n]
		var held:bool = btn_down[n] or bool(input.get(n))
		if held:
			p.y += 3
		var r := btn_radius * (0.92 if held else 1.0)
		draw_circle(p,btn_radius+5,Color("0e102d88"))
		if n=="c" and glow:
			draw_arc(p,r+6,0,TAU,40,Color("ffe45c"),4)
		var col: Color = BTN_COLORS[n]
		if held:
			col = col.darkened(0.3)
		draw_circle(p + Vector2(0, 4), btn_radius, Color(0, 0, 0, 0.35))
		draw_circle(p, r, col)
		draw_circle(p + Vector2(-r * 0.25, -r * 0.28), r * 0.3, Color(1, 1, 1, 0.25))
		draw_string(_font, Vector2(p.x - btn_radius, p.y + 8), n.to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, btn_radius * 2.0, 22, Color(1, 1, 1, 0.95))

	# 扬声器
	var sp := Vector2(w * 0.5, h - 44.0)
	for i in 5:
		draw_circle(sp + Vector2((i - 2) * 16.0, 0.0), 4.0, Color(0, 0, 0, 0.35))


func _draw_glass() -> void:
	var s := _glass.size
	var y := 0.0
	while y < s.y:
		_glass.draw_rect(Rect2(0, y, s.x, 1.0), Color(0, 0, 0, 0.10))
		y += 3.0
	_glass.draw_colored_polygon(PackedVector2Array([
		Vector2(s.x * 0.55, 0), Vector2(s.x * 0.8, 0),
		Vector2(s.x * 0.45, s.y), Vector2(s.x * 0.2, s.y)]), Color(1, 1, 1, 0.045))
	_glass.draw_rect(Rect2(0, 0, s.x, s.y), Color(0, 0, 0, 0.5), false, 2.0)
