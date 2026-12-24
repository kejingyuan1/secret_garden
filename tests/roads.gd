extends SceneTree
## 道路精灵化与自由划分测试：真实输入链路 + 存档往返 + 与物件解耦 + 旧档迁移

func _init() -> void:
	call_deferred("_run")


func _tap(main, screen_pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = screen_pos
	ev.global_position = screen_pos
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)


func _rect_center(main, arr: Array, id: String) -> Vector2:
	for b in arr:
		if String(b.id) == id:
			return (b.rect as Rect2).get_center()
	return Vector2(-1.0, -1.0)


func _run() -> void:
	get_root().size = Vector2i(1920, 1080)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	main.sim.save_path = ""
	main.sim.new_game()
	main.sim.speed = 0.0
	var s = main.sim
	var w = main.world
	var hud = main.hud
	print("[1] default roads=", (s.yard.get("roads", {}) as Dictionary).size(), " cottage=", s.find_item("cottage").id)
	assert((s.yard.get("roads", {}) as Dictionary).size() > 20)
	assert(not s.find_item("cottage").is_empty())

	# 进入道路规划模式
	_tap(main, _rect_center(main, hud.shop_rects, "fence"))
	await process_frame
	print("[2] edit mode=", main.road_edit_mode)
	assert(main.road_edit_mode == "paint")

	# 铺一格路（col 1, row 1，当前无路）
	var cell := Vector2i(20, 1)
	var key: String = s.road_tile_key(cell.x, cell.y)
	var before: bool = (s.yard.roads as Dictionary).has(key)
	var wp: Vector2 = w.road_tile_rect(cell.x, cell.y).get_center()
	_tap(main, w.to_global(wp))
	await process_frame
	var after: bool = (s.yard.roads as Dictionary).has(key)
	print("[3] paint ", key, " ", before, "->", after)
	assert(after and not before)

	# 切换铲路并移除
	_tap(main, _rect_center(main, hud.road_rects, "road_erase"))
	await process_frame
	assert(main.road_edit_mode == "erase")
	_tap(main, w.to_global(wp))
	await process_frame
	print("[4] erase ", key, " ->", (s.yard.roads as Dictionary).has(key))
	assert(not (s.yard.roads as Dictionary).has(key))

	# 完成退出
	_tap(main, _rect_center(main, hud.road_rects, "road_done"))
	await process_frame
	assert(main.road_edit_mode == "")
	print("[5] done, edit mode cleared")

	# 道路与物件解耦：挪开菜畦后道路字典不变
	var roads_before: Dictionary = (s.yard.roads as Dictionary).duplicate()
	assert(s.move_item("bed_0", 700.0, 930.0))
	assert(roads_before == s.yard.roads)
	print("[6] bed_0 moved, roads unchanged=", roads_before.size())

	# 存档往返
	var data: Dictionary = s.to_dict()
	var s2 = load("res://scripts/sim.gd").new()
	assert(s2.from_dict(data))
	assert((s2.yard.roads as Dictionary).size() == roads_before.size())
	assert(not s2.find_item("cottage").is_empty())
	print("[7] save roundtrip roads=", (s2.yard.roads as Dictionary).size())

	# v5 旧档迁移：补 roads 与 cottage
	data["version"] = 5
	var old_yard: Dictionary = (data["yard"] as Dictionary).duplicate()
	old_yard.erase("roads")
	var items: Array = []
	for it in (old_yard.items as Array):
		if String(it.kind) != "cottage":
			items.append(it)
	old_yard["items"] = items
	data["yard"] = old_yard
	var s3 = load("res://scripts/sim.gd").new()
	assert(s3.from_dict(data))
	assert((s3.yard.roads as Dictionary).size() > 20)
	assert(not s3.find_item("cottage").is_empty())
	print("[8] v5 migration roads=", (s3.yard.roads as Dictionary).size(), " cottage=", s3.find_item("cottage").id)
	print("ROADS DONE")
	quit()
