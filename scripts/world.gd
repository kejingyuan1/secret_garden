extends Node2D
## 花园世界：四季像素场景（AI 精致底图）+ 动态层（作物/锦鲤/落果/风与粒子/雨）
## + 屋门开门进出与室内场景切换。全部坐标为 1920x1080 逻辑像素。

const TEX_SPRING := preload("res://assets/art/garden_spring.png")
const TEX_SUMMER := preload("res://assets/art/garden_summer.png")
const TEX_AUTUMN := preload("res://assets/art/garden_autumn.png")
const TEX_WINTER := preload("res://assets/art/garden_winter.png")
const TEX_INTERIOR := preload("res://assets/art/cottage_interior.png")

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

# 屋门（底图实测：木门宽 52 高 104）
const DOOR_RECT := Rect2(739.0, 352.0, 52.0, 104.0)
const DOOR_TAP := Rect2(722.0, 332.0, 86.0, 148.0)
const DOOR_FRONT := Vector2(766.0, 474.0)

# 室内门（cottage_interior.png 左侧木门）
const INSIDE_DOOR_RECT := Rect2(468.0, 440.0, 190.0, 480.0)
const INSIDE_STAND := Vector2(712.0, 900.0)

const PLAYER_START := Vector2(1140.0, 888.0)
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

# 角色与进出屋状态机
var mode: String = "outside"
var player := {"pos": PLAYER_START, "path": [], "walking": false, "facing": 1, "phase": 0.0}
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


func _seed_fish() -> void:
	var cols := [
		Color("#f6f1e6"), Color("#f2703c"), Color("#e8452c"), Color("#f5b53a"),
		Color("#f6f1e6"), Color("#3a3a3a"), Color("#ff8a5c"), Color("#f7d9c4"),
	]
	for i in 8:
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
	if mode == "outside":
		_update_fish(delta)
		_spawn_weather(delta)
		_update_fruits(delta)
	_update_player(delta)
	_update_particles(delta)
	_update_fade(delta)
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
		var ex: float = (pos.x - POND_CX) / (POND_RX - 26.0)
		var ey: float = (pos.y - POND_CY) / (POND_RY - 26.0)
		if ex * ex + ey * ey > 1.0:
			f.target = _random_pond_point()
			f.vel = -(f.vel as Vector2) * 0.5
			pos = Vector2(
				POND_CX + ex * (POND_RX - 26.0) * 0.92,
				POND_CY + ey * (POND_RY - 26.0) * 0.92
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


func _random_pond_point() -> Vector2:
	var a: float = rng.randf() * TAU
	var rad: float = sqrt(rng.randf()) * 0.64
	return Vector2(POND_CX + cos(a) * POND_RX * rad, POND_CY + sin(a) * POND_RY * rad)


func _pick_fish_target() -> Vector2:
	if feed_timer > 0.0:
		return feed_pos + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-28.0, 28.0))
	return _random_pond_point()


# ------------------------------------------------------------------ 落果

func _update_fruits(delta: float) -> void:
	fruit_timer -= delta
	if fruit_timer <= 0.0:
		fruit_timer = rng.randf_range(11.0, 20.0)
		var season: String = _dominant_season()
		if season == "Summer" or season == "Autumn":
			if fruits.size() >= 4:
				fruits.pop_front()
			fruits.append({
				"pos": Vector2(rng.randf_range(CANOPY_CX - CANOPY_RX * 0.62, CANOPY_CX + CANOPY_RX * 0.62), rng.randf_range(222.0, 288.0)),
				"vy": rng.randf_range(0.0, 40.0),
				"landed": false,
				"land_y": rng.randf_range(378.0, 445.0),
				"t": 32.0,
				"col": Color("#e0483a") if season == "Summer" else Color("#e8a03a"),
				"r": 12.0,
			})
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
	return "Apple" if col.r > 0.85 and col.g < 0.45 else "Pear"


# ------------------------------------------------------------------ 角色与进出屋

func door_hit(pos: Vector2) -> bool:
	return mode == "outside" and DOOR_TAP.has_point(pos)


func inside_door_hit(pos: Vector2) -> bool:
	return mode == "inside" and INSIDE_DOOR_RECT.has_point(pos)


