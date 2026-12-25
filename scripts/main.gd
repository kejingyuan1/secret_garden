extends Node2D
## 入口：串联模拟核心（sim）、花园世界（world）、信息面板（hud）与音效（audio），
## 处理缩放/平移、点击/触摸分发、确认弹框、结算弹层、自动存档与截图自检。

const SimScript := preload("res://scripts/sim.gd")
const AudioScript := preload("res://scripts/audio.gd")
const CloudScript := preload("res://scripts/cloud_client.gd")
const AuthUIScript := preload("res://scripts/auth_ui.gd")
const ZOOM_MIN := 0.55
const ZOOM_MAX := 3.2

var sim
var world: Node2D
var hud: Control
var audio: Node
var cloud
var auth_ui: Control
var hover_plot: int = -1
var save_timer: float = 0.0

# 镜头缩放与平移
var zoom: float = 1.0
var pointer_down: bool = false
var pointer_start := Vector2.ZERO
var pointer_moved: bool = false
var touches: Dictionary = {}
var pinch_dist: float = 0.0
const LONG_PRESS_TIME := 0.42
var press_item: String = ""
var press_time: float = 0.0
var press_triggered: bool = false
var press_world_offset := Vector2.ZERO
var pending_place: Dictionary = {}
var road_edit_mode: String = ""      # "" | "paint" | "erase"
var last_vp_size := Vector2.ZERO
var camera_pan := Vector2.ZERO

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
	cloud = CloudScript.new()
	cloud.name = "CloudClient"
	add_child(cloud)
	sim.cloud_client = cloud
	auth_ui = AuthUIScript.new()
	auth_ui.name = "AuthUI"
	auth_ui.main = self
	add_child(auth_ui)
	if save_override != "":
		sim.save_path = save_override
	if not no_save:
		var auth: Dictionary = SaveBackend.load_auth()
		if save_override == "" and not auth.is_empty() and String(auth.get("token", "")) != "":
			var pid: String = String(auth.get("player_id", ""))
			cloud.configure(String(auth.get("endpoint", cloud.DEFAULT_ENDPOINT)),
				String(auth.get("token", "")), pid, String(auth.get("display_name", "")))
			sim.cloud_enabled = true
			sim.player.player_id = pid
			sim.save_path = SaveBackend.save_path_for(pid)
			sim.load_game()
			cloud.me(Callable(self, "_on_me_checked"))
		else:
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
	get_tree().set_auto_accept_quit(false)
	last_vp_size = viewport_size()
	world.position = centered_offset()
	_clamp_camera()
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


func viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func centered_offset() -> Vector2:
	## 自适应宽屏：把 1920x1080 设计画布居中，两侧多出的区域由草地填充，不留黑边
	var vp: Vector2 = viewport_size()
	return Vector2((vp.x - 1920.0) * 0.5, (vp.y - 1080.0) * 0.5)


func view_center() -> Vector2:
	var vp: Vector2 = viewport_size()
	return Vector2(vp.x * 0.5 + 190.0, vp.y * 0.5)


func _process(delta: float) -> void:
	var vp: Vector2 = viewport_size()
	if vp != last_vp_size:
		last_vp_size = vp
		_apply_camera()
		_clamp_camera()
	if pointer_down and press_item != "" and not press_triggered and not pointer_moved \
		and world != null and world.drag_id == "" and hud.dialog.is_empty():
		press_time += delta
		if press_time >= LONG_PRESS_TIME:
			press_triggered = true
			pointer_moved = true
			if world.begin_drag(press_item):
				_update_press(pointer_start)
				audio.play("click")
				world.spawn_float_text(world.drag_origin + Vector2(0.0, -46.0), "拖动摆放中…", Color("#cfe8ff"))
			press_item = ""
	if shot_mode != "":
		shot_frames += 1
		if shot_frames == 60 and not shot_done:
			shot_done = true
			_save_shot()
	if shot_mode == "":
		var events: Array = sim.advance(delta)
		_apply_events(events)
		if world.take_door_confirm():
			hud.show_dialog("要进小屋看看吗？", "木门已经打开，屋里透出暖暖的灯光。", [
				{"id": "enter", "label": "进入小屋"},
				{"id": "cancel", "label": "留在花园"},
			])
			audio.play("door")
		save_timer += delta
		if not no_save and (save_timer >= 5.0 or (sim.dirty_save and save_timer >= 0.5)):
			save_timer = 0.0
			sim.save_game()
	hover_plot = world.plot_at(world.to_local(get_viewport().get_mouse_position()))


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


