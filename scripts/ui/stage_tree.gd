extends UiScreenBase
## 单人闯关关卡树：3 个关卡按顺序解锁，一关绑定一张地图。
## 左侧为关卡树路线（节点位置来自 StageTreeData），右侧为当前选中的关卡详情。
## 点击「开始教学」后进入单人闯关战斗场景（scenes/stage_play.tscn，由 stage_play.gd 读取 Campaign.selected_stage 开课），
## 击败守关 Boss 后由 StagePlay 调用 Campaign.mark_cleared()，回到本界面即刷新解锁状态。

const MODE_SELECT_SCENE := "res://scenes/main_menu.tscn"
const PLAY_SCENE := "res://scenes/stage_play.tscn"

const BOARD_POS := Vector2(64.0, 172.0)
const BOARD_SIZE := Vector2(1180.0, 844.0)
const DETAIL_POS := Vector2(1284.0, 172.0)
const DETAIL_SIZE := Vector2(572.0, 844.0)
const NODE_SIZE := Vector2(310.0, 232.0)

var _board: Control
var _path_layer: Control
var _node_views := {}
var _node_tweens := {}
var _selected_id := "roof"
var _progress_label: Label

# 右侧详情
var _detail_panel: Panel
var _detail_chapter: Label
var _detail_preview: TextureRect
var _detail_lock_dim: ColorRect
var _detail_lock_chip: Panel
var _detail_name: Label
var _detail_blurb: Label
var _detail_objective: Label
var _detail_reward: Label
var _detail_hint: Label
var _detail_accent_line: Panel
var _cta: Button
var _progress_fills: Array[Panel] = []

# 弹窗
var _modal_layer: Control
var _modal_panel: Panel
var _modal_title: Label
var _modal_body: Label
var _modal_close: Button
var _modal_tween: Tween

# 调试截图：PD_UI_SHOT=绝对路径；PD_UI_DEMO=cleared1|cleared2|all|locked|modal 预览状态（不写存档）
var _shot_path := OS.get_environment("PD_UI_SHOT")
var _shot_demo := OS.get_environment("PD_UI_DEMO")
var _shot_time := 0.0


func _ready() -> void:
	_apply_debug_demo()
	_setup_base("stage_tree_bg", Color(0.04, 0.06, 0.14, 0.64))
	_selected_id = _pick_initial_stage()
	if _shot_demo == "locked":
		_selected_id = String(StageTreeData.ids()[StageTreeData.total() - 1])
	_build_header()
	_build_board()
	_build_detail_panel()
	_build_modal()
	_refresh_all(false)
	_fade_in()
	# 调试：PD_TREE_AUTO=1 进界面后自动触发「开始教学」，用来验证跳转到单人闯关场景
	if OS.get_environment("PD_TREE_AUTO") == "1":
		get_tree().create_timer(0.4).timeout.connect(_on_start_stage)


func _apply_debug_demo() -> void:
	if _shot_demo.begins_with("cleared"):
		Campaign.set_debug_completed(int(_shot_demo.trim_prefix("cleared")))
	elif _shot_demo == "all":
		Campaign.set_debug_completed(StageTreeData.total())
	elif _shot_demo == "locked" or _shot_demo == "modal":
		Campaign.set_debug_completed(0)


func _process(delta: float) -> void:
	if _shot_path.is_empty():
		return
	_shot_time += delta
	if _shot_time >= 0.55:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		print("[stage_tree] saved screenshot ", _shot_path)
		get_tree().quit()


func _pick_initial_stage() -> String:
	var ids := StageTreeData.ids()
	for sid in ids:
		if Campaign.is_unlocked(String(sid)) and not Campaign.is_cleared(String(sid)):
			return String(sid)
	if Campaign.cleared_count() >= StageTreeData.total():
		return String(ids[ids.size() - 1])
	for sid in ids:
		if Campaign.is_unlocked(String(sid)):
			return String(sid)
	return String(ids[0])


# ------------------------------------------------------------------ 顶部

