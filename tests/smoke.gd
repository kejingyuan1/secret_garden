extends SceneTree
## 无头冒烟测试（经营玩法 v2）：经济/订单/升级/周结算/胜败/季节/存档往返。不碰玩家正式存档。

const SimScript := preload("res://scripts/sim.gd")


func _init() -> void:
	var sim = SimScript.new()
	sim.save_path = "user://smoke_test_save.json"
	sim.new_game()
	print("[1] start week=", sim.week_number(), " coins=", sim.coins, " hearts=", sim.hearts, " orders=", sim.orders.size(), " hint='", sim.next_hint(), "'")

	# 教学单：收掉已成熟的 Beetroot → 订单完成 + 周奖励
	var m1: String = sim.tap_plot(4)
	print("[2] pick beetroot -> ", m1, " | coins=", sim.coins, " score=", sim.score, " orders_done=", sim.orders_done, " order_done=", sim.orders[0].done)

	# 花 3c 买番茄种子播种、浇水
	var m2: String = sim.tap_plot(3)
	var c_after_plant: int = sim.coins
	print("[3] plant plot3 -> ", m2, " | coins=", c_after_plant)
	print("[4] water -> ", sim.tap_plot(3), " / again -> ", sim.tap_plot(3), " watered=", sim.counters.watered)

	# 商店
	print("[5] buy can -> ", sim.buy_upgrade("can"), " | coins=", sim.coins, " can=", sim.upgrades.can)
	print("[6] buy can again -> '", sim.buy_upgrade("can"), "'")
	print("[7] buy greenhouse (too poor) -> ", sim.buy_upgrade("greenhouse"), " | coins=", sim.coins)

	# 没钱播种应被拒绝
	var poor = SimScript.new()
	poor.new_game()
	poor.coins = 0
	var before_crop: int = poor.plots[3].crop
	print("[8] plant with 0 coins -> ", poor.tap_plot(3), " | crop=", poor.plots[3].crop, " (before ", before_crop, ")")

	# 推进 21 天：跨到夏季；把 hearts 调高以观察季节与订单轮换（避免中途判负）
	sim.hearts = 9
	var days_settled := 0
	for i in 21 * 60:
		var evs: Array = sim.advance(1.0)
		days_settled += evs.size()
	var season_now: String = sim.season_name()
	var only_summer := true
	for o in sim.orders:
		for id in (o.items as Dictionary).keys():
			if not ["tomato", "squash", "onion"].has(String(id)):
				only_summer = false
	print("[9] after 21d: days=", days_settled, " day=", sim.day_index(), " week=", sim.week_number(), " season=", season_now, " hearts=", sim.hearts, " orders=", sim.orders.size(), " only_summer_crops=", only_summer)

	# 判负：把爱心设为 1，跳到下一个周结算（漏单扣心 → 0）
	sim.hearts = 1
	var guard := 0
	while sim.result == "" and guard < 30:
		sim.skip_day()
		guard += 1
	print("[10] lose check: result=", sim.result, " hearts=", sim.hearts, " blocked=", sim.is_blocked(), " skip_blocked=", sim.skip_day().size() == 0)

	# 通关：新档直接推到第 84 天
	var w = SimScript.new()
	w.save_path = ""
	w.new_game()
	w.total_day = 83.0
	w.skip_day()
	print("[11] win check: day=", w.day_index(), " result=", w.result, " blocked=", w.is_blocked())
	w.result_ack = true
	print("[12] after ack: blocked=", w.is_blocked(), " skip works=", w.skip_day().size() == 1)

	# 温室 + 洒水壶 II：过季也能长，且自动浇水
	var g = SimScript.new()
	g.save_path = ""
	g.new_game()
	g.coins = 200
	g.buy_upgrade("can")
	g.buy_upgrade("greenhouse")
	g.selected_crop = 4  # Pumpkin 仅秋季
	g.tap_plot(3)
	for k in 3:
		g.skip_day()
	var gp: Dictionary = g.plots[3]
	print("[13] greenhouse spring pumpkin: crop=", gp.crop, " growth=", snappedf(float(gp.growth), 0.01), " dead=", gp.dead, " watered=", gp.watered)

	# 存档往返
	sim.save_game()
	var loaded = SimScript.new()
	loaded.save_path = sim.save_path
	var ok: bool = loaded.load_game()
	print("[14] save/load ok=", ok, " coins=", loaded.coins, " hearts=", loaded.hearts, " upgrades=", loaded.upgrades, " orders=", loaded.orders.size(), " done=", loaded.orders[0].done, " result=", loaded.result)

	# 损坏/旧版本存档拒绝
	var f := FileAccess.open("user://smoke_bad.json", FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	loaded.save_path = "user://smoke_bad.json"
	print("[15] corrupt save rejected=", not loaded.load_game(), " week=", loaded.week_number())

	var f2 := FileAccess.open("user://smoke_v1.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify({"version": 1, "total_day": 10.0, "plots": []}))
	f2.close()
	loaded.save_path = "user://smoke_v1.json"
	print("[16] v1 save rejected=", not loaded.load_game())

	for path in ["user://smoke_test_save.json", "user://smoke_bad.json", "user://smoke_v1.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SMOKE DONE")
	quit()