# ------------------------------------------------------------------ 镜头

func _apply_camera() -> void:
	world.position = centered_offset() + camera_pan


func _zoom_at(new_zoom: float, screen_pos: Vector2) -> void:
	new_zoom = clampf(new_zoom, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(new_zoom, zoom):
		return
	var before: Vector2 = (screen_pos - world.position) / zoom
	zoom = new_zoom
	world.scale = Vector2(zoom, zoom)
	world.position = screen_pos - before * zoom
	camera_pan = world.position - centered_offset()
	_clamp_camera()


func _clamp_camera() -> void:
	if is_equal_approx(zoom, 1.0):
		camera_pan = Vector2.ZERO
		_apply_camera()
		return
	var z: float = zoom
	var vp: Vector2 = viewport_size()
	var g: Rect2 = world.yard_rect()
	var min_x: float = 390.0 - g.end.x * z + 220.0
	var max_x: float = vp.x - g.position.x * z - 220.0
	var min_y: float = 0.0 - g.end.y * z + 220.0
	var max_y: float = vp.y - g.position.y * z - 220.0
	var base: Vector2 = centered_offset()
	var px: float = (min_x + max_x) * 0.5 if min_x > max_x else clampf(world.position.x, min_x, max_x)
	var py: float = (min_y + max_y) * 0.5 if min_y > max_y else clampf(world.position.y, min_y, max_y)
	camera_pan = Vector2(px, py) - base
	_apply_camera()


func _fit_yard() -> void:
	## 把整个庭院（含扩建区）居中放进取景框
	var yr: Rect2 = world.yard_rect()
	var fit: float = clampf((viewport_size().y - 80.0) / yr.size.y, ZOOM_MIN, 1.0)
	if fit >= 0.999:
		_zoom_at(1.0, view_center())
		return
	zoom = fit
	world.scale = Vector2(fit, fit)
	world.position = Vector2(viewport_size().x * 0.5 + 190.0, viewport_size().y * 0.5) - (yr.position + yr.size * 0.5) * fit
	camera_pan = world.position - centered_offset()
	_clamp_camera()


func _touch_dist() -> float:
	var keys: Array = touches.keys()
	if keys.size() < 2:
		return 0.0
	return (touches[keys[0]] as Vector2).distance_to(touches[keys[1]] as Vector2)


func _touch_mid() -> Vector2:
	var keys: Array = touches.keys()
	if keys.size() < 2:
		return view_center()
	return ((touches[keys[0]] as Vector2) + (touches[keys[1]] as Vector2)) * 0.5


# ------------------------------------------------------------------ 输入

func _on_back_pressed() -> void:
	## 返回键/ESC 不直接退出：先保存，再弹确认框
	if sim == null:
		return
	if not no_save:
		sim.save_game()
	if not hud.dialog.is_empty():
		hud.hide_dialog()
		if not pending_place.is_empty():
			pending_place = {}
			world.clear_drag()
		return
	if road_edit_mode != "":
		road_edit_mode = ""
		return
	if sim.result != "" and not sim.result_ack:
		return
	hud.show_dialog("要离开花园吗？", "进度已自动保存，下次打开可继续经营。", [
		{"id": "stay", "label": "继续玩"},
		{"id": "quit", "label": "退出游戏"},
	])
	audio.play("click")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.keycode == KEY_BACK):
			_on_back_pressed()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(zoom * 1.18, mb.position)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(zoom / 1.18, mb.position)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_press(mb.position)
			else:
				pointer_down = false
				_end_press(mb.position)
		return
	if event is InputEventMouseMotion and pointer_down:
		var mm: InputEventMouseMotion = event
		if (mm.position - pointer_start).length() > 10.0:
			pointer_moved = true
			if world.drag_id == "":
				press_item = ""   # 未长按就移动 = 平移视角/取消误触
		_update_press(mm.position)
		if world.drag_id != "":
			return
		if pointer_moved and absf(zoom - 1.0) > 0.01:
			world.position += mm.relative
			_clamp_camera()
		return
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			touches[st.index] = st.position
			if touches.size() == 1:
				_begin_press(st.position)
			elif touches.size() == 2:
				pointer_moved = true
				press_item = ""
				pinch_dist = _touch_dist()
		else:
			touches.erase(st.index)
			if touches.size() < 2:
				pinch_dist = 0.0
			if touches.is_empty():
				pointer_down = false
				_end_press(st.position)
		return
	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		touches[sd.index] = sd.position
		if touches.size() >= 2:
			var nd: float = _touch_dist()
			if pinch_dist > 1.0 and nd > 1.0:
				_zoom_at(zoom * nd / pinch_dist, _touch_mid())
			pinch_dist = nd
			pointer_moved = true
		else:
			if pointer_down and (sd.position - pointer_start).length() > 12.0:
				pointer_moved = true
				if world.drag_id == "":
					press_item = ""
			_update_press(sd.position)
			if world.drag_id != "":
				return
			if pointer_moved and absf(zoom - 1.0) > 0.01:
				world.position += sd.relative
				_clamp_camera()


