class_name UnlockData
## 双人对战角色池的解锁规则 + 关卡 Boss 占位。
##
## - 双人对战的角色靠通关单人闯关解锁（只读 Campaign 的通关进度，不单独存档）。
## - 3 位关卡 Boss 先以"占位"条目进入角色池：名字 / 配色 / 归属关卡已定，
##   图集、招式表与选人卡片等后续再补齐（kind = "boss" 的条目暂时不能上场）。
## - 调试：环境变量 PD_UNLOCK_ALL=1 时全部视为已解锁（跑双人流程测试用）。

const POOL := [
	{"id": "p1", "kind": "fighter", "unlock_stage": ""},
	{"id": "p2", "kind": "fighter", "unlock_stage": "roof"},
	{"id": "p3", "kind": "fighter", "unlock_stage": "club"},
	{"id": "p4", "kind": "fighter", "unlock_stage": ""},
	{"id": "p5", "kind": "fighter", "unlock_stage": ""},
	{"id": "p6", "kind": "fighter", "unlock_stage": ""},
	{"id": "p7", "kind": "fighter", "unlock_stage": ""},
	{
		"id": "b1", "kind": "boss", "name": "铁桩", "tag": "天台守擂",
		"unlock_stage": "roof", "boss_of": "roof",
		"accent": Color("c7cdd6"), "blurb": "Boss 占位 · 铁皮陪练机，拳重脚慢",
	},
	{
		"id": "b2", "kind": "boss", "name": "黑曜", "tag": "拳馆擂主",
		"unlock_stage": "club", "boss_of": "club",
		"accent": Color("9b6be0"), "blurb": "Boss 占位 · 地下拳馆的卫冕擂主",
	},
	{
		"id": "b3", "kind": "boss", "name": "青岚", "tag": "竹林隐士",
		"unlock_stage": "bamboo", "boss_of": "bamboo",
		"accent": Color("57c7a0"), "blurb": "Boss 占位 · 竹林深处的最终守关者",
	},
]


static func entry(char_id: String) -> Dictionary:
	for e in POOL:
		if String(e["id"]) == char_id:
			return e
	return {}


static func is_boss(char_id: String) -> bool:
	return String(entry(char_id).get("kind", "")) == "boss"


static func display_name(char_id: String) -> String:
	var e := entry(char_id)
	if e.is_empty():
		return char_id
	if e.has("name"):
		return String(e["name"])
	var cfg: Dictionary = Roster.CHARS.get(char_id, {})
	return String(cfg.get("name", char_id))


static func accent_of(char_id: String) -> Color:
	var e := entry(char_id)
	if e.has("accent"):
		return e["accent"]
	var cfg: Dictionary = Roster.CHARS.get(char_id, {})
	return Color(cfg.get("accent", Color("#63E6E2")))


static func bosses() -> Array:
	var out: Array = []
	for e in POOL:
		if String(e["kind"]) == "boss":
			out.append(e)
	return out


static func boss_of(stage_id: String) -> Dictionary:
	for e in POOL:
		if String(e.get("boss_of", "")) == stage_id:
			return e
	return {}


## 解锁该角色需要的关卡（"" = 初始就有）
static func unlock_stage(char_id: String) -> String:
	return String(entry(char_id).get("unlock_stage", ""))


static func is_unlocked(char_id: String) -> bool:
	if OS.get_environment("PD_UNLOCK_ALL") == "1":
		return true
	var e := entry(char_id)
	if e.is_empty():
		return false
	var st := String(e.get("unlock_stage", ""))
	return st == "" or Campaign.is_cleared(st)


## 双人对战当前可选的（已解锁 + 已有图集的）角色 id，按 Roster.ORDER 顺序
static func unlocked_fighters() -> Array:
	var out: Array = []
	for cid in Roster.ORDER:
		if is_unlocked(String(cid)):
			out.append(String(cid))
	if out.is_empty():
		out.append(String(Roster.ORDER[0]))
	return out


static func is_playable(char_id: String) -> bool:
	return Roster.CHARS.has(char_id) and is_unlocked(char_id)


## 选人界面 / 结算界面上的解锁提示
static func unlock_hint(char_id: String) -> String:
	var st := unlock_stage(char_id)
	if st == "":
		return "初始角色"
	return "通关「%s」解锁" % String(StageData.STAGES.get(st, {}).get("name", st))


## 通关某关后新加入双人角色池的条目（角色 + 该关 Boss 占位）
static func stage_unlocks(stage_id: String) -> Array:
	var out: Array = []
	for e in POOL:
		if String(e.get("unlock_stage", "")) == stage_id:
			out.append(e)
	return out