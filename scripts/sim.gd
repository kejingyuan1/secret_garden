extends RefCounted
## 花园模拟核心（v2 经营玩法）：时间/季节日历、菜畦作物、每周集市订单、金币/爱心/分数、
## 升级商店、胜负结算与本地存档。与绘制完全解耦，可单独无头测试。

const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const DAYS_PER_WEEK := 7
const WEEKS_PER_SEASON := 3
const DAYS_PER_SEASON := 21      # 3 周 x 7 天
const DAYS_PER_YEAR := 84        # 4 季
const SECONDS_PER_DAY := 60.0    # 1x 速度下：真实 60 秒 = 游戏 1 天
const PLOT_COUNT := 9
const RIPE_KEEP_DAYS := 6.0      # 成熟后 6 天不收会枯萎
const MAX_LOG := 6
const MAX_DAYS_PER_FRAME := 20   # 单帧最多结算天数（防止卡顿后一次性结算爆量）
const SAVE_PATH := "user://quillmead_save.json"
const SAVE_VERSION := 2

const START_COINS := 25
const START_HEARTS := 3
const COST_CAN := 28             # 洒水壶 II：每天自动浇水
const COST_GREENHOUSE := 48      # 温室：过季作物也能生长
const WEEK_BONUS := 5            # 一周订单全清的额外奖励
const SEED_FALLBACK := 4         # 破产保护：无钱无作物时村里接济

# 作物表：适种季节、成熟所需生长天数、形态、果实/根部色与叶色、种子价、出售价
var CROPS: Array = [
	{"id": "tomato", "name": "Tomato", "seasons": ["Spring", "Summer"], "days": 4.0, "shape": "vine", "color": "#e0563c", "leaf": "#3f8f3a", "seed": 3, "sell": 6},
	{"id": "carrot", "name": "Carrot", "seasons": ["Spring", "Autumn"], "days": 3.0, "shape": "root", "color": "#f08a2c", "leaf": "#4a9a3e", "seed": 2, "sell": 4},
	{"id": "squash", "name": "Squash", "seasons": ["Summer", "Autumn"], "days": 4.0, "shape": "vine", "color": "#f2c84b", "leaf": "#3c8a38", "seed": 4, "sell": 8},
	{"id": "spinach", "name": "Spinach", "seasons": ["Spring", "Autumn"], "days": 2.0, "shape": "leaf", "color": "#3f9a4a", "leaf": "#4fae55", "seed": 2, "sell": 4},
	{"id": "pumpkin", "name": "Pumpkin", "seasons": ["Autumn"], "days": 5.0, "shape": "vine", "color": "#e8862a", "leaf": "#3f7f36", "seed": 5, "sell": 10},
	{"id": "onion", "name": "Onion", "seasons": ["Spring", "Summer"], "days": 3.0, "shape": "root", "color": "#f5ead8", "leaf": "#6aa84f", "seed": 2, "sell": 4},
	{"id": "beetroot", "name": "Beetroot", "seasons": ["Spring", "Autumn"], "days": 4.0, "shape": "root", "color": "#a02c5a", "leaf": "#4d8f43", "seed": 3, "sell": 6},
]

var save_path: String = SAVE_PATH
var total_day: float = 4.0
var speed: float = 1.0            # 0 = 暂停，1 / 2 / 4 = 倍速
var selected_crop: int = 0
var plots: Array = []
var counters: Dictionary = {"watered": 0, "harvested": 0, "fed": 0}
var harvested_by_crop: Dictionary = {}
var log_lines: Array = []
var rain: bool = false
var dirty_save: bool = false

var coins: int = START_COINS
var hearts: int = START_HEARTS
var score: int = 0
var orders: Array = []            # 本周订单 [{items:{id:n}, have:{id:n}, reward:int, done:bool}]
var upgrades: Dictionary = {"can": false, "greenhouse": false}
var orders_done: int = 0
var result: String = ""           # "" | "won" | "lost"
var result_ack: bool = false


func _init() -> void:
	new_game()