func _build_header() -> void:
	make_back_button(design_root, Vector2(64.0, 48.0))

	make_label(design_root, "单人闯关", Vector2(300.0, 22.0), Vector2(820.0, 88.0),
		64, C_WHITE, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 9)
	make_label(design_root, "关卡树 · 一图一关，通关当前关卡解锁下一关", Vector2(304.0, 106.0),
		Vector2(960.0, 42.0), 24, C_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 4)

	var chip := make_chip(design_root, "通关进度  %d / %d" % [Campaign.cleared_count(), StageTreeData.total()],
		Vector2(1516.0, 60.0), Vector2(340.0, 62.0), Color(0.07, 0.09, 0.20, 0.92),
		C_WHITE, 24, C_YELLOW, 2)
	chip.name = "ProgressChip"
	_progress_label = chip.get_node("Label") as Label


# ------------------------------------------------------------------ 关卡树面板

func _build_board() -> void:
	_board = Control.new()
	_board.name = "Board"
	_board.position = BOARD_POS
	_board.size = BOARD_SIZE
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	design_root.add_child(_board)

	make_panel(_board, Vector2.ZERO, BOARD_SIZE, Color(0.06, 0.08, 0.18, 0.86),
		Color(0.39, 0.90, 0.89, 0.55), 3, 30, true, 14)
	make_label(_board, "STAGE ROUTE", Vector2(34.0, 22.0), Vector2(420.0, 32.0),
		21, C_CYAN, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 3)
	make_label(_board, "关卡路线", Vector2(34.0, 52.0), Vector2(420.0, 48.0),
		34, C_WHITE, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 5)
	make_label(_board, "依次闯关 · 共 %d 关" % StageTreeData.total(), Vector2(760.0, 36.0),
		Vector2(386.0, 36.0), 21, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT, C_OUTLINE, 2)

	_path_layer = Control.new()
	_path_layer.name = "PathLayer"
	_path_layer.position = Vector2.ZERO
	_path_layer.size = BOARD_SIZE
	_path_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_path_layer)
	_path_layer.draw.connect(func() -> void: _draw_paths(_path_layer))

	for sid in StageTreeData.ids():
		_build_node(String(sid))


func _build_node(stage_id: String) -> void:
	var cfg := StageTreeData.config(stage_id)
	var accent: Color = cfg["accent"]
	var pos: Vector2 = cfg["node_pos"]
	var card := Control.new()
	card.name = "Node_" + stage_id
	card.position = pos
	card.size = NODE_SIZE
	card.pivot_offset = NODE_SIZE * 0.5
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(card)

	var panel := make_panel(card, Vector2.ZERO, NODE_SIZE, C_PANEL, accent, 3, 24, true, 8)
	var thumb := make_cover(card, UiAssetSlots.texture(String(cfg["thumb_slot"])),
		Vector2(10.0, 10.0), Vector2(290.0, 124.0))

	var lock_dim := ColorRect.new()
	lock_dim.position = Vector2(10.0, 10.0)
	lock_dim.size = Vector2(290.0, 124.0)
	lock_dim.color = Color(0.04, 0.06, 0.14, 0.62)
	lock_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(lock_dim)

	make_chip(card, "%02d" % int(cfg["chapter"]), Vector2(18.0, 18.0), Vector2(54.0, 38.0),
		accent, Color("#10162E"), 22, C_OUTLINE, 2)
	var lock_chip := make_chip(card, "通关上一关解锁", Vector2(64.0, 54.0), Vector2(182.0, 36.0),
		Color(0.08, 0.10, 0.20, 0.92), C_TEXT_DIM, 18, C_LOCKED, 2)

	make_label(card, String(cfg["name"]), Vector2(18.0, 140.0), Vector2(164.0, 46.0),
		31, C_WHITE, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 5)
	var status := make_chip(card, "", Vector2(188.0, 144.0), Vector2(104.0, 38.0),
		C_LOCKED_BG, C_MUTED, 18, Color.TRANSPARENT, 0)

	var blurb := make_label(card, String(cfg["blurb"]), Vector2(18.0, 188.0), Vector2(274.0, 28.0),
		19, C_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 2)
	blurb.clip_text = true
	blurb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var hit := make_transparent_button(card, Vector2.ZERO, NODE_SIZE)
	hit.name = "HitButton"
	hit.mouse_entered.connect(_on_node_hover.bind(stage_id, true))
	hit.mouse_exited.connect(_on_node_hover.bind(stage_id, false))
	hit.pressed.connect(_select_stage.bind(stage_id))

	_node_views[stage_id] = {
		"card": card,
		"panel": panel,
		"thumb": thumb,
		"lock_dim": lock_dim,
		"lock_chip": lock_chip,
		"status": status,
	}


