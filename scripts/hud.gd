extends Control
## 左侧信息面板（HUD）：周数、季节进度、金币/爱心/分数、每周集市订单、下一步提示、速度按钮、
## 种子清单（含价格）、村舍商店（升级）、日志，以及胜负结算弹层。
## 界面全部中文；字体使用内嵌的开源 Noto Sans SC（OFL 许可，见 assets/fonts/）。

const CN_FONT := preload("res://assets/fonts/NotoSansSC-Regular.otf")
const PANEL := Rect2(18.0, 22.0, 372.0, 924.0)
const PAD_L := 42.0
const PAD_R := 366.0
const CONTENT_W := 324.0
const SEASON_COLORS := {
	"Spring": Color("#6fcf6f"),
	"Summer": Color("#f2c94c"),
	"Autumn": Color("#e08a3c"),
	"Winter": Color("#8fd0f0"),
}
const SEASON_CN := {"Spring": "春", "Summer": "夏", "Autumn": "秋", "Winter": "冬"}
const ROWS_TOP := 460.0
const ROW_H := 33.0
const ROW_BOX_H := 31.0
const SHOP_TOP := 728.0
const SHOP_H := 44.0
const SHOP_GAP := 8.0
const OV_BOX := Rect2(738.0, 250.0, 800.0, 470.0)
const OV_BTN_Y := 632.0

var main
var sim
var font: Font
var btn_rects: Array = []
var crop_rects: Array = []
var shop_rects: Array = []


func _ready() -> void:
	font = CN_FONT
	_build_buttons()


func _process(_delta: float) -> void:
	# HUD 每帧按 sim 最新状态重绘，否则金币/周数/订单会变成"贴上去的字"
	if sim != null:
		queue_redraw()


func _build_buttons() -> void:
	btn_rects.clear()
	var ids := ["pause", "1x", "2x", "4x", "next"]
	var labels := ["暂停", "1x", "2x", "4x", "跳一天"]
	var gap := 6.0
	var bw: float = (CONTENT_W - gap * 4.0) / 5.0
	for i in 5:
		btn_rects.append({
			"rect": Rect2(PAD_L + float(i) * (bw + gap), 374.0, bw, 42.0),
			"id": ids[i],
			"label": labels[i],
		})
	shop_rects.clear()
	var sids := ["can", "greenhouse"]
	for i in 2:
		shop_rects.append({
			"rect": Rect2(PAD_L, SHOP_TOP + float(i) * (SHOP_H + SHOP_GAP), CONTENT_W, SHOP_H),
			"id": sids[i],
		})


func _ensure_layout() -> void:
	if sim == null:
		return
	if font == null:
		font = CN_FONT
	if btn_rects.is_empty():
		_build_buttons()
	if crop_rects.size() != (sim.CROPS as Array).size():
		crop_rects.clear()
		for i in (sim.CROPS as Array).size():
			crop_rects.append({
				"rect": Rect2(30.0, ROWS_TOP + float(i) * ROW_H, 352.0, ROW_BOX_H),
				"idx": i,
			})


func hit_button(pos: Vector2) -> String:
	if btn_rects.is_empty():
		_build_buttons()
	for b in btn_rects:
		if (b.rect as Rect2).has_point(pos):
			return String(b.id)
	return ""


func hit_crop(pos: Vector2) -> int:
	_ensure_layout()
	for c in crop_rects:
		if (c.rect as Rect2).has_point(pos):
			return int(c.idx)
	return -1


func hit_shop(pos: Vector2) -> String:
	if shop_rects.is_empty():
		_build_buttons()
	for s in shop_rects:
		if (s.rect as Rect2).has_point(pos):
			return String(s.id)
	return ""


func _overlay_buttons() -> Array:
	var out: Array = []
	if sim == null or sim.result == "" or sim.result_ack:
		return out
	var cx: float = OV_BOX.position.x + OV_BOX.size.x * 0.5
	if sim.result == "won":
		out.append({"rect": Rect2(cx - 240.0, OV_BTN_Y, 224.0, 56.0), "id": "continue", "label": "继续经营"})
		out.append({"rect": Rect2(cx + 16.0, OV_BTN_Y, 224.0, 56.0), "id": "restart", "label": "新开花园"})
	else:
		out.append({"rect": Rect2(cx - 112.0, OV_BTN_Y, 224.0, 56.0), "id": "restart", "label": "新开花园"})
	return out


