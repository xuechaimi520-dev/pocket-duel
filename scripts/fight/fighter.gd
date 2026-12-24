class_name Fighter
extends Node2D
## 角色：状态机 + 招式表 + 搓招指令 + 受击处理 + 平台碰撞。位置原点在脚底，默认朝右（facing = 1）。
##
## 招式系统要点：
##   1. 每次出招都把招式动画从第 0 帧重新播放（第 0 帧是前摇，持续到出手时刻 a0，之后各帧铺满剩余时间）。
##   2. 搓招：记录最近 0.45 秒的方向（相对朝向），按下 A / B 时匹配 ↓→ / ↓← 指令；斜向可以跳过。
##   3. 克制：防御分站立 / 下蹲两段——站立挡中上段、被下段打穿；下蹲挡中下段、被上段打穿；
##      抢在对手出招前摇里命中 = COUNTER（额外伤害）；轻击出手快可以打断慢招。
##   4. 连招：对手处于硬直中继续命中会累计连击数，伤害按连击递减。
##   5. 朝向由最近一次水平摇杆 / 方向键输入决定：推哪边就面向哪边，**所有招式都朝最后推的方向打出**
##      （出招前先按摇杆定朝向，连段取消时也能重新瞄准；受击 / 浮空 / KO 期间锁定）。
##      搓招指令里的"前 / 后"按**按下 ↓ 那一刻的朝向**解释，所以 ↓+前 / ↓+后 在任意朝向下都搓得出来。
##      按住防御时自动面向对手（否则背对对手时防御无效）。
##      图集里"朝左画"的帧（config 的 flip_frames，奶蛙的 17 号高位重踢）显示时翻转方向与朝向相反，
##      所以画面上的招式也永远朝摇杆方向。

enum S { IDLE, RUN, JUMP, CROUCH, ATTACK, BLOCK, HIT, LAUNCH, KO, WIN }

const MOVE_SPEED := 300.0
const JUMP_V := 820.0
const GRAVITY := 2100.0
const MAX_HP := 100.0
const MAX_ENERGY := 100.0
## 平台碰撞用的半宽（比受击框窄，避免卡在台阶边上）
const COL_W := 16.0
## 搓招指令的有效时间窗（秒）
const MOTION_WINDOW := 0.45
## 浮空后多久之内无敌（防止无限连）
const JUGGLE_INVULN := 0.22

