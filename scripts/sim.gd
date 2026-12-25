extends RefCounted
## 花园模拟核心（v2 经营玩法）：时间/季节日历、菜畦作物、每周集市订单、金币/爱心/分数、
## 升级商店、胜负结算与本地存档。与绘制完全解耦，可单独无头测试。

const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const DAYS_PER_WEEK := 7
const WEEKS_PER_SEASON := 3
const DAYS_PER_SEASON := 21      # 3 周 x 7 天
const DAYS_PER_YEAR := 84        # 4 季
const SECONDS_PER_DAY := 60.0    # 1x 速度下：真实 60 秒 = 游戏 1 天
const PLOT_COUNT := 9          # 初始菜畦数
const MAX_PLOTS := 24          # 满级菜畦数
const RIPE_KEEP_DAYS := 6.0      # 成熟后 6 天不收会枯萎
const MAX_LOG := 6
const MAX_DAYS_PER_FRAME := 20   # 单帧最多结算天数（防止卡顿后一次性结算爆量）
const SAVE_PATH := "user://quillmead_save.json"
const SAVE_VERSION := 8
const RESOURCE_INFO := {
	"petal": {"name": "樱花花瓣", "price": 3, "color": "#f8c0e8"},
	"wood": {"name": "干树枝", "price": 4, "color": "#8a5a34"},
	"fish": {"name": "鲜锦鲤", "price": 8, "color": "#18b8e8"},
	"egg": {"name": "兔子草蛋", "price": 6, "color": "#f4e8c8"},
	"feather": {"name": "麻雀羽毛", "price": 5, "color": "#c8b098"},
}
const DAILY_POOL := [
	{"kind": "water", "label": "浇水", "goal": 2},
	{"kind": "harvest", "label": "收获", "goal": 1},
	{"kind": "shake", "label": "摇树", "goal": 1},
	{"kind": "feed", "label": "喂鱼", "goal": 1},
	{"kind": "road", "label": "铺路", "goal": 2},
	{"kind": "animal", "label": "亲近动物", "goal": 1},
	{"kind": "decor", "label": "布置庭院", "goal": 2},
]
const ROAD_TILE := 32.0              # 道路瓦片边长（世界像素，便于精确对齐菜畦缝隙）
const COTTAGE_HOME := Vector2(620.0, 250.0)
const COTTAGE_SIZE := Vector2(360.0, 330.0)

const START_COINS := 25
const START_HEARTS := 5
const COST_CAN := 28             # 洒水壶 II：每天自动浇水
const COST_GREENHOUSE := 48      # 温室：过季作物也能生长
const WEEK_BONUS := 5            # 一周订单全清的额外奖励
const SEED_FALLBACK := 4         # 破产保护：无钱无作物时村里接济

# 庭院升级阶梯：每级向下扩展 1 排（3 块地），同时外栅栏随之下移，庭院面积变大
const YARD_LEVELS := [
	{"name": "初建小院", "cost": 0, "plots": 9, "extra_y": 0.0, "fence": "木篱笆",
	 "attrs": {"road": 1, "pond": 1, "tree": 1, "bed": 1}},
	{"name": "南扩小院", "cost": 45, "plots": 12, "extra_y": 145.0, "fence": "加固木篱笆",
	 "attrs": {"road": 2, "pond": 1, "tree": 1, "bed": 1}},
	{"name": "宽田庭院", "cost": 95, "plots": 15, "extra_y": 290.0, "fence": "彩绘木篱笆",
	 "attrs": {"road": 2, "pond": 2, "tree": 2, "bed": 1}},
	{"name": "围合大院", "cost": 165, "plots": 18, "extra_y": 435.0, "fence": "石基木栅栏",
	 "attrs": {"road": 3, "pond": 2, "tree": 2, "bed": 2}},
	{"name": "庄园庭院", "cost": 260, "plots": 21, "extra_y": 580.0, "fence": "庄园雕花围栏",
	 "attrs": {"road": 3, "pond": 3, "tree": 3, "bed": 2}},
	{"name": "植物庄园", "cost": 380, "plots": 24, "extra_y": 725.0, "fence": "自由围栏（待开放）",
	 "attrs": {"road": 3, "pond": 3, "tree": 3, "bed": 3}},
]
# 物件默认布局（世界坐标）；与工具提取的精灵尺寸一致
const BED_COLS := [958.7, 1142.8, 1326.9]
const BED_ROWS := [465.4, 610.1, 755.9]
const EXT_ROW_START := 1118.0
const EXT_ROW_STEP := 145.0
const BED_SIZE := Vector2(158.4, 110.0)
const POND_HOME := Vector2(1635.2, 795.2)
const POND_SIZE := Vector2(340.12, 249.95)
const TREE_HOME := Vector2(1622.0, 190.0)
const TREE_SIZE := Vector2(318.01, 290.61)