func hit_overlay_action(pos: Vector2) -> String:
	for b in _overlay_buttons():
		if (b.rect as Rect2).has_point(pos):
			return String(b.id)
	return ""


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
	_text(PAD_L, 54.0, "秘密花园", 26, Color("#e8f4da"))

	# 周数 / 年份 / 季节
	_text(PAD_L - 2.0, 104.0, "第 %d 周" % sim.week_number(), 48, Color("#ffffff"))
	var season: String = sim.season_name()
	var scol: Color = SEASON_COLORS[season]
	_text_right(PAD_R, 62.0, "第 %d 年" % sim.year(), 17, Color("#b9cbb8"))
	_text_right(PAD_R, 100.0, String(SEASON_CN[season]), 24, scol)

	# 季节进度条
	var bar := Rect2(PAD_L, 142.0, CONTENT_W, 12.0)
	draw_rect(bar, Color("#0d1510"))
	draw_rect(Rect2(bar.position, Vector2(CONTENT_W * sim.season_progress(), 12.0)), scol)
	for k in 2:
		draw_rect(Rect2(PAD_L + CONTENT_W * float(k + 1) / 3.0 - 1.0, 142.0, 2.0, 12.0), Color(0, 0, 0, 0.45))
	draw_rect(bar, Color("#3a5242"), false, 2.0)
	_text(PAD_L, 172.0, "第 %d/%d 天  ·  离收单还有 %d 天" % [int(sim.season_day()) + 1, sim.DAYS_PER_SEASON, sim.week_days_left()], 14, Color("#9db3a2"))

	# 金币 / 爱心 / 分数
	draw_circle(Vector2(PAD_L + 9.0, 197.0), 9.0, Color("#b8842a"))
	draw_circle(Vector2(PAD_L + 9.0, 197.0), 7.0, Color("#f2c24a"))
	draw_circle(Vector2(PAD_L + 6.5, 194.5), 2.0, Color("#fff0b8"))
	_text(PAD_L + 24.0, 204.0, "%d" % sim.coins, 20, Color("#ffe08a"))
	_text(PAD_L + 62.0, 203.0, "金币", 13, Color("#c8b484"))
	for k in sim.START_HEARTS:
		var hc: Color = Color("#ff6b6b") if k < sim.hearts else Color("#3b4a3f")
		_text(PAD_L + 124.0 + float(k) * 23.0, 204.0, "♥", 19, hc)
	_text_right(PAD_R, 204.0, "分数 %d" % sim.score, 15, Color("#b9cbb8"))

	# 订单区
	draw_rect(Rect2(PAD_L, 216.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 236.0, "集市订单", 16, Color("#9fc4a8"))
	if not (sim.orders as Array).is_empty():
		_text_right(PAD_R, 236.0, "还有 %d 天收单" % sim.week_days_left(), 13, Color("#6f8a76"))
	_draw_orders()

	# 下一步提示
	_text(PAD_L, 368.0, sim.next_hint(), 16, Color("#ffe08a"))

	# 速度按钮
	_draw_buttons()

	draw_rect(Rect2(PAD_L, 424.0, CONTENT_W, 2.0), Color("#2c4033"))

	# 种子清单
	_text(PAD_L, 446.0, "种子", 16, Color("#9fc4a8"))
	_text_right(PAD_R, 446.0, "点击选择 · 单价", 12, Color("#5f7568"))
	_draw_crop_rows()

	draw_rect(Rect2(PAD_L, 696.0, CONTENT_W, 2.0), Color("#2c4033"))

	# 村舍商店
	_text(PAD_L, 718.0, "村舍商店", 16, Color("#9fc4a8"))
	_draw_shop()

	draw_rect(Rect2(PAD_L, 836.0, CONTENT_W, 2.0), Color("#2c4033"))

	# 日志
	_text(PAD_L, 854.0, "日志", 14, Color("#7f9a85"))
	_draw_journal()

	# 操作提示
	_text(PAD_L, 922.0, "点菜地：播种 · 浇水 · 收获", 13, Color("#6f8a76"))
	_text(PAD_L, 940.0, "点鱼池喂锦鲤 · 点屋门进屋 · 点树摇果", 13, Color("#6f8a76"))

	_draw_overlay()


func _order_title(o: Dictionary) -> String:
	var parts: Array = []
	var items: Dictionary = o.items
	for id in items.keys():
		var c: Dictionary = sim._crop_by_id(String(id))
		parts.append("%d × %s" % [int(items[id]), String(c.name)])
	return " + ".join(parts)


func _order_progress(o: Dictionary) -> String:
	if bool(o.done):
		return "已完成   +%d 金" % int(o.reward)
	var parts: Array = []
	var items: Dictionary = o.items
	var have: Dictionary = o.have
	for id in items.keys():
		parts.append("%d/%d" % [int(have.get(id, 0)), int(items[id])])
	return "  ".join(parts) + "   赏金 %d 金" % int(o.reward)


func _draw_orders() -> void:
	var orders: Array = sim.orders
	if orders.is_empty():
		if sim.season_name() == "Winter":
			_text(PAD_L, 272.0, "冬季休耕，本周没有集市订单。", 15, Color("#7f9488"))
		return
	for k in 2:
		var r := Rect2(PAD_L, 248.0 + float(k) * 56.0, CONTENT_W, 50.0)
		if k >= orders.size():
			continue
		var o: Dictionary = orders[k]
		var done: bool = bool(o.done)
		draw_rect(r, Color("#152a1e") if done else Color("#16261c"))
		draw_rect(r, Color("#3f7a52") if done else Color("#2c4436"), false, 2.0)
		if done:
			draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), Color("#6fcf6f"))
		_text(r.position.x + 12.0, r.position.y + 21.0, _order_title(o), 16, Color("#7fa88a") if done else Color("#ffffff"))
		_text(r.position.x + 12.0, r.position.y + 41.0, _order_progress(o), 14, Color("#8fdc5a") if done else Color("#ffd24a"))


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
		var sz: int = 16 if id == "pause" or id == "next" else 18
		_center_text(r, String(b.label), sz, Color("#ffffff") if active else Color("#c8d8cc"))