## 招式表：dur 总时长，a0 出手时刻，reach 为朝右时的本地判定框（x 向前，y 向上为负）
##   height: "high" 上段 / "mid" 中段 / "low" 下段（决定能破哪种防御）
##   next + chain: 轻击连段；alt: 连段中按另一个键的派生
##   multi + gap: 多段命中；advance: 出手时向前突进；rise: 出手时升空
##   proj + cost + pdmg: 飞行道具
const MOVES := {
	"throw": {"anim":"heavy", "name":"背投", "dur":0.62, "a0":0.14, "dmg":13.0, "kb":360.0,
		"reach":Rect2(6,-82,49,68), "height":"throw", "launch":true, "heavy":true, "stop":0.115},
	"light1": {"anim": "light1", "name": "轻拳", "dur": 0.24, "a0": 0.06, "dmg": 5.0, "kb": 150.0,
		"stop": 0.05, "reach": Rect2(12, -100, 64, 28), "height": "mid", "next": "light2", "chain": 0.12,
		"alt": "heavy"},
	"light2": {"anim": "light2", "name": "连拳", "dur": 0.22, "a0": 0.05, "dmg": 5.0, "kb": 170.0,
		"stop": 0.05, "reach": Rect2(12, -104, 66, 28), "height": "mid", "next": "light3", "chain": 0.12,
		"alt": "heavy"},
	"light3": {"anim": "light3", "name": "连踢", "dur": 0.34, "a0": 0.06, "dmg": 8.0, "kb": 340.0,
		"stop": 0.08, "reach": Rect2(12, -86, 78, 46), "height": "mid", "launch": true},
	"heavy": {"anim": "heavy", "name": "重踢", "dur": 0.50, "a0": 0.12, "dmg": 14.0, "kb": 480.0,
		"stop": 0.11, "reach": Rect2(12, -116, 86, 62), "height": "mid", "launch": true, "heavy": true},
	"sweep": {"anim": "sweep", "name": "扫堂腿", "dur": 0.46, "a0": 0.10, "dmg": 9.0, "kb": 240.0,
		"stop": 0.07, "reach": Rect2(10, -46, 86, 40), "height": "low", "low": true, "launch": true,
		"chain": 0.24},
	"lowheavy": {"anim": "sweep", "name": "下段重踢", "dur": 0.58, "a0": 0.16, "dmg": 13.0, "kb": 320.0,
		"stop": 0.09, "reach": Rect2(10, -52, 94, 44), "height": "low", "low": true, "launch": true,
		"heavy": true, "chain": 0.30},
	"air": {"anim": "air", "name": "空中飞踢", "dur": 0.30, "a0": 0.05, "dmg": 8.0, "kb": 260.0,
		"stop": 0.06, "reach": Rect2(8, -84, 70, 234), "height": "high", "air": true},
	"airheavy": {"anim": "air", "name": "空中重踢", "dur": 0.36, "a0": 0.08, "dmg": 12.0, "kb": 380.0,
		"stop": 0.08, "reach": Rect2(8, -90, 76, 240), "height": "high", "air": true, "launch": true,
		"heavy": true},
	"upper": {"anim": "upper", "name": "升龙拳", "dur": 0.62, "a0": 0.10, "dmg": 13.0, "kb": 300.0,
		"stop": 0.09, "reach": Rect2(8, -150, 58, 96), "height": "high", "launch": true, "heavy": true,
		"rise": true},
	"spin": {"anim": "spin", "name": "旋风腿", "dur": 0.74, "a0": 0.14, "dmg": 5.0, "kb": 210.0,
		"stop": 0.04, "reach": Rect2(-10, -112, 112, 72), "height": "mid", "multi": 3, "gap": 0.12,
		"advance": 240.0},
	"dashkick": {"anim": "dashkick", "name": "突进踢", "dur": 0.60, "a0": 0.12, "dmg": 12.0, "kb": 420.0,
		"stop": 0.08, "reach": Rect2(12, -100, 90, 56), "height": "mid", "launch": true, "heavy": true,
		"advance": 520.0},
	"qwave": {"anim": "cast", "name": "气弹", "dur": 0.50, "a0": 0.16, "dmg": 0.0, "kb": 0.0,
		"stop": 0.0, "proj": true, "cost": 30.0, "pdmg": 10.0, "pkb": 300.0},
	"special": {"anim": "special", "name": "必杀", "dur": 0.55, "a0": 0.16, "dmg": 0.0, "kb": 0.0,
		"stop": 0.0, "proj": true, "cost": 100.0, "pdmg": 18.0, "pkb": 420.0},
}

## 图集里没有专用帧时的回退顺序（其他角色没有 dashkick / cast / fall / crouchblock）
const ANIM_FALLBACK := {
	"dashkick": ["heavy"],
	"cast": ["special"],
	"fall": ["jump"],
	"crouchblock": ["block"],
}

var player_index := 0
var char_id := ""
var cfg: Dictionary = {}
var facing := 1
var hp := MAX_HP
var energy := 0.0
var state: int = S.IDLE
var state_time := 0.0
var vel := Vector2.ZERO
var on_floor := true
var on_oneway := false
var drop_time := 0.0
var crouching := false
var input: PlayerInput
var opponent: Fighter
var world: FightWorld
var anim: AnimatedSprite2D
var attack: Dictionary = {}
var attack_hit := false
var projectile_alive := false
var flash := 0.0
var hit_stun := 0.26
## 连击 / 招式名 / COUNTER 提示（HUD 用）
var combo := 0
var combo_dmg := 0.0
var combo_timer := 0.0
var move_name := ""
var move_timer := 0.0
var counter_timer := 0.0
var _win_shown := false
var _hits_done := 0
var _fired := false
var _last_frame := -1
var _dir_hist: Array = []
## 当前招式实际使用的动画名（按图集回退后）
var _atk_anim := ""
## 搓招参考朝向：按下 ↓ 的那一刻角色面向哪边，指令里的"前 / 后"就按哪边解释（0 = 没有搓招窗口）
var _ref_facing := 0
var parry_time := 0.0
var parry_lock := 0.0
var parry_flash := 0.0
var dash_time := 0.0
var dash_lock := 0.0
var tap_dir := 0
var tap_left := 0.0
var dash_dir := 0
var burn_ready := false

func move_speed() -> float:
	if char_id == "p2":
		return MOVE_SPEED * 1.14
	if char_id == "p5":
		return MOVE_SPEED * 1.10
	return MOVE_SPEED

