extends Node2D
## 入口：串联模拟核心（sim）、花园世界（world）、信息面板（hud）与合成音效（audio），
## 处理点击/触摸分发、结算弹层按钮、自动存档与截图自检。

const SimScript := preload("res://scripts/sim.gd")
const AudioScript := preload("res://scripts/audio.gd")

var sim
var world: Node2D
var hud: Control
var audio: Node
var hover_plot: int = -1
var save_timer: float = 0.0

# 截图自检模式（命令行 -- --shot=<mode> --shot-out=<png>）：不读写玩家存档
var shot_mode: String = ""
var shot_path: String = ""
var shot_frames: int = 0
var shot_done: bool = false
var no_save: bool = false
var save_override: String = ""


func _ready() -> void:
	_parse_cmdline()
	sim = SimScript.new()
	if save_override != "":
		sim.save_path = save_override
	if not no_save:
		sim.load_game()
	world = $World
	hud = $Hud
	world.main = self
	world.sim = sim
	hud.main = self
	hud.sim = sim
	audio = AudioScript.new()
	audio.name = "Audio"
	add_child(audio)
	if shot_mode != "":
		_setup_shot_state()
		if DisplayServer.get_name() != "headless":
			DisplayServer.window_set_position(Vector2i(4200, 4200))


func _parse_cmdline() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_mode = a.substr(7)
			no_save = true
		elif a.begins_with("--shot-out="):
			shot_path = a.substr(11)
		elif a.begins_with("--save="):
			save_override = a.substr(7)


func _process(delta: float) -> void:
	if shot_mode != "":
		shot_frames += 1
		if shot_frames == 60 and not shot_done:
			shot_done = true
			_save_shot()
	if shot_mode == "":
		var events: Array = sim.advance(delta)
		_apply_events(events)
		save_timer += delta
		if not no_save and (save_timer >= 5.0 or (sim.dirty_save and save_timer >= 0.5)):
			save_timer = 0.0
			sim.save_game()
	hover_plot = world.plot_at(get_viewport().get_mouse_position())


func _apply_events(events: Array) -> void:
	if events.is_empty():
		return
	for ev in events:
		world.on_new_day(ev)
		for m in (ev.messages as Array):
			sim.push_log(String(m))
	if sim.result == "lost":
		audio.play("deny")
	elif sim.result == "won":
		audio.play("harvest")
	else:
		audio.play("chime")


func _unhandled_input(event: InputEvent) -> void:
	var click_pos := Vector2(-1.0, -1.0)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			click_pos = mb.position
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			click_pos = st.position
	if click_pos.x >= 0.0:
		_on_click(click_pos)
		# 每次有效操作立即落盘（持久化：点一下就算数，杀进程也不丢）
		if sim != null and not no_save and sim.dirty_save:
			sim.save_game()
			save_timer = 0.0


func _on_click(pos: Vector2) -> void:
	if sim == null:
		return
	# 0) 结算弹层（未确认时屏蔽其他操作）
	if sim.result != "" and not sim.result_ack:
		var act: String = hud.hit_overlay_action(pos)
		if act == "continue":
			sim.result_ack = true
			sim.dirty_save = true
			audio.play("click")
		elif act == "restart":
			_restart_game()
		return
	if world.fade > 0.02:
		return
	# 室内：只能点门回到花园
	if world.mode == "inside":
		if world.inside_door_hit(pos):
			if world.exit_house():
				audio.play("door")
		return
	# 1) HUD 速度按钮
	var b: String = hud.hit_button(pos)
	if b != "":
		match b:
			"pause":
				sim.speed = 0.0
			"1x":
				sim.speed = 1.0
			"2x":
				sim.speed = 2.0
			"4x":
				sim.speed = 4.0
			"next":
				_apply_events(sim.skip_day())
		sim.dirty_save = true
		audio.play("click")
		return
	# 1b) 村舍商店升级
	var sh: String = hud.hit_shop(pos)
	if sh != "":
		var r: String = sim.buy_upgrade(sh)
		if r != "":
			sim.push_log(r)
			audio.play("harvest" if r.begins_with("买到") else "deny")
			sim.dirty_save = true
		else:
			audio.play("deny")
		return
	# 2) 作物行（选种）
	var ci: int = hud.hit_crop(pos)
	if ci >= 0:
		if sim.selected_crop != ci:
			sim.selected_crop = ci
			sim.push_log("选中了%s种子。" % String(sim.CROPS[ci].name))
			sim.dirty_save = true
			audio.play("click")
		return
	# 3) 菜畦格：播种 / 浇水 / 收获 / 清枯（金币变化会浮字提示，保证点哪都有反馈）
	var pi: int = world.plot_at(pos)
	if pi >= 0:
		var before: int = sim.coins
		var msg: String = sim.tap_plot(pi)
		if msg != "":
			sim.push_log(msg)
			sim.dirty_save = true
			var gain: int = sim.coins - before
			var ftext := ""
			var fcol := Color("#ffe08a")
			if msg.begins_with("给"):
				world.spawn_drops(pi)
				audio.play("drop")
				ftext = "已浇水"
				fcol = Color("#9ad1f0")
			elif msg.begins_with("播种"):
				world.spawn_drops(pi)
				audio.play("plant")
				ftext = "播种 -%d 金" % -gain
				fcol = Color("#b7e6a0")
			elif msg.begins_with("收获"):
				audio.play("harvest")
				ftext = ("订单完成！+%d 金" % gain) if msg.contains("订单完成") else ("+%d 金" % gain)
			elif msg.begins_with("清掉"):
				audio.play("plant")
				ftext = "已清除"
				fcol = Color("#d0a06a")
			else:
				audio.play("deny")
				ftext = msg
				fcol = Color("#ff9a8a")
			if ftext != "":
				world.spawn_float_text(world._plot_center(pi) + Vector2(0.0, -42.0), ftext, fcol)
		else:
			audio.play("deny")
		return
	# 4) 屋门：走过去 → 开门 → 进屋
	if world.door_hit(pos):
		if world.go_to_door():
			sim.push_log("走向小屋……")
			audio.play("click")
		return
	# 4b) 樱花树：摇树掉花瓣/果子
	if world.tree_hit(pos):
		sim.push_log(world.shake_tree())
		audio.play("click")
		world.spawn_float_text(Vector2(world.CANOPY_CX, world.CANOPY_CY + 60.0), "摇了摇树", Color("#ffd0e2"))
		return
	# 5) 鱼池：投喂
	if world.pond_contains(pos):
		if world.feed_at(pos):
			sim.counters.fed = int(sim.counters.fed) + 1
			sim.push_log("喂了锦鲤。")
			sim.dirty_save = true
			audio.play("feed")
			world.spawn_float_text(pos + Vector2(0.0, -40.0), "喂了锦鲤", Color("#9ad1f0"))
		else:
			sim.push_log("鱼池结冰了，喂不了鱼。")
			audio.play("deny")
		return
	# 6) 树下落果：拾取换钱
	var fi: int = world.fruit_at(pos)
	if fi >= 0:
		var fpos: Vector2 = world.fruits[fi].pos
		var fname: String = world.collect_fruit(fi)
		if fname != "":
			var gain: int = sim.add_fruit_income()
			sim.push_log("捡到一颗掉落的%s。+%d 金" % [fname, gain])
			sim.dirty_save = true
			audio.play("harvest")
			world.spawn_float_text(fpos + Vector2(0.0, -30.0), "+%d 金" % gain, Color("#ffe08a"))
		return


