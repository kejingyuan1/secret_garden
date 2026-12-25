extends Node2D
## 花园世界：四季像素场景（AI 精致底图）+ 动态层（作物/锦鲤/落果/风与粒子/雨）
## + 屋门开门进出与室内场景切换。全部坐标为 1920x1080 逻辑像素。

const MEADOW_SPRING := preload("res://assets/art/meadow_spring.jpg")
const MEADOW_SUMMER := preload("res://assets/art/meadow_summer.jpg")
const MEADOW_AUTUMN := preload("res://assets/art/meadow_autumn.jpg")
const MEADOW_WINTER := preload("res://assets/art/meadow_winter.jpg")
const BED_TEX := [
	preload("res://assets/objects/b_bed.png"),
	preload("res://assets/objects/b_bed.png"),
	preload("res://assets/objects/b_bed.png"),
	preload("res://assets/objects/b_bed.png"),
]
const POND_TEX := [
	preload("res://assets/objects/b_pond.png"),
	preload("res://assets/objects/b_pond.png"),
	preload("res://assets/objects/b_pond.png"),
	preload("res://assets/objects/b_pond_winter.png"),
]
const TREE_TEX := [
	preload("res://assets/objects/b_tree_spring.png"),
	preload("res://assets/objects/b_tree_summer.png"),
	preload("res://assets/objects/b_tree_autumn.png"),
	preload("res://assets/objects/b_tree_winter.png"),
]
const ROAD_TEX := [
	preload("res://assets/objects/road_lv1.png"),
	preload("res://assets/objects/road_lv2.png"),
	preload("res://assets/objects/road_lv3.png"),
]
const COTTAGE_TEX := preload("res://assets/objects/b_cottage.png")
const TEX_BUNNY := preload("res://assets/objects/b_bunny.png")
const TEX_SPARROW := preload("res://assets/objects/b_sparrow.png")
const TEX_APPLE := preload("res://assets/objects/b_apple.png")
const TEX_PEAR := preload("res://assets/objects/b_pear.png")
const TEX_BUSH := preload("res://assets/objects/b_bush.png")
const TEX_FLOWERS := preload("res://assets/objects/b_flowers.png")
const TEX_INTERIOR := preload("res://assets/art/cottage_interior.png")
const FARMER_SHEET := preload("res://assets/sprites/farmer_sheet.png")
const FARMER_FRONT_SHEET := preload("res://assets/sprites/farmer_front_sheet.png")
const FARMER_BACK_SHEET := preload("res://assets/sprites/farmer_back_sheet.png")
const FARMER_FW := 108.0
const FARMER_FH := 180.0
const TEX_KOI := preload("res://assets/sprites/koi.png")
const TEX_SPROUT := preload("res://assets/sprites/sprout.png")
const TEX_GROWING := preload("res://assets/sprites/growing.png")
const TEX_CROP_TOMATO := preload("res://assets/sprites/tomato.png")
const TEX_CROP_CARROT := preload("res://assets/sprites/carrot.png")
const TEX_CROP_SQUASH := preload("res://assets/sprites/squash.png")
const TEX_CROP_SPINACH := preload("res://assets/sprites/spinach.png")
const TEX_CROP_PUMPKIN := preload("res://assets/sprites/pumpkin.png")
const TEX_CROP_ONION := preload("res://assets/sprites/onion.png")
const TEX_CROP_BEETROOT := preload("res://assets/sprites/beetroot.png")

const GARDEN := Rect2(392.0, 42.0, 1492.0, 995.0)
const PLOT_COUNT := 9

# 3x3 菜畦土壤中心（按底图像素实测标定）
const BED_COLS := [958.7, 1142.8, 1326.9]
const BED_ROWS := [465.4, 610.1, 755.9]
const BED_HALF_W := 53.0
const BED_HALF_H := 38.0

# 鱼池水面椭圆（底图实测）
const POND_CX := 1635.2
const POND_CY := 795.2
const POND_RX := 145.8
const POND_RY := 107.6

# 右上樱花树树冠（落花/落果起点）
const CANOPY_CX := 1622.0
const CANOPY_CY := 190.0
const CANOPY_RX := 160.0
const CANOPY_RY := 95.0

# 屋门（相对 cottage 精灵中心；cottage 移动时门与门前站位同步跟随）
const DOOR_RECT := Rect2(596.0, 298.0, 34.0, 76.0)
const DOOR_TAP := Rect2(580.0, 282.0, 66.0, 108.0)
const DOOR_FRONT := Vector2(613.0, 436.0)

# 室内门（cottage_interior.png 左侧木门）
const INSIDE_DOOR_RECT := Rect2(468.0, 440.0, 190.0, 480.0)
const INSIDE_STAND := Vector2(712.0, 900.0)

const PLAYER_START := Vector2(1140.0, 888.0)
const CN_FONT := preload("res://assets/fonts/NotoSansSC-Regular.otf")
const MAX_PARTICLES := 200
const PX := 3.0

var main
var sim

var t: float = 0.0
var rng := RandomNumberGenerator.new()
var fish: Array = []
var particles: Array = []
var spawn_acc: Dictionary = {}
var rain_spots: Array = []
var feed_pos := Vector2(-1.0, -1.0)
var feed_timer: float = 0.0
var fruits: Array = []
var fruit_timer: float = 7.0
var float_texts: Array = []
var critters: Array = []
var tex_bunny: Texture2D
var tex_sparrow: Texture2D
var tree_shake: float = 0.0
var mouse_local := Vector2(-1.0, -1.0)
var door_confirm_pending: bool = false
var ext_patches: Array = []
var decor_spots: Array = []
# 长按拖动摆放状态
var drag_id: String = ""
var drag_origin := Vector2.ZERO
var drag_target := Vector2.ZERO
var drag_valid: bool = true

# 角色与进出屋状态机
var mode: String = "outside"
var player := {"pos": PLAYER_START, "path": [], "walking": false, "facing": 1, "phase": 0.0, "dir": Vector2(1.0, 0.0), "step_dust": 0.0}
var pending_walk: String = ""
var entering: bool = false
var enter_timer: float = 0.0
var door_open: float = 0.0
var door_close_timer: float = 0.0
var fade: float = 0.0
var fade_dir: int = 0
var pending_switch: String = ""


func _ready() -> void:
	rng.seed = 20261222
	_seed_fish()
	_seed_rain()
	tex_bunny = TEX_BUNNY
	tex_sparrow = TEX_SPARROW
	_seed_critters()
	_seed_ext_patches()
	_seed_decor()


func _seed_decor() -> void:
	## 稀疏花丛/野花装饰（固定种子，遵循基调「平涂优先、稀疏点缀」）
	decor_spots.clear()
	var dr := RandomNumberGenerator.new()
	dr.seed = 20261225
	for i in 14:
		decor_spots.append({
			"x": dr.randf_range(GARDEN.position.x + 60.0, GARDEN.end.x - 60.0),
			"y": dr.randf_range(GARDEN.position.y + 60.0, GARDEN.end.y - 130.0),
			"bush": i % 2 == 0,
			"s": dr.randf_range(0.8, 1.15),
		})


func _draw_decor() -> void:
	if sim == null:
		return
	var yr: Rect2 = yard_rect()
	var roads: Dictionary = sim.yard.get("roads", {})
	var cc: Vector2 = cottage_center()
	var items: Array = sim.yard.get("items", [])
	for d in decor_spots:
		var p := Vector2(float(d.x), float(d.y))
		if not yr.has_point(p) or p.y > yr.end.y - 110.0:
			continue
		var cell: Vector2i = road_tile_at(p)
		if roads.has(sim.road_tile_key(cell.x, cell.y)):
			continue
		if Rect2(cc.x - 190.0, cc.y - 175.0, 380.0, 350.0).has_point(p):
			continue
		var blocked := false
		for it in items:
			if absf(p.x - float(it.x)) < float(it.w) * 0.55 and absf(p.y - float(it.y)) < float(it.h) * 0.55:
				blocked = true
				break
		if blocked:
			continue
		var tex: Texture2D = TEX_BUSH if bool(d.bush) else TEX_FLOWERS
		var w: float = (72.0 if bool(d.bush) else 56.0) * float(d.s)
		var h: float = (64.0 if bool(d.bush) else 48.0) * float(d.s)
		draw_texture_rect(tex, Rect2(p.x - w * 0.5, p.y - h * 0.5, w, h), false)


func _seed_ext_patches() -> void:
	ext_patches.clear()
	var er := RandomNumberGenerator.new()
	er.seed = 20261224
	for i in 90:
		ext_patches.append({
			"x": er.randf_range(GARDEN.position.x + 24.0, GARDEN.end.x - 24.0),
			"y": er.randf_range(1006.0, 1840.0),
			"r": er.randf_range(14.0, 42.0),
			"tone": i % 2,
		})


func _make_pixel_tex(rows: Array, pal: Dictionary) -> Texture2D:
	## 由像素字符画生成硬边小精灵贴图：一次生成，绘制时只占一次 draw_texture_rect
	var h: int = rows.size()
	var w: int = String(rows[0]).length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var line: String = String(rows[y])
		for x in mini(w, line.length()):
			var ch: String = line.substr(x, 1)
			if pal.has(ch):
				img.set_pixel(x, y, pal[ch])
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func _seed_critters() -> void:
	critters.clear()
	var defs := [
		["bunny", Vector2(610.0, 640.0)],
		["bunny", Vector2(1190.0, 936.0)],
		["sparrow", Vector2(1460.0, 565.0)],
		["sparrow", Vector2(640.0, 292.0)],
		["sparrow", Vector2(1045.0, 880.0)],
	]
	for d in defs:
		critters.append({
			"kind": String(d[0]),
			"pos": Vector2(d[1]),
			"home": Vector2(d[1]),
			"target": Vector2(d[1]),
			"vel": Vector2.ZERO,
			"state": "idle",
			"timer": rng.randf_range(0.5, 2.0),
			"facing": 1,
			"phase": rng.randf() * TAU,
			"dust": 0.0,
		})


func _seed_fish() -> void:
	var cols := [
		Color("#f6f1e6"), Color("#f2703c"), Color("#e8452c"), Color("#f5b53a"),
		Color("#f6f1e6"), Color("#3a3a3a"), Color("#ff8a5c"), Color("#f7d9c4"),
	]
	var count: int = 8
	if sim != null:
		count = 8 + 2 * (sim.attr_level("pond") - 1)
	for i in count:
		fish.append({
			"pos": _random_pond_point(),
			"vel": Vector2.ZERO,
			"ang": rng.randf() * TAU,
			"col": cols[i % cols.size()],
			"size": rng.randf_range(11.0, 16.0),
			"phase": rng.randf() * TAU,
			"target": _random_pond_point(),
			"fed": 0.0,
		})


func _seed_rain() -> void:
	for i in 46:
		rain_spots.append({
			"x": rng.randf_range(GARDEN.position.x, GARDEN.end.x),
			"y": rng.randf_range(GARDEN.position.y, GARDEN.end.y),
			"len": rng.randf_range(20.0, 34.0),
			"spd": rng.randf_range(620.0, 880.0),
		})


# ================================================================== 每帧更新

func _process(delta: float) -> void:
	if sim == null:
		return
	t += delta
	mouse_local = to_local(get_viewport().get_mouse_position())
	tree_shake = maxf(0.0, tree_shake - delta)
	if mode == "outside":
		_update_fish(delta)
		_update_critters(delta)
		_spawn_weather(delta)
		_update_fruits(delta)
	_update_player(delta)
	_update_particles(delta)
	_update_fade(delta)
	# 浮字：上飘并淡出
	var ft_keep: Array = []
	for ft in float_texts:
		ft.life = float(ft.life) - delta
		ft.pos = (ft.pos as Vector2) + Vector2(0.0, -30.0) * delta
		if float(ft.life) > 0.0:
			ft_keep.append(ft)
	float_texts = ft_keep
	if feed_timer > 0.0:
		feed_timer -= delta
		if feed_timer <= 0.0:
			feed_pos = Vector2(-1.0, -1.0)
	queue_redraw()


func wind() -> float:
	## 风：3 个低频正弦叠加，范围约 ±1，正=向右吹
	return 0.55 * sin(t * 0.45) + 0.30 * sin(t * 1.17 + 1.3) + 0.15 * sin(t * 2.3 + 0.4)