func _draw_paths(layer: Control) -> void:
	var ids := StageTreeData.ids()
	for i in range(ids.size() - 1):
		var from_id := String(ids[i])
		var to_id := String(ids[i + 1])
		var cfg_a := StageTreeData.config(from_id)
		var cfg_b := StageTreeData.config(to_id)
		var pos_a: Vector2 = cfg_a["node_pos"]
		var pos_b: Vector2 = cfg_b["node_pos"]
		var a := pos_a + NODE_SIZE * 0.5
		var b := pos_b + NODE_SIZE * 0.5
		var bend := 230.0 if i == 0 else 215.0
		var c := (a + b) * 0.5 + Vector2(0.0, bend)
		var pts := _curve_points(a, c, b, 32)
		var open := Campaign.is_unlocked(to_id)
		var inner := C_CYAN if open else Color("#3B4567")
		layer.draw_polyline(pts, C_OUTLINE, 26.0, true)
		layer.draw_polyline(pts, inner, 12.0, true)

		# 关卡树路径上的点状装饰
		for t in [0.18, 0.34, 0.50, 0.66, 0.82]:
			var p := _quad_point(a, c, b, float(t))
			layer.draw_circle(p, 7.0, C_OUTLINE)
			layer.draw_circle(p, 4.0, C_WHITE if open else C_LOCKED)

		# 方向箭头（指向下一关）
		var p0 := _quad_point(a, c, b, 0.56)
		var p1 := _quad_point(a, c, b, 0.60)
		var dir := (p1 - p0).normalized()
		if dir.length() > 0.01:
			var normal := Vector2(-dir.y, dir.x)
			var mid := (p0 + p1) * 0.5
			var tri := PackedVector2Array([
				mid + dir * 22.0,
				mid - dir * 10.0 + normal * 15.0,
				mid - dir * 10.0 - normal * 15.0,
			])
			layer.draw_colored_polygon(tri, C_OUTLINE)
			var tri_in := PackedVector2Array([
				mid + dir * 15.0,
				mid - dir * 7.0 + normal * 10.0,
				mid - dir * 7.0 - normal * 10.0,
			])
			layer.draw_colored_polygon(tri_in, inner)


