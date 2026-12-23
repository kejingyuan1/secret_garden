extends SceneTree
## 持久化端到端测试（无头）：
## 1) 第一次启动 → 收菜/播种 → 切后台触发保存 → 杀进程
## 2) 第二次启动（同一存档）→ 金币/订单/作物/天数全部恢复
## 3) v1 旧档自动迁移（补经营默认值 + 当前周订单）
## 4) 原子写：主档缺失时可从 .tmp 恢复
## 需以 `-- --save=user://persist_test_save.json` 运行（main 支持 --save= 覆盖存档路径，不碰正式档）。

const SimScript := preload("res://scripts/sim.gd")
const TEST_SAVE := "user://persist_test_save.json"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().size = Vector2i(1920, 1080)
	var abs_save: String = ProjectSettings.globalize_path(TEST_SAVE)
	var abs_tmp: String = abs_save + ".tmp"
	for p in [abs_save, abs_tmp]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

	# —— 第一次启动 ——
	var m1 = load("res://main.tscn").instantiate()
	root.add_child(m1)
	await process_frame
	await process_frame
	print("[1] launch#1: coins=", m1.sim.coins, " path=", m1.sim.save_path, " save_exists=", FileAccess.file_exists(TEST_SAVE))
	# 收成熟 Beetroot 入背包 → 点订单卡片交付（完成教学单）→ 在 3 号地种番茄（扣 3c）
	m1._on_click(m1.world._plot_center(4))
	m1._on_click(m1.hud.order_rects[0].rect.get_center())
	m1._on_click(m1.world._plot_center(3))
	await process_frame
	var expect_coins: int = m1.sim.coins
	var expect_done: int = m1.sim.orders_done
	var expect_crop: int = int(m1.sim.plots[3].crop)
	var expect_day: int = m1.sim.day_index()
	m1.sim.inventory["carrot"] = 2
	m1.sim.dirty_save = true
	print("[2] actions: coins=", expect_coins, " orders_done=", expect_done, " plot3.crop=", expect_crop, " bag=", m1.sim.inventory)
	# 等自动存盘（dirty 后 0.5s 内）再模拟切后台
	await create_timer(1.2).timeout
	m1.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var text_len: int = FileAccess.get_file_as_string(TEST_SAVE).length() if FileAccess.file_exists(TEST_SAVE) else -1
	print("[3] autosave + paused: save_exists=", FileAccess.file_exists(TEST_SAVE), " bytes=", text_len, " tmp_left=", FileAccess.file_exists(TEST_SAVE + ".tmp"))
	m1.queue_free()
	await process_frame
	await process_frame

	# —— 第二次启动（模拟重开 APP）——
	var m2 = load("res://main.tscn").instantiate()
	root.add_child(m2)
	await process_frame
	await process_frame
	var restored: bool = m2.sim.coins == expect_coins and m2.sim.orders_done == expect_done \
		and int(m2.sim.plots[3].crop) == expect_crop and m2.sim.day_index() >= expect_day \
		and bool(m2.sim.orders[0].done) and int(m2.sim.inventory.get("carrot", 0)) == 2
	print("[4] launch#2: coins=", m2.sim.coins, " orders_done=", m2.sim.orders_done, " plot3.crop=", m2.sim.plots[3].crop, " day=", m2.sim.day_index(), " order0.done=", m2.sim.orders[0].done, " bag=", m2.sim.inventory, " => RESTORE_OK=", restored)
	m2.queue_free()
	await process_frame

	# —— v1 旧档迁移 ——
	var v1 := {"version": 1, "total_day": 30.5, "speed": 1.0, "selected_crop": 2, "plots": [],
		"counters": {"watered": 3, "harvested": 4, "fed": 2}, "harvested": {"Tomato": 2}, "log": ["W1  hi"], "rain": false}
	for i in 9:
		v1.plots.append({"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false})
	v1.plots[0] = {"crop": 0, "growth": 0.5, "watered": true, "ripe_days": 0.0, "dead": false}
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(v1))
	f.close()
	var s = SimScript.new()
	s.save_path = TEST_SAVE
	var migrated: bool = s.load_game()
	print("[5] v1 migrate: ok=", migrated, " day=", s.day_index(), " season=", s.season_name(), " coins=", s.coins, " hearts=", s.hearts, " plot0.crop=", s.plots[0].crop, " orders=", s.orders.size(), " harvested_carried=", s.counters.harvested)

	# —— .tmp 恢复（主档被删仅剩 tmp）——
	s.save_game()
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	var f3 := FileAccess.open(TEST_SAVE + ".tmp", FileAccess.WRITE)
	f3.store_string(JSON.stringify(s.to_dict()))
	f3.close()
	var s2 = SimScript.new()
	s2.save_path = TEST_SAVE
	var tmp_ok: bool = s2.load_game()
	print("[6] tmp recovery: ok=", tmp_ok, " day=", s2.day_index(), " coins=", s2.coins)

	for p in [abs_save, abs_tmp]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	print("PERSIST DONE")
	quit()
