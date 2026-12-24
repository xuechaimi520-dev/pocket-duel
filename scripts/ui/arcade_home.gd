extends Control
## All hit regions are in the same 1280 × 720 coordinates as the drawing.
const ITEMS := ["双人对战", "单人闯关", "人机挑战", "自由训练", "生存擂台"]
const EN := ["VERSUS", "STORY", "VS  CPU", "TRAINING", "SURVIVAL"]
const HELP := [
	"两名玩家，三局两胜。各选一张地图，决胜局随机抽取。",
	"从天台打到竹林，挑战三名守关者，解锁苍雷和赤焰。",
	"与电脑切磋。试试贴身格挡，在对手收招时反击。",
	"全角色试用，无限能量。练习连段或测试怎样破防。",
	"一条命挑战连续对手。每胜一场，回复 18 点生命。"
]
const VIEWS := ["街机大屏", "同向双屏", "面对面"]
const GOLD := Color("ffdc5d")
const ICE := Color("60e7ff")
const WHITE := Color("eff4ff")
const DARK := Color("0b1023")
const SETTINGS := "user://main_menu.cfg"
var logo := preload("res://art/title/logo.png")
var sky := preload("res://art/stages/roof.png")
var sheets: Array[Texture2D] = []
var font: Font
var sel := 0
var t := 0.0
var muted := false
var guide := false
var leaving := false
var layout := Transform2D.IDENTITY
var frame := 0
var capture := OS.get_environment("PD_MENU_SHOT")


func _ready() -> void:
	font = UiKit.font()
	for key in Roster.ORDER:
		sheets.append(load(Roster.CHARS[key].sheet))
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		muted = cfg.get_value("audio", "muted", false)
	AudioServer.set_bus_mute(0, muted)
	Sfx.start_bgm()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if OS.get_environment("PD_MENU_DEMO") == "start":
		_on_action("start")


func _process(delta:float) -> void:
	t += delta
	queue_redraw()
	frame += 1
	if frame == 36 and not capture.is_empty():
		get_viewport().get_texture().get_image().save_png(capture)
		get_tree().quit()


func label(x:float, y:float, width:float, txt:String, fs:int, col:Color, alignment:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, Vector2(x,y), txt, alignment, width, fs, col)


func slab(x:float,y:float,w:float,h:float,lean:float,col:Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x+lean,y),Vector2(x+w,y),Vector2(x+w-lean,y+h),Vector2(x,y+h)]),col)


func _box(i:int) -> Rect2:
	if i < 5:
		return Rect2(66,228+80*i,389,70)
	if i == 5:
		return Rect2(1019,34,202,48)
	return Rect2(55+(i-6)*145,642,134,53)


func _draw() -> void:
	var s := minf(size.x/1280.0,size.y/720.0)
	layout = Transform2D(0.0,Vector2.ONE*s,0.0,(size-Vector2(1280,720)*s)/2.0)
	draw_rect(Rect2(Vector2.ZERO,size),DARK)
	draw_set_transform_matrix(layout)
	draw_texture_rect(sky,Rect2(-390,-335,1920,1080),false,Color("c6c7ed"))
	draw_rect(Rect2(0,0,1280,720),Color("15133935"))
	for i in 64:
		var px := fmod(i*183.17+t*(8+i%3*6),1280)
		var py := 560-fmod(i*39.81+t*(16+i%4*4),560)
		if not Campaign.reduced_motion:
			draw_rect(Rect2(px,py,2+i%3,2+i%2),Color("ffe6ac87"))
	slab(-230,0,818,720,144,Color("090e26f1"))
	slab(444,0,151,720,144,ICE)
	slab(458,0,148,720,144,Color("ff526c"))
	var lw := 362.0
	var lh := lw*logo.get_height()/logo.get_width()
	draw_texture_rect(logo,Rect2(81,113-lh*0.5,lw,lh),false)
	for i in 5:
		var r := _box(i)
		var pos := r.position
		var here := sel==i
		var c := DARK if here else WHITE
		var dx := 13 if here else 0
		var x := pos.x+dx
		slab(x,pos.y+4,r.size.x,70,15,Color("03071999"))
		slab(x,pos.y,r.size.x,70,15,GOLD if here else Color("202e50"))
		slab(x,pos.y,21,70,15,WHITE if here else Color("42567f"))
		label(x+30,pos.y+43,48,"0%d"%(i+1),17,c if here else ICE)
		label(x+80,pos.y+45,185,ITEMS[i],27,c)
		label(x+213,pos.y+42,144,EN[i],15,c if here else Color("a6bce2"),HORIZONTAL_ALIGNMENT_RIGHT)
	var pairs := [[0, 3], [0, 1], [0, 4], [5, 3], [0, 6]]
	var p1: int = mini(pairs[sel][0], Roster.ORDER.size() - 1)
	var p2: int = mini(pairs[sel][1], Roster.ORDER.size() - 1)
	_fighter(p1,687,571,346,false)
	_fighter(p2,1058,561,363,true)
	slab(620,119,570,64,16,Color("0c112bcb"))
	label(650,160,160,Roster.CHARS[Roster.ORDER[p1]].name,26,GOLD,HORIZONTAL_ALIGNMENT_CENTER)
	label(849,162,112,"VS",32,WHITE,HORIZONTAL_ALIGNMENT_CENTER)
	label(990,160,158,Roster.CHARS[Roster.ORDER[p2]].name,26,ICE,HORIZONTAL_ALIGNMENT_CENTER)
	slab(557,580,666,99,18,Color("090e26f2"))
	var record := "最高连胜    %d"%Campaign.survival_best if sel==4 else "闯关进度    %d / 3"%Campaign.cleared_count()
	label(593,615,590,record+"      ·      "+EN[sel],16,ICE)
	label(593,652,600,HELP[sel],18,WHITE)
	var buttons := ["TAB   "+VIEWS[Campaign.layout_mode],"操作说明","声音  "+("关" if muted else "开"),"减弱动效  "+("开" if Campaign.reduced_motion else "关")]
	for i in range(5,9):
		var r := _box(i)
		draw_rect(r,Color("101c39ec"))
		draw_rect(r,Color("415d80"),false,1.5)
		label(r.position.x,r.position.y+32,r.size.x,buttons[i-5],16,WHITE,HORIZONTAL_ALIGNMENT_CENTER)
	if guide:
		draw_rect(Rect2(0,0,1280,720),Color("030719dd"))
		draw_rect(Rect2(190,82,900,558),Color("121c37"))
		draw_rect(Rect2(190,82,900,5),ICE)
		label(245,157,740,"格斗手册    /    HOW TO PLAY",29,GOLD)
		var lines := ["1P     WASD 移动    J 轻拳    K 重踢    L 必杀    I 防御","2P     方向键移动    数字 1 / 2 / 3 / 5 对应轻拳、重踢、必杀、防御","手柄    十字键或左摇杆移动    A 轻拳    B 重踢    X 必杀    Y 防御","近战    轻拳命中可接重踢，轻拳与重踢同时按可近身背投破防。","格挡    蹲防挡下段，站防挡上段。命中前瞬间格挡可反制拳脚。","移动    双击同一方向冲刺。下 + 跳可穿过单向平台。下、前、轻拳出升龙。","战斗    Tab 切换视角    Esc 暂停    F11 全屏    训练中 G 切换防御，R 重置"]
		for i in lines.size():
			label(245,212+i*50,815,lines[i],19,WHITE)
		label(220,597,840,"点击任意处或按 Esc 返回",17,ICE,HORIZONTAL_ALIGNMENT_CENTER)


