extends Control
## 左侧信息面板（HUD）：周数、季节进度、下一步提示、速度按钮、作物清单、日志与统计。
## 全部用默认字体 + 程序化色块绘制，不依赖外部资源。

const PANEL := Rect2(20.0, 26.0, 360.0, 906.0)
const PAD_L := 44.0
const PAD_R := 356.0
const CONTENT_W := 312.0
const SEASON_COLORS := {
	"Spring": Color("#6fcf6f"),
	"Summer": Color("#f2c94c"),
	"Autumn": Color("#e08a3c"),
	"Winter": Color("#8fd0f0"),
}
const ROWS_TOP := 388.0
const ROW_H := 38.0
const ROW_BOX_H := 34.0

var main
var sim
var font: Font
var btn_rects: Array = []
var crop_rects: Array = []


func _ready() -> void:
	font = ThemeDB.fallback_font
	_build_buttons()


func _build_buttons() -> void:
	btn_rects.clear()
	var ids := ["pause", "1x", "2x", "4x", "next"]
	var labels := ["II", "1x", "2x", "4x", "+1d"]
	var gap := 6.0
	var bw: float = (CONTENT_W - gap * 4.0) / 5.0
	for i in 5:
		btn_rects.append({
			"rect": Rect2(PAD_L + float(i) * (bw + gap), 280.0, bw, 44.0),
			"id": ids[i],
			"label": labels[i],
		})


func _ensure_layout() -> void:
	if sim == null:
		return
	if font == null:
		font = ThemeDB.fallback_font
	if btn_rects.is_empty():
		_build_buttons()
	if crop_rects.size() != (sim.CROPS as Array).size():
		crop_rects.clear()
		for i in (sim.CROPS as Array).size():
			crop_rects.append({
				"rect": Rect2(34.0, ROWS_TOP + float(i) * ROW_H, 344.0, ROW_BOX_H),
				"idx": i,
			})


func hit_button(pos: Vector2) -> String:
	if btn_rects.is_empty():
		_build_buttons()
	for b in btn_rects:
		var r: Rect2 = b.rect
		if r.has_point(pos):
			return String(b.id)
	return ""


func hit_crop(pos: Vector2) -> int:
	_ensure_layout()
	for c in crop_rects:
		var r: Rect2 = c.rect
		if r.has_point(pos):
			return int(c.idx)
	return -1


# ------------------------------------------------------------------ 绘制

func _draw() -> void:
	if sim == null:
		return
	_ensure_layout()

	# 面板底与边框
	draw_rect(PANEL, Color(0.075, 0.105, 0.085, 0.94))
	draw_rect(PANEL, Color("#2d3d31"), false, 2.0)
	draw_rect(Rect2(PANEL.position, Vector2(6.0, PANEL.size.y)), Color("#3d5a43"))

	# 标题
	_text(PAD_L, 84.0, "Quillmead Garden", 25, Color("#e8f4da"))

	# 周数 + 年月日
	_text(PAD_L - 2.0, 156.0, "Week %d" % sim.week_number(), 56, Color("#ffffff"))
	var sub := "Year %d  ·  %s  ·  day %d/%d" % [
		sim.year(), sim.season_name(), int(sim.season_day()) + 1, sim.DAYS_PER_SEASON,
	]
	_text(PAD_L, 188.0, sub, 16, Color("#9db3a2"))

	# 季节进度条
	var season: String = sim.season_name()
	var scol: Color = SEASON_COLORS[season]
	var bar := Rect2(PAD_L, 204.0, CONTENT_W, 14.0)
	draw_rect(bar, Color("#0d1510"))
	draw_rect(Rect2(bar.position, Vector2(CONTENT_W * sim.season_progress(), 14.0)), scol)
	for k in 2:
		draw_rect(Rect2(PAD_L + CONTENT_W * float(k + 1) / 3.0 - 1.0, 204.0, 2.0, 14.0), Color(0, 0, 0, 0.45))
	draw_rect(bar, Color("#3a5242"), false, 2.0)
	# 季节名靠右贴在条下
	_text_right(PAD_R, 240.0, "%s %s" % [season, _season_glyph(season)], 15, scol)

	# 下一步提示
	_text(PAD_L, 262.0, sim.next_hint(), 19, Color("#ffe08a"))

	# 速度按钮
	_draw_buttons()

	# 分隔线
	draw_rect(Rect2(PAD_L, 346.0, CONTENT_W, 2.0), Color("#2c4033"))

	# 作物清单标题
	_text(PAD_L, 378.0, "CROPS", 15, Color("#7f9a85"))
	_text_right(PAD_R, 378.0, "tap to choose seeds", 13, Color("#5f7568"))

	# 作物行
	_draw_crop_rows()

	# 分隔线
	draw_rect(Rect2(PAD_L, 668.0, CONTENT_W, 2.0), Color("#2c4033"))

	# 日志
	_text(PAD_L, 694.0, "JOURNAL", 15, Color("#7f9a85"))
	_draw_journal()

	# 统计
	var st: String = "Watered %d  ·  Harvested %d  ·  Fed %d" % [
		int(sim.counters.watered), int(sim.counters.harvested), int(sim.counters.fed),
	]
	_text(PAD_L, 806.0, st, 15, Color("#8aa892"))

	# 操作提示
	_text(PAD_L, 842.0, "Tap a plot: plant · water · harvest", 14, Color("#6f8a76"))
	_text(PAD_L, 864.0, "Tap the pond to feed the koi", 14, Color("#6f8a76"))
	_text(PAD_L, 886.0, "Tap a crop row to switch seeds", 14, Color("#6f8a76"))


