extends Control
## 主场景：两台掌机 + 两个共享同一战斗世界的 SubViewport（各自镜头）

const VIEW_SIZE := Vector2i(560, 350)

var vp_a: SubViewport
var vp_b: SubViewport
var world: FightWorld
var cam_a: CameraRig
var cam_b: CameraRig
var console_a: PocketConsole
var console_b: PocketConsole
## 两块小屏里的 HUD（连招表各画一份；× 是否高亮由 main 写进 close_hover）
var _arcade: TextureRect
var _paused := false
var _leaving := false
var _pause_ui: ColorRect
var _resume: Button
var _buttons: Array[Button] = []
var _shortcuts: Button
var _huds: Array[FightHud] = []

# 调试用：环境变量 PD_DEBUG=ai 时自动开始人机对战并让 AI 同时操控 1P，按帧截图后退出
var _dbg := OS.get_environment("PD_DEBUG")
var _dbg_frames := 0
var _dbg_dir := OS.get_environment("PD_SHOT_DIR")
var _flow_phase := -1
var _flow_wait := 0
var _pose_name := ""
var _pose_wait := 0
var _pose_shot2 := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if _dbg == "touch":
		UiKit.debug_touch = true
	vp_a = _make_viewport()
	world = FightWorld.new()
	vp_a.add_child(world)
	cam_a = CameraRig.new()
	vp_a.add_child(cam_a)
	cam_a.make_current()
	_add_hud(vp_a, 0)

	vp_b = _make_viewport()
	vp_b.world_2d = vp_a.find_world_2d()
	cam_b = CameraRig.new()
	vp_b.add_child(cam_b)
	cam_b.make_current()
	_add_hud(vp_b, 1)

	world.cams = [cam_a, cam_b]
	cam_a.me = world.fighters[0]
	cam_a.other = world.fighters[1]
	cam_b.me = world.fighters[1]
	cam_b.other = world.fighters[0]
	cam_a.snap()
	cam_b.snap()

	console_a = _make_console(0, vp_a, 0.0, 0.5)
	console_b = _make_console(1, vp_b, 0.5, 1.0)
	_arcade = TextureRect.new()
	_arcade.texture = vp_a.get_texture()
	_arcade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arcade.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_arcade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arcade)
	_arcade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_overlay()
	_set_view(Campaign.layout_mode)
	var choice := Campaign.next_match
	Campaign.next_match = ""
	if choice != "":
		world.practice = choice == "training"
		world.survival = choice == "survival"
		world.open_select(0 if choice == "duel" else 1)
	world.flip_toggle_requested.connect(_on_flip_toggle)
	world.home_requested.connect(_return_home)
	world.debug_log = _dbg != ""
	# 调试：PD_PFX=0 关掉 pixelfx 特效，全部退回旧的 fx_sheet.png（用来做前后对比）
	if OS.get_environment("PD_PFX") == "0":
		world.use_pixelfx = false
	# 调试：PD_MAP=club|bamboo|roof 指定开局地图（仅调试模式生效）
	var dbg_map := OS.get_environment("PD_MAP")
	if dbg_map != "" and StageData.STAGES.has(dbg_map):
		world.sel_map = [dbg_map, dbg_map]
	# 调试：PD_CHAR=p1..p7 指定双方角色（仅调试模式生效）
	var dbg_char := OS.get_environment("PD_CHAR")
	if dbg_char != "" and Roster.CHARS.has(dbg_char):
		world.sel_char = [dbg_char, dbg_char]
	if _dbg == "flow":
		# 无人值守：脚本走完 菜单 → 选人 → 选图 → 三局两胜，并在每次阶段切换时截图
		world.debug_script = true
		world.debug_ai_p1 = true
		world.debug_ai_p2 = true
	elif _dbg == "climb":
		world.debug_script = true
		world.debug_script_mode = "climb"
		world.start_match(0)
	elif _dbg == "moves":
		# 2P 站着不动，1P 依次打出各招式（含搓招 / 下段 / 空中），验证招式系统
		world.debug_script = true
		world.debug_script_mode = "moves"
		world.start_match(0)
	elif _dbg == "guard":
		# 验证克制关系：站立防御 vs 下段、下蹲防御 vs 下段 / 上段
		world.debug_script = true
		world.debug_script_mode = "guard"
		world.start_match(0)
	elif _dbg == "counter":
		# 验证 COUNTER：抢在对手出招前摇里命中
		world.debug_script = true
		world.debug_script_mode = "counter"
		world.start_match(0)
	elif _dbg == "facing":
		# 验证朝向跟随摇杆：推左/推右转身、搓招期间不转身、防御自动面向对手
		world.debug_script = true
		world.debug_script_mode = "facing"
		world.start_match(0)
	elif _dbg == "poses":
		# 冻结状态机，把 1P 依次摆成各个动画的最后一帧，方便目视检查帧图集
		world.debug_script = true
		world.debug_script_mode = "poses"
		world.debug_freeze = true
		world.start_match(0)
	elif _dbg == "fx":
		# 特效验证：1P 依次打 轻击命中 / 轻击被防 / 重击命中 / 必杀飞弹（配合 PD_PFX=0 可对比旧特效）
		world.debug_script = true
		world.debug_script_mode = "fx"
		world.start_match(0)
	elif _dbg == "stage":
		# 地图验证：两名角色依次站上每块凹凸面的顶面，实心块再从两侧往里推（配合 PD_MAP 指定地图）
		world.debug_script = true
		world.debug_script_mode = "stage"
		world.start_match(0)
	elif _dbg == "maps":
		world.debug_probe_maps(200)
		get_tree().quit()
		return
	elif _dbg == "ai":
		world.debug_ai_p1 = true
		world.start_match(1)
	elif _dbg == "ko":
		world.debug_ai_p1 = true
		world.debug_low_hp = true
		world.start_match(1)
	elif _dbg == "special":
		world.debug_force_special = true
		world.debug_passive_p2 = true
		world.start_match(0)
	elif _dbg == "vs":
		world.start_match(0)
	elif _dbg == "combo":
		# 验证分屏连招表：开场就打开，第 200 帧模拟点 1P 小屏右上角的 × 关闭
		world.set_combo_sheet(true)
	elif _dbg == "select":
		# 验证选人界面：角色解锁 / 未解锁卡片 + 关卡 Boss 占位行（第 50 帧截图退出）
		world.open_select(0)