func _fighter(idx:int,x:float,y:float,w:float,flip:bool) -> void:
	var data: Dictionary = Roster.CHARS[Roster.ORDER[idx]]
	var idle: Array = data.anims.idle.frames
	var fid: int = idle[0 if Campaign.reduced_motion else int(t*3.0)%idle.size()]
	var cols: int = data.cols
	var region := Rect2((fid%cols)*64,floori(float(fid)/cols)*64,64,64)
	draw_set_transform_matrix(layout*Transform2D(0.0,Vector2(1,0.13),0,Vector2(x,y)))
	draw_circle(Vector2.ZERO,w*0.32,Color("07091ba8"))
	draw_set_transform_matrix(layout*Transform2D(0.0,Vector2(-1 if flip else 1,1),0,Vector2(x,y)))
	draw_texture_rect_region(sheets[idx],Rect2(-w/2,-w*.94,w,w),region)
	draw_set_transform_matrix(layout)


func _on_action(action:String) -> void:
	if action == "start":
		get_tree().change_scene_to_file.call_deferred("res://scenes/mode_select.tscn")


func activate(i:int) -> void:
	if leaving:
		return
	Sfx.play("select",-8)
	match i:
		0,1,2,3,4:
			leaving = true
			Campaign.next_match = ["duel","","cpu","training","survival"][i]
			var path := "res://scenes/stage_tree.tscn" if i==1 else "res://scenes/main.tscn"
			get_tree().change_scene_to_file.call_deferred(path)
		5:
			Campaign.layout_mode = (Campaign.layout_mode+1)%3
			if OS.has_feature("mobile") and Campaign.layout_mode==0:
				Campaign.layout_mode = 1
			Campaign.save_display()
		6:
			guide = true
		7:
			muted = not muted
			AudioServer.set_bus_mute(0,muted)
			var cfg := ConfigFile.new()
			cfg.load(SETTINGS)
			cfg.set_value("audio","muted",muted)
			if OS.get_environment("PD_NO_SAVE") != "1":
				cfg.save(SETTINGS)
		8:
			Campaign.reduced_motion = not Campaign.reduced_motion
			Campaign.save_display()


func _input(event:InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch and event.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true):
		click = true
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	var pad: bool = event is InputEventJoypadButton and event.pressed
	if guide:
		if click or key or pad:
			guide = false
		return
	if event is InputEventMouseMotion or click:
		var pt:Vector2 = layout.affine_inverse()*event.position
		for i in 9:
			if _box(i).has_point(pt) or (i==sel and _box(i).grow_side(SIDE_RIGHT,13).has_point(pt)):
				if i<5: sel=i
				if click: activate(i)
				break
	if key:
		match event.keycode:
			KEY_UP, KEY_W: sel=posmod(sel-1,5)
			KEY_DOWN, KEY_S: sel=(sel+1)%5
			KEY_ENTER, KEY_J, KEY_SPACE: activate(sel)
			KEY_TAB: activate(5)
			KEY_H: activate(6)
			KEY_M: activate(7)
			KEY_F11: get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if pad:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: sel=posmod(sel-1,5)
			JOY_BUTTON_DPAD_DOWN: sel=(sel+1)%5
			JOY_BUTTON_A: activate(sel)
