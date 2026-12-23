extends SceneTree
## 无头压力测试：4x 加速 + 周期性点击菜畦/鱼池/商店/结算弹层，验证脚本无报错、时间可长期推进。
## 追加 --secs=<秒>（默认 30）、--startday=<天>（提前到某天，如 60 秋冬交界附近）。

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().size = Vector2i(1920, 1080)
	var secs := 30.0
	var start_day := -1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--secs="):
			secs = float(a.substr(7))
		elif a.begins_with("--startday="):
			start_day = float(a.substr(11))
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	main.sim.save_path = ""
	main.sim.speed = 4.0
	main.sim.coins = 500
	if start_day >= 0.0:
		main.sim.total_day = start_day
	print("SOAK_START speed=", main.sim.speed, " start_day=", main.sim.day_index())
	var t0 := Time.get_ticks_msec()
	var frames := 0
	var next_click := 0
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		await process_frame
		frames += 1
		if frames >= next_click:
			next_click = frames + 12
			# 结算弹层出现：点弹层第一个按钮（输→重开；赢→继续）
			if main.sim.result != "" and not main.sim.result_ack:
				var btns: Array = main.hud._overlay_buttons()
				if not btns.is_empty():
					main._on_click((btns[0].rect as Rect2).get_center())
			else:
				# 轮询点 9 块菜畦（自动种/浇/收/清枯）+ 鱼池 + 拾取落果
				for i in 9:
					if main.world.mode == "outside":
						main._on_click(main.world._plot_center(i))
				if main.world.mode == "outside":
					main._on_click(Vector2(main.world.POND_CX, main.world.POND_CY))
				for fi in range(main.world.fruits.size() - 1, -1, -1):
					var fr: Dictionary = main.world.fruits[fi]
					if bool(fr.landed):
						main._on_click(fr.pos)
				# 钱多时买升级
				if main.sim.coins > 60:
					main.sim.buy_upgrade("can")
					main.sim.buy_upgrade("greenhouse")
		if frames % 600 == 0:
			print("SOAK_TICK frames=", frames, " day=", main.sim.day_index(), " season=", main.sim.season_name(), " coins=", main.sim.coins, " hearts=", main.sim.hearts, " result=", main.sim.result, " particles=", main.world.particles.size(), " fruits=", main.world.fruits.size())
	print("SOAK_OK frames=", frames, " day=", main.sim.day_index(), " week=", main.sim.week_number(), " season=", main.sim.season_name(), " hearts=", main.sim.hearts, " coins=", main.sim.coins, " score=", main.sim.score, " orders_done=", main.sim.orders_done, " result=", main.sim.result, " particles=", main.world.particles.size())
	quit()
