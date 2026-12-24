extends SceneTree
## 端到端状态机测试（无头）：播种 → 点屋门 → 开门 → 弹框确认 → 进入室内 → 点室内门 → 回花园。
## 同时验证缩放坐标映射、摇树、动物受惊、池塘投喂与背包交付。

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
	main.sim.speed = 0.0
	var w = main.world
	print("[1] initial mode=", w.mode, " player=", w.player.pos, " door_open=", w.door_open, " critters=", w.critters.size())

	# 点一个空地播种（plot 3）
	main._on_click(Vector2(w.BED_COLS[0], float(w.BED_ROWS[1])))
	await process_frame
	print("[2] after click plot3: crop=", main.sim.plots[3].crop, " growth=", main.sim.plots[3].growth)

	# 点树 → 树冠摇动 + 粒子爆发
	var before_p: int = w.particles.size()
	main._on_click(Vector2(w.CANOPY_CX, w.CANOPY_CY))
	await process_frame
	print("[3] tree shake=", snappedf(w.tree_shake, 0.02), " particles ", before_p, "->", w.particles.size())

	# 点小动物 → 受惊跑开
	var c0: Dictionary = w.critters[0]
	var cpos: Vector2 = c0.pos
	main._on_click(cpos + Vector2(0.0, 16.0))
	await process_frame
	print("[4] critter0 state=", w.critters[0].state, " speed=", snappedf((w.critters[0].vel as Vector2).length(), 0.0))

	# 点鱼池空白处 → 投喂 + 波纹（避开鱼身，鱼身点击会受惊）
	var fp := Vector2(w.POND_CX, w.POND_CY)
	for k in 36:
		var cand := Vector2(w.POND_CX + cos(float(k) * 0.9) * 70.0, w.POND_CY + sin(float(k) * 0.9) * 50.0)
		var near := false
		for f in w.fish:
			if (f.pos as Vector2).distance_to(cand) < 48.0:
				near = true
				break
		if not near:
			fp = cand
			break
	main._on_click(fp)
	await process_frame
	print("[5] feed_timer=", snappedf(w.feed_timer, 0.1), " fed=", main.sim.counters.fed)

	# 点屋门 → 走过去 → 开门 → 弹框确认
	var clicked: bool = w.door_hit(w.door_tap().get_center())
	main._on_click(w.door_tap().get_center())
	await process_frame
	print("[6] door_hit=", clicked, " walking=", w.player.walking, " path_len=", (w.player.path as Array).size())
	var frames := 0
	while main.hud.dialog.is_empty() and frames < 4000:
		await process_frame
		frames += 1
	print("[7] door dialog=", main.hud.dialog.title, " door_open=", snappedf(w.door_open, 0.01), " frames=", frames, " mode=", w.mode)

	# 先选"留在花园" → 门关上，不进屋
	var cancel_btn: Dictionary = main.hud.dialog.buttons[1]
	main._on_click((cancel_btn.rect as Rect2).get_center())
	frames = 0
	while w.door_close_timer > 0.0 and frames < 200:
		await process_frame
		frames += 1
	print("[8] cancel door: mode=", w.mode, " door_open=", snappedf(w.door_open, 0.01))

	# 再点门 → 选"进入小屋"
	main._on_click(w.door_tap().get_center())
	frames = 0
	while main.hud.dialog.is_empty() and frames < 4000:
		await process_frame
		frames += 1
	var enter_btn: Dictionary = main.hud.dialog.buttons[0]
	main._on_click((enter_btn.rect as Rect2).get_center())
	frames = 0
	while w.mode == "outside" and frames < 600:
		await process_frame
		frames += 1
	print("[9] after enter: mode=", w.mode, " frames=", frames)

	# 等淡入结束，再点室内门回到外面
	frames = 0
	while w.fade_dir != 0 and frames < 600:
		await process_frame
		frames += 1
	var inside_hit: bool = w.inside_door_hit(Vector2(560.0, 700.0))
	main._on_click(Vector2(560.0, 700.0))
	frames = 0
	while w.mode == "inside" and frames < 4000:
		await process_frame
		frames += 1
	print("[10] inside_door_hit=", inside_hit, " back mode=", w.mode, " frames=", frames)

	# 缩放坐标映射：放大 2 倍后，点世界坐标的树仍命中树
	main._zoom_at(2.0, Vector2(1200.0, 540.0))
	var tree_screen: Vector2 = w.to_global(Vector2(w.CANOPY_CX, w.CANOPY_CY))
	var tree_local: Vector2 = w.to_local(tree_screen)
	print("[11] zoom=", main.zoom, " world.position=", w.position, " tree_screen=", tree_screen, " roundtrip=", snappedf(tree_local.x, 0.1), ",", snappedf(tree_local.y, 0.1), " hit=", w.tree_hit(tree_local))

	# 背包交付教学单：收成熟甜菜根（不自动结算），点订单卡片交付
	var plot4_screen: Vector2 = w.to_global(Vector2(w.BED_COLS[1], float(w.BED_ROWS[1])))
	frames = 0
	while w.fade > 0.02 and frames < 400:
		await process_frame
		frames += 1
	main._on_click(plot4_screen)
	await process_frame
	var bag_before: Dictionary = main.sim.inventory.duplicate()
	var order_rect: Rect2 = main.hud.order_rects[0].rect
	main._on_click(order_rect.get_center())
	await process_frame
	print("[12] bag before=", bag_before, " after=", main.sim.inventory, " orders_done=", main.sim.orders_done, " coins=", main.sim.coins)

	print("E2E DONE")
	quit()