# 作物表：适种季节、成熟所需生长天数、形态、果实/根部色与叶色、种子价、出售价
var CROPS: Array = [
	{"id": "tomato", "name": "番茄", "seasons": ["Spring", "Summer"], "days": 4.0, "shape": "vine", "color": "#e0563c", "leaf": "#3f8f3a", "seed": 3, "sell": 6},
	{"id": "carrot", "name": "胡萝卜", "seasons": ["Spring", "Autumn"], "days": 3.0, "shape": "root", "color": "#f08a2c", "leaf": "#4a9a3e", "seed": 2, "sell": 4},
	{"id": "squash", "name": "西葫芦", "seasons": ["Summer", "Autumn"], "days": 4.0, "shape": "vine", "color": "#f2c84b", "leaf": "#3c8a38", "seed": 4, "sell": 8},
	{"id": "spinach", "name": "菠菜", "seasons": ["Spring", "Autumn"], "days": 2.0, "shape": "leaf", "color": "#3f9a4a", "leaf": "#4fae55", "seed": 2, "sell": 4},
	{"id": "pumpkin", "name": "南瓜", "seasons": ["Autumn"], "days": 5.0, "shape": "vine", "color": "#e8862a", "leaf": "#3f7f36", "seed": 5, "sell": 10},
	{"id": "onion", "name": "洋葱", "seasons": ["Spring", "Summer"], "days": 3.0, "shape": "root", "color": "#f5ead8", "leaf": "#6aa84f", "seed": 2, "sell": 4},
	{"id": "beetroot", "name": "甜菜根", "seasons": ["Spring", "Autumn"], "days": 4.0, "shape": "root", "color": "#a02c5a", "leaf": "#4d8f43", "seed": 3, "sell": 6},
]

var save_path: String = SAVE_PATH
var cloud_endpoint: String = ""      # 平台数据库地址；为空时走本地存档后端
var player: Dictionary = {}          # 玩家身份与归属（大地图/多人基础）
var total_day: float = 4.0
var speed: float = 1.0            # 0 = 暂停，1 / 2 / 4 = 倍速
var selected_crop: int = 0
var plots: Array = []
var counters: Dictionary = {"watered": 0, "harvested": 0, "fed": 0}
var harvested_by_crop: Dictionary = {}
var resources: Dictionary = {}          # 采集资源（花瓣/枯枝/鱼/蛋/羽毛），可在背包卖出
var affinity: Dictionary = {}           # 小动物好感累计，满 5 点产出礼物并回 1 心
var charm: int = 0                      # 庭院魅力：装饰互动累积，每满 10 点村庄赞赏
var daily: Dictionary = {}              # 每日小事：{"day":int,"tasks":[{kind,label,goal,progress}],"claimed":bool}
var discovered_crops: Array = []        # 长期收集：已种过的作物 id
var log_lines: Array = []
var rain: bool = false
var dirty_save: bool = false
var cloud_client = null              # CloudClient 引用；为空时纯本地模式
var cloud_enabled: bool = false      # 登录态下启用云端双写
var sync_status: String = "本地"      # 本地 / 同步中 / 已同步 / 待同步 / 版本冲突
var sync: Dictionary = {"pending": false, "last_synced_revision": 1}
var _cloud_retry: int = 0

var coins: int = START_COINS
var hearts: int = START_HEARTS
var score: int = 0
var orders: Array = []            # 本周订单 [{items:{id:n}, have:{id:n}, reward:int, done:bool}]
var inventory: Dictionary = {}    # 背包/仓库：作物 id -> 数量
var upgrades: Dictionary = {"can": false, "greenhouse": false}
var orders_done: int = 0
var yard_level: int = 1
var yard: Dictionary = {}        # 庭院扩展数据：边界/围栏段/归属/多人预留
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
	resources = {}
	affinity = {"bunny": 0, "sparrow": 0}
	charm = 0
	discovered_crops = []
	log_lines = ["欢迎来到秘密花园。"]
	rain = false
	dirty_save = false
	coins = START_COINS
	hearts = START_HEARTS
	score = 0
	upgrades = {"can": false, "greenhouse": false}
	orders = []
	inventory = {}
	orders_done = 0
	yard_level = 1
	yard = _make_yard_data(1)
	player = WorldModel.make_player()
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
	_roll_daily(day_index())


func _put(idx: int, crop_idx: int, growth: float, watered: bool) -> void:
	var p: Dictionary = plots[idx]
	p.crop = crop_idx
	p.growth = growth
	p.watered = watered
	p.ripe_days = 0.0
	p.dead = false
	var cid: String = String(CROPS[crop_idx].id)
	if not discovered_crops.has(cid):
		discovered_crops.append(cid)


func _reset_plot(p: Dictionary) -> void:
	p.crop = -1
	p.growth = 0.0
	p.watered = false
	p.ripe_days = 0.0
	p.dead = false


# ------------------------------------------------------------------ 庭院升级

func yard_spec() -> Dictionary:
	return YARD_LEVELS[clampi(yard_level, 1, YARD_LEVELS.size()) - 1]


func next_yard_spec() -> Dictionary:
	var idx: int = clampi(yard_level, 1, YARD_LEVELS.size())
	if idx >= YARD_LEVELS.size():
		return {}
	return YARD_LEVELS[idx]


