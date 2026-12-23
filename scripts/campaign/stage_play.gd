class_name StagePlay
extends Control
## 单人闯关（新手教学）战斗场景：
##   SubViewport(1280×720) 里跑 FightWorld（只用一个镜头、全屏 16:9），外层 1920×1080 设计稿叠 PlayHud。
##   流程（每节课）：
##     PROMPT  → 屏幕中间的大胶囊显示连招搓招方式（画面压暗）
##     DOCK    → 玩家点击胶囊（或 Space / Enter），胶囊缩小停到屏幕上方
##     BATTLE  → 屏幕右侧生成敌人 NPC；按本节目标（命中某招 / 防御 / COUNTER / 击败 Boss）判定
##     DONE    → 目标达成，短暂提示后进入下一节；Boss 被击败则进入结算
##     CLEAR   → 通关面板：Campaign.mark_cleared 解锁下一关，并预告本关 Boss 占位进入角色池
##   操作：左侧半透明摇杆 + 右侧 A/B/C/D（触控）；键盘同 1P：A/D 移动 W 跳 S 蹲 J 轻拳 K 重踢 L 必杀 I 防御；ESC 返回。
##   调试 / 自动通关（不写存档请配合 PD_NO_SAVE=1）：
##     PD_PLAY_STAGE=roof|club|bamboo   指定关卡
##     PD_PLAY_AUTO=1|all               自动点胶囊并按脚本打完全部课（all = 依次打三关）
##     PD_SHOT_DIR=绝对目录              关键节点截图（prompt / battle / done / clear）
##     PD_FRAMES=N                      跑 N 帧后强制退出（防测试卡死）

enum St { PROMPT, DOCK, BATTLE, DONE, CLEAR }

const TREE_SCENE := "res://scenes/stage_tree.tscn"
const PLAY_SCENE := "res://scenes/stage_play.tscn"
const VIEW := Vector2(1280.0, 720.0)
const STAGE_CX := 1040.0

# 触控布局（1920×1080 设计稿坐标，和 PlayHud 的绘制常量一致）
const JOY_CENTER := Vector2(214.0, 928.0)
const JOY_RADIUS := 100.0
const BTN_CENTER := Vector2(1706.0, 926.0)
const BTN_RADIUS := 58.0
const BTN_HIT_RADIUS := 66.0
const BTN_OFFSETS := {
	"a": Vector2(92.0, 0.0), "b": Vector2(0.0, 92.0), "c": Vector2(-92.0, 0.0), "d": Vector2(0.0, -92.0),
}

var state: int = St.PROMPT
var stage_id := "roof"
var stage_cfg: Dictionary = {}
var lessons: Array = []
var lesson_idx := 0
var lesson: Dictionary = {}
var player_char := "p1"
var enemy_max_hp := 100.0
var enemy_tag := ""

var world: FightWorld
var cam: CameraRig
var player: Fighter
var enemy: Fighter
var hud: PlayHud
var _design_root: Control
var _vp: SubViewport
var _tex: TextureRect
var _bg: ColorRect

var _t := 0.0
var _log_idx := 0
var _goal_count := 0
var _goal_done := false
var _done_t := 0.0
var _pending_clear := false

# 触控
var touch_stick_vec := Vector2.ZERO
var touch_btn_down := {"a": false, "b": false, "c": false, "d": false}
var _touches := {}
var _pad_used := false

# 敌人 AI 状态
var _ai_step := 0
var _ai_t := 0.0
var _boss_ai: AIController
var _boss_rest := false
var _boss_active_t := 1.5
var _boss_rest_t := 1.0

# 自动测试 / 截图 / 帧数保护
var _auto := false
var _auto_all := false
var _auto_prompt_t := 0.0
var _auto_done_t := 0.0
var _auto_key := ""
var _auto_steps: Array = []
var _auto_step := 0
var _auto_st := 0.0
var _shot_dir := ""
var _shots_taken := {}
var _pending_shots: Array = []
var _frames := 0
var _max_frames := 0
var _dbg_log := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var auto_env := OS.get_environment("PD_PLAY_AUTO")
	_auto = auto_env == "1" or auto_env == "all"
	_auto_all = auto_env == "all"
	_shot_dir = OS.get_environment("PD_SHOT_DIR")
	_max_frames = int(OS.get_environment("PD_FRAMES"))
	_dbg_log = OS.get_environment("PD_PLAY_LOG") == "1"
	if _shot_dir != "":
		DirAccess.make_dir_recursive_absolute(_shot_dir)

	var env_stage := OS.get_environment("PD_PLAY_STAGE")
	if StageLessons.STAGES.has(env_stage):
		stage_id = env_stage
	elif Campaign.selected_stage != "" and StageLessons.STAGES.has(Campaign.selected_stage):
		stage_id = Campaign.selected_stage
	else:
		stage_id = String(StageLessons.stage_ids()[0])
	Campaign.begin_stage(stage_id)
	stage_cfg = StageLessons.get_stage(stage_id)
	lessons = stage_cfg.get("lessons", [])
	player_char = String(stage_cfg.get("player_char", "p1"))

	_build_view()
	_start_lesson(0)
	print("[play] ready stage=%s lessons=%d auto=%s" % [stage_id, lessons.size(), str(_auto)])