func _begin_press(screen_pos: Vector2) -> void:
	## 按下：先记录候选物件，必须长按 0.42 秒才进入拖动，避免误触
	pointer_down = true
	pointer_start = screen_pos
	pointer_moved = false
	press_item = ""
	press_time = 0.0
	press_triggered = false
	if not hud.dialog.is_empty() or sim.result != "" or world.mode != "outside" or road_edit_mode != "":
		return
	var local: Vector2 = world.to_local(screen_pos)
	var id: String = world.item_at(local)
	if id == "":
		return
	var it: Dictionary = sim.find_item(id)
	if it.is_empty():
		return
	press_item = id
	press_world_offset = local - Vector2(float(it.x), float(it.y))


func _update_press(screen_pos: Vector2) -> void:
	if world.drag_id != "":
		world.update_drag(world.to_local(screen_pos) - press_world_offset)


func _end_press(screen_pos: Vector2) -> void:
	if world.drag_id != "" and pending_place.is_empty():
		_finish_item_drag()
		return
	press_item = ""
	if not pointer_moved and not press_triggered:
		_handle_tap(screen_pos)


func _finish_item_drag() -> void:
	## 松手：绿色落点弹框确认；红色落点直接拒绝并留在原位
	if world.drag_target.distance_to(world.drag_origin) < 6.0:
		world.clear_drag()
		return
	if world.drag_valid:
		pending_place = {"id": world.drag_id, "target": world.drag_target}
		var it: Dictionary = sim.find_item(world.drag_id)
		var nm: String = "菜畦" if String(it.kind) == "bed" else ("鱼池" if String(it.kind) == "pond" else ("小屋" if String(it.kind) == "cottage" else "樱花树"))
		hud.show_dialog("把%s放在这里吗？" % nm, "落点显示绿色，表示此处可以摆放；确认后会保存到新位置。", [
			{"id": "place", "label": "放在此处"},
			{"id": "place_cancel", "label": "取消"},
		])
	else:
		world.clear_drag()
		world.spawn_float_text(world.drag_target + Vector2(0.0, -30.0), "这里有东西挡着，放不下", Color("#ff8a7a"))
		audio.play("deny")


func _handle_tap(pos: Vector2) -> void:
	_on_click(pos)
	# 每次有效操作立即落盘（持久化：点一下就算数，杀进程也不丢）
	if sim != null and not no_save and sim.dirty_save:
		sim.save_game()
		save_timer = 0.0