# 先采集双方防御，再判定本帧命中。已在硬直或出招时不能抢防。
func prepare_guard(delta: float) -> void:
	parry_time = maxf(0.0, parry_time - delta)
	parry_lock = maxf(0.0, parry_lock - delta)
	parry_flash = maxf(0.0, parry_flash - delta)
	if state not in [S.IDLE, S.RUN, S.CROUCH, S.BLOCK] or not on_floor or not world.fight_active:
		parry_time = 0.0
		return
	if not (input.d or input.d_pressed) or input.a_pressed or input.b_pressed or input.c_pressed:
		parry_time = 0.0
		if state == S.BLOCK:
			_set_state(S.IDLE)
		return
	dash_time = 0.0
	_update_facing(input, true)
	crouching = input.down
	if state != S.BLOCK:
		_set_state(S.BLOCK)
	if input.d_pressed and parry_lock <= 0.0 and not world.tutorial_mode:
		parry_time = 0.12
		parry_lock = 0.56


func _check_dash(delta: float) -> void:
	dash_time = maxf(0.0, dash_time - delta)
	dash_lock = maxf(0.0, dash_lock - delta)
	tap_left = maxf(0.0, tap_left - delta)
	if world.tutorial_mode or not world.fight_active or not on_floor or state not in [S.IDLE, S.RUN] or input.down or input.d or input.up:
		dash_time = 0.0
		tap_left = 0.0
		return
	var direction := int(input.right_pressed) - int(input.left_pressed)
	if direction == 0:
		return
	if tap_left > 0.0 and tap_dir == direction and dash_lock <= 0.0:
		dash_dir = direction
		dash_time = 0.135
		dash_lock = 0.52 if char_id == "p2" else (0.60 if char_id == "p5" else 0.75)
		tap_left = 0.0
		world.spawn_dust(position)
	else:
		tap_left = 0.22
		tap_dir = direction



func _ready() -> void:
	if char_id == "":
		char_id = Roster.ORDER[player_index % Roster.ORDER.size()]
	anim = AnimatedSprite2D.new()
	add_child(anim)
	set_char(char_id)


## 切换角色：重装图集帧、缩放与脚底偏移
func set_char(cid: String) -> void:
	char_id = cid
	cfg = Roster.CHARS[cid]
	var sheet: Texture2D = load(cfg["sheet"])
	anim.sprite_frames = _build_frames(sheet, cfg["anims"])
	var s := float(cfg["scale"])
	anim.scale = Vector2(s, s)
	anim.offset = cfg["feet"]
	_play("idle", true)


func display_name() -> String:
	return String(cfg.get("name", char_id))


func _build_frames(sheet: Texture2D, map: Dictionary) -> SpriteFrames:
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	var fsize: Vector2i = cfg["frame"]
	var cols := int(cfg["cols"])
	for anim_name in map:
		var info: Dictionary = map[anim_name]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, info["fps"])
		sf.set_animation_loop(anim_name, info["loop"])
		for i in info["frames"]:
			var at := AtlasTexture.new()
			at.atlas = sheet
			var fi := int(i)
			var col: int = fi % cols
			var row: int = floori(float(fi) / float(cols))
			at.region = Rect2(col * fsize.x, row * fsize.y, fsize.x, fsize.y)
			sf.add_frame(anim_name, at)
	return sf


func reset(pos: Vector2, face: int) -> void:
	parry_time = 0.0
	parry_flash = 0.0
	parry_lock = 0.0
	dash_time = 0.0
	dash_lock = 0.0
	tap_left = 0.0
	burn_ready = false
	position = pos
	facing = face
	hp = MAX_HP
	energy = 0.0
	vel = Vector2.ZERO
	on_floor = true
	on_oneway = false
	drop_time = 0.0
	crouching = false
	projectile_alive = false
	flash = 0.0
	_win_shown = false
	attack = {}
	attack_hit = false
	combo = 0
	combo_dmg = 0.0
	combo_timer = 0.0
	move_name = ""
	move_timer = 0.0
	counter_timer = 0.0
	_dir_hist.clear()
	_ref_facing = 0
	_set_state(S.IDLE)


func invulnerable() -> bool:
	if hp <= 0.0 or state == S.KO or state == S.WIN:
		return true
	if state == S.LAUNCH and state_time < JUGGLE_INVULN:
		return true
	return false


func in_hitstun() -> bool:
	return state == S.HIT or state == S.LAUNCH


func hurtbox() -> Rect2:
	var h := float(cfg["crouch_h"]) if crouching else float(cfg["body_h"])
	var w := float(cfg["body_w"])
	return Rect2(position.x - w, position.y - h, w * 2.0, h)


