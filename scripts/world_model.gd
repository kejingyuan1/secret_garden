extends RefCounted
class_name WorldModel
## 全局世界模型：把单庭院局部坐标映射到大地图全局坐标，并定义玩家/地块/物件/房屋契约。
## 当前单机庭院位于 Parcel(0,0)，相机投影到 LOCAL_ORIGIN，画面与交互保持不变。

const PARCEL_W := 1492.0
const PARCEL_H := 995.0
const LOCAL_ORIGIN := Vector2(392.0, 42.0)


static func parcel_origin(px: int, py: int) -> Vector2:
	return Vector2(float(px) * PARCEL_W, float(py) * PARCEL_H)


static func parcel_id(px: int, py: int) -> String:
	return "%d,%d" % [px, py]


static func local_to_world(p: Vector2, parcel := Vector2i.ZERO) -> Vector2:
	return p - LOCAL_ORIGIN + parcel_origin(parcel.x, parcel.y)


static func world_to_local(p: Vector2, parcel := Vector2i.ZERO) -> Vector2:
	return p - parcel_origin(parcel.x, parcel.y) + LOCAL_ORIGIN


static func make_player(player_id: String = "local", display_name: String = "园主", home := Vector2i.ZERO) -> Dictionary:
	return {
		"player_id": player_id,
		"display_name": display_name,
		"home_parcel": [home.x, home.y],
		"revision": 1,
	}


static func make_item(id: String, kind: String, local_pos: Vector2, size: Vector2,
		plot: int = -1, owner_id: String = "local", level: int = 1) -> Dictionary:
	var g: Vector2 = local_to_world(local_pos)
	return {
		"id": id,
		"kind": kind,
		"plot": plot,
		"world_x": g.x,
		"world_y": g.y,
		"w": size.x,
		"h": size.y,
		"owner_id": owner_id,
		"level": level,
	}


static func make_house(house_id: String, parcel: String, owner_id: String, local_pos: Vector2) -> Dictionary:
	var g: Vector2 = local_to_world(local_pos)
	return {
		"house_id": house_id,
		"parcel_id": parcel,
		"owner_id": owner_id,
		"world_x": g.x,
		"world_y": g.y,
		"interior": {"level": 1, "decor": []},
	}


static func export_parcel(yard: Dictionary, player: Dictionary, parcel := Vector2i.ZERO) -> Dictionary:
	## 把当前庭院数据导出为大地图标准 parcel 结构（坐标为全局）
	var pid: String = parcel_id(parcel.x, parcel.y)
	var owner: String = String(player.get("player_id", "local"))
	var attrs: Dictionary = yard.get("attributes", {})
	var items: Array = []
	for it in (yard.get("items", []) as Array):
		var d: Dictionary = it
		var g: Vector2 = local_to_world(Vector2(float(d.x), float(d.y)), parcel)
		var kind: String = String(d.get("kind", ""))
		items.append({
			"id": String(d.id),
			"kind": kind,
			"plot": int(d.get("plot", -1)),
			"world_x": g.x,
			"world_y": g.y,
			"w": float(d.w),
			"h": float(d.h),
			"owner_id": owner,
			"level": int(attrs.get(kind, 1)),
		})
	var roads: Array = []
	for key in (yard.get("roads", {}) as Dictionary).keys():
		roads.append(String(key))
	return {
		"parcel_id": pid,
		"origin": [parcel_origin(parcel.x, parcel.y).x, parcel_origin(parcel.x, parcel.y).y],
		"owner_id": owner,
		"level": int(yard.get("level", 1)),
		"roads": roads,
		"items": items,
		"houses": [make_house("house_%s" % owner, pid, owner,
			Vector2(float(player.get("cottage_home_x", 620.0)), float(player.get("cottage_home_y", 250.0))))],
	}


static func export_world(yard: Dictionary, player: Dictionary) -> Dictionary:
	var home = player.get("home_parcel", [0, 0])
	var p := Vector2i(int(home[0]), int(home[1]))
	return {"parcels": [export_parcel(yard, player, p)]}


static func import_parcel_items(parcel: Dictionary, parcel_coord := Vector2i.ZERO) -> Array:
	## 大地图 parcel 回落到当前本地关卡坐标系
	var out: Array = []
	for it in (parcel.get("items", []) as Array):
		var d: Dictionary = it
		var l: Vector2 = world_to_local(Vector2(float(d.get("world_x", 0.0)), float(d.get("world_y", 0.0))), parcel_coord)
		out.append({
			"id": String(d.get("id", "")),
			"kind": String(d.get("kind", "")),
			"plot": int(d.get("plot", -1)),
			"x": l.x,
			"y": l.y,
			"w": float(d.get("w", 0.0)),
			"h": float(d.get("h", 0.0)),
		})
	return out
