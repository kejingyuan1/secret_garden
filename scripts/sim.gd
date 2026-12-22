extends RefCounted
## 花园模拟核心：时间/季节日历、菜畦作物状态机、收成统计与本地存档。与绘制完全解耦，可单独测试。

const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const DAYS_PER_WEEK := 7
const WEEKS_PER_SEASON := 3
const DAYS_PER_SEASON := 21      # 3 周 x 7 天
const DAYS_PER_YEAR := 84        # 4 季
const SECONDS_PER_DAY := 60.0    # 1x 速度下：真实 60 秒 = 游戏 1 天
const PLOT_COUNT := 9
const GRID_COLS := 3
const GRID_ROWS := 3
const RIPE_KEEP_DAYS := 6.0      # 成熟后 6 天不收会枯萎
const MAX_LOG := 6
const SAVE_PATH := "user://quillmead_save.json"
const SAVE_VERSION := 1

# 作物表：适合季节、成熟所需生长天数、外观形态、果实/根部色与叶色
var CROPS: Array = [
	{"id": "tomato", "name": "Tomato", "seasons": ["Spring", "Summer"], "days": 4.0, "shape": "vine", "color": "#e0563c", "leaf": "#3f8f3a"},
	{"id": "carrot", "name": "Carrot", "seasons": ["Spring", "Autumn"], "days": 3.0, "shape": "root", "color": "#f08a2c", "leaf": "#4a9a3e"},
	{"id": "squash", "name": "Squash", "seasons": ["Summer", "Autumn"], "days": 4.0, "shape": "vine", "color": "#f2c84b", "leaf": "#3c8a38"},
	{"id": "spinach", "name": "Spinach", "seasons": ["Spring", "Autumn"], "days": 2.0, "shape": "leaf", "color": "#3f9a4a", "leaf": "#4fae55"},
	{"id": "pumpkin", "name": "Pumpkin", "seasons": ["Autumn"], "days": 5.0, "shape": "vine", "color": "#e8862a", "leaf": "#3f7f36"},
	{"id": "onion", "name": "Onion", "seasons": ["Spring", "Summer"], "days": 3.0, "shape": "root", "color": "#f5ead8", "leaf": "#6aa84f"},
	{"id": "beetroot", "name": "Beetroot", "seasons": ["Spring", "Autumn"], "days": 4.0, "shape": "root", "color": "#a02c5a", "leaf": "#4d8f43"},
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


func _init() -> void:
	new_game()


func new_game() -> void:
	total_day = 4.0               # 第 1 年 · 春 · 第 5 天（Week 1）
	speed = 1.0
	selected_crop = 0
	counters = {"watered": 0, "harvested": 0, "fed": 0}
	harvested_by_crop = {}
	log_lines = ["Welcome to Quillmead Garden."]
	rain = false
	dirty_save = false
	plots.clear()
	for i in PLOT_COUNT:
		plots.append({"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false})
	# 开档就种好几块长势不同的菜，进游戏画面即有内容
	_put(0, 0, 0.55, true)    # Tomato 生长中（已浇水）
	_put(1, 1, 0.30, true)    # Carrot 生长中
	_put(2, 3, 0.85, false)   # Spinach 快熟了但缺水
	_put(4, 6, 1.00, true)    # Beetroot 成熟可收
	_put(5, 5, 0.45, true)    # Onion 生长中
	_put(7, 0, 0.15, false)   # Tomato 幼苗
	_put(8, 1, 0.70, true)    # Carrot 生长中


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


# ------------------------------------------------------------------ 日历

func day_index() -> int:
	return int(floor(total_day))


func year() -> int:
	return day_index() / DAYS_PER_YEAR + 1


func week_number() -> int:
	return day_index() / DAYS_PER_WEEK + 1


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
	## 新季节开头 3 天做调色板渐变：0..1，1 表示完全进入当季
	return clampf(season_day() / 3.0, 0.0, 1.0)


func prev_season_index() -> int:
	return (season_index() + 3) % 4


# ------------------------------------------------------------------ 时间推进

func advance(dt: float) -> Array:
	## 推进时间；跨过零点时结算新的一天，返回每天的事件字典数组
	var out: Array = []
	if speed <= 0.0 or dt <= 0.0:
		return out
	var before: int = day_index()
	total_day += dt * speed / SECONDS_PER_DAY
	var after: int = day_index()
	if after > before:
		for d in range(before + 1, after + 1):
			out.append(_settle_new_day(d))
		dirty_save = true
	return out


func skip_day() -> Array:
	## 直接跳到下一天
	var target: int = day_index() + 1
	total_day = float(target)
	var ev: Dictionary = _settle_new_day(target)
	dirty_save = true
	return [ev]


func _settle_new_day(day_idx: int) -> Dictionary:
	var season: String = SEASONS[(day_idx / DAYS_PER_SEASON) % 4]
	rain = (hash(day_idx * 7919 + 13) % 5) == 0
	if season == "Winter":
		rain = false
	var ev: Dictionary = {"day": day_idx, "rain": rain, "messages": []}
	for i in plots.size():
		var p: Dictionary = plots[i]
		if int(p.crop) < 0 or bool(p.dead):
			continue
		var c: Dictionary = CROPS[int(p.crop)]
		var in_season: bool = (c.seasons as Array).has(season)
		var was_watered: bool = bool(p.watered) or rain
		if float(p.growth) >= 1.0:
			p.ripe_days += 1.0
			if float(p.ripe_days) > RIPE_KEEP_DAYS:
				p.dead = true
				(ev.messages as Array).append("%s withered unpicked." % String(c.name))
			p.watered = rain
			continue
		if not in_season:
			p.growth -= 0.18
			if float(p.growth) <= 0.0:
				p.growth = 0.0
				p.dead = true
				(ev.messages as Array).append("%s withered out of season." % String(c.name))
		else:
			var step: float = 1.0 / float(c.days)
			p.growth += step if was_watered else step * 0.35
			if float(p.growth) >= 1.0:
				p.growth = 1.0
				p.ripe_days = 0.0
				(ev.messages as Array).append("%s is ready to pick!" % String(c.name))
		p.watered = rain
	return ev


# ------------------------------------------------------------------ 玩家操作

func tap_plot(i: int) -> String:
	## 点击菜畦：枯株清除 / 空地播种 / 成熟收获 / 其余浇水。返回给日志的一句话。
	if i < 0 or i >= plots.size():
		return ""
	var p: Dictionary = plots[i]
	if bool(p.dead):
		var dead_name: String = String(CROPS[int(p.crop)].name)
		_reset_plot(p)
		return "Cleared the withered %s." % dead_name
	if int(p.crop) < 0:
		var c: Dictionary = CROPS[selected_crop]
		p.crop = selected_crop
		p.growth = 0.0
		p.watered = false
		p.ripe_days = 0.0
		p.dead = false
		if not (c.seasons as Array).has(season_name()):
			return "Planted %s (off season)." % String(c.name)
		return "Planted %s." % String(c.name)
	var c2: Dictionary = CROPS[int(p.crop)]
	if float(p.growth) >= 1.0:
		var nm: String = String(c2.name)
		harvested_by_crop[nm] = int(harvested_by_crop.get(nm, 0)) + 1
		counters.harvested = int(counters.harvested) + 1
		_reset_plot(p)
		return "Harvested %s. +1" % nm
	if bool(p.watered) or rain:
		return "%s is already watered." % String(c2.name)
	p.watered = true
	counters.watered = int(counters.watered) + 1
	return "Watered the %s." % String(c2.name)


func next_hint() -> String:
	## 面板顶部 "Next:" 提示：先收成熟的，再浇缺水的，再提示播种
	for i in plots.size():
		var p: Dictionary = plots[i]
		if int(p.crop) >= 0 and not bool(p.dead) and float(p.growth) >= 1.0:
			return "Next: pick the %s" % String(CROPS[int(p.crop)].name)
	for i in plots.size():
		var p2: Dictionary = plots[i]
		if int(p2.crop) >= 0 and not bool(p2.dead) and float(p2.growth) < 1.0 and not bool(p2.watered) and not rain:
			return "Next: water the %s" % String(CROPS[int(p2.crop)].name)
	for i in plots.size():
		if int(plots[i].crop) < 0:
			return "Next: plant %s" % String(CROPS[selected_crop].name)
	return "Garden is tended. Enjoy."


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
	}


func from_dict(data: Dictionary) -> bool:
	if int(data.get("version", 0)) != SAVE_VERSION:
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
	dirty_save = false
	return true


func save_game() -> void:
	if save_path == "":
		return
	var f: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(to_dict()))
	f.close()
	dirty_save = false


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f: FileAccess = FileAccess.open(save_path, FileAccess.READ)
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