func hitbox() -> Rect2:
	var r: Rect2 = attack["reach"]
	if facing > 0:
		return Rect2(position.x + r.position.x, position.y + r.position.y, r.size.x, r.size.y)
	return Rect2(position.x - r.position.x - r.size.x, position.y + r.position.y, r.size.x, r.size.y)


func step(delta: float) -> void:
	flash = maxf(0.0, flash - delta)
	combo_timer = maxf(0.0, combo_timer - delta)
	move_timer = maxf(0.0, move_timer - delta)
	counter_timer = maxf(0.0, counter_timer - delta)
	if combo_timer <= 0.0:
		combo = 0
		combo_dmg = 0.0
	if world.hitstop > 0.0:
		_refresh_visual()
		return
	state_time += delta
	drop_time = maxf(0.0, drop_time - delta)
	_record_dir()
	_check_dash(delta)
	var act := world.fight_active
	var inp := input

	if act and state != S.ATTACK and not invulnerable() \
			and (state == S.IDLE or state == S.RUN or state == S.JUMP or state == S.CROUCH or state == S.BLOCK):
		# 先按摇杆定朝向再出招：推摇杆和按攻击键在同一帧也能朝摇杆方向打出去
		_update_facing(inp, act)
		var mv := _pick_attack()
		if mv != "":
			_start_attack(mv)

	match state:
		S.IDLE, S.RUN, S.CROUCH, S.BLOCK:
			_ground_logic(inp, act, delta)
		S.JUMP:
			_air_logic(inp, act, delta)
		S.ATTACK:
			_attack_logic(inp, act, delta)
		S.HIT:
			vel.x = move_toward(vel.x, 0.0, 900.0 * delta)
			if state_time >= hit_stun:
				_set_state(S.IDLE if on_floor else S.JUMP)
		S.LAUNCH:
			if on_floor:
				vel.x = move_toward(vel.x, 0.0, 1400.0 * delta)
				if hp <= 0.0:
					_set_state(S.KO)
				elif state_time >= 0.45:
					_set_state(S.IDLE)
		S.KO, S.WIN:
			vel.x = move_toward(vel.x, 0.0, 1600.0 * delta)

	if not on_floor:
		vel.y += GRAVITY * delta
	_move(delta)
	_refresh_visual()


# ------------------------------------------------------------ 搓招指令
## 把当前方向按**屏幕方向**记进历史：5 中立 6 右 4 左 2 下 3 下右 1 下左 8 上 9 上右 7 上左。
## （记绝对方向：角色朝向随时跟着摇杆变，指令要按"按下 ↓ 时的朝向"来解释前 / 后）
func _record_dir() -> void:
	var d := 5
	var mx := input.move_x
	if input.down and mx > 0.4:
		d = 3
	elif input.down and mx < -0.4:
		d = 1
	elif input.down:
		d = 2
	elif input.up and mx > 0.4:
		d = 9
	elif input.up and mx < -0.4:
		d = 7
	elif input.up:
		d = 8
	elif mx > 0.4:
		d = 6
	elif mx < -0.4:
		d = 4
	# 搓招窗口：刚出现"下"时记下参考朝向；窗口过期（0.45 秒内没有再按过下）就清掉
	if d == 1 or d == 2 or d == 3:
		if _ref_facing == 0:
			_ref_facing = facing
	elif _ref_facing != 0 and not _down_in_window():
		_ref_facing = 0
	_dir_hist.append([world.time, d])
	while _dir_hist.size() > 0 and world.time - float(_dir_hist[0][0]) > 0.7:
		_dir_hist.pop_front()


## 搓招窗口内是否还有"下"的记录
func _down_in_window() -> bool:
	for e in _dir_hist:
		if world.time - float(e[0]) <= MOTION_WINDOW:
			var d := int(e[1])
			if d == 1 or d == 2 or d == 3:
				return true
	return false


## 屏幕方向 → 相对"按下 ↓ 时的朝向"的方向（参考朝右时，屏幕右就是前）
func _rel(d: int) -> int:
	if _ref_facing >= 0:
		return d
	match d:
		6: return 4
		4: return 6
		3: return 1
		1: return 3
		9: return 7
		7: return 9
	return d


## 指令里是否按顺序出现过 seq（允许中间夹别的方向）
func _match(seq: Array) -> bool:
	if _ref_facing == 0:
		return false
	var idx := 0
	for e in _dir_hist:
		if world.time - float(e[0]) > MOTION_WINDOW:
			continue
		if _rel(int(e[1])) == int(seq[idx]):
			idx += 1
			if idx >= seq.size():
				return true
	return false