func go_to_door() -> bool:
	if mode != "outside" or fade_dir != 0 or entering or bool(player.walking):
		return false
	var p: Vector2 = player.pos
	(player.path as Array).clear()
	if p.distance_to(DOOR_FRONT) > 90.0:
		(player.path as Array).append(Vector2(1050.0, 872.0))
		(player.path as Array).append(Vector2(1050.0, 470.0))
		(player.path as Array).append(DOOR_FRONT)
	else:
		(player.path as Array).append(DOOR_FRONT)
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
			var step: float = 190.0 * delta
			if d <= step:
				p = tgt
				path.pop_front()
			else:
				p += to / d * step
				player.facing = 1 if to.x >= 0.0 else -1
				player.phase = float(player.phase) + delta * 9.0
			player.pos = p
			if path.is_empty():
				player.walking = false
				_on_walk_done()
	if entering:
		enter_timer += delta
		door_open = clampf(enter_timer / 0.35, 0.0, 1.0)
		if enter_timer >= 0.5:
			entering = false
			_start_fade_out("enter")
	if door_close_timer > 0.0:
		door_close_timer -= delta
		door_open = clampf(door_close_timer / 0.4, 0.0, 1.0)


func _on_walk_done() -> void:
	if pending_walk == "enter_door":
		pending_walk = ""
		entering = true
		enter_timer = 0.0
		player.facing = 1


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
		player.pos = DOOR_FRONT + Vector2(-4.0, 22.0)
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
	player.pos = DOOR_FRONT + Vector2(10.0, 16.0)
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
	(player.path as Array).clear()
	pending_walk = ""
	entering = false
	enter_timer = 0.0
	door_open = 0.0
	door_close_timer = 0.0
	fade = 0.0
	fade_dir = 0
	pending_switch = ""
	fish.clear()
	_seed_fish()
	for r in rain_spots:
		r.y = rng.randf_range(GARDEN.position.y, GARDEN.end.y)
		r.x = rng.randf_range(GARDEN.position.x, GARDEN.end.x)


# ================================================================== 点击命中

func _plot_center(i: int) -> Vector2:
	return Vector2(float(BED_COLS[i % 3]), float(BED_ROWS[i / 3]))


func _plot_rect(i: int) -> Rect2:
	var c: Vector2 = _plot_center(i)
	return Rect2(c.x - BED_HALF_W, c.y - BED_HALF_H - 28.0, BED_HALF_W * 2.0, BED_HALF_H * 2.0 + 52.0)


func plot_at(pos: Vector2) -> int:
	if mode != "outside" or not GARDEN.has_point(pos):
		return -1
	for i in sim.PLOT_COUNT:
		if _plot_rect(i).has_point(pos):
			return i
	return -1


func pond_contains(pos: Vector2) -> bool:
	if mode != "outside":
		return false
	var dx: float = (pos.x - POND_CX) / (POND_RX + 8.0)
	var dy: float = (pos.y - POND_CY) / (POND_RY + 8.0)
	return dx * dx + dy * dy <= 1.0


func feed_at(pos: Vector2) -> bool:
	if not pond_contains(pos) or snow_amount() > 0.45:
		return false
	feed_pos = Vector2(
		clampf(pos.x, POND_CX - POND_RX * 0.62, POND_CX + POND_RX * 0.62),
		clampf(pos.y, POND_CY - POND_RY * 0.62, POND_CY + POND_RY * 0.62)
	)
	feed_timer = 3.5
	for f in fish:
		f.target = feed_pos + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-28.0, 28.0))
	_spawn_particle_at("ripple", feed_pos)
	_spawn_particle_at("ripple", feed_pos + Vector2(9.0, 4.0))
	return true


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
			p.pos = Vector2(CANOPY_CX + rng.randf_range(-CANOPY_RX * 0.9, CANOPY_RX * 0.9), CANOPY_CY + rng.randf_range(-CANOPY_RY * 0.75, CANOPY_RY * 0.6))
			p.vel = Vector2(rng.randf_range(-22.0, 6.0), rng.randf_range(22.0, 46.0))
			p.col = [Color("#f9bfd6"), Color("#ffd6e6"), Color("#f5a8c6")][rng.randi() % 3]
			p.life = 16.0
		"leaf":
			p.pos = Vector2(rng.randf_range(GARDEN.position.x + 40.0, GARDEN.end.x - 40.0), GARDEN.position.y + rng.randf_range(-10.0, 50.0))
			if rng.randf() < 0.5:
				p.pos = Vector2(CANOPY_CX + rng.randf_range(-CANOPY_RX * 0.85, CANOPY_RX * 0.85), CANOPY_CY + rng.randf_range(-CANOPY_RY * 0.6, CANOPY_RY * 0.6))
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
	if fade > 0.0:
		draw_rect(GARDEN, Color(0.05, 0.065, 0.055, fade))
	draw_rect(GARDEN, Color("#1f2f24"), false, 8.0)