# ------------------------------------------------------------------ 锦鲤

func _update_fish(delta: float) -> void:
	var season: String = _dominant_season()
	var spd_mul := 1.0
	match season:
		"Summer":
			spd_mul = 1.15
		"Autumn":
			spd_mul = 0.85
		"Winter":
			spd_mul = 0.2
	var snow: float = snow_amount()
	var base_spd: float = 60.0 * spd_mul * lerpf(1.0, 0.3, snow)
	for f in fish:
		var pos: Vector2 = f.pos
		var target: Vector2 = f.target
		var to_t: Vector2 = target - pos
		var dist: float = to_t.length()
		if dist < 12.0:
			f.target = _pick_fish_target()
			f.vel = (f.vel as Vector2) * 0.4
		elif dist > 0.01:
			var desired: Vector2 = to_t / dist * base_spd
			f.vel = (f.vel as Vector2).lerp(desired, clampf(delta * 2.2, 0.0, 1.0))
		pos += (f.vel as Vector2) * delta
		var c: Vector2 = pond_center()
		var r: Vector2 = _pond_radii()
		var ex: float = (pos.x - c.x) / maxf(10.0, r.x - 26.0)
		var ey: float = (pos.y - c.y) / maxf(10.0, r.y - 26.0)
		if ex * ex + ey * ey > 1.0:
			f.target = _random_pond_point()
			f.vel = -(f.vel as Vector2) * 0.5
			pos = Vector2(
				c.x + ex * (r.x - 26.0) * 0.92,
				c.y + ey * (r.y - 26.0) * 0.92
			)
		f.pos = pos
		var v: Vector2 = f.vel
		if v.length() > 5.0:
			f.ang = lerp_angle(float(f.ang), v.angle(), clampf(delta * 6.0, 0.0, 1.0))
		f.phase = float(f.phase) + delta * (4.0 + v.length() * 0.06)
		if feed_timer > 0.0 and float(f.fed) <= 0.0 and pos.distance_to(feed_pos) < 42.0:
			f.fed = 1.0
			_spawn_particle_at("bubble", pos + Vector2(rng.randf_range(-8.0, 8.0), -8.0))
		if float(f.fed) > 0.0:
			f.fed = float(f.fed) - delta


# ------------------------------------------------------------------ 小动物（兔子 / 麻雀 / 锦鲤）

func _update_critters(delta: float) -> void:
	for c in critters:
		var st: String = String(c.state)
		var p: Vector2 = c.pos
		var v: Vector2 = c.vel
		c.timer = float(c.timer) - delta
		if st == "scamper":
			c.dust = float(c.dust) - delta
			if float(c.dust) <= 0.0:
				c.dust = 0.07
				var kind: String = "dust" if String(c.kind) == "bunny" else "feather"
				_spawn_particle_at(kind, p + Vector2(rng.randf_range(-8.0, 8.0), 0.0))
			p += v * delta
			# 麻雀受惊时向上飞一段
			if String(c.kind) == "sparrow":
				p.y -= 55.0 * delta * clampf(float(c.timer), 0.0, 1.0)
			v = v * pow(0.28, delta)
			if float(c.timer) <= 0.0:
				c.state = "idle"
				c.home = Vector2(
					clampf(p.x, GARDEN.position.x + 40.0, GARDEN.end.x - 40.0),
					clampf(p.y, GARDEN.position.y + 40.0, GARDEN.end.y - 40.0)
				)
				c.timer = rng.randf_range(0.6, 1.8)
				c.target = c.home
		else:
			if float(c.timer) <= 0.0 or p.distance_to(c.target) < 8.0:
				c.timer = rng.randf_range(0.8, 2.4)
				var a: float = rng.randf() * TAU
				var r: float = rng.randf_range(20.0, 95.0)
				var nt: Vector2 = Vector2(c.home) + Vector2(cos(a) * r, sin(a) * r * 0.6)
				nt.x = clampf(nt.x, GARDEN.position.x + 40.0, GARDEN.end.x - 40.0)
				nt.y = clampf(nt.y, GARDEN.position.y + 40.0, GARDEN.end.y - 40.0)
				c.target = nt
			var to: Vector2 = c.target - p
			if to.length() > 1.0:
				var sp: float = 30.0 if String(c.kind) == "bunny" else 44.0
				v = to.normalized() * sp
				p += v * delta
				c.facing = 1 if v.x >= 0.0 else -1
				c.phase = float(c.phase) + delta * 7.0
			else:
				v = Vector2.ZERO
		c.pos = p
		c.vel = v


func animal_at(pos: Vector2) -> Dictionary:
	## 优先命中锦鲤，其次地面小动物；返回 {"type": "fish"/"critter", "index": int}
	for i in fish.size():
		var f: Dictionary = fish[i]
		if (f.pos as Vector2).distance_to(pos) <= float(f.size) * 2.2 + 8.0:
			return {"type": "fish", "index": i}
	for i in critters.size():
		var c: Dictionary = critters[i]
		if (c.pos as Vector2).distance_to(pos + Vector2(0.0, 16.0)) <= 34.0:
			return {"type": "critter", "index": i}
	return {}


func scare_animal(pos: Vector2) -> String:
	var hit: Dictionary = animal_at(pos)
	if hit.is_empty():
		return ""
	var away: Vector2 = pos - (fish[int(hit.index)].pos if String(hit.type) == "fish" else critters[int(hit.index)].pos)
	if away.length() < 1.0:
		away = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	away = away.normalized()
	if String(hit.type) == "fish":
		var f: Dictionary = fish[int(hit.index)]
		f.vel = away * 260.0
		f.target = _clamp_pond((f.pos as Vector2) + away * 160.0)
		f.fed = 0.0
		for k in 3:
			_spawn_particle_at("bubble", (f.pos as Vector2) + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0)))
		_spawn_particle_at("ripple", f.pos)
		return "锦鲤受惊，摆尾窜开了！"
	var c: Dictionary = critters[int(hit.index)]
	c.state = "scamper"
	c.timer = rng.randf_range(0.75, 1.05)
	c.vel = away * (270.0 if String(c.kind) == "bunny" else 300.0)
	c.facing = 1 if c.vel.x >= 0.0 else -1
	c.target = (c.pos as Vector2) + away * 240.0
	c.dust = 0.0
	var kind: String = "dust" if String(c.kind) == "bunny" else "feather"
	_spawn_particle_at(kind, c.pos)
	var base: String = "小兔子蹦蹦跳跳跑开了！" if String(c.kind) == "bunny" else "小麻雀扑棱着翅膀飞走了！"
	var aff: String = sim.add_affinity(String(c.kind), 1)
	var bonus: String = sim.bump_daily("animal", 1)
	spawn_float_text(c.pos + Vector2(0.0, -26.0), aff, Color("#a8f0a0"))
	if bonus != "":
		base += " " + bonus
	return base


func _clamp_pond(p: Vector2) -> Vector2:
	var c: Vector2 = pond_center()
	var r: Vector2 = _pond_radii()
	var ex: float = (p.x - c.x) / maxf(10.0, r.x - 24.0)
	var ey: float = (p.y - c.y) / maxf(10.0, r.y - 24.0)
	var l: float = sqrt(ex * ex + ey * ey)
	if l > 1.0:
		ex /= l
		ey /= l
	return Vector2(c.x + ex * (r.x - 24.0), c.y + ey * (r.y - 24.0))


# ------------------------------------------------------------------ 环境可交互物件

func _prop_reward(text: String) -> String:
	## 装饰互动纳入庭院魅力与每日布置目标，杜绝「只冒粒子」的纯装饰点击
	var ch: String = sim.add_charm(1)
	var bonus: String = sim.bump_daily("decor", 1)
	var out: String = text
	if ch != "":
		out += " " + ch
	if bonus != "":
		out += " " + bonus
	return out


func poke_prop(pos: Vector2) -> String:
	## 花草、灌木、藤架、烟囱、石灯、篱笆等：点哪都有可见反馈且累积庭院魅力
	if mode != "outside" or not yard_rect().has_point(pos):
		return ""
	var chimney := Rect2(720.0, 82.0, 100.0, 96.0)
	if chimney.has_point(pos):
		for k in 5:
			_spawn_particle_at("smoke", Vector2(760.0 + rng.randf_range(-10.0, 10.0), 108.0 - float(k) * 4.0))
		return _prop_reward("烟囱里冒出炊烟。")
	var pergola := Rect2(1050.0, 120.0, 250.0, 210.0)
	if pergola.has_point(pos):
		for k in 14:
			_spawn_particle_at("leaf", Vector2(rng.randf_range(1070.0, 1290.0), rng.randf_range(130.0, 200.0)))
		_spawn_particle_at("butterfly", pos)
		return _prop_reward("藤架上的叶子沙沙作响。")
	var bushes := [Vector2(532.0, 462.0), Vector2(1427.0, 210.0), Vector2(1726.0, 564.0), Vector2(560.0, 844.0)]
	for b in bushes:
		if pos.distance_to(b) <= 68.0:
			for k in 12:
				_spawn_particle_at("leaf", b + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-36.0, 22.0)))
			_spawn_particle_at("butterfly", b + Vector2(0.0, -18.0))
			return _prop_reward("灌木丛晃了晃，飞出一只蝴蝶。")
	var flowers := [Vector2(532.0, 695.0), Vector2(952.0, 975.0), Vector2(1586.0, 975.0), Vector2(616.0, 742.0)]
	for fl in flowers:
		if pos.distance_to(fl) <= 60.0:
			var kind: String = "sparkle" if fl.x < 700.0 and fl.y > 700.0 else "petal"
			for k in 10:
				_spawn_particle_at(kind, fl + Vector2(rng.randf_range(-36.0, 36.0), rng.randf_range(-30.0, 20.0)))
			return _prop_reward("石灯叮了一声。" if kind == "sparkle" else "花丛里飘起花瓣。")
	# 篱笆（上下边缘）
	var yr: Rect2 = yard_rect()
	var fy: float = yard_rect().end.y - 88.0
	if pos.y >= fy and pos.y <= fy + 88.0 and not (pos.x > 1104.0 and pos.x < 1208.0):
		for k in 4:
			_spawn_particle_at("dust", pos + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-6.0, 6.0)))
		walk_to(Vector2(pos.x, 958.0))
		return _prop_reward("轻轻敲了敲木篱笆。")
	if pos.y < yr.position.y + 60.0 or pos.y > yr.end.y - 42.0 or pos.x < yr.position.x + 46.0 or pos.x > yr.end.x - 46.0:
		for k in 4:
			_spawn_particle_at("dust", pos + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0)))
		return _prop_reward("轻轻敲了敲木篱笆。")
	return ""


func walk_to(pos: Vector2) -> bool:
	## 点空地：农夫走过去，脚下带起尘土
	if mode != "outside" or fade_dir != 0 or entering or bool(player.walking):
		return false
	var yr: Rect2 = yard_rect()
	var dest := Vector2(
		clampf(pos.x, yr.position.x + 40.0, yr.end.x - 40.0),
		clampf(pos.y, yr.position.y + 60.0, yr.end.y - 30.0)
	)
	if dest.distance_to(player.pos) < 12.0:
		return false
	(player.path as Array).clear()
	for wp in _build_walk_path(player.pos, dest):
		(player.path as Array).append(wp)
	player.walking = true
	pending_walk = ""
	_spawn_particle_at("dust", player.pos)
	return true


func _is_obstacle(p: Vector2) -> bool:
	## 避开菜畦、鱼池、树干与小屋（留出 10px 身位）
	for i in sim.plots.size():
		var it: Dictionary = bed_item(i)
		if it.is_empty():
			continue
		var r := Rect2(float(it.x) - float(it.w) * 0.5 - 8.0, float(it.y) - float(it.h) * 0.5 - 8.0,
			float(it.w) + 16.0, float(it.h) + 16.0)
		if r.has_point(p):
			return true
	var pc: Vector2 = pond_center()
	var pr: Vector2 = _pond_radii()
	var dx: float = (p.x - pc.x) / (pr.x + 8.0)
	var dy: float = (p.y - pc.y) / (pr.y + 8.0)
	if dx * dx + dy * dy <= 1.0:
		return true
	var tc: Vector2 = tree_center()
	if absf(p.x - tc.x) < 22.0 and absf(p.y - tc.y) < 62.0:
		return true
	var cc: Vector2 = cottage_center()
	if Rect2(cc.x - 180.0, cc.y - 165.0, 360.0, 330.0).has_point(p):
		return true
	return false