func _layout() -> void:
	if _design_root == null:
		return
	var vs := get_viewport_rect().size
	if vs.x <= 1.0 or vs.y <= 1.0:
		return
	var sc := minf(vs.x / 1920.0, vs.y / 1080.0)
	_design_root.scale = Vector2(sc, sc)
	_design_root.position = (vs - Vector2(1920.0, 1080.0) * sc) * 0.5


func _to_design(gp: Vector2) -> Vector2:
	return _design_root.get_global_transform_with_canvas().affine_inverse() * gp


# ------------------------------------------------------------ 搭建
func _build_view() -> void:
	_bg = ColorRect.new()
	_bg.color = Color(0.02, 0.025, 0.05)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_vp = SubViewport.new()
	_vp.size = Vector2i(int(VIEW.x), int(VIEW.y))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.disable_3d = true
	add_child(_vp)

	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)

	world = FightWorld.new()
	_vp.add_child(world)
	world.mode = 1
	world.debug_log = _dbg_log
	world.debug_passive_p2 = true
	world.tutorial_mode = true
	world.fight_active = false
	world.phase = FightWorld.Phase.FIGHT
	world.phase_time = 0.0
	world.round_no = 1
	world.timer = 99.0
	world.sel_char = [player_char, "p2"]
	world.sel_map = [stage_id, stage_id]
	world.map_queue = [stage_id, stage_id]
	world.last_round_map = stage_id
	world.stage.load_stage(stage_id)
	world.stage_width = world.stage.width

	player = world.fighters[0]
	enemy = world.fighters[1]
	player.set_char(player_char)
	enemy.set_char("p2")
	enemy.visible = false

	cam = CameraRig.new()
	_vp.add_child(cam)
	cam.view = VIEW
	cam.me = player
	cam.other = enemy
	cam.stage_w = world.stage_width
	cam.top_limit = world.stage.top - 330.0
	cam.bottom_limit = 138.0
	world.cams.append(cam)
	cam.make_current()

	_design_root = Control.new()
	_design_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_design_root.size = Vector2(1920.0, 1080.0)
	add_child(_design_root)

	hud = PlayHud.new()
	hud.play = self
	hud.size = Vector2(1920.0, 1080.0)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_design_root.add_child(hud)

	_layout()
	resized.connect(_layout)


# ------------------------------------------------------------ 课程流程
func _start_lesson(idx: int) -> void:
	lesson_idx = idx
	lesson = lessons[idx]
	var espec: Dictionary = lesson.get("enemy", {})

	# 敌人外观：换图集 → 复制 cfg 再改名字（Roster.CHARS 里的字典是共享的）
	enemy.set_char(String(espec.get("char", "p2")))
	enemy.cfg = enemy.cfg.duplicate(true)
	enemy.cfg["name"] = String(espec.get("name", "对手"))
	var tint: Color = espec.get("tint", Color.WHITE)
	enemy.anim.self_modulate = tint
	enemy_max_hp = float(espec.get("hp", 80.0))
	enemy_tag = String(espec.get("tag", ""))
	enemy.visible = false

	world.fight_active = false
	world._clear_projectiles()
	world.hit_log.clear()
	_log_idx = 0
	_goal_count = 0
	_goal_done = false
	_done_t = 0.0
	_pending_clear = false
	_reset_ai_state()
	_reset_auto_state()
	_touches.clear()
	touch_stick_vec = Vector2.ZERO
	_pad_used = false
	for n in ["a", "b", "c", "d"]:
		touch_btn_down[n] = false
	world.inputs[0].clear()
	world.inputs[1].clear()
	# 新的一课 / 新的一关从键盘输入开始；触控只在按住屏幕控件期间接管
	world.inputs[0].touch_active = _auto

	_place_fighters()
	state = St.PROMPT
	_auto_prompt_t = 0.0
	hud.reset_prompt()
	_schedule_shot("L%d_prompt" % (idx + 1), 0.45)
	print("[play] lesson %d/%d prompt id=%s title=%s" % [idx + 1, lessons.size(),
		String(lesson.get("id", "")), String(lesson.get("title", ""))])