func _on_click(pos: Vector2) -> void:
	if sim == null:
		return
	if auth_ui != null and auth_ui.visible:
		return
	if hud.hit_account(pos):
		open_auth_ui()
		audio.play("click")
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
	# 1) 确认弹框（进屋询问等）
	if not hud.dialog.is_empty():
		var dact: String = hud.hit_dialog(pos)
		if dact == "enter":
			hud.hide_dialog()
			world.start_enter()
			audio.play("door")
		elif dact == "place":
			hud.hide_dialog()
			if not pending_place.is_empty():
				var pid: String = String(pending_place.id)
				var pt: Vector2 = pending_place.target
				pending_place = {}
				if sim.move_item(pid, pt.x, pt.y):
					sim.dirty_save = true
					if not no_save:
						sim.save_game()
					save_timer = 0.0
					world.clear_drag()
					world.spawn_float_text(pt + Vector2(0.0, -46.0), "已摆放", Color("#b8f0c0"))
					audio.play("harvest")
		elif dact == "place_cancel":
			hud.hide_dialog()
			pending_place = {}
			world.clear_drag()
			audio.play("click")
		elif dact == "stay":
			hud.hide_dialog()
			audio.play("click")
		elif dact == "quit":
			if sim != null and not no_save:
				sim.save_game()
			get_tree().quit()
		elif dact == "cancel" or dact == "close":
			hud.hide_dialog()
			if dact == "cancel":
				world.cancel_door()
			audio.play("click")
		return
	# 1b) 道路规划模式：任意铺设/铲除道路瓦片，与底图完全解耦
	if road_edit_mode != "":
		var rt: String = hud.hit_road_tool(pos)
		if rt == "road_paint":
			road_edit_mode = "paint"
			audio.play("click")
			return
		if rt == "road_erase":
			road_edit_mode = "erase"
			audio.play("click")
			return
		if rt == "road_done":
			road_edit_mode = ""
			sim.push_log("道路规划完成。")
			audio.play("click")
			return
		if hud.hit_zoom(pos) != "":
			pass  # 交给下方缩放控件处理
		elif pos.x < 400.0:
			return
		else:
			var wpos: Vector2 = world.to_local(pos)
			if world.paint_road_at(wpos, road_edit_mode == "paint"):
				sim.dirty_save = true
				audio.play("plant" if road_edit_mode == "paint" else "click")
			else:
				audio.play("deny")
			return
	# 2) 右下角缩放控件
	var zid: String = hud.hit_zoom(pos)
	if zid != "":
		match zid:
			"zoom_in":
				_zoom_at(zoom * 1.25, view_center())
			"zoom_out":
				_zoom_at(zoom / 1.25, view_center())
			"zoom_reset":
				_zoom_at(1.0, view_center())
		audio.play("click")
		return
	if world.fade > 0.02:
		return
	var wpos: Vector2 = world.to_local(pos)
	# 室内：点木床休息到次日（游戏内自主节奏）；点门回到花园
	if world.mode == "inside":
		if world.inside_bed_hit(wpos):
			var evs: Array = sim.retire_to_bed()
			if not evs.is_empty():
				_apply_events(evs)
				sim.dirty_save = true
				sim.save_game()
				world.spawn_float_text(wpos + Vector2(0.0, -36.0), "睡了一觉，迎来新的一天", Color("#ffe08a"))
		elif world.inside_door_hit(wpos):
			if world.exit_house():
				audio.play("door")
		return
	# 3) 订单卡片：交付背包里能交的作物
	var oi: int = hud.hit_order(pos)
	if oi >= 0:
		var r: String = sim.deliver_all()
		if r != "":
			sim.push_log(r)
			sim.dirty_save = true
			audio.play("harvest")
			world.spawn_float_text(Vector2(world.CANOPY_CX - 420.0, 520.0), "交付订单", Color("#8fdc5a"))
		else:
			audio.play("deny")
		return
	# 4) 背包：交付 / 卖出
	var bag: Dictionary = hud.hit_bag(pos)
	if not bag.is_empty():
		var cid: String = String(bag.id)
		var msg: String = sim.deliver_item(cid) if String(bag.action) == "deliver" else sim.sell_item(cid)
		if msg != "":
			sim.push_log(msg)
			sim.dirty_save = true
			audio.play("harvest" if String(bag.action) == "sell" or msg.contains("订单完成") else "click")
		else:
			audio.play("deny")
		return
	# 5) 村舍商店 / 庭院升级 / 围栏规划入口
	var sh: String = hud.hit_shop(pos)
	if sh != "":
		if sh == "fence":
			road_edit_mode = "paint"
			sim.push_log("道路规划：点格子铺路，可切换铲路，完成后点绿色对勾。")
			audio.play("click")
			return
		if sh == "yard":
			var yr: String = sim.upgrade_yard()
			if yr != "":
				sim.push_log(yr)
				var ok: bool = yr.contains("扩建为")
				audio.play("harvest" if ok else "deny")
				if ok:
					_fit_yard()
				world.spawn_float_text(world._plot_center(9 if sim.yard_level > 1 else 0) + Vector2(0.0, -60.0),
					"庭院扩建！" if ok else "金币不足", Color("#8fdc5a") if ok else Color("#ff9a8a"))
			else:
				audio.play("deny")
			return
		var sr: String = sim.buy_upgrade(sh)
		if sr != "":
			sim.push_log(sr)
			audio.play("harvest" if sr.begins_with("买到") else "deny")
			sim.dirty_save = true
		else:
			audio.play("deny")
		return
	# 6) 种子行
	var ci: int = hud.hit_crop(pos)
	if ci >= 0:
		if sim.selected_crop != ci:
			sim.selected_crop = ci
			sim.push_log("选中了%s种子。" % String(sim.CROPS[ci].name))
			sim.dirty_save = true
			audio.play("click")
		return
	# 7) 点动物（锦鲤 / 兔子 / 麻雀）→ 受惊跑开
	var ani: Dictionary = world.animal_at(wpos)
	if not ani.is_empty():
		var amsg: String = world.scare_animal(wpos)
		if amsg != "":
			sim.push_log(amsg)
			world.spawn_float_text(wpos + Vector2(0.0, -36.0), "跑开啦！", Color("#ffe08a"))
			audio.play("feed" if String(ani.type) == "fish" else "click")
		return
	# 8) 屋门：走过去 → 开门 → 弹框询问是否进入
	if world.door_hit(wpos):
		if world.go_to_door():
			sim.push_log("走向小屋……")
			audio.play("click")
		return
	# 9) 菜畦格：播种 / 浇水 / 收获 / 清枯
	var pi: int = world.plot_at(wpos)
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
				ftext = "收获 · 已入背包"
				fcol = Color("#ffe08a")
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
	# 10) 树下落果：拾取换钱
	var fi: int = world.fruit_at(wpos)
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
	# 11) 鱼池：投喂 / 冬季敲冰
	if world.pond_contains(wpos):
		if world.feed_at(wpos):
			sim.counters.fed = int(sim.counters.fed) + 1
			sim.push_log("喂了锦鲤。")
			sim.dirty_save = true
			audio.play("feed")
			world.spawn_float_text(wpos + Vector2(0.0, -40.0), "喂了锦鲤", Color("#9ad1f0"))
		else:
			world.poke_ice(wpos)
			sim.push_log("鱼池结冰了，敲了敲冰面。")
			audio.play("click")
			world.spawn_float_text(wpos + Vector2(0.0, -40.0), "冰面纹丝不动", Color("#cfefff"))
		return
	# 12) 樱花树：摇树掉花瓣/果子
	if world.tree_hit(wpos):
		sim.push_log(world.shake_tree())
		audio.play("click")
		world.spawn_float_text(Vector2(world.CANOPY_CX, world.CANOPY_CY + 60.0), "摇了摇树", Color("#ffd0e2"))
		return
	# 13) 外栅栏：围栏规划 / 大地图入口
	if world.fence_hit(wpos):
		_show_fence_dialog()
		audio.play("click")
		return
	# 14) 花草/灌木/藤架/烟囱/石灯/篱笆
	var prop_msg: String = world.poke_prop(wpos)
	if prop_msg != "":
		sim.push_log(prop_msg)
		audio.play("click")
		world.spawn_float_text(wpos + Vector2(0.0, -28.0), "沙沙…", Color("#d6f0c8"))
		return
	# 14) 空地：农夫走过去
	if world.walk_to(wpos):
		audio.play("click")


