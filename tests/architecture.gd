extends SceneTree
## 架构基线测试：全局世界坐标、玩家/地块/房屋契约、存档后端与云端同步契约

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var W = load("res://scripts/world_model.gd")
	var B = load("res://scripts/save_backend.gd")
	var S = load("res://scripts/sim.gd")

	# 1) 全局坐标换算（Parcel(0,0) 与 Parcel(2,-1)）
	var p0 := Vector2(958.7, 465.4)
	var g0: Vector2 = W.local_to_world(p0)
	assert(is_equal_approx(g0.x, 958.7 - 392.0) and is_equal_approx(g0.y, 465.4 - 42.0))
	assert(is_equal_approx(W.world_to_local(g0).x, p0.x))
	var far := Vector2i(2, -1)
	var gf: Vector2 = W.local_to_world(p0, far)
	assert(is_equal_approx(W.world_to_local(gf, far).x, p0.x))
	assert(W.parcel_id(2, -1) == "2,-1")
	assert(W.parcel_origin(2, -1) == Vector2(2984.0, -995.0))
	print("[1] world coords roundtrip ok origin=", W.parcel_origin(2, -1))

	# 2) 玩家 / 物件 / 房屋契约
	var pl: Dictionary = W.make_player("p_001", "爸爸", Vector2i(1, 0))
	assert(String(pl.player_id) == "p_001" and pl.home_parcel == [1, 0])
	var it: Dictionary = W.make_item("bed_0", "bed", p0, Vector2(158.4, 110.0), 0, "p_001", 2)
	assert(it.owner_id == "p_001" and it.level == 2 and it.world_x == g0.x)
	var hs: Dictionary = W.make_house("house_p_001", "1,0", "p_001", Vector2(620.0, 250.0))
	assert(hs.has("interior") and hs.parcel_id == "1,0")
	print("[2] player/item/house contract ok")

	# 3) sim 导出世界结构与存档往返
	var s = S.new()
	var d: Dictionary = s.to_dict()
	assert(int(d.version) == S.SAVE_VERSION)
	assert(d.has("player") and d.has("world") and d.has("sync"))
	var parcels: Array = d.world.parcels
	assert(parcels.size() == 1 and String(parcels[0].parcel_id) == "0,0")
	assert((parcels[0].items as Array).size() == (s.yard.items as Array).size())
	assert((parcels[0].houses as Array).size() == 1)
	assert((parcels[0].roads as Array).size() == (s.yard.roads as Dictionary).size())
	var s2 = S.new()
	assert(s2.from_dict(d))
	assert(s2.player.player_id == "local")
	print("[3] v7 export/load ok items=", (parcels[0].items as Array).size(), " roads=", (parcels[0].roads as Array).size())

	# 4) v6 旧档迁移补 player/world
	var d6: Dictionary = d.duplicate(true)
	d6["version"] = 6
	d6.erase("player")
	d6.erase("world")
	var s3 = S.new()
	assert(s3.from_dict(d6))
	assert(String(s3.player.player_id) == "local")
	assert(not S.new().to_dict().world.parcels.is_empty())
	print("[4] v6 migration ok")

	# 5) 存档后端：本地原子写 + .tmp 恢复
	var path := "user://arch_test_save.json"
	var payload := {"version": 7, "marker": "atomic"}
	assert(B.save_state(path, payload))
	assert(B.load_state(path).marker == "atomic")
	var f: FileAccess = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 7, "marker": "from_tmp"}))
	f.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert(B.load_state(path).marker == "from_tmp")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("[5] local backend atomic + tmp recovery ok")

	# 6) 云端契约与冲突合并
	var spec: Dictionary = B.cloud_request_spec("p_001", d, "https://api.test/v1", "nonce_1")
	assert(String(spec.url) == "https://api.test/v1/players/p_001/state")
	assert(spec.method == HTTPClient.METHOD_PUT)
	var body: Dictionary = JSON.parse_string(String(spec.body))
	assert(body.client_nonce == "nonce_1" and body.has("world"))
	var local_d := {"player": {"revision": 3}, "sync": {"pending": true}}
	var remote_d := {"player": {"revision": 4}, "sync": {"pending": false}}
	var merged: Dictionary = B.resolve_conflict(local_d, remote_d)
	assert(int(merged.player.revision) == 4 and bool(merged.sync.pending))
	print("[6] cloud contract + conflict merge ok")
	print("ARCHITECTURE DONE")
	quit()
