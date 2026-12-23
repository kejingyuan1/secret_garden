extends SceneTree
## 可移动物件与属性量化测试（无头）：
## 菜畦/鱼池/树木拖拽移动后命中跟随、庭院等级联动道路/池塘/树/菜畦属性、v5 存档与 v4 迁移。

const SimScript := preload("res://scripts/sim.gd")


func _init() -> void:
	call_deferred("_run")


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
	var items: Array = s.yard.items
	print("[1] items=", items.size(), " attrs=", s.yard.attributes, " fish=", w.fish.size())

	# 移动空菜畦 3 到新位置，命中与点击跟随
	var old0: Vector2 = w._plot_center(3)
	var new0 := Vector2(700.0, 930.0)
	assert(w.drag_item("bed_3", new0 - old0))
	print("[2] bed_3 moved ", old0, "->", w._plot_center(3), " plot_at=", w.plot_at(new0), " item_at=", w.item_at(new0))
	assert(w.plot_at(new0) == 3 and w.item_at(new0) == "bed_3")
	main._on_click(new0)
	await process_frame
	print("[3] plant moved bed_3: crop=", s.plots[3].crop, " coins=", s.coins)
	assert(s.plots[3].crop == 0 and s.coins == 22)

	# 移动鱼池与树，命中跟随
	var oldp: Vector2 = w.pond_center()
	var newp := Vector2(1300.0, 880.0)
	assert(w.drag_item("pond", newp - oldp))
	print("[4] pond moved ->", w.pond_center(), " contains=", w.pond_contains(newp), " item_at=", w.item_at(newp))
	assert(w.pond_contains(newp) and w.item_at(newp) == "pond")
	var oldt: Vector2 = w.tree_center()
	var newt := Vector2(1500.0, 320.0)
	assert(w.drag_item("tree", newt - oldt))
	print("[5] tree moved ->", w.tree_center(), " hit=", w.tree_hit(newt + Vector2(22.12, 13.75)), " item_at=", w.item_at(newt + Vector2(22.12, 13.75)))
	assert(w.item_at(newt + Vector2(22.12, 13.75)) == "tree")

	# 真实输入拖拽（鼠标按下 + 移动 + 抬起）
	var start_s: Vector2 = w.to_global(Vector2(w._plot_center(1).x, w._plot_center(1).y))
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = start_s
	down.global_position = start_s
	Input.parse_input_event(down)
	await process_frame
	var move := InputEventMouseMotion.new()
	move.position = start_s + Vector2(60.0, -40.0)
	move.relative = Vector2(60.0, -40.0)
	Input.parse_input_event(move)
	await process_frame
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	var b1: Dictionary = s.find_item("bed_1")
	print("[6] drag input bed_1 -> (", snappedf(b1.x, 0.1), ",", snappedf(b1.y, 0.1), ")")

	# 庭院升级联动属性（Lv1 -> Lv6）
	s.coins = 2000
	var seq: Array = []
	while not s.next_yard_spec().is_empty():
		var r: String = s.upgrade_yard()
		seq.append("Lv%d(路%d池%d树%d畦%d/鱼%d)" % [
			s.yard_level, s.attr_level("road"), s.attr_level("pond"),
			s.attr_level("tree"), s.attr_level("bed"), 8 + 2 * (s.attr_level("pond") - 1),
		])
	print("[7] attrs by level: ", " -> ".join(seq))
	assert(s.attr_level("road") == 3 and s.attr_level("pond") == 3 and s.attr_level("tree") == 3 and s.attr_level("bed") == 3)
	print("[8] items after Lv6=", (s.yard.items as Array).size(), " bed_3 kept=", snappedf(s.find_item("bed_3").x, 0.1), ",", snappedf(s.find_item("bed_3").y, 0.1))

	# v5 存档往返（含移动位置与等级属性）
	s.save_path = "user://objects_test_save.json"
	s.save_game()
	var loaded = SimScript.new()
	loaded.save_path = s.save_path
	var ok: bool = loaded.load_game()
	var lb: Dictionary = loaded.find_item("bed_3")
	var lp: Dictionary = loaded.find_item("pond")
	print("[9] v5 load=", ok, " level=", loaded.yard_level, " bed_3=", snappedf(lb.x, 0.1), ",", snappedf(lb.y, 0.1), " pond=", snappedf(lp.x, 0.1), ",", snappedf(lp.y, 0.1), " attrs=", loaded.yard.attributes)
	assert(ok and is_equal_approx(lb.x, 700.0) and is_equal_approx(lp.x, 1300.0))

	# v4 迁移（生成默认物件）
	var f := FileAccess.open("user://objects_v4.json", FileAccess.WRITE)
	var v4: Dictionary = s.to_dict()
	v4.version = 4
	v4.erase("yard")
	v4.yard_level = 3
	v4.plots = v4.plots.slice(0, 15)
	f.store_string(JSON.stringify(v4))
	f.close()
	loaded.save_path = "user://objects_v4.json"
	var ok4: bool = loaded.load_game()
	print("[10] v4 migrate=", ok4, " level=", loaded.yard_level, " items=", (loaded.yard.items as Array).size(), " attrs=", loaded.yard.attributes)

	for p in ["user://objects_test_save.json", "user://objects_v4.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("OBJECTS DONE")
	quit()