func _place_fighters() -> void:
	var gap := float(lesson.get("gap", 140.0))
	var px := STAGE_CX - gap * 0.5
	var ex := STAGE_CX + gap * 0.5
	player.reset(Vector2(px, world.stage.ground_at(px)), 1)
	enemy.reset(Vector2(ex, world.stage.ground_at(ex)), -1)
	enemy.hp = enemy_max_hp
	_apply_energy()
	player.input.clear()
	enemy.input.clear()
	cam.snap()


func _apply_energy() -> void:
	match String(lesson.get("energy", "")):
		"full":
			player.energy = Fighter.MAX_ENERGY
		"min30":
			player.energy = Fighter.MAX_ENERGY
		_:
			player.energy = 0.0


func _reset_ai_state() -> void:
	_ai_step = 0
	_ai_t = 0.0
	_boss_ai = AIController.new()
	_boss_rest = false
	var espec: Dictionary = lesson.get("enemy", {})
	var cyc: Array = espec.get("boss_cycle", [1.5, 1.0])
	_boss_active_t = float(cyc[0])
	_boss_rest_t = float(cyc[1])
	if String(espec.get("ai", "")) == "boss":
		_ai_t = _boss_active_t
	else:
		_ai_t = 0.0


func _reset_auto_state() -> void:
	_auto_key = ""
	_auto_steps = []
	_auto_step = 0
	_auto_st = 0.0


func _on_capsule_click() -> void:
	if state != St.PROMPT:
		return
	state = St.DOCK
	Sfx.play("select", -6.0)
	hud.dock_capsule(_begin_battle)
	print("[play] capsule click → dock")


func _begin_battle() -> void:
	if state != St.DOCK:
		return
	state = St.BATTLE
	enemy.visible = true
	world.spawn_dust(enemy.position)
	Sfx.play("round", -6.0)
	_reset_ai_state()
	world.hit_log.clear()
	_log_idx = 0
	_goal_count = 0
	_goal_done = false
	_apply_energy()
	_reset_auto_state()
	world.fight_active = true
	_schedule_shot("L%d_battle" % (lesson_idx + 1), 0.45)
	print("[play] battle start lesson=%d id=%s enemy=%s hp=%.0f" % [lesson_idx + 1,
		String(lesson.get("id", "")), String(lesson.get("enemy", {}).get("name", "")), enemy_max_hp])


func _next_lesson() -> void:
	if lesson_idx + 1 >= lessons.size():
		_stage_clear()
		return
	_start_lesson(lesson_idx + 1)


func _retry_lesson() -> void:
	print("[play] player KO → retry lesson id=%s" % String(lesson.get("id", "")))
	Sfx.play("ko", -6.0)
	world.fight_active = false
	world._clear_projectiles()
	world.hit_log.clear()
	_log_idx = 0
	_goal_count = 0
	_goal_done = false
	_place_fighters()
	enemy.visible = true
	_apply_energy()
	_reset_ai_state()
	_reset_auto_state()
	world.fight_active = true
	hud.set_toast("被击倒了！再来一次", Color("ff8a5c"))


# ------------------------------------------------------------ 主循环
func _physics_process(delta: float) -> void:
	_t += delta
	_frames += 1
	if _max_frames > 0 and _frames > _max_frames:
		print("[play] frames limit reached (%d), quit" % _frames)
		get_tree().quit()
		return
	match state:
		St.PROMPT:
			if _auto:
				_auto_prompt_t += delta
				if _auto_prompt_t >= 0.40:
					_on_capsule_click()
		St.BATTLE:
			if not _auto:
				_apply_touch_inputs()
			_battle_tick(delta)
		St.DONE:
			_done_t -= delta
			if _done_t <= 0.0:
				if _pending_clear:
					_stage_clear()
				else:
					_next_lesson()


func _process(delta: float) -> void:
	if not _pending_shots.is_empty():
		for s in _pending_shots:
			s["t"] = float(s["t"]) - delta
		while not _pending_shots.is_empty() and float(_pending_shots[0]["t"]) <= 0.0:
			var s2: Dictionary = _pending_shots.pop_front()
			_capture(String(s2["name"]))
	if state == St.CLEAR and _auto:
		_auto_done_t += delta
		if _auto_done_t >= 1.3:
			_auto_after_clear()