func _process(_delta: float) -> void:
	_shortcuts.visible = not _paused and _dbg == "" and not world.arcade
	_pause_ui.visible = _paused
	if _dbg == "" or _dbg_dir == "":
		return
	_dbg_frames += 1
	if _dbg == "select":
		if _dbg_frames == 60:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/select.png" % _dbg_dir)
			print("[select] saved; sel_char=%s unlocked=%s" % [str(world.sel_char), str(UnlockData.unlocked_fighters())])
			get_tree().quit()
		return
	if _dbg == "flow":
		if world.phase != _flow_phase:
			_flow_phase = world.phase
			_flow_wait = 24
		if _flow_wait > 0:
			_flow_wait -= 1
			if _flow_wait == 0:
				var img := get_viewport().get_texture().get_image()
				img.save_png("%s/flow_%s_%04d.png" % [_dbg_dir, FightWorld.Phase.keys()[world.phase], _dbg_frames])
	elif _dbg == "poses":
		if world.debug_pose_name != "" and world.debug_pose_name != _pose_name:
			_pose_name = world.debug_pose_name
			_pose_wait = 8
		if _pose_wait > 0:
			_pose_wait -= 1
			if _pose_wait == 0:
				var img := get_viewport().get_texture().get_image()
				img.save_png("%s/pose_%s.png" % [_dbg_dir, _pose_name])
	elif _dbg == "facing":
		# 1P 每次出招后第 12 帧截一张，直接看招式朝哪边打；
		# 重踢是两脚（侧踢 16 → 高位重踢 17），第 22 帧再补一张看第二脚
		var f0 := world.fighters[0]
		if _pose_wait == 0 and f0.state == Fighter.S.ATTACK and f0.state_time < 0.03:
			_pose_name = String(f0.attack.get("name", "atk"))
			_pose_wait = 12
			_pose_shot2 = false
		if _pose_wait > 0:
			_pose_wait -= 1
			if _pose_wait == 0:
				var img := get_viewport().get_texture().get_image()
				if _pose_shot2:
					img.save_png("%s/atk_%s_b_%04d.png" % [_dbg_dir, _pose_name, _dbg_frames])
				else:
					img.save_png("%s/atk_%s_%04d.png" % [_dbg_dir, _pose_name, _dbg_frames])
					if _pose_name == "重踢":
						_pose_shot2 = true
						_pose_wait = 10
	elif _dbg == "combo":
		# 验证分屏连招表：开场打开；第 200 帧模拟点一下 1P 小屏右上角的 ×，之后应回到菜单
		if _dbg_frames == 200 and world.combo_sheet_open:
			var tap := InputEventScreenTouch.new()
			tap.index = 0
			tap.position = console_a.screen_to_global(FightHud.sheet_close_rect().get_center())
			tap.pressed = true
			print("[combo] tap close at %s" % str(tap.position))
			Input.parse_input_event(tap)
		if _dbg_frames == 260:
			print("[combo] sheet_open_after_close=%s" % str(world.combo_sheet_open))
		if _dbg_frames % 150 == 20:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/shot_%03d.png" % [_dbg_dir, _dbg_frames])
	elif _dbg == "fx":
		# 特效验证：场上有特效 / 飞弹时每 2 帧截一张
		if (world.fx_items.size() > 0 or world.projectiles.size() > 0) and _dbg_frames % 2 == 0:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/fx_%04d.png" % [_dbg_dir, _dbg_frames])
	elif _dbg == "stage":
		# 地图验证：每个落脚点停稳后（每 54 帧一步）截一张
		if _dbg_frames % 54 == 50:
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/stage_%03d.png" % [_dbg_dir, _dbg_frames])
	elif _dbg_frames % 150 == 20:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%03d.png" % [_dbg_dir, _dbg_frames])
	if _dbg_frames >= int(OS.get_environment("PD_FRAMES")) if OS.has_environment("PD_FRAMES") else _dbg_frames >= 720:
		get_tree().quit()


