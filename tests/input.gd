extends SceneTree
## 真实输入注入测试：走 Input.parse_input_event → SceneTree → main._unhandled_input 的完整链路，
## 验证鼠标点击、触摸点击、缩放按钮都能驱动真实状态变化（而非直接调函数绕开输入）。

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
	var pos: Vector2 = main.world._plot_center(3)
	print("[1] before: crop=", main.sim.plots[3].crop, " coins=", main.sim.coins)

	# 鼠标点击（按下 + 抬起）→ 播种
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await process_frame
	print("[2] mouse click: crop=", main.sim.plots[3].crop, " coins=", main.sim.coins)

	# 触摸点击（播种后的浇水）
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = true
	t.position = pos
	Input.parse_input_event(t)
	var tu := t.duplicate() as InputEventScreenTouch
	tu.pressed = false
	Input.parse_input_event(tu)
	await process_frame
	await process_frame
	print("[3] touch tap: watered=", main.sim.plots[3].watered, " watered_count=", main.sim.counters.watered)

	# 点右下角"＋"缩放按钮（正式版已无加速按钮）
	var bpos := Vector2(0, 0)
	for b in main.hud.zoom_rects:
		if String(b.id) == "zoom_in":
			bpos = (b.rect as Rect2).get_center()
	var be := InputEventMouseButton.new()
	be.button_index = MOUSE_BUTTON_LEFT
	be.pressed = true
	be.position = bpos
	be.global_position = bpos
	Input.parse_input_event(be)
	await process_frame
	var be_up := be.duplicate() as InputEventMouseButton
	be_up.pressed = false
	Input.parse_input_event(be_up)
	await process_frame
	await process_frame
	print("[4] click zoom_in: zoom=", snappedf(main.zoom, 0.01), " speed=", main.sim.speed)
	print("INPUT DONE")
	quit()
