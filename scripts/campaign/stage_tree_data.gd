class_name StageTreeData
## 单人闯关关卡树配置：顺序、关卡目标、关卡树节点在面板内的设计坐标。
## 地图名 / 简介 / 背景图直接复用 StageData，保证“一关一图、关卡与地图绑定”。

const ORDER := ["roof", "club", "bamboo"]

const NODES := {
	"roof": {
		"chapter": 1,
		"tag": "夜色天台",
		"objective": "四节基础课：三连轻拳、重踢、扫堂腿、升龙拳，最后击败守关 Boss「铁桩」。",
		"reward": "解锁地下拳馆和对战角色苍雷",
		"node_pos": Vector2(70.0, 560.0),
	},
	"club": {
		"chapter": 2,
		"tag": "地下拳馆",
		"objective": "六节课：取消派生、下蹲防御、下段重踢、旋风腿、气弹、必杀，再击败 Boss「黑曜」。",
		"reward": "解锁竹林和对战角色赤焰",
		"node_pos": Vector2(430.0, 360.0),
	},
	"bamboo": {
		"chapter": 3,
		"tag": "晨雾竹林",
		"objective": "四节进阶课：空中飞踢、空中重踢、突进踢、COUNTER 抢招，最后击败 Boss「青岚」。",
		"reward": "完成全部挑战 · 记录竹林胜绩",
		"node_pos": Vector2(820.0, 190.0),
	},
}

const THUMB_SLOTS := {
	"roof": "stage_roof_thumb",
	"club": "stage_club_thumb",
	"bamboo": "stage_bamboo_thumb",
}


static func ids() -> Array:
	return ORDER


static func total() -> int:
	return ORDER.size()


static func index_of(stage_id: String) -> int:
	return ORDER.find(stage_id)


static func config(stage_id: String) -> Dictionary:
	var base: Dictionary = StageData.STAGES.get(stage_id, {})
	var cfg: Dictionary = NODES.get(stage_id, {})
	var accent: Color = base.get("accent", Color("#63E6E2"))
	var node_pos: Vector2 = cfg.get("node_pos", Vector2.ZERO)
	return {
		"id": stage_id,
		"chapter": int(cfg.get("chapter", index_of(stage_id) + 1)),
		"name": String(base.get("name", stage_id)),
		"blurb": String(base.get("blurb", "")),
		"accent": accent,
		"objective": String(cfg.get("objective", "")),
		"reward": String(cfg.get("reward", "")),
		"node_pos": node_pos,
		"thumb_slot": String(THUMB_SLOTS.get(stage_id, "")),
	}


static func previous_id(stage_id: String) -> String:
	var i := index_of(stage_id)
	if i <= 0:
		return ""
	return String(ORDER[i - 1])