## 搓招判定：斜向可以跳过（键盘 ↓ 直接滑到 → 也能搓出 ↓→）
func _motion(seq: Array) -> bool:
	if _match(seq):
		return true
	var plain: Array = []
	for s in seq:
		var d := int(s)
		if d == 1 or d == 3 or d == 7 or d == 9:
			continue
		plain.append(d)
	if plain.size() > 0 and plain.size() < seq.size():
		return _match(plain)
	return false


## 朝向由最近一次水平摇杆 / 方向键输入决定（不再自动面向对手）。
## 蹲着、跳着、刚按过 ↓ 都可以转身；出招 / 受击 / 浮空期间由状态机锁定。
func _stick_facing(inp: PlayerInput, act: bool) -> void:
	if not act or absf(inp.move_x) < 0.3:
		return
	facing = 1 if inp.move_x > 0.0 else -1


## 出招 / 移动前先定朝向：摇杆决定朝向；按住防御时自动面向对手（背对对手时防御无效）
func _update_facing(inp: PlayerInput, act: bool) -> void:
	if act and (inp.d or inp.d_pressed) and on_floor and opponent != null:
		facing = 1 if opponent.position.x >= position.x else -1
	else:
		_stick_facing(inp, act)


## 按键 → 指令招式名（没有匹配返回 ""）
func _command(btn: String) -> String:
	if not on_floor:
		return ""
	if btn == "a":
		if _motion([2, 3, 6]):
			return "upper"
		if _motion([2, 1, 4]) and energy >= float(MOVES["qwave"]["cost"]) and not projectile_alive:
			return "qwave"
	elif btn == "b":
		if _motion([2, 3, 6]):
			return "spin"
		if _motion([2, 1, 4]):
			return "dashkick"
	return ""


## 空闲时按键 → 招式名
func _pick_attack() -> String:
	var inp := input
	if not on_floor:
		if inp.a_pressed:
			return "air"
		if inp.b_pressed:
			return "airheavy"
		return ""
	if not world.tutorial_mode and ((inp.a_pressed and (inp.b or inp.b_pressed)) or (inp.b_pressed and inp.a)):
		return "throw"
	if inp.c_pressed and energy >= MAX_ENERGY and not projectile_alive:
		return "special"
	if inp.a_pressed:
		var c := _command("a")
		if c != "":
			return c
		return "sweep" if inp.down else "light1"
	if inp.b_pressed:
		var c2 := _command("b")
		if c2 != "":
			return c2
		return "lowheavy" if inp.down else "heavy"
	return ""


# ------------------------------------------------------------ 移动与碰撞
## 分轴移动 + 平台碰撞：实心块四面挡人，单向平台只在下落时接住（可从下方穿过、下+跳穿透）
func _move(delta: float) -> void:
	var solids: Array = world.stage.solids
	var oneways: Array = world.stage.oneways
	var h := float(cfg["crouch_h"]) if crouching else float(cfg["body_h"])

	# ---- 横向
	var nx := position.x + vel.x * delta
	for r in solids:
		if position.y > r.position.y + 1.0 and position.y - h < r.end.y:
			if nx + COL_W > r.position.x and nx - COL_W < r.end.x:
				if vel.x > 0.0:
					nx = minf(nx, r.position.x - COL_W)
				elif vel.x < 0.0:
					nx = maxf(nx, r.end.x + COL_W)
				else:
					if absf(position.x + COL_W - r.position.x) < absf(position.x - COL_W - r.end.x):
						nx = r.position.x - COL_W
					else:
						nx = r.end.x + COL_W
				vel.x = 0.0
	nx = clampf(nx, FightWorld.WALL, world.stage_width - FightWorld.WALL)
	position.x = nx

	# ---- 纵向
	var prev_y := position.y
	var ny := position.y + vel.y * delta
	var landed := false
	var landed_oneway := false
	if vel.y >= 0.0:
		for r in solids:
			if nx + COL_W > r.position.x and nx - COL_W < r.end.x:
				if prev_y <= r.position.y + 0.5 and ny >= r.position.y:
					ny = r.position.y
					landed = true
		if drop_time <= 0.0:
			for r in oneways:
				if nx + COL_W > r.position.x and nx - COL_W < r.end.x:
					if prev_y <= r.position.y + 0.5 and ny >= r.position.y:
						ny = r.position.y
						landed = true
						landed_oneway = true
		if ny >= 0.0:
			ny = 0.0
			landed = true
			landed_oneway = false
	else:
		for r in solids:
			if nx + COL_W > r.position.x and nx - COL_W < r.end.x:
				if prev_y - h >= r.end.y - 0.5 and ny - h < r.end.y:
					ny = r.end.y + h
					vel.y = 0.0
	position.y = ny
	on_oneway = landed_oneway
	if landed and not on_floor:
		on_floor = true
		vel.y = 0.0
		_on_land()
	elif not landed and on_floor and ny < -0.5:
		on_floor = false