func _battle_tick(delta: float) -> void:
	# 能量管理：满能量课保证随时能按 C；反向搓招课气弹要 30 能量
	match String(lesson.get("energy", "")):
		"full":
			if not _goal_done:
				player.energy = Fighter.MAX_ENERGY
		"min30":
			if not _goal_done and player.energy < 30.0 and player.state != Fighter.S.ATTACK:
				player.energy = Fighter.MAX_ENERGY

	# COUNTER 课：把这一课里敌人的下段重踢前摇拉长（attack 是 _start_attack 里 duplicate 的副本）
	if bool(lesson.get("slow_windup", false)) and enemy.state == Fighter.S.ATTACK:
		var atk: Dictionary = enemy.attack
		if not atk.is_empty() and not bool(atk.get("_tut_slow", false)):
			atk["a0"] = maxf(float(atk.get("a0", 0.1)), 0.55)
			atk["dur"] = maxf(float(atk.get("dur", 0.5)), 1.15)
			atk["_tut_slow"] = true

	_enemy_think(delta)

	# 读命中日志 → 推进教学目标
	while _log_idx < world.hit_log.size():
		var e: Dictionary = world.hit_log[_log_idx]
		_log_idx += 1
		_on_hit_entry(e)

	# 自动测试脚本
	if _auto:
		_auto_drive(delta)

	# 目标达成？
	if _check_goal():
		_on_goal_reached()
		return
	# 玩家被击倒 → 重开本课
	if player.hp <= 0.0 and not _goal_done:
		_retry_lesson()


func _check_goal() -> bool:
	var g: Dictionary = lesson.get("goal", {})
	if String(g.get("type", "")) == "defeat":
		return enemy.hp <= 0.0
	return _goal_count >= int(g.get("count", 1))


func _on_hit_entry(e: Dictionary) -> void:
	if _goal_done:
		return
	var g: Dictionary = lesson.get("goal", {})
	var gt := String(g.get("type", ""))
	var atk_id := int(e["attacker"])
	var res := String(e["res"])
	if gt == "block":
		if atk_id != 1 or res != "block":
			return
		if bool(g.get("crouch", false)) != bool(e["def_crouch"]):
			return
		_goal_count += 1
		print("[play] goal progress block %d/%d crouch=%s" % [_goal_count, int(g.get("count", 1)), str(e["def_crouch"])])
		return
	if atk_id != 0:
		return
	match gt:
		"hit":
			if res == "block" or res == "none":
				return
			if String(e["name"]) != String(g.get("name", "")):
				return
			if int(e["combo"]) < int(g.get("min_combo", 1)):
				return
			_goal_count += 1
			print("[play] goal progress hit name=%s combo=%d res=%s count=%d/%d" % [
				String(e["name"]), int(e["combo"]), res, _goal_count, int(g.get("count", 1))])
		"counter":
			if res != "counter":
				return
			_goal_count += 1
			print("[play] goal progress counter name=%s count=%d/%d" % [String(e["name"]), _goal_count, int(g.get("count", 1))])


func _on_goal_reached() -> void:
	if _goal_done:
		return
	_goal_done = true
	var g: Dictionary = lesson.get("goal", {})
	world.fight_active = false
	if String(g.get("type", "")) == "defeat":
		state = St.DONE
		_pending_clear = true
		_done_t = 1.15
		Sfx.play("ko", -3.0)
		hud.set_toast("击败 Boss「%s」！" % String(lesson.get("enemy", {}).get("name", "")), Color("ffd24a"))
		print("[play] boss defeated lesson=%d id=%s time=%.1f" % [lesson_idx + 1, String(lesson.get("id", "")), _t])
	else:
		state = St.DONE
		_pending_clear = false
		_done_t = 1.05
		Sfx.play("win", -6.0)
		hud.flash_done()
		hud.set_toast("✔ 掌握：%s" % String(lesson.get("title", "")), Color("7be495"))
		print("[play] lesson clear idx=%d id=%s time=%.1f" % [lesson_idx + 1, String(lesson.get("id", "")), _t])
		_schedule_shot("L%d_done" % (lesson_idx + 1), 0.30)


func _stage_clear() -> void:
	state = St.CLEAR
	world.fight_active = false
	_auto_done_t = 0.0
	Campaign.mark_cleared(stage_id)
	Sfx.play("win", -3.0)
	hud.show_result()
	_schedule_shot("clear", 0.8)
	print("[play] STAGE CLEAR stage=%s cleared=%d/%d unlocked=%s" % [stage_id, Campaign.cleared_count(),
		StageTreeData.total(), str(UnlockData.unlocked_fighters())])


func _exit_to_tree() -> void:
	print("[play] exit → stage tree")
	get_tree().change_scene_to_file(TREE_SCENE)


