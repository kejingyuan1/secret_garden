extends SceneTree
## 庭院升级端到端测试（无头）：升级解锁新菜畦/扩大庭院面积、扩展地块点击命中、
## 外栅栏入口、v4 存档往返与 v3 旧档迁移。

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
	print("[1] Lv", s.yard_level, " plots=", s.plots.size(), " yard_h=", w.yard_rect().size.y, " fence_hit=", w.fence_hit(Vector2(1000.0, 1030.0)))

	# 没钱拒绝
	var poor_msg: String = s.upgrade_yard()
	print("[2] upgrade with ", s.coins, "c -> ", poor_msg, " level=", s.yard_level)

	# 升到 Lv3（15 格）
	s.coins = 500
	var u1: String = s.upgrade_yard()
	var u2: String = s.upgrade_yard()
	print("[3] upgrade -> Lv", s.yard_level, " plots=", s.plots.size(), " yard_h=", w.yard_rect().size.y, " coins=", s.coins, " | ", u1, " / ", u2)
	print("[4] fence_hit(bottom)=", w.fence_hit(Vector2(1000.0, w.yard_rect().end.y)), " info=", w.fence_plan_info().style, " editable=", w.fence_plan_info().editable)

	# 扩展地块命中与点击播种（第 9 块 = 第一排扩展）
	var p9: Vector2 = w._plot_center(9)
	var hit9: int = w.plot_at(p9)
	main._on_click(p9)
	await process_frame
	print("[5] plot9 center=", p9, " hit=", hit9, " crop=", s.plots[9].crop, " coins=", s.coins, " hint='", s.next_hint(), "'")

	# 点围栏入口 → 弹框
	main._on_click(Vector2(1000.0, w.yard_rect().end.y))
	await process_frame
	print("[6] fence dialog=", main.hud.dialog.title, " buttons=", (main.hud.dialog.buttons as Array).size())
	main._on_click((main.hud.dialog.buttons[0].rect as Rect2).get_center())
	await process_frame
	print("[7] after close dialog empty=", main.hud.dialog.is_empty())

	# 点面板庭院升级按钮（Lv3 -> Lv4）
	var yard_btn: Rect2 = main.hud.shop_rects[2].rect
	main._on_click(yard_btn.get_center())
	await process_frame
	print("[8] click upgrade row -> Lv", s.yard_level, " plots=", s.plots.size(), " yard_h=", w.yard_rect().size.y)

	# 满级（Lv6）
	s.coins = 2000
	while s.next_yard_spec().size() > 0:
		s.upgrade_yard()
	print("[9] max level=", s.yard_level, " plots=", s.plots.size(), " yard_h=", w.yard_rect().size.y, " msg='", s.upgrade_yard(), "'")

	# v4 存档往返（含庭院等级/围栏/扩展地块）
	s.save_path = "user://yard_test_save.json"
	s.inventory = {"tomato": 3}
	s.save_game()
	var loaded = SimScript.new()
	loaded.save_path = s.save_path
	var ok: bool = loaded.load_game()
	print("[10] v4 load ok=", ok, " level=", loaded.yard_level, " plots=", loaded.plots.size(), " fence=", loaded.yard.fence.style, " bag=", loaded.inventory)

	# v3 迁移
	var f := FileAccess.open("user://yard_v3.json", FileAccess.WRITE)
	var v3: Dictionary = s.to_dict()
	v3.version = 3
	v3.erase("yard_level")
	v3.erase("yard")
	v3.plots = v3.plots.slice(0, 9)
	f.store_string(JSON.stringify(v3))
	f.close()
	loaded.save_path = "user://yard_v3.json"
	var ok3: bool = loaded.load_game()
	print("[11] v3 migrate ok=", ok3, " level=", loaded.yard_level, " plots=", loaded.plots.size(), " yard=", loaded.yard.name)

	for p in ["user://yard_test_save.json", "user://yard_v3.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("YARD DONE")
	quit()
