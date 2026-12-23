extends SceneTree
## 返回键确认、自适应视口、贴地奔跑与绕障寻路测试（无头）

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().size = Vector2i(2430, 1080)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	main.sim.save_path = ""
	main.sim.new_game()
	main.sim.speed = 0.0
	var w = main.world
	print("[1] quit_on_go_back=", ProjectSettings.get_setting("application/config/quit_on_go_back"),
		" stretch_aspect=", ProjectSettings.get_setting("display/window/stretch/aspect"),
		" vp=", main.viewport_size(), " centered=", main.centered_offset())
	assert(not bool(ProjectSettings.get_setting("application/config/quit_on_go_back")))
	assert(String(ProjectSettings.get_setting("display/window/stretch/aspect")) == "expand")

	# 返回键 → 弹确认框，不直接退出
	main._on_back_pressed()
	await process_frame
	var btns: Array = main.hud.dialog.buttons
	print("[2] back dialog=", main.hud.dialog.title, " buttons=", btns.size(), " ids=", [btns[0].id, btns[1].id])
	assert(btns.size() == 2 and String(btns[0].id) == "stay" and String(btns[1].id) == "quit")
	main._on_click((btns[0].rect as Rect2).get_center())
	await process_frame
	print("[3] after stay: dialog_empty=", main.hud.dialog.is_empty())
	assert(main.hud.dialog.is_empty())

	# 缩放控件贴右下角（宽屏不留在 1920 处）
	var zb: Rect2 = main.hud._zoom_box()
	print("[4] zoom_box=", zb, " right_gap=", main.viewport_size().x - zb.end.x)
	assert(absf(main.viewport_size().x - zb.end.x - 40.0) < 1.0)

	# 点击空地 → 绕开菜畦/鱼池，朝向目标且贴地奔跑（dir 非零、有脚步尘土）
	var dest := Vector2(700.0, 930.0)
	assert(w.walk_to(dest))
	var path: Array = w.player.path
	var blocked := 0
	for wp in path:
		if w._is_obstacle(wp):
			blocked += 1
	print("[5] walk path=", path, " blocked_waypoints=", blocked)
	assert(blocked == 0)
	var frames := 0
	var dust_seen := false
	while w.player.walking and frames < 2000:
		await process_frame
		frames += 1
		if w.particles.size() > 0:
			for p in w.particles:
				if String(p.kind) == "dust":
					dust_seen = true
	print("[6] arrived=", w.player.pos, " frames=", frames, " dir=", w.player.dir, " dust=", dust_seen, " phase=", snappedf(w.player.phase, 0.1))
	assert(w.player.pos.distance_to(dest) < 2.0 and dust_seen)

	# Y 排序：走到栅栏后方时栅栏遮挡人物下半身
	main._on_click(Vector2(700.0 + main.centered_offset().x, 960.0))
	var frames2 := 0
	while w.player.walking and frames2 < 2000:
		await process_frame
		frames2 += 1
	print("[8] fence depth: player_y=", snappedf(w.player.pos.y, 0.1), " behind=", w.player_is_behind_fence())
	assert(w.player_is_behind_fence())

	# ESC 同样弹确认框
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main._unhandled_input(esc)
	await process_frame
	print("[7] ESC dialog=", main.hud.dialog.title)
	assert(not main.hud.dialog.is_empty())
	print("UI DONE")
	quit()