func _segment_clear(a: Vector2, b: Vector2) -> bool:
	var n: int = maxi(6, int(a.distance_to(b) / 24.0))
	for k in range(1, n):
		var f: float = float(k) / float(n)
		if _is_obstacle(a.lerp(b, f)):
			return false
	return true


func _build_walk_path(from: Vector2, to: Vector2) -> Array:
	## 优先直线；若被菜畦/鱼池挡住，走石板主路绕行
	if _segment_clear(from, to):
		return [to]
	var candidates: Array = []
	var hub := Vector2(1150.0, 560.0)
	var hubs: Array = [Vector2(1150.0, from.y), Vector2(1150.0, to.y), Vector2(from.x, 560.0), Vector2(to.x, 560.0), hub]
	for h in hubs:
		if _segment_clear(from, h) and _segment_clear(h, to):
			candidates.append([h, to])
	# 两跳绕行
	for h1 in hubs:
		for h2 in hubs:
			if h1.distance_to(h2) < 20.0:
				continue
			if _segment_clear(from, h1) and _segment_clear(h1, h2) and _segment_clear(h2, to):
				candidates.append([h1, h2, to])
	if candidates.is_empty():
		return [to]
	candidates.sort_custom(func(a, b):
		var la: float = 0.0
		var prev: Vector2 = from
		for w in a:
			la += prev.distance_to(w)
			prev = w
		var lb: float = 0.0
		prev = from
		for w in b:
			lb += prev.distance_to(w)
			prev = w
		return la < lb
	)
	return candidates[0]


func _pond_radii() -> Vector2:
	var it: Dictionary = pond_item()
	var k: float = 1.0 + 0.10 * float((sim.attr_level("pond") if sim != null else 1) - 1)
	return Vector2(float(it.get("w", POND_RX * 2.0)) * 0.5, float(it.get("h", POND_RY * 2.0)) * 0.5) * k


func _random_pond_point() -> Vector2:
	var a: float = rng.randf() * TAU
	var rad: float = sqrt(rng.randf()) * 0.64
	var c: Vector2 = pond_center()
	var r: Vector2 = _pond_radii()
	return Vector2(c.x + cos(a) * r.x * rad, c.y + sin(a) * r.y * rad)


func _pick_fish_target() -> Vector2:
	if feed_timer > 0.0:
		return feed_pos + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-28.0, 28.0))
	return _random_pond_point()


# ------------------------------------------------------------------ 落果

func _update_fruits(delta: float) -> void:
	fruit_timer -= delta
	if fruit_timer <= 0.0:
		fruit_timer = rng.randf_range(11.0, 20.0) / float(max(1, sim.attr_level("tree")))
		var season: String = _dominant_season()
		if season == "Summer" or season == "Autumn":
			if fruits.size() >= 4:
				fruits.pop_front()
			_spawn_one_fruit(season)
	var keep: Array = []
	for fr in fruits:
		if not bool(fr.landed):
			fr.vy = float(fr.vy) + 560.0 * delta
			var p: Vector2 = fr.pos
			p.y += float(fr.vy) * delta
			p.x += wind() * 16.0 * delta
			fr.pos = p
			if p.y >= float(fr.land_y):
				p.y = float(fr.land_y)
				fr.pos = p
				fr.landed = true
				fr.t = 32.0
				_spawn_particle_at("ripple", p)
		else:
			fr.t = float(fr.t) - delta
		if float(fr.t) > 0.0:
			keep.append(fr)
	fruits = keep


func fruit_at(pos: Vector2) -> int:
	for i in fruits.size():
		var fr: Dictionary = fruits[i]
		if bool(fr.landed):
			var p: Vector2 = fr.pos
			if p.distance_to(pos) <= 30.0:
				return i
	return -1


func collect_fruit(idx: int) -> String:
	if idx < 0 or idx >= fruits.size():
		return ""
	var fr: Dictionary = fruits[idx]
	var col: Color = fr.col
	fruits.remove_at(idx)
	_spawn_particle_at("ripple", fr.pos)
	return "苹果" if col.r > 0.85 and col.g < 0.45 else "梨"


# ------------------------------------------------------------------ 角色与进出屋

func door_hit(pos: Vector2) -> bool:
	return mode == "outside" and door_tap().has_point(pos)


func inside_door_hit(pos: Vector2) -> bool:
	return mode == "inside" and INSIDE_DOOR_RECT.has_point(pos)


func inside_bed_hit(pos: Vector2) -> bool:
	## 室内木床：游戏内「回屋休息到次日」的自主节奏入口
	return mode == "inside" and Rect2(1430.0, 560.0, 250.0, 290.0).has_point(pos)


func tree_hit(pos: Vector2) -> bool:
	if mode != "outside":
		return false
	var it: Dictionary = tree_item()
	var c: Vector2 = tree_center()
	var k: float = 1.0 + 0.08 * float(sim.attr_level("tree") - 1)
	var rx: float = float(it.get("w", CANOPY_RX * 2.0)) * 0.5 * k
	var ry: float = float(it.get("h", CANOPY_RY * 2.0)) * 0.62 * k
	var dx: float = (pos.x - c.x) / rx
	var dy: float = (pos.y - (c.y - ry * 0.22)) / ry
	return dx * dx + dy * dy <= 1.0


func shake_tree() -> String:
	## 摇树：树冠晃动 + 季节粒子 + 真实采集收益（春花瓣/冬枯枝/夏秋落果），带冷却防刷
	if tree_shake > 0.3:
		return ""
	tree_shake = 0.85
	var season: String = _dominant_season()
	var burst_kind: String = "petal"
	if season == "Winter":
		burst_kind = "snow"
	elif season != "Spring":
		burst_kind = "leaf"
	var c: Vector2 = tree_center()
	var it: Dictionary = tree_item()
	var k: float = 1.0 + 0.08 * float(sim.attr_level("tree") - 1)
	var rx: float = float(it.get("w", 318.0)) * 0.45 * k
	var ry: float = float(it.get("h", 290.6)) * 0.35 * k
	for n in 34:
		_spawn_particle_at(burst_kind, Vector2(c.x + rng.randf_range(-rx, rx), c.y - ry * 0.3 + rng.randf_range(-ry, ry)))
	var res: String = ""
	if season == "Winter":
		res = sim.add_resource("wood", 1)
	elif season == "Spring":
		res = sim.add_resource("petal", 1)
	var bonus: String = sim.bump_daily("shake", 1)
	var tail: String = ""
	if res != "":
		tail += " " + res
	if bonus != "":
		tail += " " + bonus
	if season == "Summer" or season == "Autumn":
		var drops: int = sim.attr_level("tree")
		for n in drops:
			_spawn_one_fruit(season)
		return "摇了摇树，掉下 %d 颗果子！%s" % [drops, tail]
	if season == "Winter":
		return "光秃的树枝上落下雪花。%s" % tail
	return "花瓣随风飘落。%s" % tail


func _spawn_one_fruit(season: String) -> void:
	var c: Vector2 = tree_center()
	var it: Dictionary = tree_item()
	var k: float = 1.0 + 0.08 * float(sim.attr_level("tree") - 1)
	var rx: float = float(it.get("w", 318.0)) * 0.32 * k
	var ry: float = float(it.get("h", 290.6)) * 0.38 * k
	if fruits.size() >= 6:
		fruits.pop_front()
	fruits.append({
		"pos": Vector2(c.x + rng.randf_range(-rx, rx), c.y - ry + rng.randf_range(-30.0, 30.0)),
		"vy": rng.randf_range(0.0, 40.0),
		"landed": false,
		"land_y": c.y + ry + rng.randf_range(60.0, 120.0),
		"t": 32.0,
		"col": Color("#e0483a") if season == "Summer" else Color("#e8a03a"),
		"r": 12.0,
	})


func spawn_float_text(pos: Vector2, text: String, col := Color("#ffe08a")) -> void:
	if text == "":
		return
	float_texts.append({"pos": pos, "text": text, "col": col, "life": 1.7})


func go_to_door() -> bool:
	if mode != "outside" or fade_dir != 0 or entering or bool(player.walking):
		return false
	var p: Vector2 = player.pos
	(player.path as Array).clear()
	if p.distance_to(door_front()) > 90.0:
		(player.path as Array).append(Vector2(1050.0, 872.0))
		(player.path as Array).append(Vector2(1050.0, 470.0))
		(player.path as Array).append(door_front())
	else:
		(player.path as Array).append(door_front())
	player.walking = true
	pending_walk = "enter_door"
	return true


func exit_house() -> bool:
	if mode != "inside" or fade_dir != 0:
		return false
	_start_fade_out("exit")
	return true


func _update_player(delta: float) -> void:
	if bool(player.walking):
		var p: Vector2 = player.pos
		var path: Array = player.path
		if path.is_empty():
			player.walking = false
		else:
			var tgt: Vector2 = path[0]
			var to: Vector2 = tgt - p
			var d: float = to.length()
			# 道路效率收益：沿玩家自铺道路奔跑速度 +35%
			var rc: Vector2i = road_tile_at(p)
			var on_road: bool = (sim.yard.get("roads", {}) as Dictionary).has("%d,%d" % [rc.x, rc.y])
			var step: float = (290.0 if on_road else 215.0) * delta
			if d <= step:
				p = tgt
				path.pop_front()
			else:
				var dir: Vector2 = to / d
				p += dir * step
				player.dir = dir
				if absf(dir.x) > 0.15:
					player.facing = 1 if dir.x >= 0.0 else -1
				player.phase = float(player.phase) + delta * 13.0
				player.step_dust = float(player.step_dust) - delta
				if float(player.step_dust) <= 0.0:
					player.step_dust = 0.18
					_spawn_particle_at("dust", p + Vector2(rng.randf_range(-6.0, 6.0), 1.0))
			player.pos = p
			if path.is_empty():
				player.walking = false
				_on_walk_done()
	if entering:
		enter_timer += delta
		door_open = clampf(enter_timer / 0.35, 0.0, 1.0)
		if enter_timer >= 0.42 and door_open >= 0.99:
			entering = false
			# 门开到位后弹框询问是否进入，不自动切场景
			door_confirm_pending = true
	if door_close_timer > 0.0:
		door_close_timer -= delta
		door_open = clampf(door_close_timer / 0.4, 0.0, 1.0)


func _on_walk_done() -> void:
	if pending_walk == "enter_door":
		pending_walk = ""
		entering = true
		enter_timer = 0.0
		player.facing = 1
	elif pending_walk == "":
		_spawn_particle_at("dust", player.pos)


func take_door_confirm() -> bool:
	if door_confirm_pending:
		door_confirm_pending = false
		return true
	return false


func start_enter() -> void:
	## 玩家在弹框中选择"进入小屋"
	door_confirm_pending = false
	_start_fade_out("enter")


func cancel_door() -> void:
	## 玩家选择"留在花园"：门缓缓关上
	door_confirm_pending = false
	door_close_timer = 0.45


func _start_fade_out(then: String) -> void:
	if fade_dir != 0:
		return
	fade_dir = 1
	pending_switch = then


func _update_fade(delta: float) -> void:
	if fade_dir == 0:
		return
	fade = clampf(fade + float(fade_dir) * delta / 0.30, 0.0, 1.0)
	if fade_dir > 0 and fade >= 1.0:
		_do_switch(pending_switch)
		pending_switch = ""
		fade_dir = -1
	elif fade_dir < 0 and fade <= 0.0:
		fade_dir = 0


func _do_switch(what: String) -> void:
	if what == "enter":
		mode = "inside"
		door_open = 0.0
		door_close_timer = 0.0
		entering = false
		player.walking = false
		(player.path as Array).clear()
		player.pos = INSIDE_STAND
		player.facing = 1
	else:
		mode = "outside"
		player.pos = door_front() + Vector2(-4.0, 22.0)
		player.facing = -1
		player.walking = false
		(player.path as Array).clear()
		if fruits.is_empty():
			fruit_timer = maxf(fruit_timer, 6.0)
		door_open = 1.0
		door_close_timer = 0.42