func default_plot_pos(i: int) -> Vector2:
	var col: int = i % 3
	var row: int = i / 3
	if row < BED_ROWS.size():
		return Vector2(float(BED_COLS[col]), float(BED_ROWS[row]))
	return Vector2(float(BED_COLS[col]), EXT_ROW_START + float(row - BED_ROWS.size()) * EXT_ROW_STEP)


func _default_items(plot_count: int) -> Array:
	var out: Array = []
	for i in plot_count:
		var p: Vector2 = default_plot_pos(i)
		out.append({
			"id": "bed_%d" % i, "kind": "bed", "plot": i,
			"x": p.x, "y": p.y, "w": BED_SIZE.x, "h": BED_SIZE.y,
		})
	out.append({"id": "pond", "kind": "pond", "plot": -1,
		"x": POND_HOME.x, "y": POND_HOME.y, "w": POND_SIZE.x, "h": POND_SIZE.y})
	out.append({"id": "tree", "kind": "tree", "plot": -1,
		"x": TREE_HOME.x, "y": TREE_HOME.y, "w": TREE_SIZE.x, "h": TREE_SIZE.y})
	out.append({"id": "cottage", "kind": "cottage", "plot": -1,
		"x": COTTAGE_HOME.x, "y": COTTAGE_HOME.y, "w": COTTAGE_SIZE.x, "h": COTTAGE_SIZE.y})
	return out


func default_roads() -> Dictionary:
	## 默认道路瓦片（稀疏字典 "col,row" -> 1），按 32px 网格精确铺在菜畦缝隙
	var d := {}
	# 小屋门前路（x≈616..648）
	for row in range(12, 30):
		d["%d,%d" % [7, row]] = 1
	# 菜畦间两条竖路（x≈1032..1064、1224..1256）
	for row in range(6, 30):
		d["%d,%d" % [20, row]] = 1
		d["%d,%d" % [26, row]] = 1
	# 菜畦间两条横路（y≈520..552、682..714）
	for col in range(7, 31):
		d["%d,%d" % [col, 15]] = 1
		d["%d,%d" % [col, 20]] = 1
	# 小屋门前接横向主路
	for col in range(7, 21):
		d["%d,%d" % [col, 15]] = 1
	# 南门石板通道（x≈1108..1172）
	for row in range(27, 30):
		for col in range(22, 25):
			d["%d,%d" % [col, row]] = 1
	# 鱼池前连接小路
	for col in range(27, 31):
		d["%d,%d" % [col, 23]] = 1
	return d


func road_tile_key(col: int, row: int) -> String:
	return "%d,%d" % [col, row]


func toggle_road(col: int, row: int, add: bool) -> bool:
	## 铺设/铲除道路瓦片，返回状态是否发生变化
	var roads: Dictionary = yard.get("roads", {})
	var key: String = road_tile_key(col, row)
	if add:
		if roads.has(key):
			return false
		roads[key] = 1
	else:
		if not roads.has(key):
			return false
		roads.erase(key)
	yard["roads"] = roads
	dirty_save = true
	return true


func _make_yard_data(level: int, keep_items: Array = []) -> Dictionary:
	## 未来大地图 / 多人庭院 / 自由围院的预留数据结构；items 为可拖动物件
	var spec: Dictionary = YARD_LEVELS[clampi(level, 1, YARD_LEVELS.size()) - 1]
	var items: Array = _default_items(int(spec.plots))
	var old_by_id := {}
	for it in keep_items:
		old_by_id[String(it.id)] = it
	for i in items.size():
		var id: String = String(items[i].id)
		if old_by_id.has(id):
			var old: Dictionary = old_by_id[id]
			items[i].x = float(old.x)
			items[i].y = float(old.y)
	return {
		"level": level,
		"name": String(spec.name),
		"bounds": {"x": 392.0, "y": 42.0, "w": 1492.0, "h": 995.0 + float(spec.extra_y)},
		"fence": {
			"style": String(spec.fence),
			"editable": false,
			"segments": [],
			"unlock_level": 6,
		},
		"attributes": (spec.attrs as Dictionary).duplicate(),
		"items": items,
		"roads": default_roads(),
		"plots": int(spec.plots),
		"layout_version": 3,
		"owner": "local",
		"multiplayer": false,
	}


func find_item(id: String) -> Dictionary:
	if not yard.has("items"):
		return {}
	for it in (yard.items as Array):
		if String(it.id) == id:
			return it
	return {}


func find_item_by_kind(kind: String) -> Dictionary:
	if not yard.has("items"):
		return {}
	for it in (yard.items as Array):
		if String(it.kind) == kind:
			return it
	return {}


func move_item(id: String, x: float, y: float) -> bool:
	## 拖拽移动物件：限制在当前庭院边界内
	var it: Dictionary = find_item(id)
	if it.is_empty():
		return false
	var b: Dictionary = yard.bounds
	var hw: float = float(it.w) * 0.5
	var hh: float = float(it.h) * 0.5
	it.x = clampf(x, float(b.x) + hw, float(b.x) + float(b.w) - hw)
	it.y = clampf(y, float(b.y) + hh, float(b.y) + float(b.h) - hh)
	dirty_save = true
	return true