func _ground_logic(inp: PlayerInput, act: bool, delta: float) -> void:
	_update_facing(inp, act)
	crouching = act and inp.down
	var mx := inp.move_x if act else 0.0
	if act and (inp.d or inp.d_pressed):
		vel.x = move_toward(vel.x, 0.0, 2400.0 * delta)
		if state != S.BLOCK:
			_set_state(S.BLOCK)
		return
	if act and inp.down and inp.up_pressed and on_oneway:
		drop_time = 0.28
		on_floor = false
		on_oneway = false
		crouching = false
		vel.y = 60.0
		_set_state(S.JUMP)
		return
	if dash_time > 0.0:
		vel.x = dash_dir * 860.0
		if state != S.RUN:
			_set_state(S.RUN)
		return
	if crouching:
		vel.x = move_toward(vel.x, 0.0, 60.0)
		if state != S.CROUCH:
			_set_state(S.CROUCH)
		return
	if act and (inp.up or inp.up_pressed) and on_floor:
		vel.y = -JUMP_V
		on_floor = false
		vel.x = mx * move_speed()
		_set_state(S.JUMP)
		Sfx.play("jump", -10.0)
		return
	if absf(mx) > 0.2:
		vel.x = move_toward(vel.x, mx * move_speed(), 3200.0 * delta)
		if state != S.RUN:
			_set_state(S.RUN)
	else:
		vel.x = move_toward(vel.x, 0.0, 2600.0 * delta)
		if state != S.IDLE:
			_set_state(S.IDLE)


func _air_logic(inp: PlayerInput, act: bool, delta: float) -> void:
	if act:
		vel.x = move_toward(vel.x, inp.move_x * move_speed(), 900.0 * delta)
		_update_facing(inp, act)


func _attack_logic(inp: PlayerInput, act: bool, delta: float) -> void:
	var t := state_time
	if on_floor:
		vel.x = move_toward(vel.x, 0.0, 1800.0 * delta)
	# 突进招式：出手阶段向前冲
	if attack.has("advance") and t >= float(attack["a0"]) * 0.5 and t <= float(attack["a0"]) + 0.14:
		vel.x = float(facing) * float(attack["advance"])

	if not _fired and t >= float(attack["a0"]):
		_fired = true
		if attack.has("proj"):
			var cost := float(attack.get("cost", 0.0))
			energy = maxf(0.0, energy - cost)
			world.spawn_projectile(self, attack)
			Sfx.play(str(cfg["special_sfx"]), -2.0)
		else:
			if attack.has("rise"):
				vel.y = -720.0
				on_floor = false
				Sfx.play("jump", -8.0)
			_hits_done = 0
	# 多段招式按间隔连续判定
	if not attack.has("proj"):
		var hits := int(attack.get("multi", 1))
		while _hits_done < hits and t >= float(attack["a0"]) + float(_hits_done) * float(attack.get("gap", 0.1)):
			_hits_done += 1
			world.try_hit(self, attack)

	# 连段 / 取消：命中后或过了取消窗口才能接下一招
	if act:
		var can_cancel: bool = attack_hit and attack.get("height") != "throw" and not attack.has("multi") and not attack.has("proj") and not attack.has("rise")
		if can_cancel:
			var nxt := ""
			if inp.a_pressed:
				nxt = _command("a")
				if nxt == "" and attack.has("next"):
					nxt = String(attack["next"])
			elif inp.b_pressed:
				nxt = _command("b")
				if nxt == "" and attack.has("alt"):
					nxt = String(attack["alt"])
			elif inp.c_pressed and energy >= MAX_ENERGY and not projectile_alive:
				nxt = "special"
			if nxt != "" and nxt != attack.get("id", ""):
				# 取消接招时也按摇杆重新瞄准：连段中可以转身朝另一个方向踢
				_update_facing(inp, act)
				_start_attack(nxt)
				return
	if t >= float(attack["dur"]):
		_set_state(S.IDLE if on_floor else S.JUMP)


