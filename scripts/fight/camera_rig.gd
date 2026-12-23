class_name CameraRig
extends Camera2D
## 每个小屏一台镜头：以己方角色为主，自动缩放把双方都框进画面

const VIEW := Vector2(560.0, 350.0)
## 单屏（单人教学关）时 StagePlay 会把它改成 1280×720，双人掌机保持 560×350
var view := VIEW
## 最小缩放：放开屏幕锁后，镜头要能一路拉远到把整张舞台（1920 宽）框进小屏
const MIN_ZOOM := 0.28
const MAX_ZOOM := 1.12

var top_limit := -560.0
var bottom_limit := 130.0

var me: Fighter
var other: Fighter
var stage_w := 1800.0
var shake := 0.0
var arcade := false


func _process(delta: float) -> void:
	if me == null or other == null:
		return
	var mid := (me.position + other.position) * 0.5
	mid.y = minf(me.position.y, other.position.y) * 0.5 - 78.0
	var need_w := absf(me.position.x - other.position.x) + 320.0
	var need_h := absf(me.position.y - other.position.y) + 310.0
	var z := clampf(minf(view.x / need_w, view.y / need_h), maxf(view.x / stage_w, view.y / 1070.0) if arcade else MIN_ZOOM, 2.12 if arcade else MAX_ZOOM)
	zoom = zoom.lerp(Vector2(z, z), clampf(delta * 6.0, 0.0, 1.0))
	if arcade:
		mid.y -= 40.0
		zoom = Vector2.ONE * minf(zoom.x, z + 0.06)
	var half := view * 0.5 / zoom
	var cx := clampf(mid.x, half.x, maxf(half.x, stage_w - half.x))
	var cy := clampf(mid.y, top_limit + half.y, maxf(top_limit + half.y, bottom_limit - half.y))
	if arcade:
		cy = clampf(mid.y, -896.0 + half.y, 176.0 - half.y)
	global_position = global_position.lerp(Vector2(cx, cy), clampf(delta * 9.0, 0.0, 1.0))
	if shake > 0.0:
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
		shake = maxf(0.0, shake - delta * 34.0)
	else:
		offset = Vector2.ZERO


func snap() -> void:
	zoom = Vector2.ONE * (1.72 if arcade else 0.9)
	global_position = Vector2(stage_w * 0.5, -78.0)