func _show_fence_dialog() -> void:
	var info: Dictionary = world.fence_plan_info()
	var body: String = "庭院 Lv.%d · %s，已开垦 %d/%d 格。\n" % [sim.yard_level, String(info.get("style", "木篱笆")), sim.plots.size(), sim.MAX_PLOTS]
	body += "物件属性：道路 Lv.%d · 池塘 Lv.%d · 果树 Lv.%d · 菜畦 Lv.%d。\n" % [sim.attr_level("road"), sim.attr_level("pond"), sim.attr_level("tree"), sim.attr_level("bed")]
	body += "按住菜畦、鱼池、树木可拖动摆放；升级庭院自动提升上述等级。\n自由围栏、多人庭院与大地图迁徙已预留围栏段与归属数据，将在后续版本开放。"
	hud.show_dialog("围栏规划 · 大地图入口", body, [{"id": "close", "label": "知道了"}])


func _restart_game() -> void:
	hud.hide_dialog()
	pending_place = {}
	road_edit_mode = ""
	world.clear_drag()
	_zoom_at(1.0, view_center())
	sim.new_game()
	world.reset_after_restart()
	hover_plot = -1
	audio.play("chime")


# ------------------------------------------------------------------ 通知

func _notification(what: int) -> void:
	var saving: bool = what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT
	if saving:
		if sim != null and not no_save:
			sim.save_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		hover_plot = -1
		touches.clear()
		pointer_down = false
		press_item = ""
		press_triggered = false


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
		"run":
			sim.total_day = 6.0
			world.walk_to(Vector2(float(world.player.pos.x) + 360.0, float(world.player.pos.y) - 40.0))
		"run_front":
			sim.total_day = 6.0
			world.player.pos = Vector2(1140.0, 600.0)
			world.walk_to(Vector2(1140.0, 1000.0))
		"auth_login":
			sim.total_day = 6.0
			auth_ui.open("login")
		"auth_account":
			sim.total_day = 6.0
			cloud.configure(cloud.DEFAULT_ENDPOINT, "demo_token", "p_demo", "爸爸")
			auth_ui.open("account")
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
		"yard3":
			sim.total_day = 6.0
			sim.coins = 300
			sim.upgrade_yard()
			sim.upgrade_yard()
			world.position = Vector2(0.0, -247.0)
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