func _start_attack(attack_name: String) -> void:
	attack = MOVES[attack_name].duplicate()
	attack["id"] = attack_name
	if attack_name in ["spin", "upper", "qwave", "dashkick", "special"]:
		_dir_hist.clear()
		_ref_facing = 0
	dash_time = 0.0
	if char_id == "p3" and burn_ready and attack_name in ["heavy", "lowheavy"]:
		attack["dmg"] = float(attack["dmg"]) + 6.0
		attack["ignited"] = true
		burn_ready = false
	if char_id == "p7" and attack_name in ["heavy", "lowheavy", "throw", "upper", "airheavy"]:
		attack["dmg"] = float(attack["dmg"]) + 2.5
	if world != null and world.debug_log:
		print("[atk] %s" % attack_name)
	if attack_name == "special":
		# 技能时长与出手时刻按角色配置（例如奶蛙要先把大笑动作做出来）
		attack["dur"] = float(cfg["special_dur"])
		attack["a0"] = float(cfg["special_a0"])
	_atk_anim = _resolve_anim(String(attack["anim"]))
	attack_hit = false
	_hits_done = 0
	_fired = false
	_last_frame = -1
	crouching = bool(attack.get("low", false))
	_set_state(S.ATTACK)
	if on_floor:
		vel.x *= 0.25
	if not attack.has("proj"):
		Sfx.play("swing", -12.0)


func _on_land() -> void:
	world.spawn_dust(position)
	Sfx.play("land", -14.0)
	if state == S.JUMP or (state == S.ATTACK and (attack.get("air", false) or attack.has("rise"))):
		_set_state(S.IDLE)


## 受到攻击。atk 为招式表条目（可带 scale 伤害系数）。返回 "none" / "block" / "hit" / "counter"
func take_hit(atk: Dictionary, from_x: float) -> String:
	if invulnerable():
		return "none"
	var dir := 1.0 if position.x >= from_x else -1.0
	if absf(position.x - from_x) < 1.0:
		dir = float(-facing)
	var height := String(atk.get("height", "mid"))
	var heavy: bool = atk.get("heavy", false)
	var launch: bool = atk.get("launch", false)
	var dmg := float(atk["dmg"]) * float(atk.get("scale", 1.0))

	# 防御：站立挡中上段（被下段打穿）；下蹲挡中下段（被上段打穿）
	if state == S.BLOCK and height != "throw" and facing == -int(dir):
		var blocked := (height != "high") if crouching else (height != "low")
		if blocked:
			if parry_time > 0.0:
				parry_time = 0.0
				parry_flash = 0.58
				energy = minf(MAX_ENERGY, energy + (22.5 if char_id == "p6" else 15.0))
				Sfx.play("block", -3.0)
				return "parry"
			var chip := dmg * (0.4 if heavy else 0.1)
			if char_id == "p1":
				chip *= 0.5
			hp = maxf(minf(hp, 1.0), hp - chip)
			vel.x = dir * float(atk["kb"]) * (0.18 if char_id == "p1" else (0.25 if char_id == "p7" else 0.4))
			energy = minf(MAX_ENERGY, energy + (4.5 if char_id == "p6" else 3.0))
			Sfx.play("block", -6.0)
			return "block"

	# COUNTER：对手还在出招前摇里就被打中
	var counter := state == S.ATTACK and state_time < float(attack.get("a0", 0.0))
	if counter:
		dmg *= float(atk.get("counter_mult", 1.25))
		hit_stun = 0.34
	else:
		hit_stun = 0.26
	hp = maxf(0.0, hp - dmg)
	energy = minf(MAX_ENERGY, energy + (7.5 if char_id == "p6" else 5.0))
	flash = 0.12
	vel.x = dir * float(atk["kb"])
	if height == "throw":
		vel.x = -dir * 520.0
	facing = -int(dir)
	# 被打断：搓招窗口清空
	_ref_facing = 0
	_dir_hist.clear()
	crouching = false
	var juggle := state == S.LAUNCH
	if hp <= 0.0:
		vel.y = -540.0
		on_floor = false
		_set_state(S.LAUNCH)
		Sfx.play("ko", -2.0)
	elif launch or juggle:
		vel.y = -420.0 if juggle else (-580.0 if heavy else -320.0)
		on_floor = false
		_set_state(S.LAUNCH)
	else:
		_set_state(S.HIT)
	return "counter" if counter else "hit"


func repel() -> void:
	if state != S.ATTACK or hp <= 0.0:
		return
	hit_stun = 0.23
	vel.x = -facing * 140.0
	crouching = false
	_set_state(S.HIT)


func set_win() -> void:
	if state != S.KO:
		_win_shown = true
		_set_state(S.WIN)