# ------------------------------------------------------------------ 供截图/调试

func enter_inside_now() -> void:
	mode = "inside"
	player.pos = INSIDE_STAND
	player.walking = false
	fade = 0.0
	fade_dir = 0


func demo_open_door() -> void:
	mode = "outside"
	player.pos = door_front() + Vector2(10.0, 16.0)
	player.facing = -1
	door_open = 1.0
	entering = false
	fade = 0.0
	fade_dir = 0


func reset_after_restart() -> void:
	## 重开新档时把场景动态状态清回初始（不影响底图与 sim）
	fruits.clear()
	particles.clear()
	spawn_acc.clear()
	feed_pos = Vector2(-1.0, -1.0)
	feed_timer = 0.0
	fruit_timer = 7.0
	mode = "outside"
	player.pos = PLAYER_START
	player.facing = 1
	player.walking = false
	player.phase = 0.0
	player.dir = Vector2(1.0, 0.0)
	player.step_dust = 0.0
	(player.path as Array).clear()
	pending_walk = ""
	entering = false
	enter_timer = 0.0
	door_open = 0.0
	door_close_timer = 0.0
	door_confirm_pending = false
	tree_shake = 0.0
	fade = 0.0
	fade_dir = 0
	pending_switch = ""
	fish.clear()
	_seed_fish()
	_seed_critters()
	for r in rain_spots:
		r.y = rng.randf_range(GARDEN.position.y, GARDEN.end.y)
		r.x = rng.randf_range(GARDEN.position.x, GARDEN.end.x)


# ================================================================== 点击命中

func yard_rect() -> Rect2:
	## 当前庭院世界边界：随庭院等级向下扩展，未来可对接大地图绝对坐标
	var extra_y: float = 0.0
	if sim != null:
		extra_y = float(sim.yard_spec().extra_y)
	return Rect2(GARDEN.position.x, GARDEN.position.y, GARDEN.size.x, GARDEN.size.y + extra_y)


func bed_item(i: int) -> Dictionary:
	return sim.find_item("bed_%d" % i) if sim != null else {}


func pond_item() -> Dictionary:
	return sim.find_item("pond") if sim != null else {}


func tree_item() -> Dictionary:
	return sim.find_item("tree") if sim != null else {}


func cottage_item() -> Dictionary:
	return sim.find_item("cottage") if sim != null else {}


func cottage_center() -> Vector2:
	var it: Dictionary = cottage_item()
	return Vector2(it.x, it.y) if not it.is_empty() else Vector2(620.0, 250.0)


func door_rect() -> Rect2:
	var delta: Vector2 = cottage_center() - Vector2(620.0, 250.0)
	return Rect2(DOOR_RECT.position + delta, DOOR_RECT.size)


func door_tap() -> Rect2:
	var delta: Vector2 = cottage_center() - Vector2(620.0, 250.0)
	return Rect2(DOOR_TAP.position + delta, DOOR_TAP.size)


func door_front() -> Vector2:
	var delta: Vector2 = cottage_center() - Vector2(620.0, 250.0)
	return DOOR_FRONT + delta


const POND_SPRITE_OFFSET := Vector2(0.0, 0.0)
const TREE_SPRITE_OFFSET := Vector2(22.12, 13.75)


func pond_center() -> Vector2:
	var it: Dictionary = pond_item()
	return (Vector2(it.x, it.y) + POND_SPRITE_OFFSET) if not it.is_empty() else Vector2(POND_CX, POND_CY)


func tree_center() -> Vector2:
	var it: Dictionary = tree_item()
	return (Vector2(it.x, it.y) + TREE_SPRITE_OFFSET) if not it.is_empty() else Vector2(CANOPY_CX, CANOPY_CY)


func _plot_center(i: int) -> Vector2:
	var it: Dictionary = bed_item(i)
	if not it.is_empty():
		return Vector2(float(it.x), float(it.y))
	return sim.default_plot_pos(i) if sim != null else Vector2(float(BED_COLS[i % 3]), float(BED_ROWS[i / 3]))


func _plot_rect(i: int) -> Rect2:
	var c: Vector2 = _plot_center(i)
	return Rect2(c.x - BED_HALF_W, c.y - BED_HALF_H - 28.0, BED_HALF_W * 2.0, BED_HALF_H * 2.0 + 52.0)


func plot_at(pos: Vector2) -> int:
	if mode != "outside" or sim == null or not yard_rect().has_point(pos):
		return -1
	for i in sim.plots.size():
		if _plot_rect(i).has_point(pos):
			return i
	return -1


func fence_hit(pos: Vector2) -> bool:
	## 外栅栏命中：作为围栏规划 / 大地图入口的点击位
	if mode != "outside" or sim == null or int(sim.yard_level) <= 1:
		return false
	var r: Rect2 = yard_rect()
	var band: float = 28.0
	return (absf(pos.y - r.end.y) <= band and pos.x >= r.position.x and pos.x <= r.end.x) \
		or (absf(pos.x - r.position.x) <= band and pos.y >= 1006.0 and pos.y <= r.end.y) \
		or (absf(pos.x - r.end.x) <= band and pos.y >= 1006.0 and pos.y <= r.end.y)


func fence_plan_info() -> Dictionary:
	## 面向未来的围栏 / 大地图 / 多人庭院接口数据
	if sim == null:
		return {}
	return {
		"level": int(sim.yard_level),
		"style": String(sim.yard.get("fence", {}).get("style", "木篱笆")),
		"editable": bool(sim.yard.get("fence", {}).get("editable", false)),
		"segments": sim.yard.get("fence", {}).get("segments", []),
		"bounds": sim.yard.get("bounds", {}),
		"owner": String(sim.yard.get("owner", "local")),
		"multiplayer": bool(sim.yard.get("multiplayer", false)),
	}


func pond_contains(pos: Vector2) -> bool:
	if mode != "outside":
		return false
	var it: Dictionary = pond_item()
	var c: Vector2 = pond_center()
	var rx: float = float(it.get("w", POND_RX * 2.0)) * 0.5 * (1.0 + 0.10 * float(sim.attr_level("pond") - 1))
	var ry: float = float(it.get("h", POND_RY * 2.0)) * 0.5 * (1.0 + 0.10 * float(sim.attr_level("pond") - 1))
	var dx: float = (pos.x - c.x) / (rx + 4.0)
	var dy: float = (pos.y - c.y) / (ry + 4.0)
	return dx * dx + dy * dy <= 1.0


func feed_at(pos: Vector2) -> bool:
	if not pond_contains(pos) or snow_amount() > 0.45:
		return false
	var it: Dictionary = pond_item()
	var c: Vector2 = pond_center()
	var rx: float = float(it.get("w", POND_RX * 2.0)) * 0.5
	var ry: float = float(it.get("h", POND_RY * 2.0)) * 0.5
	feed_pos = Vector2(
		clampf(pos.x, c.x - rx * 0.62, c.x + rx * 0.62),
		clampf(pos.y, c.y - ry * 0.62, c.y + ry * 0.62)
	)
	feed_timer = 3.5
	for f in fish:
		f.target = feed_pos + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-28.0, 28.0))
	_spawn_particle_at("splash", feed_pos)
	_spawn_particle_at("ripple", feed_pos)
	_spawn_particle_at("ripple", feed_pos + Vector2(9.0, 4.0))
	_spawn_particle_at("ripple", feed_pos + Vector2(-7.0, -5.0))
	var bonus: String = sim.bump_daily("feed", 1)
	if rng.randf() < 0.55 + 0.1 * float(sim.attr_level("pond") - 1):
		var got: String = sim.add_resource("fish", 1)
		if got != "":
			sim.push_log("喂鱼后捞到" + got + "。")
			spawn_float_text(feed_pos + Vector2(0.0, -18.0), got, Color("#9ad1f0"))
	if bonus != "":
		sim.push_log(bonus)
	return true


func poke_ice(pos: Vector2) -> void:
	## 冬季冰面：点了有冰屑与裂纹波纹
	for k in 7:
		_spawn_particle_at("ice", pos + Vector2(rng.randf_range(-14.0, 14.0), rng.randf_range(-10.0, 10.0)))
	_spawn_particle_at("ripple", pos)


func spawn_drops(plot_idx: int) -> void:
	var r: Rect2 = Rect2(_plot_center(plot_idx) - Vector2(BED_HALF_W, BED_HALF_H), Vector2(BED_HALF_W * 2.0, BED_HALF_H * 2.0))
	for k in 7:
		_spawn_particle_at(
			"drop",
			Vector2(rng.randf_range(r.position.x + 12.0, r.end.x - 12.0), rng.randf_range(r.position.y + 10.0, r.end.y - 10.0))
		)


func on_new_day(_ev: Dictionary) -> void:
	if mode != "outside":
		return
	for k in 2:
		_spawn_particle_at("ripple", _random_pond_point())


# ================================================================== 天气/粒子

func _dominant_season() -> String:
	if sim.in_transition() >= 0.5:
		return sim.season_name()
	return sim.SEASONS[sim.prev_season_index()]


func snow_amount() -> float:
	var cur: int = sim.season_index()
	var prev: int = (cur + 3) % 4
	var a := 1.0 if String(sim.SEASONS[prev]) == "Winter" else 0.0
	var b := 1.0 if String(sim.SEASONS[cur]) == "Winter" else 0.0
	return lerpf(a, b, sim.in_transition())


func _acc(kind: String, delta: float, rate: float) -> void:
	spawn_acc[kind] = float(spawn_acc.get(kind, 0.0)) + delta * rate
	while float(spawn_acc[kind]) >= 1.0:
		spawn_acc[kind] = float(spawn_acc[kind]) - 1.0
		_spawn_particle(kind)


func _spawn_weather(delta: float) -> void:
	if sim.rain:
		return
	var w: float = wind()
	var push: float = maxf(0.0, w)
	match _dominant_season():
		"Spring":
			_acc("petal", delta, 4.5 + 10.0 * push)
			_acc("butterfly", delta, 0.45)
		"Summer":
			_acc("butterfly", delta, 1.1)
			_acc("petal", delta, 0.5 + 1.5 * push)
		"Autumn":
			_acc("leaf", delta, 2.5 + 9.0 * push)
			_acc("butterfly", delta, 0.1)
		"Winter":
			_acc("snow", delta, 9.5 + 7.0 * push)
	if absf(w) > 0.78:
		_acc("gust", delta, 2.0)