func _on_result_button(id: String) -> void:
	Sfx.play("select", -8.0)
	match id:
		"next":
			var ids := StageTreeData.ids()
			var i := ids.find(stage_id)
			if i >= 0 and i + 1 < ids.size():
				var nid := String(ids[i + 1])
				Campaign.begin_stage(nid)
				get_tree().change_scene_to_file(PLAY_SCENE)
		"replay":
			get_tree().reload_current_scene()
		_:
			_exit_to_tree()


# ------------------------------------------------------------ 敌人 AI（写 inputs[1]）
func _enemy_think(delta: float) -> void:
	var inp: PlayerInput = world.inputs[1]
	inp.move_x = 0.0
	inp.up = false
	inp.down = false
	inp.a = false
	inp.b = false
	inp.c = false
	inp.d = false
	if not world.fight_active:
		return
	var espec: Dictionary = lesson.get("enemy", {})
	# 不在出招 / 硬直里时自动面向玩家（站防时朝向错了防御无效）
	if enemy.state != Fighter.S.ATTACK and enemy.state != Fighter.S.HIT and enemy.state != Fighter.S.LAUNCH \
			and enemy.state != Fighter.S.KO and absf(player.position.x - enemy.position.x) > 4.0:
		enemy.facing = 1 if player.position.x > enemy.position.x else -1
	match String(espec.get("ai", "dummy")):
		"dummy":
			pass
		"guard_stand":
			inp.d = true
		"guard_crouch":
			inp.d = true
			inp.down = true
		"puncher":
			_think_puncher(delta, inp, espec)
		"telegraph":
			_think_telegraph(delta, inp, espec)
		"boss":
			_think_boss(delta, inp)


## 朝玩家走，直到距离 ≤ target_gap；已到位返回 true
func _approach(inp: PlayerInput, target_gap: float) -> bool:
	var dx := player.position.x - enemy.position.x
	if absf(dx) <= target_gap:
		return true
	inp.move_x = signf(dx)
	return false


func _think_puncher(delta: float, inp: PlayerInput, espec: Dictionary) -> void:
	_ai_t += delta
	match _ai_step:
		0:
			if _approach(inp, 94.0):
				_ai_step = 1
				_ai_t = 0.0
		1:
			if enemy.state != Fighter.S.ATTACK:
				if absf(player.position.x - enemy.position.x) > 125.0:
					_ai_step = 0
					_ai_t = 0.0
				elif _ai_t >= float(espec.get("interval", 1.2)):
					_ai_step = 2
					_ai_t = 0.0
		2:
			inp.b = true
			if _ai_t >= 0.07:
				_ai_step = 3
				_ai_t = 0.0
		3:
			if _ai_t >= 0.45:
				_ai_step = 1
				_ai_t = 0.0


func _think_telegraph(delta: float, inp: PlayerInput, espec: Dictionary) -> void:
	_ai_t += delta
	match _ai_step:
		0:
			if _approach(inp, 86.0):
				_ai_step = 1
				_ai_t = 0.0
		1:
			if enemy.state != Fighter.S.ATTACK:
				if absf(player.position.x - enemy.position.x) > 140.0:
					_ai_step = 0
					_ai_t = 0.0
				elif _ai_t >= float(espec.get("interval", 1.5)):
					_ai_step = 2
					_ai_t = 0.0
		2:
			inp.down = true
			inp.b = true
			if _ai_t >= 0.07:
				_ai_step = 3
				_ai_t = 0.0
		3:
			if _ai_t >= 0.40:
				_ai_step = 1
				_ai_t = 0.0


func _drop_through(f: Fighter) -> void:
	f.drop_time = 0.30
	f.on_floor = false
	f.on_oneway = false
	f.vel.y = 80.0
	f._set_state(Fighter.S.JUMP)


func _think_boss(delta: float, inp: PlayerInput) -> void:
	# 教学关防卡死：Boss 被击飞到高处平台后，主动回到玩家所在的地面
	if enemy.on_floor and enemy.position.y < player.position.y - 24.0 \
			and enemy.state != Fighter.S.ATTACK and enemy.state != Fighter.S.HIT \
			and enemy.state != Fighter.S.LAUNCH and enemy.state != Fighter.S.KO:
		if enemy.on_oneway:
			_drop_through(enemy)
		else:
			var dirx := signf(player.position.x - enemy.position.x)
			if absf(player.position.x - enemy.position.x) < 30.0:
				dirx = -1.0 if enemy.position.x > 960.0 else 1.0
			inp.move_x = dirx
		return
	_ai_t -= delta
	if _boss_rest:
		if _ai_t <= 0.0:
			_boss_rest = false
			_ai_t = _boss_active_t
		return
	if _ai_t <= 0.0:
		_boss_rest = true
		_ai_t = _boss_rest_t
		return
	if _boss_ai == null:
		_boss_ai = AIController.new()
	_boss_ai.think(delta, enemy, player, inp)