func _set_state(s: int) -> void:
	state = s
	state_time = 0.0
	match s:
		S.IDLE: _play("idle")
		S.RUN: _play("run")
		S.JUMP: _play("jump")
		S.CROUCH: _play("crouch")
		S.BLOCK: _play("block")
		S.HIT: _play("hit")
		S.LAUNCH: _play("launch")
		S.KO: _play("ko")
		S.WIN: _play("win")
		S.ATTACK: _play(_atk_anim, true)


## 招式动画名 → 图集里真实存在的动画名（没有专用帧就按 ANIM_FALLBACK 回退）
func _resolve_anim(aname: String) -> String:
	if anim == null or anim.sprite_frames == null:
		return aname
	if anim.sprite_frames.has_animation(aname):
		return aname
	for fb in ANIM_FALLBACK.get(aname, []):
		if anim.sprite_frames.has_animation(String(fb)):
			return String(fb)
	return aname


## 调试：把角色摆成指定动画的指定帧（不参与状态机，PD_DEBUG=poses 用）
func debug_pose(aname: String, frame_idx: int = 0) -> void:
	if anim == null or anim.sprite_frames == null or not anim.sprite_frames.has_animation(aname):
		return
	anim.animation = aname
	anim.speed_scale = 0.0
	anim.set_frame_and_progress(clampi(frame_idx, 0, anim.sprite_frames.get_frame_count(aname) - 1), 0.0)
	anim.flip_h = _flip_for_frame()
	anim.modulate = Color.WHITE


## 当前显示的帧要不要左右翻转。
## 图集里的角色默认朝右；`flip_frames` 里的帧是"朝左画"的（奶蛙的 17 号高位重踢），
## 显示这些帧时翻转方向要和朝向相反，否则招式会朝身后打。
func _flip_for_frame() -> bool:
	var base := facing < 0
	var ff: Array = cfg.get("flip_frames", [])
	if ff.is_empty() or anim == null:
		return base
	var info: Dictionary = cfg["anims"].get(String(anim.animation), {})
	var arr: Array = info.get("frames", [])
	if anim.frame >= 0 and anim.frame < arr.size():
		return base != ff.has(int(arr[anim.frame]))
	return base


func _play(anim_name: String, restart := false) -> void:
	if anim == null or anim.sprite_frames == null:
		return
	if not anim.sprite_frames.has_animation(anim_name):
		anim_name = "idle"
	anim.speed_scale = 1.0
	if restart or anim.animation != anim_name or not anim.is_playing():
		anim.stop()
		anim.animation = anim_name
		anim.frame = 0
		anim.play(anim_name)


func _refresh_visual() -> void:
	if anim == null:
		return
	if anim.sprite_frames != null:
		# 跳跃：上升用 jump、下落用 fall（没有 fall 就一直用 jump）
		if state == S.JUMP:
			var want := "fall" if vel.y > 0.0 else "jump"
			if anim.sprite_frames.has_animation(want) and anim.animation != want:
				_play(want)
		# 防御：下蹲防御有专用帧
		elif state == S.BLOCK:
			var want2 := "crouchblock" if crouching else "block"
			if anim.sprite_frames.has_animation(want2) and anim.animation != want2:
				_play(want2)
	# 出招时手动驱动招式帧：第 0 帧是前摇（持续到出手时刻 a0），之后各帧铺满剩余时间；
	# 每次出招都从第 0 帧重新开始。
	if state == S.ATTACK and anim.sprite_frames != null and anim.sprite_frames.has_animation(_atk_anim):
		var n := anim.sprite_frames.get_frame_count(_atk_anim)
		var dur := maxf(0.05, float(attack["dur"]))
		var a0 := float(attack.get("a0", 0.0))
		var i := 0
		if n >= 2 and state_time >= a0:
			var span := maxf(0.01, dur - a0)
			i = clampi(1 + int((state_time - a0) / span * float(n - 1)), 1, n - 1)
		anim.animation = _atk_anim
		anim.speed_scale = 0.0
		anim.set_frame_and_progress(i, 0.0)
		if world != null and world.debug_log and i != _last_frame:
			_last_frame = i
			print("[anim] %s frame=%d/%d t=%.2f" % [_atk_anim, i, n, state_time])
	# 招式帧定下来之后再算翻转（朝左画的帧要反过来翻）
	anim.flip_h = _flip_for_frame()
	if flash > 0.0:
		anim.modulate = Color(2.4, 2.4, 2.4, 1.0)
	elif energy >= MAX_ENERGY and world.fight_active:
		var p := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		anim.modulate = Color(1.0 + 0.35 * p, 1.0 + 0.35 * p, 1.0 + 0.2 * p, 1.0)
	else:
		anim.modulate = Color.WHITE