func _draw_crop_rows() -> void:
	var season: String = sim.season_name()
	var y: float = ROWS_TOP
	for i in (sim.CROPS as Array).size():
		var c: Dictionary = sim.CROPS[i]
		var in_season: bool = (c.seasons as Array).has(season)
		if sim.selected_crop == i:
			draw_rect(Rect2(30.0, y, 352.0, ROW_BOX_H), Color("#264631"))
			draw_rect(Rect2(30.0, y, 4.0, ROW_BOX_H), Color("#8fdc5a"))
		# 色块
		var sw := Rect2(46.0, y + 8.0, 15.0, 15.0)
		draw_rect(sw, Color(String(c.color)))
		draw_rect(sw, Color("#18241c"), false, 2.0)
		if not in_season:
			draw_rect(sw, Color(0.08, 0.11, 0.09, 0.55))
		# 名称
		var name_col := Color("#ffffff") if in_season else Color("#7f8f85")
		_text(70.0, y + 22.0, String(c.name), 17, name_col)
		# 右侧：单价 + 田间状态
		var counts: Dictionary = sim.crop_counts(i)
		var right := "%d 金" % int(c.seed)
		var rcol := Color("#d8c48a") if in_season else Color("#6f8076")
		if int(counts.ripe) > 0:
			right += " · 熟 %d" % int(counts.ripe)
			rcol = Color("#ffd24a")
		elif int(counts.growing) > 0:
			right += " · ×%d" % int(counts.growing)
			rcol = Color("#8fdc5a") if in_season else Color("#6f8076")
		_text_right(PAD_R, y + 22.0, right, 14, rcol)
		y += ROW_H