func _make_viewport() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = VIEW_SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.disable_3d = true
	add_child(vp)
	return vp


func _add_hud(vp: SubViewport, idx: int) -> void:
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var hud := FightHud.new()
	hud.world = world
	hud.me_idx = idx
	hud.position = Vector2.ZERO
	hud.size = Vector2(VIEW_SIZE)
	layer.add_child(hud)
	_huds.append(hud)


func _make_console(idx: int, vp: SubViewport, a_left: float, a_right: float) -> PocketConsole:
	var c := PocketConsole.new()
	c.player_index = idx
	c.input = world.inputs[idx]
	c.fighter = world.fighters[idx]
	c.screen_tex = vp.get_texture()
	c.anchor_left = a_left
	c.anchor_right = a_right
	c.anchor_top = 0.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_right = 0.0
	c.offset_top = 0.0
	c.offset_bottom = 0.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


func _on_flip_toggle() -> void:
	_set_view(1 if Campaign.layout_mode == 2 else 2)


func _set_view(view_id: int) -> void:
	for pad in [console_a, console_b]:
		for touch_id in pad.touches.keys():
			pad.on_touch(touch_id, Vector2.ZERO, false)
		pad.input.clear()
		pad.input.touch_active = false
	Campaign.layout_mode = view_id
	world.arcade = view_id == 0
	world.p2_flipped = view_id == 2
	console_b.flipped = world.p2_flipped
	_arcade.visible = world.arcade
	console_a.visible = not world.arcade
	console_b.visible = not world.arcade
	vp_b.render_target_update_mode = SubViewport.UPDATE_DISABLED if world.arcade else SubViewport.UPDATE_ALWAYS
	vp_a.size = Vector2i(1280,720) if world.arcade else VIEW_SIZE
	cam_a.arcade = world.arcade
	cam_a.view = Vector2(vp_a.size)
	cam_a.snap()
	cam_b.snap()
	_huds[0].scale = Vector2(2,2) if world.arcade else Vector2.ONE
	_huds[0].size = Vector2(640,360) if world.arcade else Vector2(VIEW_SIZE)
	_huds[0].position = Vector2.ZERO
	_huds[1].visible = not world.arcade
	_buttons[1].text = "显示    /    " + ["街机大屏", "同向双屏", "面对面"][view_id]


