extends Node
## 单人闯关进度（Autoload: Campaign）
## 存档：user://campaign.cfg，记录已通关关卡列表与上次选择的关卡。
## 后续单人战斗场景通关时调用 mark_cleared(stage_id)，关卡树会自动解锁下一关。

const SAVE_PATH := "user://campaign.cfg"

# 显示偏好与通关进度独立，训练不会解锁正式对战角色。
var layout_mode := 2 if OS.has_feature("mobile") else 0
var next_match := ""
var survival_best := 0
const SCORE_PATH := "user://survival.cfg"

func save_streak(streak:int) -> void:
	if streak <= survival_best:
		return
	survival_best = streak
	if OS.get_environment("PD_NO_SAVE") == "1":
		return
	var scores := ConfigFile.new()
	scores.set_value("arena","best",survival_best)
	scores.save(SCORE_PATH)

var reduced_motion := false
var cleared: Array = []
var selected_stage := ""

## 仅用于截图 / 演示预览通关状态，不写入存档；-1 表示关闭
var _debug_cleared := -1


func _ready() -> void:
	load_progress()
	var scores := ConfigFile.new()
	if scores.load(SCORE_PATH)==OK:
		survival_best = maxi(0,int(scores.get_value("arena","best",0)))
	var prefs := ConfigFile.new()
	if prefs.load("user://display.cfg") == OK:
		layout_mode = clampi(int(prefs.get_value("view", "layout", layout_mode)), 0, 2)
		reduced_motion = bool(prefs.get_value("view", "reduce", false))
	if OS.has_feature("mobile") and layout_mode == 0:
		layout_mode = 2


func save_display() -> void:
	if OS.get_environment("PD_NO_SAVE") == "1":
		return
	var prefs := ConfigFile.new()
	prefs.set_value("view", "layout", layout_mode)
	prefs.set_value("view", "reduce", reduced_motion)
	prefs.save("user://display.cfg")


func load_progress() -> void:
	cleared.clear()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	var raw = cfg.get_value("campaign", "cleared", [])
	if raw is Array:
		for item in raw:
			var sid := String(item)
			if StageTreeData.index_of(sid) >= 0 and not cleared.has(sid):
				cleared.append(sid)
	selected_stage = String(cfg.get_value("campaign", "selected_stage", ""))


func save_progress() -> void:
	if _debug_cleared >= 0:
		return
	if OS.get_environment("PD_NO_SAVE") == "1":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("campaign", "cleared", cleared)
	cfg.set_value("campaign", "selected_stage", selected_stage)
	cfg.save(SAVE_PATH)


func is_cleared(stage_id: String) -> bool:
	if _debug_cleared >= 0:
		return StageTreeData.index_of(stage_id) < _debug_cleared
	return cleared.has(stage_id)


func cleared_count() -> int:
	if _debug_cleared >= 0:
		return clampi(_debug_cleared, 0, StageTreeData.total())
	var n := 0
	for sid in StageTreeData.ids():
		if cleared.has(String(sid)):
			n += 1
	return n


func is_unlocked(stage_id: String) -> bool:
	var idx := StageTreeData.index_of(stage_id)
	if idx < 0:
		return false
	if idx == 0:
		return true
	if _debug_cleared >= 0:
		return idx < _debug_cleared + 1
	return is_cleared(String(StageTreeData.previous_id(stage_id)))


func mark_cleared(stage_id: String) -> void:
	if StageTreeData.index_of(stage_id) < 0:
		return
	if not cleared.has(stage_id):
		cleared.append(stage_id)
	save_progress()


func begin_stage(stage_id: String) -> void:
	if StageTreeData.index_of(stage_id) < 0:
		return
	selected_stage = stage_id
	save_progress()


func reset_progress() -> void:
	cleared.clear()
	selected_stage = ""
	save_progress()


## 调试：只改内存中的通关状态，不写存档（界面截图用）
func set_debug_completed(count: int) -> void:
	_debug_cleared = clampi(count, -1, StageTreeData.total())