func _spawn_particle(kind: String) -> void:
	var p := {
		"kind": kind, "pos": Vector2.ZERO, "vel": Vector2.ZERO,
		"life": 6.0, "max_life": 6.0, "size": 4.0,
		"col": Color.WHITE, "phase": rng.randf() * TAU,
	}
	match kind:
		"petal":
			var tc: Vector2 = tree_center()
			p.pos = Vector2(tc.x + rng.randf_range(-CANOPY_RX * 0.9, CANOPY_RX * 0.9), tc.y + rng.randf_range(-CANOPY_RY * 0.75, CANOPY_RY * 0.6))
			p.vel = Vector2(rng.randf_range(-22.0, 6.0), rng.randf_range(22.0, 46.0))
			p.col = [Color("#f9bfd6"), Color("#ffd6e6"), Color("#f5a8c6")][rng.randi() % 3]
			p.life = 16.0
		"leaf":
			p.pos = Vector2(rng.randf_range(GARDEN.position.x + 40.0, GARDEN.end.x - 40.0), GARDEN.position.y + rng.randf_range(-10.0, 50.0))
			if rng.randf() < 0.5:
				var tc2: Vector2 = tree_center()
				p.pos = Vector2(tc2.x + rng.randf_range(-CANOPY_RX * 0.85, CANOPY_RX * 0.85), tc2.y + rng.randf_range(-CANOPY_RY * 0.6, CANOPY_RY * 0.6))
			p.vel = Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(30.0, 56.0))
			p.col = [Color("#e8933a"), Color("#d9a63a"), Color("#c8642c"), Color("#e8b24a")][rng.randi() % 4]
			p.life = 18.0
		"snow":
			p.pos = Vector2(rng.randf_range(GARDEN.position.x + 10.0, GARDEN.end.x - 10.0), GARDEN.position.y - 10.0)
			p.vel = Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(28.0, 54.0))
			p.size = rng.randf_range(2.4, 4.8)
			p.life = 24.0
		"butterfly":
			p.pos = Vector2(rng.randf_range(GARDEN.position.x + 70.0, GARDEN.end.x - 70.0), rng.randf_range(GARDEN.position.y + 110.0, GARDEN.end.y - 110.0))
			p.col = [Color("#ffe066"), Color("#ffffff"), Color("#ffb3c7"), Color("#ff9a5a")][rng.randi() % 4]
			p.vel = Vector2(rng.randf_range(-18.0, 18.0), 0.0)
			p.life = 18.0
		"gust":
			p.pos = Vector2(rng.randf_range(GARDEN.position.x + 120.0, GARDEN.end.x - 120.0), rng.randf_range(GARDEN.position.y + 120.0, GARDEN.end.y - 120.0))
			p.vel = Vector2((1.0 if wind() >= 0.0 else -1.0) * rng.randf_range(360.0, 520.0), rng.randf_range(-10.0, 10.0))
			p.life = 1.0
		"bubble":
			p.size = rng.randf_range(3.0, 6.0)
			p.vel = Vector2(rng.randf_range(-6.0, 6.0), -26.0)
			p.life = 1.4
		"ripple":
			p.size = 8.0
			p.life = 1.1
		"drop":
			p.life = 0.5
			p.vel = Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-95.0, -45.0))
		"dust":
			p.life = 0.65
			p.size = rng.randf_range(3.0, 6.0)
			p.col = Color("#d9c79e")
			p.vel = Vector2(rng.randf_range(-55.0, 55.0), rng.randf_range(-45.0, -12.0))
		"feather":
			p.life = 1.5
			p.size = rng.randf_range(4.0, 7.0)
			p.col = Color("#a47246")
			p.vel = Vector2(rng.randf_range(-60.0, 60.0), rng.randf_range(-28.0, 18.0))
		"smoke":
			p.life = 2.6
			p.size = rng.randf_range(6.0, 11.0)
			p.col = Color("#e6e2da")
			p.vel = Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-42.0, -26.0))
		"splash":
			p.life = 0.7
			p.vel = Vector2(rng.randf_range(-45.0, 45.0), rng.randf_range(-80.0, -30.0))
			p.col = Color("#b8e6ff")
		"ice":
			p.life = 0.9
			p.size = rng.randf_range(3.0, 6.0)
			p.vel = Vector2(rng.randf_range(-90.0, 90.0), rng.randf_range(-75.0, -20.0))
			p.col = Color("#dcf4ff")
		"sparkle":
			p.life = 1.1
			p.size = rng.randf_range(3.0, 5.0)
			p.vel = Vector2(rng.randf_range(-25.0, 25.0), rng.randf_range(-60.0, -20.0))
			p.col = Color("#ffe9a8")
	p.max_life = p.life
	particles.append(p)
	if particles.size() > MAX_PARTICLES:
		particles = particles.slice(particles.size() - MAX_PARTICLES)

func _spawn_particle_at(kind: String, at: Vector2) -> void:
	_spawn_particle(kind)
	var p: Dictionary = particles[particles.size() - 1]
	p.pos = at


func _update_particles(delta: float) -> void:
	for r in rain_spots:
		r.y = float(r.y) + float(r.spd) * delta
		if float(r.y) > GARDEN.end.y:
			r.y = GARDEN.position.y - 30.0
			r.x = rng.randf_range(GARDEN.position.x, GARDEN.end.x)
	var w: float = wind()
	var keep: Array = []
	for p in particles:
		p.life = float(p.life) - delta
		var k: String = String(p.kind)
		if k == "butterfly":
			var pos: Vector2 = p.pos
			pos.y += sin(t * 5.0 + float(p.phase)) * 26.0 * delta
			pos.x += sin(t * 1.1 + float(p.phase)) * 24.0 * delta + w * 12.0 * delta
			if pos.y < GARDEN.position.y + 70.0:
				pos.y = GARDEN.position.y + 70.0
			if pos.y > GARDEN.end.y - 70.0:
				pos.y = GARDEN.end.y - 70.0
			if pos.x < GARDEN.position.x + 40.0:
				pos.x = GARDEN.position.x + 40.0
			if pos.x > GARDEN.end.x - 40.0:
				pos.x = GARDEN.end.x - 40.0
			p.pos = pos
			p.vel = Vector2(sin(t * 1.1 + float(p.phase)) * 24.0, 0.0)
		else:
			p.pos = (p.pos as Vector2) + (p.vel as Vector2) * delta
			if k == "petal" or k == "leaf" or k == "snow":
				p.vel.x = clampf(float(p.vel.x) + w * 34.0 * delta, -190.0, 190.0)
				p.pos.x = float(p.pos.x) + sin(t * 2.4 + float(p.phase)) * 14.0 * delta
				if k == "petal" or k == "leaf":
					p.vel.y = float(p.vel.y) + sin(t * 3.0 + float(p.phase)) * 10.0 * delta
			elif k == "drop":
				p.vel.y = float(p.vel.y) + 330.0 * delta
			elif k == "dust" or k == "ice" or k == "splash":
				p.vel.y = float(p.vel.y) + 260.0 * delta
			elif k == "smoke":
				p.vel.x = float(p.vel.x) + w * 14.0 * delta
			elif k == "feather":
				p.vel.x = float(p.vel.x) + w * 20.0 * delta
		if float(p.life) > 0.0 and (p.pos as Vector2).y < GARDEN.end.y + 12.0:
			keep.append(p)
	particles = keep


# ================================================================== 尺寸辅助

func _a(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, alpha * col.a)


func _px_circle(c: Vector2, r: float, col: Color, u: float = PX) -> void:
	_px_ellipse(c, r, r, col, u)


func _px_ellipse(c: Vector2, rx: float, ry: float, col: Color, u: float = PX) -> void:
	## 用 u 像素方块堆出硬边椭圆，保证像素画质感（不抗锯齿）
	if rx <= 0.0 or ry <= 0.0:
		return
	var n: int = int(ceil(ry / u))
	for i in range(-n, n):
		var yy: float = (float(i) + 0.5) * u
		var k: float = 1.0 - (yy * yy) / (ry * ry)
		if k <= 0.0:
			continue
		var w: int = int(floor(rx * sqrt(k) / u))
		if w > 0:
			draw_rect(Rect2(c.x - float(w) * u, c.y + float(i) * u, float(w) * 2.0 * u, u), col)


# ================================================================== 绘制主流程

func _draw() -> void:
	if sim == null:
		return
	if mode == "inside":
		_draw_inside()
	else:
		_draw_outside()
	_draw_float_texts()
	if fade > 0.0:
		draw_rect(GARDEN, Color(0.05, 0.065, 0.055, fade))
	draw_rect(GARDEN, Color("#1f2f24"), false, 8.0)


func _draw_outside() -> void:
	var yr: Rect2 = yard_rect()
	_draw_garden_bg(yr)
	_draw_fish()
	_draw_fruits()
	_draw_plots()
	_draw_drag_overlay()
	_draw_critters()
	_draw_particles()
	if sim.rain:
		_draw_rain()
	_draw_door_state()
	_draw_depth_sorted_player_and_fence()
	_draw_hover()


func player_is_behind_fence() -> bool:
	## Y 排序判据：脚底 y 小于当前底部前景栅栏中心时，栅栏遮挡人物下半身
	return float(player.pos.y) < yard_rect().end.y - 45.0


func _fence_palette() -> Dictionary:
	var wood := Color("#b8783f")
	var light := Color("#d99a5c")
	var outline := Color("#4a2e1a")
	match sim.season_name():
		"Summer":
			wood = Color("#a86d38"); light = Color("#cb8c50")
		"Autumn":
			wood = Color("#c07a38"); light = Color("#e0a25a")
		"Winter":
			wood = Color("#a87448"); light = Color("#c99a6c")
	if int(sim.yard_level) >= 3:
		light = light.lightened(0.08)
	return {"wood": wood, "light": light, "outline": outline}


func _draw_fence_post(cx: float, top_y: float, w: float, h: float, pal: Dictionary, snow: float) -> void:
	## 像素尖顶木桩：深描边 + 木色 + 高光 + 钉点 + 冬季积雪
	var x: float = cx - w * 0.5
	draw_rect(Rect2(cx - 3.5, top_y - 2.0, 7.0, 10.0), pal.outline)
	draw_rect(Rect2(cx - 2.0, top_y, 4.0, 8.0), pal.light)
	draw_rect(Rect2(cx - w * 0.34 - 2.0, top_y + 6.0, w * 0.68 + 4.0, 10.0), pal.outline)
	draw_rect(Rect2(cx - w * 0.34, top_y + 8.0, w * 0.68, 8.0), pal.wood)
	draw_rect(Rect2(x - 2.0, top_y + 12.0, w + 4.0, h - 12.0), pal.outline)
	draw_rect(Rect2(x, top_y + 14.0, w, h - 14.0), pal.wood)
	draw_rect(Rect2(x + 2.0, top_y + 16.0, maxf(2.0, w * 0.22), h - 18.0), pal.light)
	draw_rect(Rect2(cx - 2.0, top_y + h * 0.56, 4.0, 4.0), pal.outline)
	if snow > 0.03:
		draw_rect(Rect2(cx - w * 0.30, top_y + 6.0, w * 0.60, 4.0), Color(1.0, 1.0, 1.0, 0.85 * snow))


func _draw_fence_rail(x0: float, x1: float, y: float, pal: Dictionary) -> void:
	if x1 <= x0:
		return
	draw_rect(Rect2(x0, y - 2.0, x1 - x0, 12.0), pal.outline)
	draw_rect(Rect2(x0, y, x1 - x0, 8.0), pal.wood)
	draw_rect(Rect2(x0, y + 1.0, x1 - x0, 2.0), pal.light)


func _draw_front_fence_strip(yr: Rect2) -> void:
	## 程序化底部前景栅栏 + 南门（完全替代旧抠图，零残边）
	var pal: Dictionary = _fence_palette()
	var snow: float = snow_amount()
	var top_y: float = yr.end.y - 88.0
	var h: float = 54.0
	# 南门地面通道：与道路层使用完全相同的 32px 瓦片，无接缝无残边
	var road_tex: Texture2D = ROAD_TEX[clampi(sim.attr_level("road"), 1, 3) - 1]
	for gx in 3:
		for gy in 2:
			draw_texture_rect(road_tex, Rect2(1104.0 + float(gx) * 32.0, top_y + 14.0 + float(gy) * 32.0, 32.0, 32.0), false)
	for seg in [[yr.position.x, 1100.0], [1210.0, yr.end.x]]:
		_draw_fence_rail(float(seg[0]), float(seg[1]), top_y + 20.0, pal)
		_draw_fence_rail(float(seg[0]), float(seg[1]), top_y + 48.0, pal)
	for x in range(int(yr.position.x) + 14, int(yr.end.x), 38):
		if x > 1080.0 and x < 1230.0:
			continue
		_draw_fence_post(float(x), top_y, 16.0, h, pal, snow)
	_draw_fence_post(1092.0, top_y - 8.0, 22.0, h + 8.0, pal, snow)
	_draw_fence_post(1218.0, top_y - 8.0, 22.0, h + 8.0, pal, snow)


func _draw_side_fences(yr: Rect2) -> void:
	## 庭院左右围合栅栏，随庭院等级自动向下延伸
	var pal: Dictionary = _fence_palette()
	var snow: float = snow_amount()
	var top_y: float = yr.position.y + 40.0
	var bot_y: float = yr.end.y - 88.0
	for x in [yr.position.x + 18.0, yr.end.x - 18.0]:
		draw_rect(Rect2(x - 8.0, top_y + 18.0, 16.0, bot_y - top_y - 18.0), pal.outline)
		draw_rect(Rect2(x - 6.0, top_y + 20.0, 12.0, bot_y - top_y - 20.0), pal.wood)
		for y in range(int(top_y), int(bot_y), 38):
			_draw_fence_post(x, float(y), 20.0, 48.0, pal, snow)


