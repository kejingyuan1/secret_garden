extends SceneTree
## 真实输入注入测试：走 Input.parse_input_event → SceneTree → main._unhandled_input 的完整链路，
## 验证鼠标点击与触摸都能驱动播种/浇水（而非直接调函数绕开输入）。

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
	var pos: Vector2 = main.world._plot_center(3)
	print("[1] before: crop=", main.sim.plots[3].crop, " coins=", main.sim.coins)

	# 鼠标点击（按下 + 抬起）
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
	print("[3] touch tap: watered=", main.sim.plots[3].watered, " counters.watered=", main.sim.counters.watered, " last_log=", main.sim.log_lines.back())

	# 点 4x 按钮（输入链路到 HUD）
	var bpos := Vector2(0, 0)
	for b in main.hud.btn_rects:
		if String(b.id) == "4x":
			bpos = (b.rect as Rect2).get_center()
	var be := InputEventMouseButton.new()
	be.button_index = MOUSE_BUTTON_LEFT
	be.pressed = true
	be.position = bpos
	Input.parse_input_event(be)
	await process_frame
	print("[4] click 4x: speed=", main.sim.speed)
	print("INPUT DONE")
	quit()
