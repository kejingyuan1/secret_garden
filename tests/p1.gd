extends SceneTree
## P1 可玩性补齐测试：每日小事 / 场景机制收益 / 自主节奏 / 长期收集 / v8 存档迁移

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	get_root().size = Vector2i(1920, 1080)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	var sim = main.sim
	sim.save_path = ""
	sim.new_game()
	var w = main.world

	# [1] 每日小事确定性（同日两次开档任务一致）
	var t0: Array = (sim.daily.tasks as Array).duplicate(true)
	sim.new_game()
	var t1: Array = (sim.daily.tasks as Array).duplicate(true)
	print("[1] daily tasks=", t0, " deterministic=", t0 == t1)
	assert(t0.size() == 2 and t0 == t1)

	# [2] 每日小事完成发奖励
	var coins0: int = sim.coins
	var charm0: int = sim.charm
	for t in (sim.daily.tasks as Array):
		sim.bump_daily(String(t.kind), int(t.goal))
	var bonus: String = sim.bump_daily(String((sim.daily.tasks[0] as Dictionary).kind), 1)
	print("[2] daily claimed=", sim.daily.claimed, " coins+", sim.coins - coins0, " charm+", sim.charm - charm0)
	assert(bool(sim.daily.claimed) and sim.coins - coins0 == 4 and sim.charm - charm0 == 1)

	# [3] 庭院魅力每满 10 点村庄赞赏 +3 金
	var c1: int = sim.coins
	var msg: String = ""
	for k in 10:
		var m: String = sim.add_charm(1)
		if m != "":
			msg = m
	print("[3] charm=", sim.charm, " village bonus=", sim.coins - c1, " msg=", msg)
	assert(sim.coins - c1 == 3 and msg.contains("+3 金"))

	# [4] 小动物好感满 5 点产出礼物并回 1 心
	sim.hearts = 3
	var hearts0: int = sim.hearts
	var gmsg: String = sim.add_affinity("bunny", 5)
	print("[4] bunny gift=", gmsg, " egg=", int(sim.resources.get("egg", 0)), " hearts+", sim.hearts - hearts0)
	assert(int(sim.resources.get("egg", 0)) >= 1 and sim.hearts - hearts0 == 1)

	# [5] 采集资源进入背包并可卖出换金币
	sim.add_resource("fish", 1)
	var bag: Array = sim.bag_items()
	var has_fish := false
	for b in bag:
		if String(b.id) == "fish" and not String(b.get("color", "")).is_empty():
			has_fish = true
	var c2: int = sim.coins
	var sell_msg: String = sim.sell_item("fish")
	print("[5] bag fish=", has_fish, " sell=", sell_msg, " coins+", sim.coins - c2)
	assert(has_fish and sim.coins - c2 == 8)

	# [6] 摇树春季产出花瓣并计入当日小事；树冷却期间不重复刷资源
	var petal0: int = int(sim.resources.get("petal", 0))
	w.shake_tree()
	w.shake_tree()
	print("[6] shake tree petal+", int(sim.resources.get("petal", 0)) - petal0, " tree_shake=", snappedf(w.tree_shake, 2))
	assert(int(sim.resources.get("petal", 0)) - petal0 == 1)

	# [7] 回屋休息推进 1 天并刷新每日小事
	var day0: int = sim.day_index()
	var evs: Array = sim.retire_to_bed()
	print("[7] retire day ", day0, "->", sim.day_index(), " daily.day=", int(sim.daily.day), " events=", evs.size())
	assert(sim.day_index() == day0 + 1 and int(sim.daily.day) == sim.day_index() and evs.size() == 1)

	# [8] 室内木床命中
	w.mode = "inside"
	var bed_hit: bool = w.inside_bed_hit(Vector2(1555.0, 700.0))
	w.mode = "outside"
	print("[8] inside bed hit=", bed_hit)
	assert(bed_hit)

	# [9] v8 存档往返 + v7 旧档迁移
	sim.add_resource("wood", 2)
	var d: Dictionary = sim.to_dict()
	var sim2 = load("res://scripts/sim.gd").new()
	assert(sim2.from_dict(d))
	var wood_ok: int = int(sim2.resources.get("wood", 0))
	var charm_ok: int = sim2.charm
	var daily_ok: bool = int(sim2.daily.get("day", -1)) == sim.day_index()
	d["version"] = 7
	d.erase("charm")
	var sim3 = load("res://scripts/sim.gd").new()
	var v7_ok: bool = sim3.from_dict(d)
	print("[9] v8 roundtrip wood=", wood_ok, " charm=", charm_ok, " daily=", daily_ok, " v7 migrate=", v7_ok)
	assert(wood_ok == 2 and charm_ok == sim.charm and daily_ok and v7_ok)

	print("P1 DONE")
	quit()