func _draw_outside() -> void:
	draw_rect(Rect2(GARDEN.position + Vector2(10.0, 12.0), GARDEN.size), Color(0, 0, 0, 0.30))
	_draw_garden_bg()
	_draw_fish()
	_draw_fruits()
	_draw_plots()
	_draw_particles()
	if sim.rain:
		_draw_rain()
	_draw_door_state()
	_draw_player_at(player.pos, int(player.facing), bool(player.walking), 1.0, float(player.phase))
	_draw_hover()


func _draw_garden_bg() -> void:
	var cur: int = sim.season_index()
	var prev: int = (cur + 3) % 4
	var k: float = sim.in_transition()
	var texs: Array = [TEX_SPRING, TEX_SUMMER, TEX_AUTUMN, TEX_WINTER]
	if k < 1.0:
		draw_texture_rect(texs[prev], GARDEN, false)
		draw_texture_rect(texs[cur], GARDEN, false, Color(1.0, 1.0, 1.0, k))
	else:
		draw_texture_rect(texs[cur], GARDEN, false)


func _draw_inside() -> void:
	draw_rect(Rect2(GARDEN.position + Vector2(10.0, 12.0), GARDEN.size), Color(0, 0, 0, 0.30))
	draw_texture_rect(TEX_INTERIOR, GARDEN, false)
	_draw_player_at(player.pos, 1, false, 1.0, 0.0)
	# 门微光提示（可点返回花园）
	var pulse: float = 0.35 + 0.25 * sin(t * 2.4)
	draw_rect(Rect2(478.0, 452.0, 178.0, 456.0), Color(1.0, 0.9, 0.55, pulse * 0.35), false, 4.0)
	# 室内文案
	var f: Font = ThemeDB.fallback_font
	var box := Rect2(770.0, 926.0, 760.0, 78.0)
	draw_rect(box, Color(0.07, 0.09, 0.075, 0.78))
	draw_rect(box, Color("#3c5544"), false, 2.0)
	_text_centered(f, "Cozy cottage  -  interior decorating & play coming soon", 24, 964.0, box, Color("#f4e8c8"))
	_text_centered(f, "Tap the wooden door to go back to the garden", 17, 990.0, box, Color("#a9c4b0"))