func _restart_game() -> void:
	sim.new_game()
	world.reset_after_restart()
	hover_plot = -1
	audio.play("chime")


# ------------------------------------------------------------------ 通知

func _notification(what: int) -> void:
	var saving: bool = what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_GO_BACK_REQUEST
	if saving:
		if sim != null and not no_save:
			sim.save_game()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		hover_plot = -1


# ------------------------------------------------------------------ 截图自检

func _set_plots(defs: Array) -> void:
	for i in sim.PLOT_COUNT:
		sim.plots[i] = {"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false}
	for d in defs:
		var idx: int = int(d[0])
		var p: Dictionary = sim.plots[idx]
		p.crop = int(d[1])
		p.growth = float(d[2])
		p.watered = bool(d[3]) if (d as Array).size() > 3 else true
		p.ripe_days = 0.0
		p.dead = bool(d[4]) if (d as Array).size() > 4 else false


func _setup_shot_state() -> void:
	sim.new_game()
	sim.save_path = ""
	match shot_mode:
		"spring":
			sim.total_day = 6.0
		"summer":
			sim.total_day = 27.0
			sim._open_week(4, "Summer")
			_set_plots([
				[0, 0, 1.00], [1, 2, 0.85], [2, 5, 0.40], [3, 2, 0.55],
				[4, 0, 0.62], [5, 2, 1.00], [6, 5, 0.30], [7, 0, 1.00], [8, 5, 1.00],
			])
			world.fruits.append({"pos": Vector2(1590.0, 420.0), "vy": 0.0, "landed": true, "land_y": 420.0, "t": 30.0, "col": Color("#e0483a"), "r": 12.0})
		"autumn":
			sim.total_day = 48.0
			sim._open_week(7, "Autumn")
			_set_plots([
				[0, 4, 1.00], [1, 1, 0.70], [2, 3, 1.00], [3, 4, 0.90],
				[4, 6, 0.60], [5, 1, 1.00], [6, 3, 0.45], [7, 4, 1.00], [8, 6, 1.00],
			])
			world.fruits.append({"pos": Vector2(1560.0, 430.0), "vy": 0.0, "landed": true, "land_y": 430.0, "t": 30.0, "col": Color("#e8a03a"), "r": 12.0})
		"winter":
			sim.total_day = 69.0
			sim._open_week(10, "Winter")
			_set_plots([
				[4, 0, 0.0, false, true], [7, 1, 0.0, false, true],
			])
		"feed":
			sim.total_day = 27.5
			sim._open_week(4, "Summer")
			_set_plots([
				[0, 0, 1.00], [1, 2, 0.85], [2, 5, 0.40], [4, 0, 0.55],
				[5, 2, 1.00], [7, 5, 1.00],
			])
			world.feed_at(Vector2(world.POND_CX - 20.0, world.POND_CY - 6.0))
		"rain":
			sim.total_day = 8.0
			sim.rain = true
		"inside":
			sim.total_day = 6.0
			world.enter_inside_now()
		"door":
			sim.total_day = 6.0
			world.demo_open_door()
		"lost":
			sim.total_day = 30.0
			sim.hearts = 0
			sim.result = "lost"
			sim.orders_done = 1
			sim.score = 64
			sim.coins = 21
		"won":
			sim.total_day = 84.0
			sim.hearts = 2
			sim.result = "won"
			sim.orders_done = 17
			sim.score = 612
			sim.coins = 88
		"shop":
			sim.total_day = 10.0
			sim.coins = 64
		_:
			sim.total_day = 6.0


func _save_shot() -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and shot_path != "":
		DirAccess.make_dir_recursive_absolute(shot_path.get_base_dir())
		img.save_png(shot_path)
		print("SHOT_SAVED ", shot_path, " ", img.get_width(), "x", img.get_height())
	else:
		print("SHOT_FAILED")
	get_tree().quit()