func new_game() -> void:
	total_day = 4.0               # 第 1 年 · 春 · 第 5 天（Week 1，留给教学订单 3 天）
	speed = 1.0
	selected_crop = 0
	counters = {"watered": 0, "harvested": 0, "fed": 0}
	harvested_by_crop = {}
	log_lines = ["Welcome to Quillmead Garden."]
	rain = false
	dirty_save = false
	coins = START_COINS
	hearts = START_HEARTS
	score = 0
	upgrades = {"can": false, "greenhouse": false}
	orders = []
	orders_done = 0
	result = ""
	result_ack = false
	plots.clear()
	for i in PLOT_COUNT:
		plots.append({"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false})
	# 开档就种好几块长势不同的菜，进游戏就有可收获的 Beetroot 完成教学单
	_put(0, 0, 0.55, true)    # Tomato 生长中
	_put(1, 1, 0.30, true)    # Carrot 生长中
	_put(2, 3, 0.85, false)   # Spinach 快熟了但缺水
	_put(4, 6, 1.00, true)    # Beetroot 成熟可收（教学单）
	_put(5, 5, 0.45, true)    # Onion 生长中
	_put(7, 0, 0.15, false)   # Tomato 幼苗
	_put(8, 1, 0.70, true)    # Carrot 生长中
	_open_week(1, "Spring")


func _put(idx: int, crop_idx: int, growth: float, watered: bool) -> void:
	var p: Dictionary = plots[idx]
	p.crop = crop_idx
	p.growth = growth
	p.watered = watered
	p.ripe_days = 0.0
	p.dead = false


func _reset_plot(p: Dictionary) -> void:
	p.crop = -1
	p.growth = 0.0
	p.watered = false
	p.ripe_days = 0.0
	p.dead = false


func is_blocked() -> bool:
	## 结算弹层未确认时冻结时间与操作
	return result != "" and not result_ack


# ------------------------------------------------------------------ 日历

func day_index() -> int:
	return int(floor(total_day))


func year() -> int:
	return day_index() / DAYS_PER_YEAR + 1


func week_number() -> int:
	return day_index() / DAYS_PER_WEEK + 1


func week_days_left() -> int:
	## 离下一次周结算还有几天
	return DAYS_PER_WEEK - (day_index() % DAYS_PER_WEEK)


func season_index() -> int:
	return (day_index() / DAYS_PER_SEASON) % 4


func season_name() -> String:
	return SEASONS[season_index()]


func season_day() -> float:
	var start: int = (day_index() / DAYS_PER_SEASON) * DAYS_PER_SEASON
	return total_day - float(start)


func season_progress() -> float:
	return clampf(season_day() / float(DAYS_PER_SEASON), 0.0, 1.0)


func in_transition() -> float:
	## 新季节开头 3 天做底图渐变：0..1，1 表示完全进入当季（开局直接满显示春季）
	return clampf(season_day() / 3.0, 0.0, 1.0)


func prev_season_index() -> int:
	return (season_index() + 3) % 4


# ------------------------------------------------------------------ 集市订单

func _crop_by_id(id: String) -> Dictionary:
	for c in CROPS:
		if String(c.id) == id:
			return c
	return CROPS[0]


func _make_order(items: Dictionary, bonus: int) -> Dictionary:
	var base := 0
	for id in items.keys():
		base += int(_crop_by_id(String(id)).sell) * int(items[id])
	var have := {}
	for id in items.keys():
		have[id] = 0
	return {"items": items, "have": have, "reward": int(round(float(base) * 1.5)) + 6 + bonus, "done": false}


func _open_week(week: int, season: String) -> void:
	## 新一周订单：冬季无订单（休耕周，不扣心）；第 1 周是教学单
	orders = []
	if season == "Winter":
		return
	if week <= 1:
		orders.append(_make_order({"beetroot": 1}, 0))
		return
	var pool: Array = []
	for c in CROPS:
		if (c.seasons as Array).has(season):
			pool.append(c)
	if pool.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(week * 97 + 5)
	# 订单 A：单一作物 2~3 个
	var a: Dictionary = pool[rng.randi() % pool.size()]
	orders.append(_make_order({String(a.id): 2 + rng.randi() % 2}, rng.randi() % 3))
	# 订单 B：两种作物各 1~2 个
	var b: Dictionary = pool[rng.randi() % pool.size()]
	var n_pool: int = pool.size()
	var c2: Dictionary = pool[(pool.find(b) + 1 + rng.randi() % max(1, n_pool - 1)) % n_pool]
	var items := {String(b.id): 1 + rng.randi() % 2}
	items[String(c2.id)] = 1 + rng.randi() % 2
	orders.append(_make_order(items, rng.randi() % 3))


func _order_done(o: Dictionary) -> bool:
	var need: Dictionary = o.items
	var have: Dictionary = o.have
	for k in need.keys():
		if int(have.get(k, 0)) < int(need[k]):
			return false
	return true


func _all_orders_done() -> bool:
	if orders.is_empty():
		return false
	for o in orders:
		if not bool(o.done):
			return false
	return true


func _has_living_crop() -> bool:
	for p in plots:
		if int(p.crop) >= 0 and not bool(p.dead):
			return true
	return false


# ------------------------------------------------------------------ 时间推进

func advance(dt: float) -> Array:
	## 推进时间；跨过零点时结算新的一天，返回每天的事件字典数组
	var out: Array = []
	if speed <= 0.0 or dt <= 0.0 or is_blocked():
		return out
	var before: int = day_index()
	total_day += dt * speed / SECONDS_PER_DAY
	var after: int = day_index()
	if after - before > MAX_DAYS_PER_FRAME:
		after = before + MAX_DAYS_PER_FRAME
		total_day = float(after)
	if after > before:
		for d in range(before + 1, after + 1):
			out.append(_settle_new_day(d))
		dirty_save = true
	return out


func skip_day() -> Array:
	## 直接跳到下一天
	if is_blocked():
		return []
	var target: int = day_index() + 1
	total_day = float(target)
	dirty_save = true
	return [_settle_new_day(target)]


func _settle_new_day(day_idx: int) -> Dictionary:
	var season: String = SEASONS[(day_idx / DAYS_PER_SEASON) % 4]
	rain = (hash(day_idx * 7919 + 13) % 5) == 0
	if season == "Winter":
		rain = false
	var ev: Dictionary = {"day": day_idx, "rain": rain, "messages": []}
	var msgs: Array = ev.messages

	# 周结算：没交的订单扣爱心，扣完判负；否则开新一周订单
	if day_idx > 0 and day_idx % DAYS_PER_WEEK == 0:
		for o in orders:
			if not bool(o.done):
				hearts -= 1
				msgs.append("An order was missed. -1 heart")
		if hearts <= 0:
			hearts = 0
			result = "lost"
			msgs.append("The village lost faith in the garden.")
		else:
			msgs.append("A new week begins. New market orders are up.")
			_open_week(day_idx / DAYS_PER_WEEK + 1, season)

	# 满一年：通关（结算弹层可继续玩）
	if result == "" and day_idx >= DAYS_PER_YEAR:
		result = "won"
		msgs.append("A year of harvests! The village celebrates you.")

	# 作物日结算
	var auto_water: bool = bool(upgrades.can)
	for i in plots.size():
		var p: Dictionary = plots[i]
		if int(p.crop) < 0 or bool(p.dead):
			continue
		var c: Dictionary = CROPS[int(p.crop)]
		var in_season: bool = (c.seasons as Array).has(season)
		var was_watered: bool = bool(p.watered) or rain or auto_water
		if float(p.growth) >= 1.0:
			p.ripe_days += 1.0
			if float(p.ripe_days) > RIPE_KEEP_DAYS:
				p.dead = true
				msgs.append("%s withered unpicked." % String(c.name))
			p.watered = rain or auto_water
			continue
		if not in_season and not bool(upgrades.greenhouse):
			p.growth -= 0.18
			if float(p.growth) <= 0.0:
				p.growth = 0.0
				p.dead = true
				msgs.append("%s withered out of season." % String(c.name))
		else:
			var step: float = 1.0 / float(c.days)
			p.growth += step if was_watered else step * 0.35
			if float(p.growth) >= 1.0:
				p.growth = 1.0
				p.ripe_days = 0.0
				msgs.append("%s is ready to pick!" % String(c.name))
		p.watered = rain or auto_water

	# 破产保护：没钱且地里没有任何活作物时，村里接济一点种子钱（避免死局）
	if result == "" and coins < 2 and not _has_living_crop():
		coins += SEED_FALLBACK
		msgs.append("The village shared %d coins for seeds." % SEED_FALLBACK)
	return ev


# ------------------------------------------------------------------ 玩家操作

func tap_plot(i: int) -> String:
	## 点击菜畦：枯株清除 / 空地播种 / 成熟收获 / 其余浇水。返回给日志的一句话。
	if is_blocked() or i < 0 or i >= plots.size():
		return ""
	var p: Dictionary = plots[i]
	if bool(p.dead):
		var dead_name: String = String(CROPS[int(p.crop)].name)
		_reset_plot(p)
		return "Cleared the withered %s." % dead_name
	if int(p.crop) < 0:
		var c: Dictionary = CROPS[selected_crop]
		var cost: int = int(c.seed)
		if coins < cost:
			return "Need %dc for %s seeds." % [cost, String(c.name)]
		coins -= cost
		p.crop = selected_crop
		p.growth = 0.0
		p.watered = false
		p.ripe_days = 0.0
		p.dead = false
		if not (c.seasons as Array).has(season_name()) and not bool(upgrades.greenhouse):
			return "Planted %s (-%dc). Off season, it may wither." % [String(c.name), cost]
		return "Planted %s (-%dc)." % [String(c.name), cost]
	var c2: Dictionary = CROPS[int(p.crop)]
	if float(p.growth) >= 1.0:
		var nm: String = String(c2.name)
		var cid: String = String(c2.id)
		harvested_by_crop[nm] = int(harvested_by_crop.get(nm, 0)) + 1
		counters.harvested = int(counters.harvested) + 1
		var msg := ""
		for o in orders:
			var od: Dictionary = o
			if bool(od.done):
				continue
			var need: Dictionary = od.items
			var have: Dictionary = od.have
			if need.has(cid) and int(have.get(cid, 0)) < int(need[cid]):
				have[cid] = int(have.get(cid, 0)) + 1
				if _order_done(od):
					od.done = true
					coins += int(od.reward)
					score += int(od.reward)
					orders_done += 1
					msg = "Harvested %s. Order done! +%dc" % [nm, int(od.reward)]
					if _all_orders_done():
						coins += WEEK_BONUS
						score += WEEK_BONUS
						msg += " Weekly bonus +%dc" % WEEK_BONUS
				else:
					msg = "Harvested %s. Order %d/%d" % [nm, int(have[cid]), int(need[cid])]
				break
		if msg == "":
			var sp: int = int(c2.sell)
			coins += sp
			score += sp
			msg = "Harvested %s. Sold +%dc" % [nm, sp]
		_reset_plot(p)
		return msg
	if bool(p.watered) or rain or bool(upgrades.can):
		return "%s is already watered." % String(c2.name)
	p.watered = true
	counters.watered = int(counters.watered) + 1
	return "Watered the %s." % String(c2.name)


func buy_upgrade(which: String) -> String:
	## 购买升级：can=洒水壶II（自动浇水），greenhouse=温室（过季可种）
	if is_blocked():
		return ""
	if bool(upgrades.get(which, false)):
		return ""
	var cost: int = COST_CAN if which == "can" else COST_GREENHOUSE
	var title: String = "Watering Can II" if which == "can" else "Greenhouse"
	if coins < cost:
		return "Need %dc for %s." % [cost, title]
	coins -= cost
	upgrades[which] = true
	score += 5
	dirty_save = true
	return "Bought %s! (%s)" % [title, "auto-waters every day" if which == "can" else "off-season crops now grow"]


func add_fruit_income() -> int:
	## 拾取落果：+2 金币
	if is_blocked():
		return 0
	coins += 2
	score += 2
	return 2


func next_hint() -> String:
	## 面板 "Next:" 提示：先收本周订单需要的成熟作物，再收任何成熟作物，再浇水，再播种
	for i in plots.size():
		var p: Dictionary = plots[i]
		if int(p.crop) >= 0 and not bool(p.dead) and float(p.growth) >= 1.0:
			var c: Dictionary = CROPS[int(p.crop)]
			for o in orders:
				if not bool(o.done) and (o.items as Dictionary).has(String(c.id)) and int((o.have as Dictionary).get(String(c.id), 0)) < int((o.items as Dictionary)[String(c.id)]):
					return "Next: pick %s for the order" % String(c.name)
	for i in plots.size():
		var p2: Dictionary = plots[i]
		if int(p2.crop) >= 0 and not bool(p2.dead) and float(p2.growth) >= 1.0:
			return "Next: pick the %s" % String(CROPS[int(p2.crop)].name)
	for i in plots.size():
		var p3: Dictionary = plots[i]
		if int(p3.crop) >= 0 and not bool(p3.dead) and float(p3.growth) < 1.0 and not bool(p3.watered) and not rain and not bool(upgrades.can):
			return "Next: water the %s" % String(CROPS[int(p3.crop)].name)
	for i in plots.size():
		if int(plots[i].crop) < 0:
			var sel: Dictionary = CROPS[selected_crop]
			if coins >= int(sel.seed):
				return "Next: plant %s (%dc)" % [String(sel.name), int(sel.seed)]
			return "Coins low - harvest to earn more"
	return "Garden is tended. Check the orders."


func crop_counts(crop_idx: int) -> Dictionary:
	var growing := 0
	var ripe := 0
	for p in plots:
		if int(p.crop) == crop_idx and not bool(p.dead):
			if float(p.growth) >= 1.0:
				ripe += 1
			else:
				growing += 1
	return {"growing": growing, "ripe": ripe}


func push_log(text: String) -> void:
	if text == "":
		return
	log_lines.append("W%d  %s" % [week_number(), text])
	while log_lines.size() > MAX_LOG:
		log_lines.pop_front()


# ------------------------------------------------------------------ 存档

func to_dict() -> Dictionary:
	var ps: Array = []
	for p in plots:
		ps.append({
			"crop": int(p.crop),
			"growth": float(p.growth),
			"watered": bool(p.watered),
			"ripe_days": float(p.ripe_days),
			"dead": bool(p.dead),
		})
	return {
		"version": SAVE_VERSION,
		"total_day": total_day,
		"speed": speed,
		"selected_crop": selected_crop,
		"plots": ps,
		"counters": (counters as Dictionary).duplicate(),
		"harvested": (harvested_by_crop as Dictionary).duplicate(),
		"log": (log_lines as Array).duplicate(),
		"rain": rain,
		"coins": coins,
		"hearts": hearts,
		"score": score,
		"orders": (orders as Array).duplicate(true),
		"upgrades": (upgrades as Dictionary).duplicate(),
		"orders_done": orders_done,
		"result": result,
		"result_ack": result_ack,
	}


func from_dict(data: Dictionary) -> bool:
	## 兼容 v1（无经营玩法）旧档：能读就迁移，读不出就调用方回退新档
	var ver: int = int(data.get("version", 0))
	if ver != SAVE_VERSION and ver != 1:
		return false
	var raw_plots = data.get("plots", [])
	if typeof(raw_plots) != TYPE_ARRAY or (raw_plots as Array).size() != PLOT_COUNT:
		return false
	total_day = maxf(0.0, float(data.get("total_day", 0.0)))
	var sp: float = float(data.get("speed", 1.0))
	speed = sp if (sp == 0.0 or sp == 1.0 or sp == 2.0 or sp == 4.0) else 1.0
	selected_crop = clampi(int(data.get("selected_crop", 0)), 0, CROPS.size() - 1)
	plots.clear()
	for rp in raw_plots:
		var d: Dictionary = rp
		plots.append({
			"crop": clampi(int(d.get("crop", -1)), -1, CROPS.size() - 1),
			"growth": clampf(float(d.get("growth", 0.0)), 0.0, 1.0),
			"watered": bool(d.get("watered", false)),
			"ripe_days": maxf(0.0, float(d.get("ripe_days", 0.0))),
			"dead": bool(d.get("dead", false)),
		})
	var cc = data.get("counters", {})
	counters = {"watered": 0, "harvested": 0, "fed": 0}
	if typeof(cc) == TYPE_DICTIONARY:
		var ccd: Dictionary = cc
		counters = {
			"watered": int(ccd.get("watered", 0)),
			"harvested": int(ccd.get("harvested", 0)),
			"fed": int(ccd.get("fed", 0)),
		}
	harvested_by_crop = {}
	var hb = data.get("harvested", {})
	if typeof(hb) == TYPE_DICTIONARY:
		for k in (hb as Dictionary).keys():
			harvested_by_crop[String(k)] = int((hb as Dictionary)[k])
	log_lines = []
	var lg = data.get("log", [])
	if typeof(lg) == TYPE_ARRAY:
		for s in lg:
			log_lines.append(String(s))
	rain = bool(data.get("rain", false))
	coins = max(0, int(data.get("coins", START_COINS)))
	hearts = clampi(int(data.get("hearts", START_HEARTS)), 0, START_HEARTS)
	score = max(0, int(data.get("score", 0)))
	orders_done = max(0, int(data.get("orders_done", 0)))
	orders = []
	var ro = data.get("orders", [])
	if typeof(ro) == TYPE_ARRAY:
		for row in (ro as Array):
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var rd: Dictionary = row
			var items := {}
			var have := {}
			var ri = rd.get("items", {})
			var rh = rd.get("have", {})
			if typeof(ri) != TYPE_DICTIONARY:
				continue
			for k in (ri as Dictionary).keys():
				items[String(k)] = max(1, int((ri as Dictionary)[k]))
			if typeof(rh) == TYPE_DICTIONARY:
				for k in (rh as Dictionary).keys():
					have[String(k)] = max(0, int((rh as Dictionary)[k]))
			for k in items.keys():
				if not have.has(k):
					have[k] = 0
			orders.append({"items": items, "have": have, "reward": max(0, int(rd.get("reward", 0))), "done": bool(rd.get("done", false))})
	upgrades = {"can": false, "greenhouse": false}
	var ru = data.get("upgrades", {})
	if typeof(ru) == TYPE_DICTIONARY:
		upgrades["can"] = bool((ru as Dictionary).get("can", false))
		upgrades["greenhouse"] = bool((ru as Dictionary).get("greenhouse", false))
	result = String(data.get("result", ""))
	if result != "won" and result != "lost":
		result = ""
	result_ack = bool(data.get("result_ack", false))
	# v1 旧档迁移：补经营玩法默认值，并按当前周补开订单，老进度不清零
	if ver == 1:
		coins = START_COINS
		hearts = START_HEARTS
		score = 0
		orders = []
		orders_done = 0
		upgrades = {"can": false, "greenhouse": false}
		result = ""
		result_ack = false
		_open_week(week_number(), season_name())
	dirty_save = false
	return true


func save_game() -> void:
	if save_path == "":
		return
	var json_text: String = JSON.stringify(to_dict())
	var tmp_path: String = save_path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(json_text)
	f.close()
	# 原子替换：先写 .tmp 再改名，避免写到一半被杀导致主档损坏
	var abs_save: String = ProjectSettings.globalize_path(save_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(abs_save)
	var ren_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if ren_err != OK:
		var f2: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
		if f2 == null:
			return
		f2.store_string(json_text)
		f2.close()
	dirty_save = false


func load_game() -> bool:
	var chosen: String = save_path
	if not FileAccess.file_exists(chosen):
		# 主档缺失但残留 .tmp（上次替换前被杀）：尝试从 .tmp 恢复
		if FileAccess.file_exists(save_path + ".tmp"):
			chosen = save_path + ".tmp"
		else:
			return false
	var f: FileAccess = FileAccess.open(chosen, FileAccess.READ)
	if f == null:
		return false
	var text: String = f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return false
	var parsed = parser.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	if not from_dict(parsed):
		new_game()
		return false
	return true
