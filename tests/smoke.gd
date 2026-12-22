extends SceneTree
## 无头冒烟测试：验证时间推进、跨季、点击逻辑、收成、存档往返。不碰玩家正式存档。

const SimScript := preload("res://scripts/sim.gd")


func _init() -> void:
	var sim = SimScript.new()
	sim.save_path = "user://smoke_test_save.json"
	sim.new_game()
	print("[1] start week=", sim.week_number(), " season=", sim.season_name(), " hint='", sim.next_hint(), "'")

	# 模拟 1 帧 1 秒，推进 21 天（= 一整个季节，1x 下 60 秒/天）
	var days_settled := 0
	for i in 21 * 60:
		var evs: Array = sim.advance(1.0)
		days_settled += evs.size()
	print("[2] advanced days=", days_settled, " day_index=", sim.day_index(), " season=", sim.season_name(), " week=", sim.week_number())

	# 点击：空地播种、成熟收获、浇水
	var m1: String = sim.tap_plot(3)
	print("[3] tap empty plot 3 -> ", m1)
	var m2: String = sim.tap_plot(4)
	print("[4] tap plot 4 -> ", m2, " harvested=", sim.counters.harvested)
	# 找一个生长中的地块浇水两次
	var target := -1
	for i in sim.PLOT_COUNT:
		var p: Dictionary = sim.plots[i]
		if int(p.crop) >= 0 and float(p.growth) < 1.0 and not bool(p.dead):
			target = i
			break
	if target >= 0:
		print("[5] water plot ", target, " -> ", sim.tap_plot(target), " / again -> ", sim.tap_plot(target))

	# 存档往返
	sim.save_game()
	var loaded = SimScript.new()
	loaded.save_path = sim.save_path
	var ok: bool = loaded.load_game()
	print("[6] save/load ok=", ok, " week=", loaded.week_number(), " total_day=", loaded.total_day, " harvested=", loaded.counters.harvested, " plots4=", loaded.plots[4].crop)

	# skip_day
	var sk: Array = loaded.skip_day()
	print("[7] skip_day events=", (sk as Array).size(), " day_index=", loaded.day_index())

	# 损坏存档应安全回退新档
	var f := FileAccess.open("user://smoke_bad.json", FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	loaded.save_path = "user://smoke_bad.json"
	var bad_ok: bool = loaded.load_game()
	print("[8] corrupt save rejected=", not bad_ok, " week=", loaded.week_number())

	# 清理测试文件
	for path in ["user://smoke_test_save.json", "user://smoke_bad.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SMOKE DONE")
	quit()