func attr_level(kind: String) -> int:
	var attrs: Dictionary = yard.get("attributes", {})
	return clampi(int(attrs.get(kind, 1)), 1, 3)


func upgrade_yard() -> String:
	## 庭院扩建：扣金币解锁新一排菜畦、扩大庭院面积并同步升级道路/池塘/树/菜畦属性
	if is_blocked():
		return ""
	var nxt: Dictionary = next_yard_spec()
	if nxt.is_empty():
		return "庭院已扩至最大，围栏自由规划将在大地图版本开放。"
	var cost: int = int(nxt.cost)
	if coins < cost:
		return "金币不足：扩建%s需要 %d 金。" % [String(nxt.name), cost]
	var old_items: Array = yard.get("items", [])
	coins -= cost
	yard_level += 1
	var spec: Dictionary = yard_spec()
	var target: int = int(spec.plots)
	while plots.size() < target:
		plots.append({"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false})
	yard = _make_yard_data(yard_level, old_items)
	score += 10
	dirty_save = true
	var attrs: Dictionary = spec.attrs
	var up: Array = []
	if int(attrs.road) > int(YARD_LEVELS[yard_level - 2].attrs.road):
		up.append("道路 Lv.%d" % int(attrs.road))
	if int(attrs.pond) > int(YARD_LEVELS[yard_level - 2].attrs.pond):
		up.append("池塘 Lv.%d" % int(attrs.pond))
	if int(attrs.tree) > int(YARD_LEVELS[yard_level - 2].attrs.tree):
		up.append("果树 Lv.%d" % int(attrs.tree))
	if int(attrs.bed) > int(YARD_LEVELS[yard_level - 2].attrs.bed):
		up.append("菜畦 Lv.%d" % int(attrs.bed))
	var extra: String = ("；升级 " + "、".join(up)) if not up.is_empty() else ""
	return "庭院扩建为%s！新开垦 %d 块菜地，外栅栏已外移%s。" % [String(spec.name), target - int(YARD_LEVELS[yard_level - 2].plots), extra]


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


func _has_inventory() -> bool:
	for k in inventory.keys():
		if int(inventory[k]) > 0:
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
		var missed := 0
		for o in orders:
			if not bool(o.done):
				missed += 1
		if missed > 0:
			# 每周最多扣 1 心，避免连续几周直接判负；完成订单可回血
			hearts -= 1
			msgs.append("错过了 %d 个订单，爱心 -1" % missed)
		if hearts <= 0:
			hearts = 0
			result = "lost"
			msgs.append("村民们对这座花园失去了信心。")
		else:
			msgs.append("新的一周开始了，集市挂出了新订单。")
			_open_week(day_idx / DAYS_PER_WEEK + 1, season)

	# 满一年：通关（结算弹层可继续玩）
	if result == "" and day_idx >= DAYS_PER_YEAR:
		result = "won"
		msgs.append("一年的丰收！村民们为你庆祝。")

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
				msgs.append("%s 没人收，枯死了。" % String(c.name))
			p.watered = rain or auto_water
			continue
		if not in_season and not bool(upgrades.greenhouse):
			p.growth -= 0.18
			if float(p.growth) <= 0.0:
				p.growth = 0.0
				p.dead = true
				msgs.append("%s 过季枯死了。" % String(c.name))
		else:
			var step: float = (1.0 / float(c.days)) * (1.0 + 0.08 * float(attr_level("bed") - 1))
			p.growth += step if was_watered else step * 0.35
			if float(p.growth) >= 1.0:
				p.growth = 1.0
				p.ripe_days = 0.0
				msgs.append("%s 成熟了，可以收了！" % String(c.name))
		p.watered = rain or auto_water

	# 破产保护：没钱且地里没有任何活作物时，村里接济一点种子钱（避免死局）
	if result == "" and coins < 2 and not _has_living_crop() and not _has_inventory():
		coins += SEED_FALLBACK
		msgs.append("村里接济了 %d 金币买种子。" % SEED_FALLBACK)
	_roll_daily(day_idx)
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
		return "清掉了枯死的%s。" % dead_name
	if int(p.crop) < 0:
		var c: Dictionary = CROPS[selected_crop]
		var cost: int = int(c.seed)
		if coins < cost:
			return "金币不足：%s种子要 %d 金。" % [String(c.name), cost]
		coins -= cost
		p.crop = selected_crop
		p.growth = 0.0
		p.watered = false
		p.ripe_days = 0.0
		p.dead = false
		if not (c.seasons as Array).has(season_name()) and not bool(upgrades.greenhouse):
			return "播种%s（-%d 金）。过季了，可能会枯死。" % [String(c.name), cost]
		return "播种%s（-%d 金）。" % [String(c.name), cost]
	var c2: Dictionary = CROPS[int(p.crop)]
	if float(p.growth) >= 1.0:
		var nm: String = String(c2.name)
		var cid: String = String(c2.id)
		harvested_by_crop[nm] = int(harvested_by_crop.get(nm, 0)) + 1
		counters.harvested = int(counters.harvested) + 1
		inventory[cid] = int(inventory.get(cid, 0)) + 1
		_reset_plot(p)
		var bonus_h: String = bump_daily("harvest", 1)
		var msg_h := "收获%s，已放入背包。" % nm
		if bonus_h != "":
			msg_h += " " + bonus_h
		return msg_h
	if bool(p.watered) or rain or bool(upgrades.can):
		return "%s已经浇过水了。" % String(c2.name)
	p.watered = true
	counters.watered = int(counters.watered) + 1
	var bonus_w: String = bump_daily("water", 1)
	var msg_w := "给%s浇了水。" % String(c2.name)
	if bonus_w != "":
		msg_w += " " + bonus_w
	return msg_w


func buy_upgrade(which: String) -> String:
	## 购买升级：can=洒水壶II（自动浇水），greenhouse=温室（过季可种）
	if is_blocked():
		return ""
	if bool(upgrades.get(which, false)):
		return ""
	var cost: int = COST_CAN if which == "can" else COST_GREENHOUSE
	var title: String = "洒水壶 II" if which == "can" else "温室"
	if coins < cost:
		return "金币不足：%s要 %d 金。" % [title, cost]
	coins -= cost
	upgrades[which] = true
	score += 5
	dirty_save = true
	return "买到了%s！（%s）" % [title, "每天自动浇水" if which == "can" else "过季作物也能生长了"]


func bag_items() -> Array:
	## 背包清单：按作物表顺序返回有库存的作物，含是否订单需要
	var out: Array = []
	for c in CROPS:
		var cid: String = String(c.id)
		var n: int = int(inventory.get(cid, 0))
		if n <= 0:
			continue
		out.append({
			"id": cid,
			"name": String(c.name),
			"count": n,
			"sell": int(c.sell),
			"wanted": _is_wanted(cid),
			"color": String(c.color),
		})
	for rid in RESOURCE_INFO.keys():
		var rn: int = int(resources.get(rid, 0))
		if rn > 0:
			var info: Dictionary = RESOURCE_INFO[rid]
			out.append({
				"id": rid,
				"name": String(info.name),
				"count": rn,
				"sell": int(info.price),
				"wanted": false,
				"color": String(info.color),
			})
	return out


func _is_wanted(cid: String) -> bool:
	for o in orders:
		if bool(o.done):
			continue
		var need: Dictionary = o.items
		var have: Dictionary = o.have
		if need.has(cid) and int(have.get(cid, 0)) < int(need[cid]):
			return true
	return false


func _complete_order(od: Dictionary) -> String:
	od.done = true
	coins += int(od.reward)
	score += int(od.reward)
	orders_done += 1
	hearts = mini(hearts + 1, START_HEARTS)
	var msg := "订单完成！+%d 金" % int(od.reward)
	if _all_orders_done():
		coins += WEEK_BONUS
		score += WEEK_BONUS
		msg += " 本周全清奖励 +%d 金" % WEEK_BONUS
	return msg


func deliver_item(cid: String) -> String:
	## 从背包交付 1 个作物到匹配订单
	if is_blocked():
		return ""
	if int(inventory.get(cid, 0)) <= 0:
		return ""
	for o in orders:
		var od: Dictionary = o
		if bool(od.done):
			continue
		var need: Dictionary = od.items
		var have: Dictionary = od.have
		if need.has(cid) and int(have.get(cid, 0)) < int(need[cid]):
			inventory[cid] = int(inventory[cid]) - 1
			if int(inventory[cid]) <= 0:
				inventory.erase(cid)
			have[cid] = int(have.get(cid, 0)) + 1
			var c: Dictionary = _crop_by_id(cid)
			if _order_done(od):
				return "交付%s。%s" % [String(c.name), _complete_order(od)]
			return "交付%s。订单进度 %d/%d" % [String(c.name), int(have[cid]), int(need[cid])]
	return "当前订单不需要%s。" % String(_crop_by_id(cid).name)


func deliver_all() -> String:
	## 点击订单卡片：把背包里能交的作物尽量交付
	if is_blocked():
		return ""
	var parts: Array = []
	var guard := 0
	while guard < 40:
		guard += 1
		var did := false
		for o in orders:
			if bool(o.done):
				continue
			var need: Dictionary = o.items
			var have: Dictionary = o.have
			for cid in need.keys():
				if int(inventory.get(cid, 0)) > 0 and int(have.get(cid, 0)) < int(need[cid]):
					var r: String = deliver_item(String(cid))
					if r != "":
						parts.append(r)
						did = true
					break
			if did:
				break
		if not did:
			break
	return "；".join(parts)


func sell_item(cid: String) -> String:
	## 从背包卖出 1 个作物或采集资源
	if is_blocked():
		return ""
	if RESOURCE_INFO.has(cid):
		if int(resources.get(cid, 0)) <= 0:
			return ""
		resources[cid] = int(resources[cid]) - 1
		if int(resources[cid]) <= 0:
			resources.erase(cid)
		var ri: Dictionary = RESOURCE_INFO[cid]
		var rp: int = int(ri.price)
		coins += rp
		score += rp
		return "售出%s +%d 金" % [String(ri.name), rp]
	if int(inventory.get(cid, 0)) <= 0:
		return ""
	var c: Dictionary = _crop_by_id(cid)
	inventory[cid] = int(inventory[cid]) - 1
	if int(inventory[cid]) <= 0:
		inventory.erase(cid)
	var sp: int = int(c.sell)
	coins += sp
	score += sp
	return "售出%s +%d 金" % [String(c.name), sp]


func add_fruit_income() -> int:
	## 拾取落果：+2 金币
	if is_blocked():
		return 0
	coins += 2
	score += 2
	return 2


# ------------------------------------------------------------------ P1 玩法：每日小事 / 场景机制 / 长期收集

func _roll_daily(day_idx: int) -> void:
	## 按日期确定性生成 2 个当日小事，避免读档/跨日随机跳变
	var n: int = DAILY_POOL.size()
	var i0: int = (day_idx * 3 + 1) % n
	var i1: int = (i0 + 1 + (day_idx / 5) % (n - 1)) % n
	if i1 == i0:
		i1 = (i0 + 1) % n
	var t0: Dictionary = (DAILY_POOL[i0] as Dictionary).duplicate()
	var t1: Dictionary = (DAILY_POOL[i1] as Dictionary).duplicate()
	t0["progress"] = 0
	t1["progress"] = 0
	daily = {
		"day": day_idx,
		"tasks": [t0, t1],
		"claimed": false,
	}


func daily_text() -> String:
	if daily.is_empty() or int(daily.get("day", -1)) != day_index():
		_roll_daily(day_index())
	var parts: Array = []
	for t in (daily.get("tasks", []) as Array):
		parts.append("%s %d/%d" % [String(t.get("label", "")), int(t.get("progress", 0)), int(t.get("goal", 1))])
	var prefix: String = "今日小事 ✓ " if bool(daily.get("claimed", false)) else "今日小事 · "
	return prefix + "  |  ".join(parts)


func bump_daily(kind: String, n: int = 1) -> String:
	## 任意有效交互写入每日小事进度；全清发奖励并落日志
	if daily.is_empty() or int(daily.get("day", -1)) != day_index():
		_roll_daily(day_index())
	if bool(daily.get("claimed", false)):
		return ""
	var changed := false
	for t in (daily.get("tasks", []) as Array):
		if String(t.get("kind", "")) == kind and int(t.get("progress", 0)) < int(t.get("goal", 1)):
			t["progress"] = mini(int(t.get("goal", 1)), int(t.get("progress", 0)) + n)
			changed = true
	if not changed:
		return ""
	var all_done := true
	for t in (daily.get("tasks", []) as Array):
		if int(t.get("progress", 0)) < int(t.get("goal", 1)):
			all_done = false
			break
	if all_done:
		daily.claimed = true
		coins += 4
		score += 4
		charm += 1
		push_log("今日小事全部完成：+4 金 · 魅力 +1")
		return "今日小事完成！+4 金 · 魅力 +1"
	return ""


func add_resource(rid: String, n: int = 1) -> String:
	if not RESOURCE_INFO.has(rid) or n <= 0:
		return ""
	resources[rid] = int(resources.get(rid, 0)) + n
	dirty_save = true
	return "获得%s ×%d" % [String((RESOURCE_INFO[rid] as Dictionary).name), n]


func add_charm(n: int = 1) -> String:
	if n <= 0:
		return ""
	var before: int = charm / 10
	charm += n
	dirty_save = true
	if charm / 10 > before:
		var bonus: int = (charm / 10 - before) * 3
		coins += bonus
		score += bonus
		push_log("庭院魅力吸引来村民赞赏，+%d 金" % bonus)
		return "庭院魅力 +%d，村民赞赏 +%d 金！" % [n, bonus]
	return ""


func add_affinity(kind: String, n: int = 1) -> String:
	if kind != "bunny" and kind != "sparrow":
		return ""
	var before: int = int(affinity.get(kind, 0))
	affinity[kind] = before + n
	dirty_save = true
	if int(affinity[kind]) / 5 > before / 5:
		var rid: String = "egg" if kind == "bunny" else "feather"
		add_resource(rid, 1)
		hearts = mini(hearts + 1, START_HEARTS)
		push_log("%s亲近到满 5 点，送来%s，爱心 +1" % ["小兔子" if kind == "bunny" else "小麻雀", String((RESOURCE_INFO[rid] as Dictionary).name)])
		return "好感满 5 点：收到%s，爱心 +1！" % String((RESOURCE_INFO[rid] as Dictionary).name)
	return ""


func retire_to_bed() -> Array:
	## 游戏内自主节奏：回屋睡一觉推进到次日（非开发者加速面板）
	var evs: Array = skip_day()
	if not evs.is_empty():
		push_log("回屋睡了一觉，迎来新的一天。")
		dirty_save = true
	return evs


func next_hint() -> String:
	## 面板提示：每日小事优先，其次交付订单 / 收获 / 浇水 / 播种
	if daily.is_empty() or int(daily.get("day", -1)) != day_index():
		_roll_daily(day_index())
	if not bool(daily.get("claimed", false)):
		return daily_text()
	for b in bag_items():
		if bool(b.wanted):
			return "下一步：点订单交付%s" % String(b.name)
	for i in plots.size():
		var p: Dictionary = plots[i]
		if int(p.crop) >= 0 and not bool(p.dead) and float(p.growth) >= 1.0:
			var c: Dictionary = CROPS[int(p.crop)]
			for o in orders:
				if not bool(o.done) and (o.items as Dictionary).has(String(c.id)) and int((o.have as Dictionary).get(String(c.id), 0)) < int((o.items as Dictionary)[String(c.id)]):
					return "下一步：收%s交付订单" % String(c.name)
	for i in plots.size():
		var p2: Dictionary = plots[i]
		if int(p2.crop) >= 0 and not bool(p2.dead) and float(p2.growth) >= 1.0:
			return "下一步：收获%s" % String(CROPS[int(p2.crop)].name)
	for i in plots.size():
		var p3: Dictionary = plots[i]
		if int(p3.crop) >= 0 and not bool(p3.dead) and float(p3.growth) < 1.0 and not bool(p3.watered) and not rain and not bool(upgrades.can):
			return "下一步：给%s浇水" % String(CROPS[int(p3.crop)].name)
	for i in plots.size():
		if int(plots[i].crop) < 0:
			var sel: Dictionary = CROPS[selected_crop]
			if coins >= int(sel.seed):
				return "下一步：播种%s（%d 金）" % [String(sel.name), int(sel.seed)]
			return "金币不足了，先收获卖钱"
	if not bag_items().is_empty():
		return "下一步：在背包卖出作物换金币"
	return "花园打理好了，看看订单吧。"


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
	log_lines.append("第%d周  %s" % [week_number(), text])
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
		"resources": (resources as Dictionary).duplicate(),
		"affinity": (affinity as Dictionary).duplicate(),
		"charm": charm,
		"daily": (daily as Dictionary).duplicate(true),
		"discovered_crops": (discovered_crops as Array).duplicate(),
		"log": (log_lines as Array).duplicate(),
		"rain": rain,
		"coins": coins,
		"hearts": hearts,
		"score": score,
		"orders": (orders as Array).duplicate(true),
		"inventory": (inventory as Dictionary).duplicate(),
		"upgrades": (upgrades as Dictionary).duplicate(),
		"orders_done": orders_done,
		"yard_level": yard_level,
		"yard": (yard as Dictionary).duplicate(true),
		"player": (player as Dictionary).duplicate(true),
		"world": WorldModel.export_world(yard, player),
		"sync": (sync as Dictionary).duplicate(),
		"result": result,
		"result_ack": result_ack,
	}


func from_dict(data: Dictionary) -> bool:
	## 兼容 v1/v2 旧档：能读就迁移，读不出就调用方回退新档
	var ver: int = int(data.get("version", 0))
	if ver != SAVE_VERSION and ver != 1 and ver != 2 and ver != 3 and ver != 4 and ver != 5 and ver != 6 and ver != 7:
		return false
	var raw_plots = data.get("plots", [])
	if typeof(raw_plots) != TYPE_ARRAY:
		return false
	yard_level = clampi(int(data.get("yard_level", 1)), 1, YARD_LEVELS.size())
	var expected_plots: int = int(yard_spec().plots)
	if (raw_plots as Array).size() != expected_plots:
		if ver == SAVE_VERSION:
			return false
		if (raw_plots as Array).size() < PLOT_COUNT:
			raw_plots = []
	total_day = maxf(0.0, float(data.get("total_day", 0.0)))
	var sp: float = float(data.get("speed", 1.0))
	speed = sp if (sp == 0.0 or sp == 1.0 or sp == 2.0 or sp == 4.0) else 1.0
	selected_crop = clampi(int(data.get("selected_crop", 0)), 0, CROPS.size() - 1)
	plots.clear()
	for i in expected_plots:
		plots.append({"crop": -1, "growth": 0.0, "watered": false, "ripe_days": 0.0, "dead": false})
	for k in mini((raw_plots as Array).size(), expected_plots):
		var d: Dictionary = raw_plots[k]
		plots[k] = {
			"crop": clampi(int(d.get("crop", -1)), -1, CROPS.size() - 1),
			"growth": clampf(float(d.get("growth", 0.0)), 0.0, 1.0),
			"watered": bool(d.get("watered", false)),
			"ripe_days": maxf(0.0, float(d.get("ripe_days", 0.0))),
			"dead": bool(d.get("dead", false)),
		}
	var ry = data.get("yard", {})
	var old_items: Array = []
	if typeof(ry) == TYPE_DICTIONARY and (ry as Dictionary).has("items"):
		old_items = (ry as Dictionary).items
	if typeof(ry) == TYPE_DICTIONARY and ver >= 7:
		yard = _make_yard_data(yard_level, old_items)
		for key in yard.keys():
			if (ry as Dictionary).has(key):
				yard[key] = (ry as Dictionary)[key]
	else:
		yard = _make_yard_data(yard_level, old_items)
	yard["level"] = yard_level
	yard["plots"] = expected_plots
	var rp = data.get("player", {})
	player = WorldModel.make_player()
	if typeof(rp) == TYPE_DICTIONARY:
		for key in player.keys():
			if (rp as Dictionary).has(key):
				player[key] = (rp as Dictionary)[key]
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
	inventory = {}
	var inv = data.get("inventory", {})
	if typeof(inv) == TYPE_DICTIONARY:
		for k in (inv as Dictionary).keys():
			var cid: String = String(k)
			var n: int = int((inv as Dictionary)[k])
			if n > 0 and _crop_by_id(cid).id == cid:
				inventory[cid] = n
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
	resources = {}
	var rs = data.get("resources", {})
	if typeof(rs) == TYPE_DICTIONARY:
		for k in (rs as Dictionary).keys():
			var rid: String = String(k)
			if RESOURCE_INFO.has(rid) and int((rs as Dictionary)[k]) > 0:
				resources[rid] = int((rs as Dictionary)[k])
	affinity = {"bunny": 0, "sparrow": 0}
	var af = data.get("affinity", {})
	if typeof(af) == TYPE_DICTIONARY:
		affinity["bunny"] = max(0, int((af as Dictionary).get("bunny", 0)))
		affinity["sparrow"] = max(0, int((af as Dictionary).get("sparrow", 0)))
	charm = max(0, int(data.get("charm", 0)))
	discovered_crops = []
	var dc = data.get("discovered_crops", [])
	if typeof(dc) == TYPE_ARRAY:
		for cid in (dc as Array):
			if not discovered_crops.has(String(cid)):
				discovered_crops.append(String(cid))
	var dd = data.get("daily", {})
	if typeof(dd) == TYPE_DICTIONARY and int((dd as Dictionary).get("day", -1)) == day_index() \
			and (dd as Dictionary).has("tasks") and typeof((dd as Dictionary).tasks) == TYPE_ARRAY:
		daily = (dd as Dictionary).duplicate(true)
	else:
		_roll_daily(day_index())
	var ds = data.get("sync", {})
	if typeof(ds) == TYPE_DICTIONARY:
		sync = {
			"pending": bool((ds as Dictionary).get("pending", false)),
			"last_synced_revision": int((ds as Dictionary).get("last_synced_revision", int(player.get("revision", 1)))),
		}
	else:
		sync = {"pending": false, "last_synced_revision": int(player.get("revision", 1))}
	dirty_save = false
	return true


func save_game() -> void:
	## 统一走存档后端：本地原子写保证离线可玩；登录态下异步双写云端
	if save_path == "":
		return
	if SaveBackend.save_state(save_path, to_dict()):
		dirty_save = false
	if cloud_enabled and cloud_client != null and cloud_client.is_logged_in():
		sync_status = "同步中"
		cloud_client.save_state(String(player.get("player_id", "local")), to_dict(), _on_cloud_saved)


func _on_cloud_saved(code: int, body: Dictionary) -> void:
	if code == 200:
		var rev: int = int(body.get("revision", int(player.get("revision", 1))))
		player["revision"] = rev
		sync["pending"] = false
		sync["last_synced_revision"] = rev
		sync_status = "已同步"
		_cloud_retry = 0
		if save_path != "":
			SaveBackend.save_state(save_path, to_dict())
		return
	if code == 409:
		var remote: Dictionary = body.get("state", {})
		if not remote.is_empty() and _cloud_retry < 1:
			_cloud_retry += 1
			var merged: Dictionary = SaveBackend.resolve_conflict(to_dict(), remote)
			# 以服务端 revision 为基线，保留本地未同步的摆放与背包增量
			var base: Dictionary = remote.duplicate(true)
			base["yard"] = merged.get("yard", base.get("yard", {}))
			base["inventory"] = merged.get("inventory", base.get("inventory", {}))
			base["resources"] = merged.get("resources", base.get("resources", {}))
			base["player"] = merged.get("player", base.get("player", {}))
			from_dict(base)
			player["revision"] = int(body.get("server_revision", 1))
			sync_status = "版本冲突，已合并"
			save_game()
		else:
			sync_status = "版本冲突 · 待同步"
			sync["pending"] = true
		return
	sync_status = "离线 · 待同步"
	sync["pending"] = true


func apply_cloud_state(payload: Dictionary) -> bool:
	## 登录后用服务端状态覆盖本地视图，保留玩家身份与归属
	if payload.is_empty():
		return false
	var ok: bool = from_dict(payload)
	if ok:
		sync_status = "已同步"
		sync["pending"] = false
		sync["last_synced_revision"] = int(player.get("revision", 1))
		if save_path != "":
			SaveBackend.save_state(save_path, to_dict())
	return ok


func load_game() -> bool:
	var parsed: Dictionary = SaveBackend.load_state(save_path)
	if parsed.is_empty():
		return false
	if not from_dict(parsed):
		new_game()
		return false
	return true