func _cycle_view() -> void:
	var next := (Campaign.layout_mode + 1) % 3
	_set_view(1 if next == 0 and OS.has_feature("mobile") else next)
	Campaign.save_display()


func _build_overlay() -> void:
	_shortcuts = Button.new()
	_shortcuts.text = "Ⅱ"
	_shortcuts.focus_mode = Control.FOCUS_NONE
	_shortcuts.size = Vector2(52,40)
	_shortcuts.pressed.connect(_pause.bind(true))
	add_child(_shortcuts)
	_shortcuts.set_anchors_preset(Control.PRESET_CENTER)
	_shortcuts.position = size * 0.5 - _shortcuts.size * 0.5
	_pause_ui = ColorRect.new()
	_pause_ui.color = Color("050b20e9")
	add_child(_pause_ui)
	_pause_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_ui.visible = false
	var box := VBoxContainer.new()
	_pause_ui.add_child(box)
	box.add_theme_constant_override("separation", 14)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = size * 0.5 - Vector2(210, 175)
	box.size = Vector2(420,350)
	var actions := [_pause.bind(false), _cycle_view, _return_lobby, _return_home]
	for i in 4:
		var b := Button.new()
		b.text = ["继续游戏", "显示", "返回对战大厅", "回到首页"][i]
		b.custom_minimum_size = Vector2(420,72)
		b.add_theme_font_override("font", UiKit.font())
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(actions[i])
		box.add_child(b)
		_buttons.append(b)
	_resume = _buttons[0]


func _return_lobby() -> void:
	_pause(false)
	world.back_to_menu()


func _return_home() -> void:
	if _leaving:
		return
	_leaving = true
	world.freeze_input = true
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")


func _pause(active: bool) -> void:
	_paused = active
	world.freeze_input = active
	_pause_ui.visible = active
	for f in world.fighters:
		f.anim.process_mode = Node.PROCESS_MODE_DISABLED if active else Node.PROCESS_MODE_INHERIT
	for cam in world.cams:
		cam.set_process(not active)
	if active:
		for pad in [console_a, console_b]:
			for idx in pad.touches.keys():
				pad.on_touch(idx,Vector2.ZERO,false)
			pad.input.clear()
			pad.input.touch_active = false
	if active:
		_resume.grab_focus()
	else:
		for b in _buttons:
			b.release_focus()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and _dbg == "" and world.phase == FightWorld.Phase.FIGHT:
		_pause(true)


func _select_card(xy: Vector2) -> void:
	var selecting := world.phase == FightWorld.Phase.SELECT_CHAR
	var player := 0 if not world.locked[0] else 1
	if player==1 and world.mode==1:
		return
	var total := Roster.ORDER.size() if selecting else StageData.ORDER.size()
	for i in total:
		if not FightHud.card_rect(640.0,i,selecting).has_point(xy):
			continue
		if selecting:
			var id: String = Roster.ORDER[i]
			if id not in world.roster_pool():
				return
			world.sel_char[player]=id
		else:
			world.sel_map[player]=StageData.ORDER[i]
		world.locked[player]=true
		Sfx.play("select",-7)
		return