func _curve_points(a: Vector2, c: Vector2, b: Vector2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		pts.append(_quad_point(a, c, b, float(i) / float(steps)))
	return pts


func _quad_point(a: Vector2, c: Vector2, b: Vector2, t: float) -> Vector2:
	return a.lerp(c, t).lerp(c.lerp(b, t), t)


# ------------------------------------------------------------------ 右侧详情面板

func _build_detail_panel() -> void:
	_detail_panel = make_panel(design_root, DETAIL_POS, DETAIL_SIZE, C_PANEL, C_CYAN, 4, 30, true, 14)
	make_label(_detail_panel, "当前选择", Vector2(32.0, 24.0), Vector2(200.0, 34.0),
		22, C_CYAN, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 3)
	_detail_chapter = make_label(_detail_panel, "", Vector2(300.0, 24.0), Vector2(244.0, 34.0),
		22, C_TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT, C_OUTLINE, 2)

	_detail_preview = make_cover(_detail_panel, null, Vector2(28.0, 68.0), Vector2(516.0, 290.0))
	_detail_lock_dim = ColorRect.new()
	_detail_lock_dim.position = Vector2(28.0, 68.0)
	_detail_lock_dim.size = Vector2(516.0, 290.0)
	_detail_lock_dim.color = Color(0.04, 0.06, 0.14, 0.64)
	_detail_lock_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_child(_detail_lock_dim)
	_detail_lock_chip = make_chip(_detail_panel, "未解锁", Vector2(206.0, 190.0), Vector2(160.0, 46.0),
		Color(0.08, 0.10, 0.20, 0.92), C_MUTED, 23, C_LOCKED, 2)

	_detail_name = make_label(_detail_panel, "", Vector2(30.0, 364.0), Vector2(512.0, 68.0),
		52, C_WHITE, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 6)
	_detail_blurb = make_label(_detail_panel, "", Vector2(32.0, 432.0), Vector2(512.0, 36.0),
		24, C_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 3)
	_detail_accent_line = Panel.new()
	_detail_accent_line.position = Vector2(32.0, 474.0)
	_detail_accent_line.size = Vector2(72.0, 6.0)
	_detail_accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_child(_detail_accent_line)

	make_label(_detail_panel, "关卡目标", Vector2(32.0, 486.0), Vector2(220.0, 32.0),
		22, C_CYAN, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 3)
	_detail_objective = make_label(_detail_panel, "", Vector2(32.0, 520.0), Vector2(508.0, 72.0),
		25, C_WHITE, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 2)
	_detail_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_reward = make_label(_detail_panel, "", Vector2(32.0, 598.0), Vector2(508.0, 32.0),
		19, C_YELLOW, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 2)

	make_label(_detail_panel, "关卡进度", Vector2(32.0, 640.0), Vector2(220.0, 28.0),
		20, C_MUTED, HORIZONTAL_ALIGNMENT_LEFT, C_OUTLINE, 2)
	for i in StageTreeData.total():
		var bg_bar := Panel.new()
		bg_bar.position = Vector2(32.0 + i * 176.0, 676.0)
		bg_bar.size = Vector2(164.0, 14.0)
		bg_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_bar.add_theme_stylebox_override("panel", make_box(Color("#2A3150"), Color.TRANSPARENT, 0, 7, false))
		_detail_panel.add_child(bg_bar)

		var fill := Panel.new()
		fill.name = "Fill%d" % i
		fill.position = Vector2(32.0 + i * 176.0, 676.0)
		fill.size = Vector2(164.0, 14.0)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_detail_panel.add_child(fill)
		_progress_fills.append(fill)

	_detail_hint = make_label(_detail_panel, "", Vector2(30.0, 700.0), Vector2(512.0, 28.0),
		20, C_YELLOW, HORIZONTAL_ALIGNMENT_CENTER, C_OUTLINE, 3)

	_cta = make_button(_detail_panel, "开始闯关", Vector2(28.0, 742.0), Vector2(516.0, 78.0),
		C_CYAN, Color("#10162E"), 30, 22, C_OUTLINE)
	_cta.name = "BtnStartStage"
	_cta.pressed.connect(_on_start_stage)


# ------------------------------------------------------------------ 弹窗

func _build_modal() -> void:
	_modal_layer = Control.new()
	_modal_layer.name = "ModalLayer"
	_modal_layer.size = DESIGN_SIZE
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_layer.visible = false
	design_root.add_child(_modal_layer)

	var dim := ColorRect.new()
	dim.size = DESIGN_SIZE
	dim.color = Color(0.04, 0.05, 0.10, 0.70)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_layer.add_child(dim)

	_modal_panel = Panel.new()
	_modal_panel.position = Vector2(560.0, 320.0)
	_modal_panel.size = Vector2(800.0, 440.0)
	_modal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_panel.add_theme_stylebox_override("panel", make_box(C_PANEL, C_CYAN, 4, 28, true, 18))
	_modal_layer.add_child(_modal_panel)

	_modal_title = make_label(_modal_panel, "", Vector2(40.0, 34.0), Vector2(720.0, 62.0),
		38, C_WHITE, HORIZONTAL_ALIGNMENT_CENTER, C_OUTLINE, 5)
	var accent := ColorRect.new()
	accent.position = Vector2(356.0, 104.0)
	accent.size = Vector2(88.0, 6.0)
	accent.color = C_CYAN
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_panel.add_child(accent)

	_modal_body = make_label(_modal_panel, "", Vector2(60.0, 136.0), Vector2(680.0, 180.0),
		26, C_TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER, C_OUTLINE, 3)
	_modal_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_modal_close = make_button(_modal_panel, "知道了", Vector2(250.0, 338.0), Vector2(300.0, 70.0),
		C_CYAN, Color("#10162E"), 28, 20, C_OUTLINE)
	_modal_close.name = "BtnCloseModal"
	_modal_close.pressed.connect(_close_modal)


func _show_modal(title: String, body: String) -> void:
	_modal_title.text = title
	_modal_body.text = body
	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()
	_modal_layer.visible = true
	_modal_layer.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_modal_panel.pivot_offset = _modal_panel.size * 0.5
	_modal_panel.scale = Vector2(0.94, 0.94)
	_modal_tween = create_tween().set_parallel(true)
	_modal_tween.tween_property(_modal_layer, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.14)
	_modal_tween.tween_property(_modal_panel, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_modal() -> void:
	if not _modal_layer.visible:
		return
	if _modal_tween != null and _modal_tween.is_valid():
		_modal_tween.kill()
	_modal_tween = create_tween()
	_modal_tween.tween_property(_modal_layer, "modulate:a", 0.0, 0.12)
	_modal_tween.tween_callback(func() -> void: _modal_layer.visible = false)


# ------------------------------------------------------------------ 刷新显示

func _refresh_all(animate := true) -> void:
	_progress_label.text = "通关进度  %d / %d" % [Campaign.cleared_count(), StageTreeData.total()]
	for sid in StageTreeData.ids():
		_refresh_node(String(sid), animate)
	_path_layer.queue_redraw()
	_refresh_detail()


func _refresh_node(stage_id: String, animate := true) -> void:
	var view: Dictionary = _node_views.get(stage_id, {})
	if view.is_empty():
		return
	var cfg := StageTreeData.config(stage_id)
	var accent: Color = cfg["accent"]
	var unlocked := Campaign.is_unlocked(stage_id)
	var cleared := Campaign.is_cleared(stage_id)
	var selected := stage_id == _selected_id

	var panel: Panel = view["panel"]
	var border_color := C_LOCKED
	var border_width := 3
	if cleared:
		border_color = C_GREEN
		border_width = 3
	elif unlocked:
		border_color = C_YELLOW
		border_width = 3
	if selected:
		border_color = accent if unlocked else Color("#8B97BD")
		border_width = 5
	panel.add_theme_stylebox_override("panel", make_box(C_PANEL, border_color, border_width, 24, true, 8))

	var thumb: TextureRect = view["thumb"]
	thumb.modulate = Color.WHITE if unlocked else Color(0.30, 0.35, 0.50, 1.0)
	(view["lock_dim"] as ColorRect).visible = not unlocked
	(view["lock_chip"] as Panel).visible = not unlocked

	var status: Panel = view["status"]
	var status_label := status.get_node("Label") as Label
	var sbg := C_LOCKED_BG
	var sfg := C_MUTED
	var sborder := Color.TRANSPARENT
	if cleared:
		sbg = Color("#1F4D4B")
		sfg = C_GREEN
		sborder = C_GREEN
	elif unlocked:
		sbg = Color("#4B3D16")
		sfg = C_YELLOW
		sborder = C_YELLOW
	status.add_theme_stylebox_override("panel", make_box(sbg, sborder, 2, 18, false))
	status_label.text = "已通关" if cleared else ("可挑战" if unlocked else "未解锁")
	status_label.add_theme_color_override("font_color", sfg)

	var card: Control = view["card"]
	var target_scale := 1.035 if selected else 1.0
	if animate:
		_scale_node(stage_id, target_scale, 0.12)
	else:
		card.scale = Vector2(target_scale, target_scale)


func _refresh_detail() -> void:
	var cfg := StageTreeData.config(_selected_id)
	var accent: Color = cfg["accent"]
	var unlocked := Campaign.is_unlocked(_selected_id)
	var cleared := Campaign.is_cleared(_selected_id)
	var idx := StageTreeData.index_of(_selected_id)

	_detail_panel.add_theme_stylebox_override("panel",
		make_box(C_PANEL, accent if unlocked else C_LOCKED, 4, 30, true, 14))
	_detail_chapter.text = "第 %d 关 / 共 %d 关" % [int(cfg["chapter"]), StageTreeData.total()]

	_detail_preview.texture = UiAssetSlots.texture(String(cfg["thumb_slot"]))
	_detail_preview.modulate = Color.WHITE if unlocked else Color(0.30, 0.35, 0.50, 1.0)
	_detail_lock_dim.visible = not unlocked
	_detail_lock_chip.visible = not unlocked

	_detail_name.text = String(cfg["name"])
	_detail_name.add_theme_color_override("font_color", C_WHITE if unlocked else C_MUTED)
	_detail_blurb.text = String(cfg["blurb"])
	_detail_accent_line.add_theme_stylebox_override("panel", make_box(accent, Color.TRANSPARENT, 0, 3, false, 0))

	if unlocked:
		_detail_objective.text = String(cfg["objective"])
		_detail_reward.text = "通关奖励：%s" % String(cfg["reward"])
		_detail_hint.text = ""
	else:
		var prev := StageTreeData.previous_id(_selected_id)
		var prev_name := String(StageTreeData.config(prev)["name"]) if prev != "" else "上一关"
		_detail_objective.text = "通关「%s」后解锁本关。" % prev_name
		_detail_reward.text = "解锁条件：先通关上一关"
		_detail_hint.text = "先通关「%s」才能挑战本关" % prev_name

	# 三个小进度条
	for i in StageTreeData.total():
		var sid := String(StageTreeData.ids()[i])
		var fill := _progress_fills[i]
		var fg := Color.TRANSPARENT
		if Campaign.is_cleared(sid):
			fg = C_GREEN
		elif Campaign.is_unlocked(sid):
			fg = C_YELLOW
		var full := Campaign.is_unlocked(sid)
		fill.visible = full
		fill.size = Vector2(164.0, 14.0)
		fill.add_theme_stylebox_override("panel", make_box(fg, Color.TRANSPARENT, 0, 7, false))
		if i == idx:
			fill.size = Vector2(164.0, 14.0)

	# CTA 按钮状态
	if not unlocked:
		_cta.disabled = true
		_cta.text = "尚未解锁"
		apply_button_style(_cta, C_LOCKED, C_WHITE, 30, 22, C_OUTLINE, 3)
	else:
		_cta.disabled = false
		_cta.text = "再次挑战" if cleared else "开始闯关"
		apply_button_style(_cta, accent, Color("#10162E"), 30, 22, C_OUTLINE, 3)


# ------------------------------------------------------------------ 交互

func _on_node_hover(stage_id: String, entered: bool) -> void:
	if _navigating:
		return
	if entered:
		_scale_node(stage_id, 1.055, 0.10)
	else:
		_scale_node(stage_id, 1.035 if stage_id == _selected_id else 1.0, 0.10)


func _scale_node(stage_id: String, target: float, duration: float) -> void:
	var view: Dictionary = _node_views.get(stage_id, {})
	if view.is_empty():
		return
	var card: Control = view["card"]
	var old: Tween = _node_tweens.get(stage_id)
	if old != null and old.is_valid():
		old.kill()
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(target, target), duration)
	_node_tweens[stage_id] = tw


func _select_stage(stage_id: String) -> void:
	if _navigating:
		return
	if _selected_id == stage_id:
		return
	_selected_id = stage_id
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").play("select", -10.0)
	_refresh_all(true)


func _on_start_stage() -> void:
	if _navigating or not Campaign.is_unlocked(_selected_id):
		return
	Campaign.begin_stage(_selected_id)
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").play("round", -6.0)
	print("[stage_tree] start stage=%s" % _selected_id)
	navigate_to(PLAY_SCENE, "round", -6.0)


func _cycle_unlocked(dir: int) -> void:
	var ids := StageTreeData.ids()
	var i := StageTreeData.index_of(_selected_id)
	for _step in ids.size():
		i = posmod(i + dir, ids.size())
		var sid := String(ids[i])
		if Campaign.is_unlocked(sid):
			_select_stage(sid)
			return


func _on_back() -> void:
	if _modal_layer != null and _modal_layer.visible:
		_close_modal()
		return
	navigate_to(MODE_SELECT_SCENE, "select", -10.0)


func _on_extra_key(k: InputEventKey) -> void:
	if _navigating:
		return
	if _modal_layer != null and _modal_layer.visible:
		if k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_close_modal()
		return
	match k.keycode:
		KEY_LEFT, KEY_A:
			_cycle_unlocked(-1)
		KEY_RIGHT, KEY_D:
			_cycle_unlocked(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_on_start_stage()