# ------------------------------------------------------------ 触控 / 键盘 UI
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var tp: Vector2 = _to_design(event.position)
		if event.pressed:
			_touch_down(int(event.index), tp)
		else:
			_touch_up(int(event.index))
	elif event is InputEventScreenDrag:
		var dp: Vector2 = _to_design(event.position)
		_touch_drag(int(event.index), dp)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if state != St.CLEAR:
					_exit_to_tree()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if state == St.PROMPT:
					_on_capsule_click()


func _touch_down(idx: int, dp: Vector2) -> void:
	if state == St.CLEAR:
		for b in hud.result_buttons():
			var br: Rect2 = b["rect"]
			if br.has_point(dp):
				_touches[idx] = "ui"
				_on_result_button(String(b["id"]))
				return
	if state == St.PROMPT:
		if hud.capsule_rect().has_point(dp):
			_touches[idx] = "ui"
			_on_capsule_click()
			return
	if state != St.CLEAR and hud.back_rect().has_point(dp):
		_touches[idx] = "ui"
		_exit_to_tree()
		return
	if state != St.BATTLE:
		return
	for n in ["a", "b", "c", "d"]:
		if dp.distance_to(BTN_CENTER + BTN_OFFSETS[n]) <= BTN_HIT_RADIUS:
			_touches[idx] = n
			_set_btn_touch(n, true)
			return
	if dp.distance_to(JOY_CENTER) <= JOY_RADIUS + 30.0:
		_touches[idx] = "joy"
		_pad_used = true
		_begin_pad()
		_stick_from_dp(dp)
		return


func _touch_drag(idx: int, dp: Vector2) -> void:
	if String(_touches.get(idx, "")) == "joy":
		_stick_from_dp(dp)


func _touch_up(idx: int) -> void:
	var tgt := String(_touches.get(idx, ""))
	_touches.erase(idx)
	if tgt == "joy":
		touch_stick_vec = Vector2.ZERO
	elif tgt in ["a", "b", "c", "d"]:
		_set_btn_touch(tgt, false)


func _stick_from_dp(dp: Vector2) -> void:
	var v := dp - JOY_CENTER
	if v.length() > JOY_RADIUS:
		v = v.normalized() * JOY_RADIUS
	touch_stick_vec = v / JOY_RADIUS


func _begin_pad() -> void:
	_pad_used = true
	if world != null and world.inputs.size() > 0:
		world.inputs[0].touch_active = true


func _set_btn_touch(n: String, v: bool) -> void:
	touch_btn_down[n] = v
	if world == null:
		return
	var inp: PlayerInput = world.inputs[0]
	if v:
		_begin_pad()
	inp.set_btn(n, v)
	if v:
		inp.tap(n)


## 是否有手指正按在摇杆 / A/B/C/D 上（松开后要把控制权还给键盘）
func _touch_control_held() -> bool:
	for idx in _touches:
		var tgt := String(_touches[idx])
		if tgt == "joy" or tgt in ["a", "b", "c", "d"]:
			return true
	return false


func _apply_touch_inputs() -> void:
	var inp: PlayerInput = world.inputs[0]
	# 只有触控真正按住时才屏蔽键盘；松开后 touch_active 必须恢复 false，
	# 否则 FightWorld._apply_keyboard() 会一直跳过键盘轮询，键盘再也无法操控。
	if not _pad_used or not _touch_control_held():
		inp.touch_active = false
		return
	inp.touch_active = true
	inp.move_x = clampf(touch_stick_vec.x, -1.0, 1.0)
	if absf(inp.move_x) < 0.22:
		inp.move_x = 0.0
	inp.up = touch_stick_vec.y < -0.45
	inp.down = touch_stick_vec.y > 0.45
	inp.a = bool(touch_btn_down["a"])
	inp.b = bool(touch_btn_down["b"])
	inp.c = bool(touch_btn_down["c"])
	inp.d = bool(touch_btn_down["d"])


