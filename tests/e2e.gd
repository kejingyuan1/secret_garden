extends SceneTree
## 端到端状态机测试（无头）：点击菜畦 → 走到屋门 → 开门 → 进室内 → 点室内门 → 回到花园。
## 同时验证音频合成函数在无音频设备模式下的构建不报错。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	main.sim.save_path = ""
	main.sim.speed = 0.0
	var w = main.world
	print("[1] initial mode=", w.mode, " player=", w.player.pos, " door_open=", w.door_open)

	# 点一个空地播种（plot 3）
	main._on_click(Vector2(w.BED_COLS[0], float(w.BED_ROWS[1])))
	await process_frame
	print("[2] after click plot3: crop=", main.sim.plots[3].crop, " growth=", main.sim.plots[3].growth)

	# 点屋门 → 走过去 → 进屋
	var clicked: bool = w.door_hit(w.DOOR_TAP.get_center())
	main._on_click(w.DOOR_TAP.get_center())
	await process_frame
	print("[3] door_hit=", clicked, " walking=", w.player.walking, " path_len=", (w.player.path as Array).size())
	var frames := 0
	while w.mode == "outside" and frames < 4000:
		await process_frame
		frames += 1
	print("[4] after walk: mode=", w.mode, " frames=", frames, " player=", w.player.pos, " door_open=", w.door_open)

	# 等淡入结束
	frames = 0
	while w.fade_dir != 0 and frames < 600:
		await process_frame
		frames += 1
	# 在室内点门 → 回到外面
	var inside_hit: bool = w.inside_door_hit(Vector2(560.0, 700.0))
	main._on_click(Vector2(560.0, 700.0))
	frames = 0
	while w.mode == "inside" and frames < 4000:
		await process_frame
		frames += 1
	print("[5] inside_door_hit=", inside_hit, " back mode=", w.mode, " frames=", frames, " player=", w.player.pos, " door_open=", w.door_open)

	# 初始状态（新档）下点门 → 应能触发走路
	print("[6] fruits=", w.fruits.size(), " particles=", w.particles.size(), " wind=", snappedf(w.wind(), 0.01))
	print("E2E DONE")
	quit()