# ------------------------------------------------------------------ 账号与云同步

func open_auth_ui() -> void:
	if auth_ui != null:
		auth_ui.open()


func _on_me_checked(code: int, body: Dictionary) -> void:
	if code == 200:
		var p: Dictionary = body.get("player", {})
		cloud.player_id = String(p.get("player_id", cloud.player_id))
		cloud.display_name = String(p.get("display_name", cloud.display_name))
		sim.player.display_name = cloud.display_name
		cloud.fetch_state(cloud.player_id, Callable(self, "_on_cloud_state_loaded"))
		return
	# 登录态失效：清凭据并回落本地访客档，不阻断游玩；测试 --save= 覆盖路径优先
	var saved_ep: String = cloud.endpoint
	SaveBackend.clear_auth()
	cloud.configure(saved_ep)
	sim.cloud_enabled = false
	if save_override == "":
		sim.save_path = SaveBackend.save_path_for("local")
		sim.load_game()


func _on_auth_response(code: int, body: Dictionary) -> void:
	if code != 200 and code != 201:
		auth_ui.set_status(String(body.get("error", "登录失败")), true)
		return
	var p: Dictionary = body.get("player", {})
	var pid: String = String(p.get("player_id", ""))
	var display: String = String(p.get("display_name", ""))
	var tok: String = String(body.get("token", ""))
	if pid == "" or tok == "":
		auth_ui.set_status("服务端返回信息不完整。", true)
		return
	cloud.configure(cloud.endpoint, tok, pid, display)
	SaveBackend.save_auth({"endpoint": cloud.endpoint, "token": tok, "player_id": pid, "display_name": display})
	sim.cloud_enabled = true
	sim.player.player_id = pid
	sim.player.display_name = display
	sim.save_path = SaveBackend.save_path_for(pid)
	if not sim.load_game():
		sim.new_game()
		sim.player.player_id = pid
		sim.player.display_name = display
	cloud.fetch_state(pid, Callable(self, "_on_cloud_state_loaded"))
	auth_ui.close()
	audio.play("chime")


func _on_cloud_state_loaded(code: int, body: Dictionary) -> void:
	if code == 200:
		if sim.apply_cloud_state(body):
			sim.player.player_id = cloud.player_id
			sim.player.display_name = cloud.display_name
			world.reset_after_restart()
			sim.sync_status = "已同步"
		return
	if code == 404:
		sim.save_game()
		sim.sync_status = "已同步"
		return
	sim.sync_status = "离线 · 待同步"
	if auth_ui != null and auth_ui.visible:
		auth_ui.set_status("云端读取失败：%s" % String(body.get("error", "网络错误")), true)


func auth_offline() -> void:
	var saved_ep: String = cloud.endpoint
	SaveBackend.clear_auth()
	cloud.configure(saved_ep)
	sim.cloud_enabled = false
	sim.save_path = SaveBackend.save_path_for("local")
	sim.load_game()
	sim.sync_status = "本地"


func auth_logout() -> void:
	if not no_save:
		sim.save_game()
	auth_offline()