func _text_centered(f: Font, text: String, size: int, baseline: float, box: Rect2, col: Color) -> void:
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(f, Vector2(box.position.x + (box.size.x - w) * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


# ------------------------------------------------------------------ 锦鲤

func _draw_fish() -> void:
	if snow_amount() > 0.45:
		return
	for f in fish:
		var pos: Vector2 = f.pos
		var ang: float = f.ang
		var col: Color = f.col
		var sz: float = f.size
		# 水下阴影
		draw_set_transform(pos + Vector2(3.0, 5.0), ang, Vector2(1.0, 0.5))
		_px_circle(Vector2.ZERO, sz * 0.9, Color(0.05, 0.15, 0.25, 0.25))
		draw_set_transform(pos, ang, Vector2(1.0, 0.62))
		var wag: float = sin(float(f.phase)) * 5.0
		# 尾巴：两条粗线组成分叉鳍（不用多边形，避免三角剖分原生崩溃）
		draw_line(Vector2(-sz * 0.5, 0.0), Vector2(-sz * 1.8, -sz * 0.8 + wag), col.darkened(0.5), sz * 0.62)
		draw_line(Vector2(-sz * 0.5, 0.0), Vector2(-sz * 1.8, sz * 0.8 + wag), col.darkened(0.5), sz * 0.62)
		draw_line(Vector2(-sz * 0.5, 0.0), Vector2(-sz * 1.8, -sz * 0.8 + wag), col, sz * 0.36)
		draw_line(Vector2(-sz * 0.5, 0.0), Vector2(-sz * 1.8, sz * 0.8 + wag), col, sz * 0.36)
		# 身体：深描边 → 底色 → 斑块 → 高光
		_px_circle(Vector2.ZERO, sz + 3.0, col.darkened(0.6), 3.0)
		_px_ellipse(Vector2.ZERO, sz, sz * 0.78, col, 3.0)
		if col.r > 0.85 and col.g > 0.8:
			_px_circle(Vector2(-sz * 0.25, -sz * 0.05), sz * 0.46, Color("#f2703c"), 3.0)
			_px_circle(Vector2(sz * 0.3, sz * 0.15), sz * 0.3, Color("#f5b53a"), 3.0)
		else:
			_px_circle(Vector2(-sz * 0.22, -sz * 0.1), sz * 0.42, col.lightened(0.35), 3.0)
			_px_circle(Vector2(sz * 0.3, sz * 0.2), sz * 0.3, col.darkened(0.2), 3.0)
		draw_rect(Rect2(sz * 0.52, -sz * 0.38, 4.0, 4.0), Color("#141414"))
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
		_px_ellipse(p + Vector2(0.0, r + 3.0), r * 1.1, 5.0, Color(0, 0, 0, 0.22), 3.0)
		_draw_fruit_round(p, r, fr.col, 1.0)
		if bool(fr.landed):
			var a: float = 0.5 + 0.5 * sin(t * 5.0 + p.x * 0.05)
			draw_circle(p + Vector2(r + 10.0, -r - 8.0), 3.0 + a * 1.5, Color(1.0, 0.95, 0.6, 0.85))


# ------------------------------------------------------------------ 菜畦与作物

func _draw_plots() -> void:
	var hover: int = -1
	if main != null:
		hover = main.hover_plot
	for i in sim.PLOT_COUNT:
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


func _draw_crop(crop: Dictionary, g: float, base: Vector2, sway: float, alpha: float, watered: bool) -> void:
	var leaf := Color(String(crop.leaf))
	var fruit := Color(String(crop.color))
	var shape: String = String(crop.shape)
	var cid: String = String(crop.id)
	var s: float = 0.55 + 0.45 * clampf(g, 0.0, 1.0)
	var ripe: bool = g >= 1.0
	var top := base + Vector2(sway, 0.0)
	if g < 0.16:
		# 幼苗：小茎 + 两片小叶
		_px_ellipse(base + Vector2(-12.0, -26.0), 12.0, 12.0, _a(leaf.darkened(0.45), alpha))
		_px_ellipse(base + Vector2(12.0, -30.0), 12.0, 12.0, _a(leaf.darkened(0.45), alpha))
		draw_rect(Rect2(base.x - 2.0, base.y - 24.0, 4.0, 24.0), _a(leaf.darkened(0.35), alpha))
		_px_ellipse(base + Vector2(-12.0, -26.0), 8.0, 8.0, _a(leaf, alpha))
		_px_ellipse(base + Vector2(12.0, -30.0), 8.0, 8.0, _a(leaf.lightened(0.2), alpha))
		return
	# 主茎
	draw_rect(Rect2(base.x - 2.0 + sway * 0.25, base.y - 36.0 * s, 4.0, 36.0 * s), _a(leaf.darkened(0.36), alpha))
	if shape == "vine":
		_px_leaf_cluster(top + Vector2(-30.0 * s, -28.0 * s), 22.0 * s, leaf, alpha)
		_px_leaf_cluster(top + Vector2(30.0 * s, -28.0 * s), 22.0 * s, leaf.darkened(0.05), alpha)
		_px_leaf_cluster(top + Vector2(0.0, -60.0 * s), 32.0 * s, leaf.lightened(0.05), alpha)
		if ripe:
			if cid == "tomato":
				for k in 3:
					var o: Vector2 = [Vector2(-27.0, -26.0), Vector2(26.0, -34.0), Vector2(2.0, -11.0)][k]
					_draw_fruit_round(top + o * s, 14.0 * s, fruit, alpha)
			elif cid == "squash":
				_draw_fruit_oval(top + Vector2(0.0, -18.0 * s), 23.0 * s, 32.0 * s, fruit, alpha)
				draw_rect(Rect2(top.x - 4.0, top.y - 58.0 * s, 8.0, 14.0), _a(Color("#5c7a34"), alpha))
			else:
				_draw_fruit_pumpkin(top + Vector2(0.0, -24.0 * s), 34.0 * s, 26.0 * s, fruit, alpha)
		elif g > 0.55 and cid != "pumpkin":
			_draw_px_blossom(top + Vector2(-22.0 * s, -66.0 * s), 8.0, alpha)
			_draw_px_blossom(top + Vector2(26.0 * s, -56.0 * s), 8.0, alpha)
	elif shape == "root":
		# 顶部叶丛：粗叶脉向上散开
		for k in 5:
			var f: float = float(k) - 2.0
			var tip := top + Vector2(f * 15.0 * s, -(46.0 + (8.0 if k % 2 == 0 else 0.0)) * s)
			draw_line(base + Vector2(f * 6.0, -20.0), tip, _a(leaf.darkened(0.42), alpha), 10.0 * s)
			draw_line(base + Vector2(f * 6.0, -20.0), tip, _a(leaf if k % 2 == 0 else leaf.lightened(0.14), alpha), 6.0 * s)
		if ripe:
			if cid == "carrot":
				_draw_fruit_carrot(base + Vector2(0.0, 0.0), 26.0 * s, fruit, alpha)
			elif cid == "onion":
				_draw_fruit_onion(base + Vector2(0.0, -8.0), 23.0 * s, fruit, alpha)
			else:
				_draw_fruit_beet(base + Vector2(0.0, -6.0), 21.0 * s, fruit, alpha)
	else:
		# 莲座叶菜
		for k in 7:
			var ang: float = TAU * float(k) / 7.0 + 0.35
			var lp: Vector2 = top + Vector2(cos(ang) * 30.0 * s, -36.0 * s + sin(ang) * 19.0 * s)
			_px_leaf_cluster(lp, 18.0 * s, leaf.lightened(0.05 * float(k % 2)), alpha)
		_px_leaf_cluster(top + Vector2(0.0, -42.0 * s), 21.0 * s, leaf.lightened(0.08), alpha)
		if ripe:
			_draw_px_blossom(top + Vector2(-26.0 * s, -66.0 * s), 7.5, alpha)
			_draw_px_blossom(top + Vector2(28.0 * s, -58.0 * s), 7.5, alpha)
	# 缺水：整体轻微蒙黄提示（叠在格子里更明显的是水滴）
	if not watered:
		draw_rect(Rect2(base.x - 44.0, base.y - 92.0 * s, 88.0, 92.0 * s), Color(0.98, 0.86, 0.36, 0.07 * alpha))


func _px_leaf_cluster(c: Vector2, r: float, leaf: Color, alpha: float) -> void:
	var out := Color(leaf.r * 0.30, leaf.g * 0.36, leaf.b * 0.28, alpha)
	_px_circle(c, r + 5.0, out)
	_px_circle(c, r, _a(leaf, alpha))
	_px_circle(c + Vector2(-r * 0.26, -r * 0.30), r * 0.52, _a(leaf.lightened(0.24), alpha))
	_px_circle(c + Vector2(r * 0.30, r * 0.34), r * 0.42, _a(leaf.darkened(0.20), alpha))


func _draw_fruit_round(c: Vector2, r: float, col: Color, alpha: float) -> void:
	_px_circle(c, r + 4.0, _a(col.darkened(0.62), alpha))
	_px_circle(c, r, _a(col, alpha))
	_px_circle(c + Vector2(-r * 0.30, -r * 0.32), r * 0.42, _a(col.lightened(0.38), alpha))
	_px_circle(c + Vector2(r * 0.34, r * 0.36), r * 0.38, _a(col.darkened(0.18), alpha))
	draw_rect(Rect2(c.x - 2.0, c.y - r - 5.0, 4.0, 6.0), _a(Color("#4c6e2c"), alpha))


func _draw_fruit_oval(c: Vector2, rx: float, ry: float, col: Color, alpha: float) -> void:
	_px_ellipse(c, rx + 5.0, ry + 5.0, _a(col.darkened(0.62), alpha))
	_px_ellipse(c, rx, ry, _a(col, alpha))
	_px_ellipse(c + Vector2(-rx * 0.28, -ry * 0.30), rx * 0.42, ry * 0.32, _a(col.lightened(0.32), alpha))
	_px_ellipse(c + Vector2(rx * 0.30, ry * 0.35), rx * 0.40, ry * 0.30, _a(col.darkened(0.16), alpha))


func _draw_fruit_pumpkin(c: Vector2, rx: float, ry: float, col: Color, alpha: float) -> void:
	_draw_fruit_oval(c, rx, ry, col, alpha)
	draw_rect(Rect2(c.x - rx * 0.45, c.y - ry * 0.7, 4.0, ry * 1.4), _a(col.darkened(0.22), alpha))
	draw_rect(Rect2(c.x + rx * 0.35, c.y - ry * 0.7, 4.0, ry * 1.4), _a(col.darkened(0.22), alpha))
	draw_rect(Rect2(c.x - 4.0, c.y - ry - 12.0, 8.0, 14.0), _a(Color("#55732f"), alpha))


func _draw_fruit_carrot(c: Vector2, r: float, col: Color, alpha: float) -> void:
	# 露土的胡萝卜上半截：像素台阶倒三角（描边 → 填色 → 高光），不用多边形
	var widths := [2.1, 1.7, 1.3, 0.9, 0.5]
	var rh: float = r * 0.34
	for k in widths.size():
		var w0: float = r * float(widths[k]) * 1.12
		draw_rect(Rect2(c.x - w0, c.y - r * 0.62 + float(k) * rh, w0 * 2.0, rh + 2.0), _a(col.darkened(0.58), alpha))
	for k in widths.size():
		var w1: float = r * float(widths[k])
		draw_rect(Rect2(c.x - w1, c.y - r * 0.62 + float(k) * rh, w1 * 2.0, rh), _a(col, alpha))
	draw_rect(Rect2(c.x - r * 0.3, c.y - r * 0.42, 4.0, rh * 2.0), _a(col.lightened(0.36), alpha))
	for k in 2:
		draw_rect(Rect2(c.x - r * 0.34, c.y - r * 0.30 + float(k) * rh, r * 0.66, 3.0), _a(col.darkened(0.24), alpha))


func _draw_fruit_onion(c: Vector2, r: float, col: Color, alpha: float) -> void:
	_px_circle(c, r + 4.0, _a(Color("#6f5f42"), alpha))
	_px_circle(c, r, _a(col, alpha))
	_px_circle(c + Vector2(-r * 0.30, -r * 0.30), r * 0.42, _a(Color(1.0, 1.0, 1.0), alpha))
	_px_circle(c + Vector2(r * 0.35, r * 0.36), r * 0.40, _a(col.darkened(0.14), alpha))
	draw_rect(Rect2(c.x - 3.0, c.y - r - 8.0, 6.0, 10.0), _a(Color("#b8a47a"), alpha))


func _draw_fruit_beet(c: Vector2, r: float, col: Color, alpha: float) -> void:
	_px_circle(c, r + 4.0, _a(col.darkened(0.62), alpha))
	_px_circle(c, r, _a(col, alpha))
	_px_circle(c + Vector2(-r * 0.30, -r * 0.32), r * 0.38, _a(col.lightened(0.38), alpha))
	_px_circle(c + Vector2(r * 0.30, r * 0.36), r * 0.40, _a(col.darkened(0.20), alpha))
	draw_rect(Rect2(c.x - 3.0, c.y - r - 9.0, 6.0, 12.0), _a(col.darkened(0.3), alpha))


func _draw_px_blossom(c: Vector2, r: float, alpha: float) -> void:
	_px_circle(c, r + 3.0, _a(Color("#8a6a20"), alpha))
	_px_circle(c, r, _a(Color("#ffe066"), alpha))
	_px_circle(c + Vector2(-r * 0.30, -r * 0.30), r * 0.40, _a(Color("#fff2a8"), alpha))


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
	if DOOR_TAP.has_point(get_viewport().get_mouse_position()) and fade_dir == 0 and not entering:
		draw_rect(DOOR_RECT.grow(4.0), Color(1.0, 0.92, 0.62, 0.85), false, 3.0)
		_px_circle(Vector2(DOOR_RECT.position.x - 16.0, DOOR_RECT.position.y + 10.0), 14.0, Color(0.08, 0.11, 0.09, 0.85))
		var f: Font = ThemeDB.fallback_font
		var w: float = f.get_string_size("Enter", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(f, Vector2(DOOR_RECT.position.x - 16.0 - w * 0.5, DOOR_RECT.position.y + 15.0), "Enter", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe9b8"))
	if door_open <= 0.01:
		return
	# 打开的门：在底图木门位置覆盖一个暖光门洞 + 向左下推开的门板
	var a: float = clampf(door_open, 0.0, 1.0)
	var r := DOOR_RECT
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


# ------------------------------------------------------------------ 角色

func _draw_player_at(pos: Vector2, facing: int, walking: bool, alpha: float, phase: float) -> void:
	if alpha <= 0.0:
		return
	# 地面投影
	_px_ellipse(pos + Vector2(0.0, 2.0), 24.0, 7.0, Color(0, 0, 0, 0.26), 3.0)
	draw_set_transform(pos, 0.0, Vector2(0.82, 0.82))
	var f: float = 1.0 if facing >= 0 else -1.0
	var step: float = sin(phase) if walking else 0.0
	var bob: float = absf(sin(phase)) * 3.0 if walking else 0.0
	var o := Vector2(0.0, -bob)
	# 腿与靴子
	for k in 2:
		var lx: float = (-13.0 if k == 0 else 3.0) + step * (7.0 if k == 0 else -7.0)
		draw_rect(Rect2(o.x + lx - 2.0, o.y - 24.0, 13.0, 22.0), _a(Color("#3a2c22"), alpha))
		draw_rect(Rect2(o.x + lx, o.y - 23.0, 9.0, 19.0), _a(Color("#5c4832"), alpha))
		draw_rect(Rect2(o.x + lx - 2.0, o.y - 8.0, 13.0, 8.0), _a(Color("#2c2018"), alpha))
	# 身体：衬衣 + 绿围裙
	draw_rect(Rect2(o.x - 21.0, o.y - 62.0, 42.0, 44.0), _a(Color("#2f3f28"), alpha))
	draw_rect(Rect2(o.x - 18.0, o.y - 60.0, 36.0, 42.0), _a(Color("#5c8f4a"), alpha))
	draw_rect(Rect2(o.x - 18.0, o.y - 60.0, 36.0, 8.0), _a(Color("#4a7a3c"), alpha))
	draw_rect(Rect2(o.x - 18.0 + f * 2.0, o.y - 60.0, 10.0, 20.0), _a(Color("#e9b765"), alpha))
	draw_rect(Rect2(o.x + 8.0 + f * 2.0, o.y - 60.0, 10.0, 20.0), _a(Color("#e9b765"), alpha))
	# 围裙口袋
	draw_rect(Rect2(o.x - 9.0 + f * 4.0, o.y - 44.0, 16.0, 12.0), _a(Color("#4f7f41"), alpha))
	draw_rect(Rect2(o.x - 9.0 + f * 4.0, o.y - 44.0, 16.0, 3.0), _a(Color("#3e6a33"), alpha))
	# 手臂（与步伐反向摆动）
	var arm: float = -step * 6.0
	for k in 2:
		var ax: float = (-29.0 if k == 0 else 19.0)
		var ay: float = o.y - 58.0 + arm * (1.0 if k == 0 else -1.0)
		draw_rect(Rect2(ax, ay, 10.0, 28.0), _a(Color("#d8a04e"), alpha))
		draw_rect(Rect2(ax, ay + 22.0, 10.0, 8.0), _a(Color("#f2c79c"), alpha))
	# 头
	_px_circle(o + Vector2(0.0, -76.0), 16.0, _a(Color("#3a2a1c"), alpha))
	_px_circle(o + Vector2(0.0, -76.0), 13.0, _a(Color("#f4cfa4"), alpha))
	draw_rect(Rect2(o.x - 13.0, o.y - 89.0, 26.0, 8.0), _a(Color("#7a4a24"), alpha))
	draw_rect(Rect2(o.x + f * 5.0 - 2.0, o.y - 81.0, 4.0, 4.0), _a(Color("#2b1c12"), alpha))
	# 草帽
	_px_ellipse(o + Vector2(0.0, -91.0), 28.0, 8.0, _a(Color("#3a2a1c"), alpha))
	_px_ellipse(o + Vector2(0.0, -92.0), 25.0, 6.0, _a(Color("#e8c46a"), alpha))
	_px_circle(o + Vector2(0.0, -98.0), 15.0, _a(Color("#3a2a1c"), alpha))
	_px_circle(o + Vector2(0.0, -98.0), 12.0, _a(Color("#f0d07a"), alpha))
	draw_rect(Rect2(o.x - 12.0, o.y - 98.0, 24.0, 5.0), _a(Color("#c0563a"), alpha))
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
	if hp < 0 or hp >= sim.PLOT_COUNT:
		return
	var c: Vector2 = _plot_center(hp)
	var soil := Rect2(c.x - BED_HALF_W, c.y - BED_HALF_H, BED_HALF_W * 2.0, BED_HALF_H * 2.0)
	draw_rect(soil.grow(7.0), Color(1.0, 1.0, 1.0, 0.85), false, 4.0)
