extends SceneTree
## 镜头缩放/平移输入测试：滚轮、双指捏合、单指拖拽、右下角按钮、缩放后坐标命中。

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
	var w = main.world
	print("[1] initial zoom=", main.zoom, " pos=", w.position)

	# 滚轮放大
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(1200.0, 540.0)
	Input.parse_input_event(wheel)
	await process_frame
	print("[2] wheel up: zoom=", snappedf(main.zoom, 0.01))

	# 双指捏合放大（距离 100 -> 200）
	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(1100.0, 540.0)
	var t1 := InputEventScreenTouch.new()
	t1.index = 1
	t1.pressed = true
	t1.position = Vector2(1200.0, 540.0)
	Input.parse_input_event(t0)
	Input.parse_input_event(t1)
	await process_frame
	var d0 := InputEventScreenDrag.new()
	d0.index = 0
	d0.position = Vector2(1000.0, 540.0)
	d0.relative = Vector2(-100.0, 0.0)
	var d1 := InputEventScreenDrag.new()
	d1.index = 1
	d1.position = Vector2(1200.0, 540.0)
	d1.relative = Vector2(100.0, 0.0)
	Input.parse_input_event(d0)
	Input.parse_input_event(d1)
	await process_frame
	var z_after_pinch: float = main.zoom
	# 抬起两指
	for idx in [0, 1]:
		var up := InputEventScreenTouch.new()
		up.index = idx
		up.pressed = false
		up.position = Vector2(1100.0, 540.0)
		Input.parse_input_event(up)
	await process_frame
	print("[3] pinch zoom=", snappedf(z_after_pinch, 0.01), " touches=", main.touches.size())

	# 单指拖拽平移
	var before_pos: Vector2 = w.position
	var pdown := InputEventScreenTouch.new()
	pdown.index = 2
	pdown.pressed = true
	pdown.position = Vector2(1200.0, 540.0)
	Input.parse_input_event(pdown)
	await process_frame
	var pdrag := InputEventScreenDrag.new()
	pdrag.index = 2
	pdrag.position = Vector2(1080.0, 480.0)
	pdrag.relative = Vector2(-120.0, -60.0)
	Input.parse_input_event(pdrag)
	await process_frame
	var pup := InputEventScreenTouch.new()
	pup.index = 2
	pup.pressed = false
	pup.position = Vector2(1080.0, 480.0)
	Input.parse_input_event(pup)
	await process_frame
	print("[4] pan delta=", w.position - before_pos, " moved=", main.pointer_moved)

	# 缩放后点击树（坐标转换命中）
	var tree_s: Vector2 = w.to_global(Vector2(w.CANOPY_CX, w.CANOPY_CY))
	var hit: bool = w.tree_hit(w.to_local(tree_s))
	main._on_click(tree_s)
	await process_frame
	print("[5] zoomed tree hit=", hit, " tree_shake=", snappedf(w.tree_shake, 0.02))

	# 复位按钮
	main._on_click(main.hud.zoom_rects[1].rect.get_center())
	await process_frame
	print("[6] reset zoom=", main.zoom, " pos=", w.position)
	print("ZOOM DONE")
	quit()
