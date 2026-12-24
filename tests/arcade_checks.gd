extends Node
## Run with --audio-driver Dummy --fixed-fps 60 res://tests/arcade_checks.tscn.
## PD_CAPTURE=1 additionally captures the rendered frames to build/review.
var game
var w: FightWorld
var count := 0
var failures := 0
var step := 1.0/60.0

func check(ok: bool, test_name:String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error("FAIL "+test_name)
	else:
		print("PASS ",test_name)

func tick(n:=1) -> void:
	for j in n:
		w._physics_process(step)

func snapshot(tag:String) -> void:
	if OS.get_environment("PD_CAPTURE")!="1" or DisplayServer.get_name()=="headless":
		return
	for k in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var out := ProjectSettings.globalize_path("res://build/review/")
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().get_texture().get_image().save_png(out+tag+".png")

func duel() -> void:
	w.practice = false
	w.hitstop = 0.0
	w.sel_char = ["p1","p2"]
	w.sel_map = ["roof","roof"]
	w.start_match(0)
	w.phase = FightWorld.Phase.FIGHT
	w.fight_active = true
	w.message = ""
	w.sub_message = ""
	for i in 2:
		var f := w.fighters[i]
		f.reset(Vector2(925+i*70,0),1-2*i)
		f.input.clear()
		f.input.update()
		f.input.touch_active = true
		f.anim.speed_scale = 1.0
		f._refresh_visual()

func _ready() -> void:
	OS.set_environment("PD_NO_SAVE","1")
	call_deferred("test")

func test() -> void:
	Campaign.layout_mode=0
	game=load("res://scenes/main.tscn").instantiate()
	add_child(game)
	w=game.world
	w.set_physics_process(false)
	await snapshot("lobby")
	w.practice=true
	w.open_select(1)
	await snapshot("choose")
	check(w.roster_pool().size()==7, "training roster")
	tick(46)
	w.inputs[0].tap("a")
	tick(2)
	check(w.phase==FightWorld.Phase.SELECT_MAP,"training to map")
	await snapshot("map")
	tick(46)
	w.inputs[0].tap("a")
	tick(90)
	check(w.practice and w.fight_active and w.fighters[0].energy == 100, "training start")
	await snapshot("train")
	var a:=w.fighters[0]
	var b:=w.fighters[1]
	duel()
	a._start_attack("light1")
	b._start_attack("light1")
	a.state_time=.055
	b.state_time=.055
	tick()
	check(a.hp==95 and b.hp==95,"same-frame trade")
	for i in 2:
		duel()
		var striker:=w.fighters[i]
		var defender:=w.fighters[1-i]
		striker._start_attack("light1")
		striker.state_time=.055
		defender.input.d=true
		tick()
		check(defender.hp==100 and defender.energy==15 and striker.state==Fighter.S.HIT and striker.combo==0, "parry "+str(i))
	await snapshot("parry")
	duel()
	b.input.d=true
	tick(12)
	a.input.tap("a")
	tick(6)
	check(b.hp<100 and b.hp>98 and a.combo==0 and not a.attack_hit,"late guard no combo")
	duel()
	a.input.tap("a")
	tick(5)
	check(w.hitstop>0,"light hit pauses")
	a.input.b=true
	tick()
	a.input.b=false
	tick(5)
	check(a.attack.get("id")=="heavy","buffered heavy during hitstop")
	duel()
	a.position.x=710
	a.input.tap("b")
	tick(12)
	a.energy=100
	a.input.tap("c")
	tick()
	check(a.attack.get("id")=="heavy","no cancel on whiff")
	duel()
	a.position=Vector2(1380,-184)
	a.on_oneway=true
	a.input.down=true
	a.input.up=true
	tick(3)
	check(a.position.y > -184 and not a.on_floor, "drop through platform")
	duel()
	a.input.move_x=-1
	tick(2)
	a.input.move_x=0
	tick()
	a.input.move_x=-1
	tick()
	check(a.dash_time>0 and a.vel.x < -500, "direction double tap")
	duel()
	check(b.move_speed()>a.move_speed(),"thunder movement")
	a.set_char("p3")
	a.input.tap("a")
	tick(6)
	a.input.tap("a")
	tick(12)
	check(a.combo==2 and a.burn_ready,"ember primed")
	a._start_attack("heavy")
	check(a.attack.dmg==20.0 and not a.burn_ready, "ember consumed")
	duel()
	var hp1:=a.hp
	a.input.d=true
	tick(12)
	b.input.tap("a")
	tick(6)
	check(is_equal_approx(a.hp,hp1-0.25), "frog guard")
	duel()
	a.input.tap("a")
	tick(4)
	await snapshot("arcade")
	game._set_view(1)
	await snapshot("side")
	game._set_view(2)
	await snapshot("opposed")
	game._set_view(0)
	check(w.arcade and not w.inputs[0].touch_active and not game.console_b.visible,"view clean switch")
	game._pause(true)
	var timer:=w.timer
	tick(15)
	check(timer==w.timer,"pause")
	await snapshot("pause")
	game._pause(false)
	duel()
	w.wins = [1,0]
	b.hp=5
	a.input.tap("b")
	tick(38)
	check(w.phase==FightWorld.Phase.ROUND_END and w.finisher, "heavy finish")
	await snapshot("finish")
	tick(170)
	check(w.phase==FightWorld.Phase.MATCH_END and w.wins[0]==2, "match over")
	await snapshot("result")
	w.inputs[0].tap("a")
	tick(2)
	check(w.phase==FightWorld.Phase.INTRO and w.wins[0]==0,"rematch")
	duel()
	a.input.a=true
	a.input.b=true
	b.input.d=true
	tick(11)
	check(b.hp==87.0 and b.vel.x<0,"throw beats grounded guard")
	duel()
	a.input.a=true
	a.input.b=true
	b.input.up=true
	tick(11)
	check(b.hp==100.0, "jump beats throw")
	duel()
	a.input.a=true
	a.input.b=true
	b.input.a=true
	tick(11)
	check(a.hp<100 and b.hp==100, "light interrupts throw")
	duel()
	w.survival=true
	w.mode=1
	w.debug_passive_p2=true
	a.hp=46.0
	a.energy=35
	b.hp=0
	tick(173)
	check(w.streak==1 and w.phase==FightWorld.Phase.INTRO and a.hp==64 and a.energy==35, "survival recovery")
	check(b.char_id=="p3" and w.last_round_map=="club" and Campaign.survival_best>=1, "survival rotation and record")
	tick(95)
	await snapshot("survival")
	a.hp=0
	tick(173)
	check(w.phase==FightWorld.Phase.MATCH_END and w.streak==1,"survival defeat")
	await snapshot("survival_end")
	a.input.tap("a")
	tick()
	check(w.streak==0 and a.hp==100 and w.phase==FightWorld.Phase.INTRO,"survival restart")
	w.back_to_menu()
	check(not w.practice and not w.survival and w.mode==0,"return to lobby clears modifiers")
	duel()
	a.input.tap("a")
	tick(5)
	b.input.d=true
	tick()
	b.input.d=false
	tick(3)
	check(b.state==Fighter.S.HIT,"no instant guard while stunned")
	duel()
	var pad: PocketConsole=game.console_a
	game._set_view(1)
	await get_tree().process_frame
	var tap:=pad.get_global_transform_with_canvas()*Vector2(pad.btn_pos["a"])
	pad.on_touch(55,tap,true)
	check(a.input.touch_active and a.input.a,"virtual attack button")
	game._set_view(0)
	check(not a.input.touch_active and not a.input.a and pad.touches.is_empty(),"no stuck touch")
	w.back_to_menu()
	w.set_combo_sheet(true)
	var click:=InputEventMouseButton.new()
	var factor := minf(game.size.x / 1280.0, game.size.y / 720.0)
	click.position=game.size*0.5 + (FightHud.sheet_close_rect().get_center()-Vector2(280,175)) * (2.0 * factor)
	click.pressed=true
	click.button_index=MOUSE_BUTTON_LEFT
	game._input(click)
	check(not w.combo_sheet_open,"arcade move list close")
	w.open_select(0)
	a.input.touch_active=true
	a.input.a=true
	tick(16)
	check(not w.locked[0],"held menu confirm does not lock 1P")
	a.input.a=false
	tick(2)
	game._select_card(FightHud.card_rect(640,0,true).get_center())
	game._select_card(FightHud.card_rect(640,0,true).get_center())
	tick()
	check(w.phase==FightWorld.Phase.SELECT_MAP,"click both fighter cards")
	game._select_card(FightHud.card_rect(640,0,false).get_center())
	game._select_card(FightHud.card_rect(640,2,false).get_center())
	tick(93)
	check(w.fight_active and w.sel_map==["roof","bamboo"] and b.anim.material!=null,"card maps and mirror palette")
	await snapshot("mirror")
	game._set_view(1)
	await get_tree().process_frame
	pad.on_touch(71,tap,true)
	var up:=InputEventScreenTouch.new()
	up.index=71
	up.position=game._shortcuts.get_global_rect().get_center()
	up.pressed=false
	game._input(up)
	check(pad.touches.is_empty() and not a.input.touch_active,"release over pause")
	pad.on_touch(72,tap,true)
	game._pause(true)
	check(not a.input.touch_active and not a.input.a and pad.touches.is_empty(),"pause clears touch ownership")
	game._pause(false)
	game._set_view(0)
	w.back_to_menu()
	w.survival=true
	w.open_select(1)
	a.input.touch_active=true
	a.input.a=true
	tick(17)
	check(w.phase==FightWorld.Phase.SELECT_CHAR and not w.locked[0],"survival waits for new press")
	# 4 位新增像素角色：默认全解锁、点击新角色卡片可选、专属被动与飞弹验证
	var unlocked_def: Array = UnlockData.unlocked_fighters()
	check(unlocked_def.has("p4") and unlocked_def.has("p5") and unlocked_def.has("p6") and unlocked_def.has("p7"), "new 4 chars unlocked by default")
	w.back_to_menu()
	w.open_select(0)
	tick(12)
	game._select_card(FightHud.card_rect(640,3,true).get_center())
	game._select_card(FightHud.card_rect(640,6,true).get_center())
	tick()
	check(w.phase==FightWorld.Phase.SELECT_MAP and w.sel_char==["p4","p7"], "select new chars tangzhan vs thanos")
	duel()
	a.set_char("p4")
	b.set_char("p1")
	b._start_attack("heavy")
	b.state_time=0.05
	a._start_attack("light1")
	a.state_time=0.055
	tick()
	check(is_equal_approx(b.hp, 100.0 - 5.0 * 1.45) and a.energy >= 16.0, "tangzhan counter passive")
	duel()
	a.set_char("p5")
	check(a.move_speed() > Fighter.MOVE_SPEED, "hajimi move speed")
	a.input.tap("a")
	tick(6)
	a.input.tap("a")
	tick(10)
	var hp_before_3 := b.hp
	a.input.tap("a")
	tick(10)
	check(a.combo == 3 and b.hp < hp_before_3 - 7.5, "hajimi 3-hit claw bonus")
	duel()
	a.set_char("p6")
	a.input.tap("a")
	tick(6)
	check(is_equal_approx(a.energy, 12.0), "gugugaga energy passive")
	duel()
	a.set_char("p7")
	a._start_attack("heavy")
	check(is_equal_approx(float(a.attack.dmg), 16.5), "thanos heavy damage passive")
	a.reset(Vector2(925,0),1)
	b.reset(Vector2(995,0),-1)
	a.input.d=true
	tick(12)
	b.input.tap("a")
	tick(6)
	check(absf(a.vel.x) < 42.0, "thanos sturdy block")
	duel()
	a.set_char("p4")
	b.set_char("p7")
	a.reset(Vector2(880,0),1)
	b.reset(Vector2(1035,0),-1)
	tick(30)
	a.input.tap("b")
	tick(8)
	await snapshot("new_chars_fight")
	duel()
	a.set_char("p5")
	b.set_char("p6")
	a.reset(Vector2(895,0),1)
	b.reset(Vector2(1020,0),-1)
	tick(30)
	a.input.tap("a")
	tick(6)
	await snapshot("new_chars_fight2")
	print("ARCADE_CHECKS ",count," FAILED ",failures)
	get_tree().quit(0 if failures==0 else 1)