func _input(event: InputEvent) -> void:
	if _leaving:
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_pause(not _paused)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if _paused:
				_pause(false)
			elif world.combo_sheet_open:
				world.set_combo_sheet(false)
			elif world.phase == FightWorld.Phase.MENU:
				_return_home()
			elif world.phase in [FightWorld.Phase.SELECT_CHAR, FightWorld.Phase.SELECT_MAP]:
				_return_lobby()
			else:
				_pause(true)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_TAB:
			_cycle_view()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_F11:
			get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if _paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and world.phase == FightWorld.Phase.FIGHT:
		# 捕获两次物理帧之间很短的点按。
		var map := {KEY_J:"a", KEY_K:"b", KEY_L:"c", KEY_I:"d", KEY_W:"up",
			KEY_1:"a",KEY_2:"b",KEY_3:"c",KEY_5:"d",KEY_UP:"up",
			KEY_KP_1:"a",KEY_KP_2:"b",KEY_KP_3:"c",KEY_KP_5:"d"}
		if map.has(event.physical_keycode):
			var who := 0 if event.physical_keycode in [KEY_J,KEY_K,KEY_L,KEY_I,KEY_W] else 1
			if who == 0 or world.mode == 0:
				world.inputs[who].tap(map[event.physical_keycode])
	if event is InputEventScreenTouch and event.pressed and _shortcuts.visible and _shortcuts.get_global_rect().has_point(event.position):
		return
	if world.arcade:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var ratio := minf(size.x/1280.0, size.y/720.0)
			var xy: Vector2 = (event.position - size * 0.5) / (2.0 * ratio) + Vector2(320,180)
			if world.phase in [FightWorld.Phase.SELECT_CHAR, FightWorld.Phase.SELECT_MAP]:
				_select_card(xy)
			elif world.combo_sheet_open and FightHud.sheet_close_rect().has_point(xy - Vector2(40,5)):
				world.set_combo_sheet(false)
			elif world.phase == FightWorld.Phase.MENU and not world.combo_sheet_open:
				if xy.y >= 140 and xy.y < 244:
					var n := int((xy.y-140)/26)
					world.inputs[0].tap(["a","b","c","d"][n])
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if UiKit.debug_touch:
			print("[touch] idx=%d pos=%s pressed=%s" % [t.index, str(t.position), str(t.pressed)])
		if t.pressed:
			# 连招表打开时：点中某块小屏右上角的 × 就关闭
			if world.combo_sheet_open and _sheet_tap(t.position):
				return
			if console_a.on_touch(t.index, t.position, true):
				return
			console_b.on_touch(t.index, t.position, true)
		else:
			console_a.on_touch(t.index, t.position, false)
			console_b.on_touch(t.index, t.position, false)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if world.combo_sheet_open:
			_sheet_hover(d.position)
		console_a.on_drag(d.index, d.position)
		console_b.on_drag(d.index, d.position)
	elif event is InputEventMouseMotion:
		if world.combo_sheet_open:
			_sheet_hover((event as InputEventMouseMotion).position)


## 点中某块小屏右上角的 × 就关掉连招表；返回是否命中
func _sheet_tap(gpos: Vector2) -> bool:
	for i in 2:
		var c: PocketConsole = console_a if i == 0 else console_b
		var sp := c.to_screen(gpos)
		if sp.x >= 0.0 and FightHud.sheet_close_rect().has_point(sp):
			print("[combo] tap close on %dP screen at %s" % [i + 1, str(sp)])
			world.set_combo_sheet(false)
			return true
	return false


## 指针压在哪块小屏的 × 上（只用来高亮）
func _sheet_hover(gpos: Vector2) -> void:
	for i in 2:
		var c: PocketConsole = console_a if i == 0 else console_b
		var sp := c.to_screen(gpos)
		_huds[i].close_hover = sp.x >= 0.0 and FightHud.sheet_close_rect().has_point(sp)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if _paused or k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_F:
			_on_flip_toggle()
		KEY_T:
			if world.phase == FightWorld.Phase.MENU and not world.combo_sheet_open:
				world.practice = true
				world.open_select(1)
		KEY_R:
			if world.practice and world.phase == FightWorld.Phase.FIGHT:
				world._start_round()
		KEY_G:
			if world.practice:
				world.practice_guard = not world.practice_guard
		# 首页按字母 C 唤出 / 关闭连招表；L（1P 的 C 键）和小键盘 3（2P 的 C 键）
		# 由 FightWorld 统一处理，这里不重复响应
		KEY_C:
			if world.phase == FightWorld.Phase.MENU:
				world.set_combo_sheet(not world.combo_sheet_open)