# ------------------------------------------------------------ 自动测试脚本
func _auto_drive(delta: float) -> void:
	if not _auto:
		return
	_auto_st += delta
	var key := "%s/%s" % [stage_id, String(lesson.get("id", ""))]
	if _auto_key != key:
		_auto_key = key
		_auto_steps = _auto_plan()
		_auto_step = 0
		_auto_st = 0.0
	var inp: PlayerInput = world.inputs[0]
	inp.touch_active = true
	inp.move_x = 0.0
	inp.up = false
	inp.down = false
	inp.a = false
	inp.b = false
	inp.c = false
	inp.d = false
	# 保活：Boss 战自动测试不让玩家被打死
	if String(lesson.get("kind", "")) == "boss" and player.hp < 55.0:
		player.hp = Fighter.MAX_HP

	var guard := 0
	while _auto_step < _auto_steps.size() and guard < 12:
		guard += 1
		var step: Dictionary = _auto_steps[_auto_step]
		if step.has("approach"):
			var target := float(step["approach"])
			var dx := enemy.position.x - player.position.x
			if absf(dx) > target and _auto_st < 2.2:
				inp.move_x = signf(dx)
				return
			_auto_step += 1
			_auto_st = 0.0
			continue
		if step.has("pulse_boss"):
			var dx2 := enemy.position.x - player.position.x
			var dist2 := absf(dx2)
			var toward := signf(dx2)
			# 自动测试也可能被击飞到平台上：自己走下来 / 穿下单向台
			if player.on_floor and player.position.y < enemy.position.y - 24.0:
				if player.on_oneway:
					_drop_through(player)
				else:
					inp.move_x = (-1.0 if player.position.x > 960.0 else 1.0) if absf(dx2) < 30.0 else toward
				return
			if _dbg_log and int(_auto_st * 60.0) % 30 == 0:
				print("[play-dbg] t=%.2f dx=%.0f p.x=%.0f e.x=%.0f p.st=%d/%.2f(%s,f%d) p.hp=%.0f e.st=%d/%.2f(%s,f%d) e.hp=%.0f hs=%.2f proj=%d inp_a=%s inp_dn=%s" % [
					_auto_st, dx2, player.position.x, enemy.position.x, player.state, player.state_time, String(player.attack.get("name", "-")),
					player.facing, player.hp, enemy.state, enemy.state_time, String(enemy.attack.get("name", "-")), enemy.facing, enemy.hp,
					world.hitstop, world.projectiles.size(), str(inp.a), str(inp.down)])
			if dist2 > 84.0:
				inp.move_x = toward
			elif enemy.state == Fighter.S.BLOCK and enemy.on_floor and enemy.crouching:
				# 蹲防 → 升龙拳（上段）破防：↓、↓→、→+A
				var up_ph := fmod(_auto_st, 0.62)
				if up_ph < 0.12:
					inp.down = true
				elif up_ph < 0.22:
					inp.down = true
					inp.move_x = toward
				elif up_ph < 0.34:
					inp.move_x = toward
					inp.a = true
				else:
					inp.a = int(_auto_st / 0.085) % 2 == 0
			elif enemy.state == Fighter.S.BLOCK and enemy.on_floor:
				# 站防 → 下段扫堂腿（↓ + A）破防
				var sw_ph := fmod(_auto_st, 0.40)
				if sw_ph < 0.12:
					inp.down = true
				elif sw_ph < 0.24:
					inp.down = true
					inp.a = true
				else:
					inp.a = int(_auto_st / 0.085) % 2 == 0
			else:
				inp.a = int(_auto_st / 0.085) % 2 == 0
			if _auto_st > 46.0:
				print("[play] AUTO TIMEOUT boss lesson=%s enemy_hp=%.0f" % [key, enemy.hp])
				_auto_step += 1
				_auto_st = 0.0
			return
		if step.has("counter_loop"):
			if enemy.state == Fighter.S.ATTACK and enemy.state_time < 0.28:
				inp.a = int(_auto_st / 0.09) % 2 == 0
			if _auto_st > 20.0:
				print("[play] AUTO TIMEOUT counter lesson=%s enemy_hp=%.0f" % [key, enemy.hp])
				_auto_step += 1
				_auto_st = 0.0
			return
		if _auto_st < float(step.get("t", 0.0)):
			if bool(step.get("mx_toward", false)):
				inp.move_x = signf(enemy.position.x - player.position.x)
			else:
				inp.move_x = float(step.get("mx", 0.0))
			inp.down = bool(step.get("down", false))
			inp.up = bool(step.get("up", false))
			inp.a = bool(step.get("a", false))
			inp.b = bool(step.get("b", false))
			inp.c = bool(step.get("c", false))
			inp.d = bool(step.get("d", false))
			return
		_auto_step += 1
		_auto_st = 0.0
	if _auto_st > 8.0 and not _goal_done:
		print("[play] AUTO PLAN ENDED without goal lesson=%s id=%s enemy_hp=%.0f p.x=%.0f p.face=%d e.x=%.0f p.atk=%s p.state=%d" % [key,
		String(lesson.get("id", "")), enemy.hp, player.position.x, player.facing, enemy.position.x, String(player.attack.get("name", "-")), player.state])
		_auto_st = -900.0