func _season_glyph(season: String) -> String:
	match season:
		"Spring": return "~ blossom"
		"Summer": return "~ sun"
		"Autumn": return "~ harvest"
		_: return "~ frost"


func _draw_buttons() -> void:
	for b in btn_rects:
		var r: Rect2 = b.rect
		var id: String = b.id
		var active := false
		var sp: float = sim.speed
		if id == "pause":
			active = sp <= 0.0
		elif id == "1x":
			active = is_equal_approx(sp, 1.0)
		elif id == "2x":
			active = is_equal_approx(sp, 2.0)
		elif id == "4x":
			active = is_equal_approx(sp, 4.0)
		var bg := Color("#3f804d") if active else Color("#1b2a20")
		if id == "next" and not active:
			bg = Color("#2a3b2e")
		draw_rect(r, bg)
		draw_rect(r, Color("#54705b") if active else Color("#33493a"), false, 2.0)
		_center_text(r, String(b.label), 19, Color("#ffffff") if active else Color("#c8d8cc"))
	if sim.speed <= 0.0:
		_center_text(Rect2(PAD_L, 330.0, 0.0, 0.0), "PAUSED", 12, Color("#ffb37a"))


func _draw_crop_rows() -> void:
	var season: String = sim.season_name()
	var y: float = ROWS_TOP
	for i in (sim.CROPS as Array).size():
		var c: Dictionary = sim.CROPS[i]
		var in_season: bool = (c.seasons as Array).has(season)
		if sim.selected_crop == i:
			draw_rect(Rect2(34.0, y, 344.0, ROW_BOX_H), Color("#264631"))
			draw_rect(Rect2(34.0, y, 4.0, ROW_BOX_H), Color("#8fdc5a"))
		# 作物色块
		var sw := Rect2(48.0, y + 9.0, 16.0, 16.0)
		draw_rect(sw, Color(String(c.color)))
		draw_rect(sw, Color("#18241c"), false, 2.0)
		if not in_season:
			draw_rect(sw, Color(0.08, 0.11, 0.09, 0.55))
		# 名称
		var name_col := Color("#ffffff") if in_season else Color("#7f8f85")
		_text(76.0, y + 24.0, String(c.name), 19, name_col)
		# 右侧状态
		var counts: Dictionary = sim.crop_counts(i)
		var right := ""
		var rcol := Color("#8aa892")
		if int(counts.ripe) > 0:
			right = "ripe x%d" % int(counts.ripe)
			rcol = Color("#ffd24a")
		elif int(counts.growing) > 0:
			right = "growing x%d" % int(counts.growing)
			rcol = Color("#8fdc5a")
		elif not in_season:
			right = "off season"
			rcol = Color("#5f7066")
		else:
			right = "in season"
			rcol = Color("#7fbf8a")
		_text_right(PAD_R, y + 23.0, right, 15, rcol)
		y += ROW_H


func _draw_journal() -> void:
	var lines: Array = sim.log_lines
	var ly := 722.0
	if lines.is_empty():
		_text(PAD_L, ly, "Nothing yet. Go say hello to the beds.", 14, Color("#7f9488"))
		return
	var start: int = max(0, lines.size() - 3)
	for k in range(start, lines.size()):
		_text(PAD_L, ly, String(lines[k]), 14, Color("#a8c0ad"))
		ly += 23.0


# ------------------------------------------------------------------ 文本辅助

func _text(x: float, baseline: float, text: String, size: int, col: Color) -> void:
	draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _text_right(right_x: float, baseline: float, text: String, size: int, col: Color) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(right_x - w, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _center_text(rect: Rect2, text: String, size: int, col: Color) -> void:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x: float = rect.position.x + (rect.size.x - w) * 0.5
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(size) * 0.36
	draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