func _draw_depth_sorted_player_and_fence() -> void:
	## Y 排序：脚底 y 小于前景栅栏中心时人在栅栏后（被栅栏遮挡），否则人在栅栏前
	var player_behind: bool = player_is_behind_fence()
	if player_behind:
		_draw_player_at(player.pos, int(player.facing), bool(player.walking), 1.0, float(player.phase))
	_draw_front_fence_strip(yard_rect())
	if not player_behind:
		_draw_player_at(player.pos, int(player.facing), bool(player.walking), 1.0, float(player.phase))


func _draw_yard_extension(yr: Rect2) -> void:
	## 庭院扩建区：程序化像素草地 + 明暗斑块 + 石径 + 花丛 + 外栅栏（零外部素材）
	var season: String = sim.season_name()
	var grass := Color("#7fcf3f")
	var dark := Color("#68b432")
	var light := Color("#92dc54")
	var path_col := Color("#f2c46a")
	var path_edge := Color("#d9a552")
	var snow: float = snow_amount()
	match season:
		"Summer":
			grass = Color("#7ec72c"); dark = Color("#63ab24"); light = Color("#98d646")
		"Autumn":
			grass = Color("#d9b120"); dark = Color("#ba9320"); light = Color("#e6c43a")
		"Winter":
			grass = Color("#e7edf5"); dark = Color("#cbd9e4"); light = Color("#f5f8fc")
	var top: float = 1006.0
	var ext := Rect2(GARDEN.position.x, top, GARDEN.size.x, yr.end.y - top)
	draw_rect(ext, grass)
	for gp in ext_patches:
		var r: float = float(gp.r)
		if gp.y - r < top + 10.0 or gp.y + r > yr.end.y - 44.0 \
			or gp.x - r < GARDEN.position.x + 26.0 or gp.x + r > GARDEN.end.x - 26.0:
			continue
		var pc: Color = dark if int(gp.tone) == 0 else light
		draw_circle(Vector2(gp.x, gp.y), r, pc)
	# 道路由 yard.roads 瓦片层统一绘制，扩展区不再硬编码石板路
	# 两侧花丛（像素小花）
	for side in [GARDEN.position.x + 70.0, GARDEN.end.x - 70.0]:
		for k in range(int(top) + 40, int(yr.end.y) - 40, 96):
			var p := Vector2(side + sin(float(k) * 0.07) * 18.0, float(k))
			_px_circle(p, 14.0, dark)
			_px_circle(p, 10.0, light)
			var fc: Color = [Color("#ffd6e6"), Color("#ffe066"), Color("#ff9a8a"), Color("#d9b3ff")][(k / 96) % 4]
			_px_circle(p + Vector2(-5.0, -3.0), 4.0, fc)
			_px_circle(p + Vector2(5.0, 3.0), 4.0, fc)
	if snow > 0.03:
		draw_rect(ext, Color(0.95, 0.98, 1.0, 0.55 * snow))


func _draw_garden_bg(yr: Rect2) -> void:
	var cur: int = sim.season_index()
	var prev: int = (cur + 3) % 4
	var k: float = sim.in_transition()
	var bases: Array = [MEADOW_SPRING, MEADOW_SUMMER, MEADOW_AUTUMN, MEADOW_WINTER]
	var z: float = float(main.zoom) if main != null else 1.0
	var vis := Rect2(-position / z, get_viewport().get_visible_rect().size / z)
	# 宽屏自适应：先用草地纹理铺满整个可见区域（两侧无纯色边），再在 GARDEN 内按原比例精确绘制
	if k < 1.0:
		draw_texture_rect(bases[prev], vis, false)
		draw_texture_rect(bases[cur], vis, false, Color(1.0, 1.0, 1.0, k))
		draw_texture_rect(bases[prev], GARDEN, false)
		draw_texture_rect(bases[cur], GARDEN, false, Color(1.0, 1.0, 1.0, k))
	else:
		draw_texture_rect(bases[cur], vis, false)
		draw_texture_rect(bases[cur], GARDEN, false)
	# 庭院右下边缘轻微投影（不压暗草地）
	draw_rect(Rect2(yr.position.x + 10.0, yr.end.y, yr.size.x, 12.0), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(yr.end.x, yr.position.y + 12.0, 10.0, yr.size.y), Color(0, 0, 0, 0.25))
	if int(sim.yard_level) > 1:
		_draw_yard_extension(yr)
	_draw_roads()
	_draw_objects(prev, cur, k)
	_draw_decor()
	_draw_side_fences(yr)


func road_tile_rect(col: int, row: int) -> Rect2:
	var t: float = sim.ROAD_TILE
	return Rect2(GARDEN.position.x + float(col) * t, GARDEN.position.y + float(row) * t, t, t)


func road_tile_at(pos: Vector2) -> Vector2i:
	var rel: Vector2 = pos - GARDEN.position
	var col: int = int(floor(rel.x / sim.ROAD_TILE))
	var row: int = int(floor(rel.y / sim.ROAD_TILE))
	return Vector2i(col, row)


func paint_road_at(pos: Vector2, add: bool) -> bool:
	## 任意划分道路：返回是否发生变化
	var cell: Vector2i = road_tile_at(pos)
	var r: Rect2 = road_tile_rect(cell.x, cell.y)
	var yr: Rect2 = yard_rect()
	if r.position.x < yr.position.x or r.end.x > yr.end.x or r.position.y < yr.position.y or r.end.y > yr.end.y:
		return false
	if add:
		# 不允许把道路铺在小屋/前景栅栏上，但允许覆盖可移动物件（用户可自行移开）
		if r.intersects(Rect2(cottage_center() - Vector2(180.0, 165.0), Vector2(360.0, 330.0))):
			return false
		if r.intersects(Rect2(yr.position.x, yr.end.y - 98.0, yr.size.x, 108.0)) \
			and not (r.get_center().x > 1100.0 and r.get_center().x < 1210.0):
			return false
	var changed: bool = sim.toggle_road(cell.x, cell.y, add)
	if changed and add:
		var bonus: String = sim.bump_daily("road", 1)
		if bonus != "":
			sim.push_log(bonus)
	return changed


func _draw_roads() -> void:
	## 道路瓦片精灵层：完全由 yard.roads 数据决定，与底图彻底解耦
	var roads: Dictionary = sim.yard.get("roads", {})
	var tex: Texture2D = ROAD_TEX[clampi(sim.attr_level("road"), 1, 3) - 1]
	var yr: Rect2 = yard_rect()
	for key in roads.keys():
		var parts: PackedStringArray = String(key).split(",")
		if parts.size() != 2:
			continue
		var r: Rect2 = road_tile_rect(int(parts[0]), int(parts[1]))
		if r.position.x < yr.position.x or r.end.x > yr.end.x or r.position.y < yr.position.y or r.end.y > yr.end.y:
			continue
		# 季节积雪：冬季道路覆一层薄雪
		draw_texture_rect(tex, r, false)
		var snow: float = snow_amount()
		if snow > 0.03:
			draw_rect(r, Color(0.94, 0.97, 1.0, 0.52 * snow))
	if main != null and String(main.road_edit_mode) != "":
		var cell: Vector2i = road_tile_at(mouse_local)
		var r2: Rect2 = road_tile_rect(cell.x, cell.y)
		var col := Color("#54e06a") if String(main.road_edit_mode) == "paint" else Color("#ef4d4d")
		draw_rect(r2, Color(col.r, col.g, col.b, 0.28))
		draw_rect(r2, col, false, 2.0)


func rng_determinant(n: int) -> float:
	return float((n * 37 + 11) % 100) / 100.0


func _draw_objects(prev: int, cur: int, k: float) -> void:
	## 按 yard.items 数据绘制可移动物件（菜畦/鱼池/树），位置改变时全部跟随
	var items: Array = sim.yard.get("items", [])
	if items.is_empty():
		return
	var shake_dx: float = sin(tree_shake * 48.0) * 13.0 * tree_shake if tree_shake > 0.01 else 0.0
	var passes: Array = []
	if k < 1.0:
		passes.append([prev, 1.0 - k])
	passes.append([cur, k])
	for p in passes:
		var idx: int = int(p[0])
		var alpha: float = float(p[1])
		if alpha <= 0.01:
			continue
		var col := Color(1.0, 1.0, 1.0, alpha)
		for it in items:
			if drag_id != "" and String(it.id) == drag_id:
				continue
			var kind: String = String(it.kind)
			var tex: Texture2D
			var sc: float = 1.0
			var off := Vector2.ZERO
			match kind:
				"bed":
					tex = BED_TEX[idx]
					sc = 1.0 + 0.04 * float(sim.attr_level("bed") - 1)
				"pond":
					tex = POND_TEX[idx]
					sc = 1.0 + 0.10 * float(sim.attr_level("pond") - 1)
					off = POND_SPRITE_OFFSET * sc
				"tree":
					tex = TREE_TEX[idx]
					sc = 1.0 + 0.08 * float(sim.attr_level("tree") - 1)
					off = TREE_SPRITE_OFFSET * sc + Vector2(shake_dx, 0.0)
				"cottage":
					tex = COTTAGE_TEX
				_:
					continue
			var w: float = float(it.w) * sc
			var h: float = float(it.h) * sc
			var c: Vector2 = Vector2(float(it.x), float(it.y)) + off
			draw_texture_rect(tex, Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h), false, col)


func item_at(pos: Vector2) -> String:
	## 命中可拖动物件（树 > 鱼池 > 菜畦）
	if mode != "outside" or sim == null:
		return ""
	var items: Array = sim.yard.get("items", [])
	for i in range(items.size() - 1, -1, -1):
		var it: Dictionary = items[i]
		var kind: String = String(it.kind)
		if kind == "cottage":
			if absf(pos.x - float(it.x)) <= float(it.w) * 0.5 and absf(pos.y - float(it.y)) <= float(it.h) * 0.5:
				return String(it.id)
			continue
		var dx: float = (pos.x - float(it.x)) / (float(it.w) * 0.5)
		var dy: float = (pos.y - float(it.y)) / (float(it.h) * 0.5)
		if kind == "tree":
			dx = (pos.x - float(it.x) - TREE_SPRITE_OFFSET.x) / (float(it.w) * 0.46)
			dy = (pos.y - float(it.y) - TREE_SPRITE_OFFSET.y + float(it.h) * 0.1) / (float(it.h) * 0.42)
		elif kind == "pond":
			dx = (pos.x - float(it.x) - POND_SPRITE_OFFSET.x) / (float(it.w) * 0.5)
			dy = (pos.y - float(it.y) - POND_SPRITE_OFFSET.y) / (float(it.h) * 0.5)
		if dx * dx + dy * dy <= 1.0:
			return String(it.id)
	return ""


func drag_item(id: String, delta_world: Vector2) -> bool:
	var it: Dictionary = sim.find_item(id)
	if it.is_empty():
		return false
	return sim.move_item(id, float(it.x) + delta_world.x, float(it.y) + delta_world.y)


func begin_drag(id: String) -> bool:
	var it: Dictionary = sim.find_item(id)
	if it.is_empty():
		return false
	drag_id = id
	drag_origin = Vector2(float(it.x), float(it.y))
	drag_target = drag_origin
	drag_valid = _placement_valid(drag_id, drag_target)
	return true


func update_drag(target_center: Vector2) -> void:
	if drag_id == "":
		return
	var it: Dictionary = sim.find_item(drag_id)
	if it.is_empty():
		return
	var b: Dictionary = sim.yard.bounds
	var hw: float = float(it.w) * 0.5
	var hh: float = float(it.h) * 0.5
	drag_target = Vector2(
		clampf(target_center.x, float(b.x) + hw, float(b.x) + float(b.w) - hw),
		clampf(target_center.y, float(b.y) + hh + 30.0, float(b.y) + float(b.h) - hh - 34.0)
	)
	drag_valid = _placement_valid(drag_id, drag_target)


func clear_drag() -> void:
	drag_id = ""
	drag_valid = true


func commit_drag() -> bool:
	if drag_id == "" or not drag_valid:
		return false
	var ok: bool = sim.move_item(drag_id, drag_target.x, drag_target.y)
	clear_drag()
	return ok