func _auto_plan() -> Array:
	match String(lesson.get("id", "")):
		"r_light3":
			return [{"approach": 78.0},
				{"t": 0.07, "a": true}, {"t": 0.09},
				{"t": 0.07, "a": true}, {"t": 0.09},
				{"t": 0.07, "a": true}, {"t": 1.0}]
		"r_heavy":
			return [{"approach": 82.0}, {"t": 0.07, "b": true}, {"t": 0.9}]
		"r_sweep":
			return [{"approach": 88.0}, {"t": 0.12, "down": true},
				{"t": 0.08, "down": true, "a": true}, {"t": 0.9}]
		"r_upper":
			return [{"approach": 74.0}, {"t": 0.10, "down": true},
				{"t": 0.08, "down": true, "mx": 1.0},
				{"t": 0.08, "mx": 1.0, "a": true}, {"t": 1.0}]
		"r_boss":
			return [{"approach": 80.0}, {"pulse_boss": true}]
		"c_cancel":
			return [{"approach": 78.0}, {"t": 0.07, "a": true}, {"t": 0.06},
				{"t": 0.07, "b": true}, {"t": 0.9}]
		"c_guard":
			return [{"t": 30.0, "down": true, "d": true}, {"t": 0.5}]
		"c_lowheavy":
			return [{"approach": 88.0}, {"t": 0.12, "down": true},
				{"t": 0.07, "down": true, "b": true}, {"t": 0.9}]
		"c_spin":
			return [{"approach": 96.0}, {"t": 0.10, "down": true},
				{"t": 0.08, "down": true, "mx": 1.0},
				{"t": 0.08, "mx": 1.0, "b": true}, {"t": 1.1}]
		"c_qwave":
			return [{"t": 0.06, "mx": -1.0}, {"t": 0.06}, {"t": 0.10, "down": true},
				{"t": 0.09, "down": true, "mx": 1.0},
				{"t": 0.08, "mx": 1.0, "a": true}, {"t": 1.3}]
		"c_special":
			return [{"t": 0.08, "c": true}, {"t": 1.5}]
		"c_boss":
			return [{"approach": 80.0}, {"pulse_boss": true}]
		"b_air":
			return [{"approach": 96.0}, {"t": 0.08, "up": true, "mx": 1.0},
				{"t": 0.16, "mx": 1.0}, {"t": 0.08, "mx": 1.0, "a": true}, {"t": 0.9}]
		"b_airheavy":
			return [{"approach": 140.0}, {"t": 0.08, "up": true, "mx": 1.0},
				{"t": 0.16, "mx": 1.0}, {"t": 0.08, "mx": 1.0, "b": true}, {"t": 1.0}]
		"b_dashkick":
			return [{"t": 0.06, "mx": -1.0}, {"t": 0.06}, {"t": 0.10, "down": true},
				{"t": 0.09, "down": true, "mx": 1.0},
				{"t": 0.08, "mx": 1.0, "b": true}, {"t": 1.0}]
		"b_counter":
			return [{"counter_loop": true}]
		"b_boss":
			return [{"approach": 80.0}, {"pulse_boss": true}]
	return []


func _auto_after_clear() -> void:
	if state != St.CLEAR:
		return
	_auto_done_t = -900.0
	if _auto_all:
		var ids := StageTreeData.ids()
		var i := ids.find(stage_id)
		if i >= 0 and i + 1 < ids.size():
			var nid := String(ids[i + 1])
			Campaign.begin_stage(nid)
			print("[play] auto → next stage=%s" % nid)
			get_tree().change_scene_to_file(PLAY_SCENE)
			return
	print("[play] auto finished stage=%s cleared_count=%d" % [stage_id, Campaign.cleared_count()])
	get_tree().quit()


# ------------------------------------------------------------ 截图
func _schedule_shot(tag: String, delay: float) -> void:
	if _shot_dir.is_empty():
		return
	if _shots_taken.has(tag):
		return
	_shots_taken[tag] = true
	_pending_shots.append({"t": maxf(delay, 0.05), "name": "play_%s_%s.png" % [stage_id, tag]})


func _capture(fname: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		print("[play] screenshot failed (no image) ", fname)
		return
	var path := _shot_dir.path_join(fname)
	img.save_png(path)
	print("[play] saved screenshot ", path)