func _draw_shop() -> void:
	for s in shop_rects:
		var r: Rect2 = s.rect
		var which: String = s.id
		var owned: bool = bool(sim.upgrades.get(which, false))
		var cost: int = sim.COST_CAN if which == "can" else sim.COST_GREENHOUSE
		var title: String = "洒水壶 II" if which == "can" else "温室"
		var note: String = "每天自动浇水" if which == "can" else "过季也能种"
		draw_rect(r, Color("#182b1f") if owned else Color("#1b2a20"))
		draw_rect(r, Color("#3f6b4a") if owned else Color("#44584a"), false, 2.0)
		_text(r.position.x + 12.0, r.position.y + 28.0, title, 17, Color("#9fc4a8") if owned else Color("#ffffff"))
		_text(r.position.x + 118.0, r.position.y + 27.0, note, 12, Color("#6f8f78") if owned else Color("#8aa892"))
		if owned:
			_text_right(r.end.x - 10.0, r.end.y - 14.0, "已购买", 14, Color("#8fdc5a"))
		else:
			var col := Color("#ffe08a") if sim.coins >= cost else Color("#8a7a55")
			_text_right(r.end.x - 10.0, r.position.y + 28.0, "%d 金" % cost, 16, col)


func _draw_journal() -> void:
	var lines: Array = sim.log_lines
	var ly := 874.0
	if lines.is_empty():
		_text(PAD_L, ly, "还没有记录，去菜地看看吧。", 13, Color("#7f9488"))
		return
	var start: int = max(0, lines.size() - 2)
	for k in range(start, lines.size()):
		_text(PAD_L, ly, String(lines[k]), 13, Color("#a8c0ad"))
		ly += 19.0


func _draw_overlay() -> void:
	if sim.result == "" or sim.result_ack:
		return
	var win: bool = sim.result == "won"
	draw_rect(Rect2(0.0, 0.0, 1920.0, 1080.0), Color(0.02, 0.03, 0.025, 0.62))
	draw_rect(Rect2(OV_BOX.position + Vector2(8.0, 10.0), OV_BOX.size), Color(0, 0, 0, 0.35))
	draw_rect(OV_BOX, Color("#122119"))
	draw_rect(OV_BOX, Color("#c9a24a") if win else Color("#7c4a42"), false, 4.0)
	var title := "丰收的一年！" if win else "花园荒废了"
	var sub := "村民们为你的收成欢呼。" if win else "错过了太多订单，集市不再等你了。"
	_centered_in(OV_BOX, title, 42, OV_BOX.position.y + 92.0, Color("#ffe08a") if win else Color("#f0a090"))
	_centered_in(OV_BOX, sub, 20, OV_BOX.position.y + 136.0, Color("#c8d8cc"))
	var lines := [
		"第 %d 年 · 第 %d 周 · %s季" % [sim.year(), sim.week_number(), String(SEASON_CN[sim.season_name()])],
		"完成订单：%d" % sim.orders_done,
		"最终得分：%d  ·  金币：%d" % [sim.score, sim.coins],
	]
	var yy := OV_BOX.position.y + 196.0
	for ln in lines:
		_centered_in(OV_BOX, String(ln), 22, yy, Color("#e9f4dc"))
		yy += 38.0
	var tip := "可以继续经营，也可以重新开园。"
	if not win:
		tip = "剩余爱心：%d/%d。记得在周末前交付订单。" % [sim.hearts, sim.START_HEARTS]
	_centered_in(OV_BOX, tip, 17, yy + 22.0, Color("#8aa892"))
	for b in _overlay_buttons():
		var r: Rect2 = b.rect
		var primary := String(b.id) == "continue"
		draw_rect(r, Color("#3f804d") if primary else Color("#243c2c"))
		draw_rect(r, Color("#6fa97c") if primary else Color("#4f6e58"), false, 2.0)
		_center_text(r, String(b.label), 22, Color("#ffffff"))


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


func _centered_in(box: Rect2, text: String, size: int, baseline: float, col: Color) -> void:
	draw_string(font, Vector2(box.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, size, col)
