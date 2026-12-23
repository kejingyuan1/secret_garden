extends SceneTree
## 无头冒烟测试（v3 背包仓库版）：经济/订单/背包交付/卖出/升级/周结算/胜败/季节/存档迁移。

const SimScript := preload("res://scripts/sim.gd")


func _init() -> void:
	var sim = SimScript.new()
	sim.save_path = "user://smoke_test_save.json"
	sim.new_game()
	print("[1] start week=", sim.week_number(), " coins=", sim.coins, " hearts=", sim.hearts, " orders=", sim.orders.size(), " hint='", sim.next_hint(), "'")

	# 教学单：收 Beetroot → 进背包，金币不变；再交付 → 订单完成 + 周奖励
	var m1: String = sim.tap_plot(4)
	print("[2] pick beetroot -> ", m1, " | coins=", sim.coins, " bag=", sim.inventory, " orders_done=", sim.orders_done)
	var d1: String = sim.deliver_item("beetroot")
	print("[3] deliver beetroot -> ", d1, " | coins=", sim.coins, " hearts=", sim.hearts, " orders_done=", sim.orders_done, " order_done=", sim.orders[0].done, " bag=", sim.inventory)

	# 花 3c 买番茄种子播种、浇水、收获入背包、卖出
	var m2: String = sim.tap_plot(3)
	var c_after_plant: int = sim.coins
	print("[4] plant plot3 -> ", m2, " | coins=", c_after_plant)
	print("[5] water -> ", sim.tap_plot(3), " / again -> ", sim.tap_plot(3), " watered=", sim.counters.watered)
	sim.plots[3].growth = 1.0
	print("[6] harvest -> ", sim.tap_plot(3), " | bag=", sim.inventory, " coins=", sim.coins)
	print("[7] sell tomato -> ", sim.sell_item("tomato"), " | coins=", sim.coins, " bag=", sim.inventory)
	print("[8] sell empty -> '", sim.sell_item("tomato"), "'")

	# 商店
	sim.coins = 100
	print("[9] buy can -> ", sim.buy_upgrade("can"), " | coins=", sim.coins, " can=", sim.upgrades.can)
	print("[10] buy can again -> '", sim.buy_upgrade("can"), "'")
	print("[11] buy greenhouse -> ", sim.buy_upgrade("greenhouse"), " | coins=", sim.coins)

	# 没钱播种应被拒绝
	var poor = SimScript.new()
	poor.save_path = ""
	poor.new_game()
	poor.coins = 0
	var before_crop: int = poor.plots[3].crop
	print("[12] plant with 0 coins -> ", poor.tap_plot(3), " | crop=", poor.plots[3].crop, " (before ", before_crop, ")")

	# 推进 21 天：跨到夏季；把 hearts 调高以观察季节与订单轮换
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
	print("[13] after 21d: days=", days_settled, " day=", sim.day_index(), " week=", sim.week_number(), " season=", season_now, " hearts=", sim.hearts, " orders=", sim.orders.size(), " only_summer_crops=", only_summer)

	# 背包交付全部（订单可能有多种，直接造库存）
	sim.inventory = {}
	for o in sim.orders:
		for id in (o.items as Dictionary).keys():
			sim.inventory[String(id)] = int(o.items[id])
	var before_orders: int = sim.orders_done
	var da: String = sim.deliver_all()
	print("[14] deliver_all -> ", da, " | orders_done ", before_orders, "->", sim.orders_done, " bag=", sim.inventory)

	# 判负
	sim.hearts = 1
	var guard := 0
	while sim.result == "" and guard < 30:
		sim.skip_day()
		guard += 1
	print("[15] lose check: result=", sim.result, " hearts=", sim.hearts, " blocked=", sim.is_blocked(), " skip_blocked=", sim.skip_day().size() == 0)

	# 通关
	var w = SimScript.new()
	w.save_path = ""
	w.new_game()
	w.total_day = 83.0
	w.skip_day()
	print("[16] win check: day=", w.day_index(), " result=", w.result, " blocked=", w.is_blocked())
	w.result_ack = true
	print("[17] after ack: blocked=", w.is_blocked(), " skip works=", w.skip_day().size() == 1)

	# 温室 + 洒水壶 II
	var g = SimScript.new()
	g.save_path = ""
	g.new_game()
	g.coins = 200
	g.buy_upgrade("can")
	g.buy_upgrade("greenhouse")
	g.selected_crop = 4
	g.tap_plot(3)
	for k in 3:
		g.skip_day()
	var gp: Dictionary = g.plots[3]
	print("[18] greenhouse spring pumpkin: crop=", gp.crop, " growth=", snappedf(float(gp.growth), 0.01), " dead=", gp.dead, " watered=", gp.watered)

	# v3 存档往返（含背包）
	sim.inventory = {"tomato": 2, "carrot": 1}
	sim.save_game()
	var loaded = SimScript.new()
	loaded.save_path = sim.save_path
	var ok: bool = loaded.load_game()
	print("[19] save/load ok=", ok, " coins=", loaded.coins, " hearts=", loaded.hearts, " inventory=", loaded.inventory, " done=", loaded.orders[0].done, " result=", loaded.result)

	# 损坏档拒绝
	var f := FileAccess.open("user://smoke_bad.json", FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	loaded.save_path = "user://smoke_bad.json"
	print("[20] corrupt save rejected=", not loaded.load_game(), " week=", loaded.week_number())

	# v2 迁移（背包为空，其余进度保留）
	var f2 := FileAccess.open("user://smoke_v2.json", FileAccess.WRITE)
	f2.store_string(JSON.stringify({"version": 2, "total_day": 30.0, "plots": [], "coins": 77, "hearts": 4}))
	f2.close()
	loaded.save_path = "user://smoke_v2.json"
	var ok2: bool = loaded.load_game()
	print("[21] v2 migrate ok=", ok2, " day=", loaded.day_index(), " coins=", loaded.coins, " inventory=", loaded.inventory)

	# v1 迁移
	var f3 := FileAccess.open("user://smoke_v1.json", FileAccess.WRITE)
	f3.store_string(JSON.stringify({"version": 1, "total_day": 10.0, "plots": []}))
	f3.close()
	loaded.save_path = "user://smoke_v1.json"
	var ok3: bool = loaded.load_game()
	print("[22] v1 migrate ok=", ok3, " week=", loaded.week_number(), " orders=", loaded.orders.size())

	for path in ["user://smoke_test_save.json", "user://smoke_bad.json", "user://smoke_v2.json", "user://smoke_v1.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SMOKE DONE")
	quit()