func _placement_valid(id: String, c: Vector2) -> bool:
	## 摆放合法性：庭院边界内、不压房屋/栅栏/石板主路、不与任何其它物件重叠
	var me: Dictionary = sim.find_item(id)
	if me.is_empty():
		return false
	var w: float = float(me.w)
	var h: float = float(me.h)
	var r := Rect2(c.x - w * 0.42, c.y - h * 0.36, w * 0.84, h * 0.72)
	# 小屋本体禁放（小屋自身拖动时跳过）
	if String(id) != "cottage":
		var ch: Vector2 = cottage_center()
		if r.intersects(Rect2(ch.x - 186.0, ch.y - 171.0, 372.0, 342.0)):
			return false
	var yr: Rect2 = yard_rect()
	# 前景木栅栏带
	var fy: float = yr.end.y - 88.0
	if r.end.y > fy - 10.0 and r.position.y < fy + 98.0:
		return false
	# 外栅栏与扩张边界内侧
	if r.position.x < yr.position.x + 18.0 or r.end.x > yr.end.x - 18.0:
		return false
	if r.end.y > yr.end.y - 44.0:
		return false
	# 与其它物件重叠检测（留 6px 间隙）
	for it in (sim.yard.get("items", []) as Array):
		if String(it.id) == id:
			continue
		var iw: float = float(it.w)
		var ih: float = float(it.h)
		var cx: float = float(it.x)
		var cy: float = float(it.y)
		if String(it.kind) == "pond":
			cx += POND_SPRITE_OFFSET.x
			cy += POND_SPRITE_OFFSET.y
			iw *= 0.9
			ih *= 0.82
		elif String(it.kind) == "tree":
			cx += TREE_SPRITE_OFFSET.x
			cy += TREE_SPRITE_OFFSET.y
			iw *= 0.68
			ih *= 0.54
		elif String(it.kind) == "bed":
			iw *= 0.97
			ih *= 0.95
		var other := Rect2(cx - iw * 0.5 - 6.0, cy - ih * 0.5 - 6.0, iw + 12.0, ih + 12.0)
		if r.intersects(other):
			return false
	return true


func _draw_drag_overlay() -> void:
	if drag_id == "":
		return
	var it: Dictionary = sim.find_item(drag_id)
	if it.is_empty():
		return
	var w: float = float(it.w)
	var h: float = float(it.h)
	var col := Color("#54e06a") if drag_valid else Color("#ef4d4d")
	# 下方落点区域：绿色可放 / 红色被挡（整块半透明底 + 地面实心条 + 粗描边）
	var zone := Rect2(drag_target.x - w * 0.5, drag_target.y - h * 0.46, w, h * 0.94)
	draw_rect(zone, Color(col.r, col.g, col.b, 0.30))
	draw_rect(zone, col, false, 5.0)
	var foot := Rect2(drag_target.x - w * 0.46, drag_target.y + h * 0.30, w * 0.92, 12.0)
	draw_rect(foot, col)
	draw_rect(Rect2(foot.position.x, foot.position.y, foot.size.x, 3.0), Color(1, 1, 1, 0.45))
	# 被拖物件虚化显示（半透明）
	var cur: int = sim.season_index()
	var tex: Texture2D
	if String(it.kind) == "bed":
		tex = BED_TEX[cur]
	elif String(it.kind) == "pond":
		tex = POND_TEX[cur]
	elif String(it.kind) == "cottage":
		tex = COTTAGE_TEX
	else:
		tex = TREE_TEX[cur]
	var ghost_col := Color(1.0, 1.0, 1.0, 0.58)
	draw_texture_rect(tex, Rect2(drag_target.x - w * 0.5, drag_target.y - h * 0.5, w, h), false, ghost_col)


func _draw_inside() -> void:
	draw_rect(Rect2(GARDEN.position + Vector2(10.0, 12.0), GARDEN.size), Color(0, 0, 0, 0.30))
	draw_texture_rect(TEX_INTERIOR, GARDEN, false)
	_draw_player_at(player.pos, 1, false, 1.0, 0.0)
	# 门与木床微光提示（点床休息推进到次日，点门返回花园）
	var pulse: float = 0.35 + 0.25 * sin(t * 2.4)
	draw_rect(Rect2(478.0, 452.0, 178.0, 456.0), Color(1.0, 0.9, 0.55, pulse * 0.35), false, 4.0)
	draw_rect(Rect2(1430.0, 560.0, 250.0, 290.0), Color(1.0, 0.92, 0.62, pulse * 0.42), false, 4.0)
	# 室内文案
	var f: Font = CN_FONT
	var box := Rect2(770.0, 926.0, 760.0, 78.0)
	draw_rect(box, Color(0.07, 0.09, 0.075, 0.78))
	draw_rect(box, Color("#3c5544"), false, 2.0)
	_text_centered(f, "温馨小屋 —— 点右侧木床休息到次日", 24, 964.0, box, Color("#f4e8c8"))
	_text_centered(f, "点左侧木门回到花园 · 室内装修玩法后续扩展", 17, 990.0, box, Color("#a9c4b0"))


func _text_centered(f: Font, text: String, size: int, baseline: float, box: Rect2, col: Color) -> void:
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(f, Vector2(box.position.x + (box.size.x - w) * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _draw_float_texts() -> void:
	if float_texts.is_empty():
		return
	var f: Font = CN_FONT
	for ft in float_texts:
		var pos: Vector2 = ft.pos
		var col: Color = ft.col
		var a: float = clampf(float(ft.life), 0.0, 1.0)
		var txt: String = ft.text
		var w: float = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(f, Vector2(pos.x - w * 0.5 + 2.0, pos.y + 2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0, 0, 0, 0.7 * a))
		draw_string(f, Vector2(pos.x - w * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(col.r, col.g, col.b, a))


# ------------------------------------------------------------------ 锦鲤

func _draw_fish() -> void:
	if snow_amount() > 0.45:
		return
	for f in fish:
		var pos: Vector2 = f.pos
		var ang: float = f.ang
		var col: Color = f.col
		var sz: float = f.size
		var size: float = sz * 3.2
		# 影子
		_px_ellipse(pos + Vector2(2.0, 4.0), size * 0.34, size * 0.13, Color(0.03, 0.12, 0.20, 0.20), 3.0)
		# 锦鲤贴图：鱼头朝右上，旋转 ang + PI/4 对齐游动方向；纵向微缩放模拟摆尾
		var squash: float = 1.0 + 0.05 * sin(float(f.phase))
		draw_set_transform(pos, ang + PI * 0.25, Vector2(1.0, squash))
		var tint := Color(col.r, col.g, col.b, 0.96)
		draw_texture_rect(TEX_KOI, Rect2(-size * 0.5, -size * 0.5, size, size), false, tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 投喂点金色提示
	if feed_timer > 0.0 and feed_pos.x > 0.0:
		var pulse: float = 0.6 + 0.4 * sin(t * 8.0)
		_px_circle(feed_pos, 7.0 + 3.0 * pulse, Color(1.0, 0.84, 0.42, 0.85))


# ------------------------------------------------------------------ 落果

func _draw_fruits() -> void:
	for fr in fruits:
		var p: Vector2 = fr.pos
		var r: float = fr.r
		var col: Color = fr.col
		var tex: Texture2D = TEX_APPLE if (col.r > 0.8 and col.g < 0.45) else TEX_PEAR
		_px_ellipse(p + Vector2(0.0, r + 3.0), r * 1.1, 5.0, Color(0, 0, 0, 0.22), 3.0)
		draw_texture_rect(tex, Rect2(p.x - r * 1.25, p.y - r * 1.25, r * 2.5, r * 2.5), false)
		if bool(fr.landed):
			var a: float = 0.5 + 0.5 * sin(t * 5.0 + p.x * 0.05)
			draw_circle(p + Vector2(r + 10.0, -r - 8.0), 3.0 + a * 1.5, Color(1.0, 0.95, 0.6, 0.85))


# ------------------------------------------------------------------ 菜畦与作物

func _draw_plots() -> void:
	var hover: int = -1
	if main != null:
		hover = main.hover_plot
	for i in sim.plots.size():
		var p: Dictionary = sim.plots[i]
		var c: Vector2 = _plot_center(i)
		var soil := Rect2(c.x - BED_HALF_W, c.y - BED_HALF_H, BED_HALF_W * 2.0, BED_HALF_H * 2.0)
		var wnd: float = wind()
		var sway: float = wnd * (3.5 + 1.5 * sin(t * 1.9 + float(i) * 1.7))
		var base := Vector2(c.x, c.y + 14.0)
		if int(p.crop) >= 0:
			var crop: Dictionary = sim.CROPS[int(p.crop)]
			if bool(p.dead):
				_draw_dead_plant(base)
			else:
				var g: float = float(p.growth)
				_draw_crop(crop, g, base, sway, 1.0, bool(p.watered) or sim.rain)
				if g >= 1.0:
					var glow: float = 0.55 + 0.35 * sin(t * 4.0 + float(i) * 1.3)
					draw_rect(soil.grow(7.0), Color(1.0, 0.84, 0.30, glow), false, 4.0)
				elif not (bool(p.watered) or sim.rain):
					_draw_drop_icon(Vector2(soil.end.x - 18.0, soil.end.y - 20.0))
		elif i == hover:
			# 空地悬停：幽灵预览当前选中的种子
			var sel: Dictionary = sim.CROPS[sim.selected_crop]
			_draw_crop(sel, 0.0, base, sway, 0.45, true)
		if i == hover:
			draw_rect(soil.grow(7.0), Color(1.0, 1.0, 1.0, 0.85), false, 4.0)


func _draw_bed_frame(soil: Rect2) -> void:
	## 扩展区菜畦的木框与翻耕土（与底图 3×3 菜畦保持同风格）
	draw_rect(soil.grow(10), Color("#3d2514"))
	draw_rect(soil.grow(8), Color("#b57a42"))
	draw_rect(soil.grow(8), Color("#6e4522"), false, 2.0)
	draw_rect(soil, Color("#5a3820"))
	draw_rect(soil, Color("#3d2514"), false, 2.0)
	for k in 4:
		draw_rect(Rect2(soil.position.x + 8.0, soil.position.y + 11.0 + float(k) * 16.0, soil.size.x - 16.0, 3.0), Color("#4a2c18"))
	draw_rect(Rect2(soil.position.x + 2.0, soil.position.y + 2.0, soil.size.x - 4.0, 4.0), Color("#6b4526"))


func _crop_texture(cid: String) -> Texture2D:
	match cid:
		"tomato":
			return TEX_CROP_TOMATO
		"carrot":
			return TEX_CROP_CARROT
		"squash":
			return TEX_CROP_SQUASH
		"spinach":
			return TEX_CROP_SPINACH
		"pumpkin":
			return TEX_CROP_PUMPKIN
		"onion":
			return TEX_CROP_ONION
		_:
			return TEX_CROP_BEETROOT


func _draw_crop(crop: Dictionary, g: float, base: Vector2, sway: float, alpha: float, watered: bool) -> void:
	## 高质量 AI 像素作物贴图：幼苗/生长共用贴图 + 每种作物独立成熟贴图，随风轻摆
	var cid: String = String(crop.id)
	var tex: Texture2D
	var h: float
	if g < 0.16:
		tex = TEX_SPROUT
		h = 22.0 + g * 30.0
	elif g < 1.0:
		tex = TEX_GROWING
		h = 44.0 + g * 46.0
	else:
		tex = _crop_texture(cid)
		h = 108.0
	var w: float = h * float(tex.get_width()) / float(tex.get_height())
	var lean: float = sway * 0.006
	var bottom := base + Vector2(0.0, 6.0)
	# 软阴影
	_px_ellipse(base + Vector2(0.0, 10.0), w * 0.36, 7.0, Color(0, 0, 0, 0.20 * alpha), 3.0)
	draw_set_transform(bottom, lean, Vector2.ONE)
	var tint := Color(1.0, 1.0, 1.0, alpha)
	if not watered:
		tint = Color(1.0, 0.94, 0.78, alpha)
	draw_texture_rect(tex, Rect2(-w * 0.5, -h, w, h), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_fruit_round(c: Vector2, r: float, col: Color, alpha: float) -> void:
	_px_circle(c, r + 4.0, _a(col.darkened(0.62), alpha))
	_px_circle(c, r, _a(col, alpha))
	_px_circle(c + Vector2(-r * 0.30, -r * 0.32), r * 0.42, _a(col.lightened(0.38), alpha))
	_px_circle(c + Vector2(r * 0.34, r * 0.36), r * 0.38, _a(col.darkened(0.18), alpha))
	draw_rect(Rect2(c.x - 2.0, c.y - r - 5.0, 4.0, 6.0), _a(Color("#4c6e2c"), alpha))


func _draw_dead_plant(base: Vector2) -> void:
	var col := Color("#7d5f38")
	var dark := Color("#4a3620")
	var tips := [base + Vector2(-30.0, -40.0), base + Vector2(4.0, -52.0), base + Vector2(32.0, -32.0)]
	var roots := [base + Vector2(-14.0, 0.0), base + Vector2(0.0, 0.0), base + Vector2(14.0, 0.0)]
	for k in 3:
		draw_line(roots[k], tips[k], dark, 9.0)
		draw_line(roots[k], tips[k], col, 5.0)
		draw_line(tips[k], tips[k] + Vector2(14.0 if k < 2 else -14.0, 8.0), dark, 8.0)
		draw_line(tips[k], tips[k] + Vector2(14.0 if k < 2 else -14.0, 8.0), col, 4.0)
		_px_circle(tips[k] + Vector2(14.0 if k < 2 else -14.0, 8.0), 6.0, Color("#9a7b4a"))


func _draw_drop_icon(c: Vector2) -> void:
	_px_circle(c + Vector2(0.0, 4.0), 10.0, Color("#1d4a72"))
	_px_circle(c + Vector2(0.0, 4.0), 7.0, Color("#5fb6ef"))
	draw_rect(Rect2(c.x - 6.0, c.y - 10.0, 12.0, 4.0), Color("#5fb6ef"))
	draw_rect(Rect2(c.x - 4.0, c.y - 14.0, 8.0, 4.0), Color("#5fb6ef"))
	draw_rect(Rect2(c.x - 2.0, c.y - 18.0, 4.0, 4.0), Color("#5fb6ef"))
	draw_rect(Rect2(c.x - 3.0, c.y + 0.0, 3.0, 3.0), Color("#d6f1ff"))


# ------------------------------------------------------------------ 屋门

func _draw_door_state() -> void:
	# 悬停提示框
	if door_tap().has_point(mouse_local) and fade_dir == 0 and not entering:
		draw_rect(door_rect().grow(4.0), Color(1.0, 0.92, 0.62, 0.85), false, 3.0)
		_px_circle(Vector2(door_rect().position.x - 16.0, door_rect().position.y + 10.0), 14.0, Color(0.08, 0.11, 0.09, 0.85))
		var f: Font = CN_FONT
		var w: float = f.get_string_size("进屋", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(f, Vector2(door_rect().position.x - 16.0 - w * 0.5, door_rect().position.y + 15.0), "进屋", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe9b8"))
	if door_open <= 0.01:
		return
	# 打开的门：在底图木门位置覆盖一个暖光门洞 + 向左下推开的门板
	var a: float = clampf(door_open, 0.0, 1.0)
	var r := door_rect()
	var inner := r.grow(-4.0)
	draw_rect(Rect2(inner.position.x, inner.position.y + 8.0, inner.size.x, inner.size.y - 8.0), Color(0.08, 0.055, 0.035, 0.96 * a))
	_px_ellipse(Vector2(r.position.x + r.size.x * 0.5, r.position.y + 12.0), inner.size.x * 0.5, 9.0, Color(0.08, 0.055, 0.035, 0.96 * a))
	# 室内暖光
	var grad := Rect2(inner.position.x + 4.0, inner.position.y + 16.0, inner.size.x - 8.0, inner.size.y - 30.0)
	draw_rect(grad, Color(0.85, 0.56, 0.28, 0.42 * a))
	draw_rect(Rect2(grad.position.x, grad.end.y - 26.0, grad.size.x, 26.0), Color(0.95, 0.70, 0.38, 0.35 * a))
	# 推开的门板（铰链在左侧，透视收窄）
	if a >= 0.25:
		var leaf_w: float = 20.0 * a
		var hinge_x: float = r.position.x + 1.0
		var top_y: float = r.position.y + 4.0
		var bot_y: float = r.position.y + r.size.y - 2.0
		draw_rect(Rect2(hinge_x - leaf_w, top_y + 3.0, leaf_w, bot_y - top_y - 2.0), Color("#c98a4a"))
		draw_rect(Rect2(hinge_x - leaf_w + 3.0, top_y + 10.0, 4.0, bot_y - top_y - 16.0), Color("#e3a563"))
		draw_rect(Rect2(hinge_x - leaf_w, top_y + 3.0, leaf_w, 3.0), Color("#e3a563"))


# ------------------------------------------------------------------ 小动物

func _draw_critters() -> void:
	for c in critters:
		var p: Vector2 = c.pos
		var is_bunny: bool = String(c.kind) == "bunny"
		var tex: Texture2D = tex_bunny if is_bunny else tex_sparrow
		if tex == null:
			continue
		var h: float = 56.0 if is_bunny else 42.0
		var w: float = h * float(tex.get_width()) / float(tex.get_height())
		var moving: bool = String(c.state) == "scamper" or (c.vel as Vector2).length() > 4.0
		var bob: float = absf(sin(float(c.phase))) * 4.0 if moving else 0.0
		var f: float = 1.0 if int(c.facing) >= 0 else -1.0
		_px_ellipse(p + Vector2(0.0, 4.0), w * 0.42, 6.0, Color(0, 0, 0, 0.22), 3.0)
		draw_set_transform(p + Vector2(0.0, -bob), 0.0, Vector2(f, 1.0))
		draw_texture_rect(tex, Rect2(-w * 0.5, -h, w, h), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------------ 角色

func _draw_player_at(pos: Vector2, facing: int, walking: bool, alpha: float, phase: float) -> void:
	if alpha <= 0.0:
		return
	## AI 像素四方向逐帧农夫：侧面/正面/背面独立精灵，髋部固定+脚端剪切迈腿，靴底与阴影同锚点贴地
	var dir: Vector2 = player.dir
	var h: float = 104.0
	var w: float = h * FARMER_FW / FARMER_FH
	var is_back: bool = walking and dir.y < -0.35
	var is_front: bool = walking and dir.y > 0.35
	var sheet: Texture2D = FARMER_BACK_SHEET if is_back else (FARMER_FRONT_SHEET if is_front else FARMER_SHEET)
	var frame_count: int = 4 if is_back else 8
	var frame: int = 0
	var stride: float = 0.0
	if walking:
		frame = int(floor(phase / TAU * float(frame_count))) % frame_count
		stride = absf(sin(phase))
	var f: float = 1.0 if is_front or is_back or facing >= 0 else -1.0
	var sx: float = f * (1.0 + 0.015 * stride)
	var sy: float = 1.0 - 0.03 * stride
	var lean: float = 0.0 if is_front or is_back else (-dir.x * 0.03 if walking else 0.0)
	if is_back:
		sx *= 0.92
		sy *= 0.94
	# 阴影与靴底共用 pos 锚点（半径仅 5px，紧贴脚底，不留空隙）
	_px_ellipse(pos + Vector2(0.0, 1.0), 17.0, 5.0, Color(0, 0, 0, 0.34 * alpha), 2.0)
	draw_set_transform(pos, lean, Vector2(sx, sy))
	draw_texture_rect_region(sheet, Rect2(-w * 0.5, -h, w, h), Rect2(float(frame) * FARMER_FW, 0.0, FARMER_FW, FARMER_FH), Color(1.0, 1.0, 1.0, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ------------------------------------------------------------------ 粒子/雨/悬停

func _draw_particles() -> void:
	for p in particles:
		var k: String = String(p.kind)
		var pos: Vector2 = p.pos
		var life: float = float(p.life)
		var fade_a: float = clampf(life, 0.0, 1.0)
		match k:
			"petal":
				var c: Color = p.col
				draw_rect(Rect2(pos.x - 5.0, pos.y - 3.0, 10.0, 6.0), Color(c.r, c.g, c.b, fade_a))
				draw_rect(Rect2(pos.x - 2.0, pos.y - 6.0, 5.0, 3.0), Color(minf(1.0, c.r + 0.08), minf(1.0, c.g + 0.12), c.b, fade_a))
			"leaf":
				var c2: Color = p.col
				draw_rect(Rect2(pos.x - 6.0, pos.y - 4.0, 12.0, 8.0), Color(c2.r, c2.g, c2.b, fade_a))
				draw_rect(Rect2(pos.x - 6.0, pos.y - 4.0, 12.0, 2.0), Color(minf(1.0, c2.r + 0.15), minf(1.0, c2.g + 0.15), minf(1.0, c2.b + 0.1), fade_a))
				draw_rect(Rect2(pos.x - 2.0, pos.y - 4.0, 2.0, 8.0), Color(c2.r * 0.6, c2.g * 0.6, c2.b * 0.6, fade_a))
			"snow":
				draw_circle(pos, float(p.size), Color(1.0, 1.0, 1.0, 0.9 * clampf(life / 2.0, 0.0, 1.0)))
			"butterfly":
				var c3: Color = p.col
				var wing: float = 0.35 + 0.65 * absf(sin(t * 13.0 + float(p.phase)))
				_px_circle(pos + Vector2(-6.0 * wing, -2.0), 8.0 * wing + 2.0, c3, 2.0)
				_px_circle(pos + Vector2(6.0 * wing, -2.0), 8.0 * wing + 2.0, c3, 2.0)
				draw_rect(Rect2(pos.x - 1.5, pos.y - 6.0, 3.0, 11.0), Color("#4a3b2a"))
			"gust":
				var ga: float = 0.28 * clampf(life / float(p.max_life), 0.0, 1.0)
				var dir: float = 1.0 if float(p.vel.x) >= 0.0 else -1.0
				draw_arc(pos, 24.0, -0.95, 0.95, 8, Color(1.0, 1.0, 1.0, ga), 3.0)
				var gl: float = 42.0 * dir
				var gx: float = pos.x - 30.0 * dir
				if gl < 0.0:
					gx += gl
					gl = -gl
				draw_rect(Rect2(gx, pos.y + 14.0, gl, 3.0), Color(1.0, 1.0, 1.0, ga * 0.8))
			"bubble":
				draw_arc(pos, float(p.size), 0.0, TAU, 12, Color(1.0, 1.0, 1.0, 0.85 * clampf(life / 1.2, 0.0, 1.0)), 2.0)
			"ripple":
				var kk: float = 1.0 - clampf(life / float(p.max_life), 0.0, 1.0)
				draw_arc(pos, 8.0 + kk * 42.0, 0.0, TAU, 28, Color(1.0, 1.0, 1.0, 0.7 * (1.0 - kk)), 3.0)
			"drop":
				draw_circle(pos, 4.0, Color(0.45, 0.76, 0.97, clampf(life / 0.35, 0.0, 0.9)))
			"dust", "ice", "feather", "splash", "sparkle":
				var c4: Color = p.col
				var sz4: float = float(p.size)
				var a4: float = clampf(life / float(p.max_life), 0.0, 1.0)
				draw_rect(Rect2(pos.x - sz4 * 0.5, pos.y - sz4 * 0.5, sz4, sz4 * 0.7), Color(c4.r, c4.g, c4.b, a4 * 0.9))
			"smoke":
				var a5: float = 0.55 * clampf(life / float(p.max_life), 0.0, 1.0)
				var s5: float = float(p.size) * (1.6 - 0.6 * clampf(life / float(p.max_life), 0.0, 1.0))
				draw_circle(pos, s5, Color(0.92, 0.90, 0.86, a5))


func _draw_rain() -> void:
	draw_rect(GARDEN, Color(0.16, 0.24, 0.34, 0.10))
	for r in rain_spots:
		var rx: float = float(r.x)
		var ry: float = float(r.y)
		draw_line(Vector2(rx, ry), Vector2(rx - 9.0, ry + float(r.len)), Color(0.80, 0.90, 0.98, 0.55), 2.5)


func _draw_hover() -> void:
	if main == null:
		return
	var hp: int = main.hover_plot
	if hp < 0 or hp >= sim.plots.size():
		return
	var c: Vector2 = _plot_center(hp)
	var soil := Rect2(c.x - BED_HALF_W, c.y - BED_HALF_H, BED_HALF_W * 2.0, BED_HALF_H * 2.0)
	draw_rect(soil.grow(7.0), Color(1.0, 1.0, 1.0, 0.85), false, 4.0)
