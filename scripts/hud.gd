extends Control
## 左侧信息面板（HUD）：周数、季节进度、金币/爱心/分数、每周集市订单、背包/仓库、
## 种子清单、村舍商店、日志；右下角缩放控件；确认弹框与胜负结算弹层。
## 正式版不含加速/跳天等开发者面板；界面全部中文，内嵌开源 Noto Sans SC（OFL 许可）。

const CN_FONT := preload("res://assets/fonts/NotoSansSC-Regular.otf")
const PANEL := Rect2(18.0, 18.0, 372.0, 1044.0)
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
const BAG_TOP := 414.0
const BAG_ROW_H := 34.0
const ROWS_TOP := 558.0
const ROW_H := 28.0
const ROW_BOX_H := 26.0
const SHOP_TOP := 796.0
const SHOP_H := 40.0
const SHOP_GAP := 4.0
const OV_BOX := Rect2(738.0, 250.0, 800.0, 470.0)
const OV_BTN_Y := 632.0
const DLG_BOX := Rect2(680.0, 330.0, 760.0, 300.0)
const ZOOM_BOX := Rect2(1580.0, 916.0, 300.0, 128.0)
const ACCOUNT_BTN := Rect2(250.0, 26.0, 116.0, 36.0)

var main
var sim
var font: Font
var crop_rects: Array = []
var shop_rects: Array = []
var order_rects: Array = []
var bag_rects: Array = []
var zoom_rects: Array = []
var road_rects: Array = []
var dialog: Dictionary = {}


func _ready() -> void:
	font = CN_FONT
	_build_rects()


func _process(_delta: float) -> void:
	# HUD 每帧按 sim 最新状态重绘，否则金币/周数/订单/背包会变成"贴上去的字"
	if sim != null:
		queue_redraw()


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size


func _zoom_box() -> Rect2:
	var vp: Vector2 = _vp()
	return Rect2(vp.x - 340.0, vp.y - 122.0, 300.0, 86.0)


func _dialog_box() -> Rect2:
	var vp: Vector2 = _vp()
	return Rect2((vp.x - 760.0) * 0.5, (vp.y - 300.0) * 0.5, 760.0, 300.0)


func _overlay_box() -> Rect2:
	var vp: Vector2 = _vp()
	return Rect2((vp.x - 800.0) * 0.5, (vp.y - 470.0) * 0.5, 800.0, 470.0)


func _build_rects() -> void:
	shop_rects.clear()
	var sids := ["can", "greenhouse", "yard", "fence"]
	for i in sids.size():
		shop_rects.append({
			"rect": Rect2(PAD_L, SHOP_TOP + float(i) * (SHOP_H + SHOP_GAP), CONTENT_W, SHOP_H),
			"id": sids[i],
		})
	order_rects.clear()
	for k in 2:
		order_rects.append({
			"rect": Rect2(PAD_L, 246.0 + float(k) * 56.0, CONTENT_W, 50.0),
			"idx": k,
		})
	_build_zoom_rects()


func _road_tool_box() -> Rect2:
	var vp: Vector2 = _vp()
	return Rect2(vp.x - 340.0, vp.y - 226.0, 300.0, 86.0)


func _build_zoom_rects() -> void:
	var zb: Rect2 = _zoom_box()
	zoom_rects.clear()
	var zids := ["zoom_out", "zoom_reset", "zoom_in"]
	for i in 3:
		zoom_rects.append({
			"rect": Rect2(zb.position.x + 20.0 + float(i) * 90.0, zb.position.y + 12.0, 76.0, 62.0),
			"id": zids[i],
		})
	var rb: Rect2 = _road_tool_box()
	road_rects.clear()
	var rids := ["road_paint", "road_erase", "road_done"]
	for i in 3:
		road_rects.append({
			"rect": Rect2(rb.position.x + 20.0 + float(i) * 90.0, rb.position.y + 12.0, 76.0, 62.0),
			"id": rids[i],
		})


func hit_road_tool(pos: Vector2) -> String:
	if road_rects.is_empty():
		_build_zoom_rects()
	for b in road_rects:
		if (b.rect as Rect2).has_point(pos):
			return String(b.id)
	return ""


func _ensure_layout() -> void:
	if sim == null:
		return
	if font == null:
		font = CN_FONT
	if shop_rects.is_empty():
		_build_rects()
	_build_zoom_rects()
	if crop_rects.size() != (sim.CROPS as Array).size():
		crop_rects.clear()
		for i in (sim.CROPS as Array).size():
			crop_rects.append({
				"rect": Rect2(30.0, ROWS_TOP + float(i) * ROW_H, 352.0, ROW_BOX_H),
				"idx": i,
			})
	# 背包行按当前库存重建
	bag_rects.clear()
	var items: Array = sim.bag_items()
	for i in mini(items.size(), 3):
		var y: float = BAG_TOP + float(i) * BAG_ROW_H
		bag_rects.append({
			"rect": Rect2(30.0, y, 352.0, 32.0),
			"id": String(items[i].id),
			"deliver": Rect2(232.0, y + 3.0, 62.0, 26.0),
			"sell": Rect2(300.0, y + 3.0, 62.0, 26.0),
		})


func hit_account(pos: Vector2) -> bool:
	return ACCOUNT_BTN.has_point(pos)


func hit_zoom(pos: Vector2) -> String:
	if zoom_rects.is_empty():
		_build_rects()
	for b in zoom_rects:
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
		_build_rects()
	for s in shop_rects:
		if (s.rect as Rect2).has_point(pos):
			return String(s.id)
	return ""


func hit_order(pos: Vector2) -> int:
	if order_rects.is_empty():
		_build_rects()
	for o in order_rects:
		if (o.rect as Rect2).has_point(pos):
			return int(o.idx)
	return -1


func hit_bag(pos: Vector2) -> Dictionary:
	_ensure_layout()
	for b in bag_rects:
		if (b.deliver as Rect2).has_point(pos):
			return {"id": String(b.id), "action": "deliver"}
		if (b.sell as Rect2).has_point(pos):
			return {"id": String(b.id), "action": "sell"}
	return {}


func show_dialog(title: String, body: String, buttons: Array) -> void:
	## buttons: [{"id": "...", "label": "..."}]
	var out: Array = []
	var n: int = buttons.size()
	var bw: float = 240.0
	var gap: float = 32.0
	var total: float = float(n) * bw + float(max(0, n - 1)) * gap
	var dbox: Rect2 = _dialog_box()
	var x0: float = dbox.position.x + (dbox.size.x - total) * 0.5
	for i in n:
		var b: Dictionary = buttons[i]
		out.append({
			"id": String(b.id),
			"label": String(b.label),
			"rect": Rect2(x0 + float(i) * (bw + gap), dbox.position.y + 196.0, bw, 62.0),
		})
	dialog = {"title": title, "body": body, "buttons": out}


func hide_dialog() -> void:
	dialog = {}


func hit_dialog(pos: Vector2) -> String:
	if dialog.is_empty():
		return ""
	for b in (dialog.get("buttons", []) as Array):
		if (b.rect as Rect2).has_point(pos):
			return String(b.id)
	return ""


func _overlay_buttons() -> Array:
	var out: Array = []
	if sim == null or sim.result == "" or sim.result_ack:
		return out
	var obox: Rect2 = _overlay_box()
	var cx: float = obox.position.x + obox.size.x * 0.5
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

	draw_rect(PANEL, Color(0.075, 0.105, 0.085, 0.94))
	draw_rect(PANEL, Color("#2d3d31"), false, 2.0)
	draw_rect(Rect2(PANEL.position, Vector2(6.0, PANEL.size.y)), Color("#3d5a43"))

	_text(PAD_L, 50.0, "秘密花园", 26, Color("#e8f4da"))
	var logged: bool = main != null and main.cloud != null and main.cloud.is_logged_in()
	draw_rect(ACCOUNT_BTN, Color("#3f804d") if logged else Color("#243c2c"))
	draw_rect(ACCOUNT_BTN, Color("#8fdc5a") if logged else Color("#4f6e58"), false, 2.0)
	_center_text(ACCOUNT_BTN, "账号 ›", 15, Color("#ffffff"))
	draw_rect(Rect2(ACCOUNT_BTN.position.x, ACCOUNT_BTN.end.y + 3.0, ACCOUNT_BTN.size.x, 3.0),
		Color("#8fdc5a") if sim.sync_status == "已同步" else (Color("#f2c94c") if "待同步" in sim.sync_status else Color("#4f6e58")))
	_text(160.0, 50.0, "第 %d 年" % sim.year(), 15, Color("#b9cbb8"))
	_text(PAD_L - 2.0, 100.0, "第 %d 周" % sim.week_number(), 48, Color("#ffffff"))
	var season: String = sim.season_name()
	var scol: Color = SEASON_COLORS[season]
	_text_right(PAD_R, 100.0, String(SEASON_CN[season]), 24, scol)

	var bar := Rect2(PAD_L, 138.0, CONTENT_W, 12.0)
	draw_rect(bar, Color("#0d1510"))
	draw_rect(Rect2(bar.position, Vector2(CONTENT_W * sim.season_progress(), 12.0)), scol)
	for k in 2:
		draw_rect(Rect2(PAD_L + CONTENT_W * float(k + 1) / 3.0 - 1.0, 138.0, 2.0, 12.0), Color(0, 0, 0, 0.45))
	draw_rect(bar, Color("#3a5242"), false, 2.0)
	_text(PAD_L, 168.0, "第 %d/%d 天  ·  离收单还有 %d 天" % [int(sim.season_day()) + 1, sim.DAYS_PER_SEASON, sim.week_days_left()], 14, Color("#9db3a2"))
	var short_sync := "本地"
	if sim.sync_status == "已同步":
		short_sync = "已同步"
	elif sim.sync_status == "同步中":
		short_sync = "同步中"
	elif "待同步" in sim.sync_status or "冲突" in sim.sync_status:
		short_sync = "待同步"
	_text_right(PAD_R, 168.0, "同步：" + short_sync, 11,
		Color("#8fdc5a") if short_sync == "已同步" else (Color("#f2c94c") if short_sync == "待同步" else Color("#8aa892")))

	draw_circle(Vector2(PAD_L + 9.0, 197.0), 9.0, Color("#b8842a"))
	draw_circle(Vector2(PAD_L + 9.0, 197.0), 7.0, Color("#f2c24a"))
	draw_circle(Vector2(PAD_L + 6.5, 194.5), 2.0, Color("#fff0b8"))
	_text(PAD_L + 24.0, 204.0, "%d" % sim.coins, 20, Color("#ffe08a"))
	_text(PAD_L + 62.0, 203.0, "金币", 13, Color("#c8b484"))
	for k in sim.START_HEARTS:
		var hc: Color = Color("#ff6b6b") if k < sim.hearts else Color("#3b4a3f")
		_text(PAD_L + 124.0 + float(k) * 23.0, 204.0, "♥", 19, hc)
	_text_right(PAD_R, 204.0, "分数 %d" % sim.score, 15, Color("#b9cbb8"))

	draw_rect(Rect2(PAD_L, 214.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 234.0, "集市订单", 16, Color("#9fc4a8"))
	if not (sim.orders as Array).is_empty():
		_text_right(PAD_R, 234.0, "还有 %d 天收单" % sim.week_days_left(), 13, Color("#6f8a76"))
	_draw_orders()
	_text(PAD_L, 368.0, sim.next_hint(), 13, Color("#ffe08a"))

	draw_rect(Rect2(PAD_L, 384.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 402.0, "背包 / 仓库", 16, Color("#9fc4a8"))
	_text_right(PAD_R, 402.0, "点订单交付 · 点卖出换钱", 12, Color("#5f7568"))
	_draw_bag()

	draw_rect(Rect2(PAD_L, 528.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 546.0, "种子", 16, Color("#9fc4a8"))
	_text_right(PAD_R, 546.0, "点击选择 · 单价", 12, Color("#5f7568"))
	_draw_crop_rows()

	draw_rect(Rect2(PAD_L, 766.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 784.0, "村舍商店 · 庭院升级", 16, Color("#9fc4a8"))
	_draw_shop()

	draw_rect(Rect2(PAD_L, 978.0, CONTENT_W, 2.0), Color("#2c4033"))
	_text(PAD_L, 996.0, "日志", 14, Color("#7f9a85"))
	_text_right(PAD_R, 996.0, "图鉴 %d/%d · 魅力 %d" % [sim.discovered_crops.size(), (sim.CROPS as Array).size(), sim.charm], 12, Color("#8aa892"))
	_draw_journal()

	_draw_zoom_box()
	_draw_road_tool()
	_draw_overlay()
	_draw_dialog()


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
		var r: Rect2 = order_rects[k].rect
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


func _draw_bag() -> void:
	var items: Array = sim.bag_items()
	if items.is_empty():
		_text(PAD_L, 438.0, "背包空空的，去菜地收获吧。", 14, Color("#7f9488"))
		return
	for i in mini(items.size(), 3):
		var b: Dictionary = bag_rects[i]
		var it: Dictionary = items[i]
		var r: Rect2 = b.rect
		draw_rect(r, Color("#17271d"))
		draw_rect(r, Color("#2c4436"), false, 1.0)
		var col: Color = Color(String(it.get("color", "#cccccc")))
		draw_rect(Rect2(r.position.x + 10.0, r.position.y + 8.0, 15.0, 15.0), col)
		draw_rect(Rect2(r.position.x + 10.0, r.position.y + 8.0, 15.0, 15.0), Color("#18241c"), false, 2.0)
		_text(r.position.x + 32.0, r.position.y + 22.0, "%s ×%d" % [String(it.name), int(it.count)], 16, Color("#ffffff"))
		var dr: Rect2 = b.deliver
		var wanted: bool = bool(it.wanted)
		draw_rect(dr, Color("#2f6a40") if wanted else Color("#1d3024"))
		draw_rect(dr, Color("#5ba46c") if wanted else Color("#364d3c"), false, 1.0)
		_center_text(dr, "交付", 14, Color("#ffffff") if wanted else Color("#728b79"))
		var sr: Rect2 = b.sell
		draw_rect(sr, Color("#5a4a22"))
		draw_rect(sr, Color("#8a7137"), false, 1.0)
		_center_text(sr, "卖出", 14, Color("#ffe9a8"))


func _draw_crop_rows() -> void:
	var season: String = sim.season_name()
	var y: float = ROWS_TOP
	for i in (sim.CROPS as Array).size():
		var c: Dictionary = sim.CROPS[i]
		var in_season: bool = (c.seasons as Array).has(season)
		if sim.selected_crop == i:
			draw_rect(Rect2(30.0, y, 352.0, ROW_BOX_H), Color("#264631"))
			draw_rect(Rect2(30.0, y, 4.0, ROW_BOX_H), Color("#8fdc5a"))
		var sw := Rect2(46.0, y + 6.0, 15.0, 15.0)
		draw_rect(sw, Color(String(c.color)))
		draw_rect(sw, Color("#18241c"), false, 2.0)
		if not in_season:
			draw_rect(sw, Color(0.08, 0.11, 0.09, 0.55))
		var name_col := Color("#ffffff") if in_season else Color("#7f8f85")
		_text(70.0, y + 20.0, String(c.name), 16, name_col)
		var counts: Dictionary = sim.crop_counts(i)
		var right := "%d 金" % int(c.seed)
		var rcol := Color("#d8c48a") if in_season else Color("#6f8076")
		if int(counts.ripe) > 0:
			right += " · 熟 %d" % int(counts.ripe)
			rcol = Color("#ffd24a")
		elif int(counts.growing) > 0:
			right += " · ×%d" % int(counts.growing)
			rcol = Color("#8fdc5a") if in_season else Color("#6f8076")
		_text_right(PAD_R, y + 20.0, right, 13, rcol)
		y += ROW_H


func _draw_shop() -> void:
	for s in shop_rects:
		var r: Rect2 = s.rect
		var which: String = s.id
		var title := ""
		var note := ""
		var right := ""
		var right_col := Color("#ffe08a")
		var bg := Color("#1b2a20")
		var border := Color("#44584a")
		if which == "can" or which == "greenhouse":
			var owned: bool = bool(sim.upgrades.get(which, false))
			var cost: int = sim.COST_CAN if which == "can" else sim.COST_GREENHOUSE
			title = "洒水壶 II" if which == "can" else "温室"
			note = "每天自动浇水" if which == "can" else "过季也能种"
			bg = Color("#182b1f") if owned else bg
			right = "已购买" if owned else "%d 金" % cost
			right_col = Color("#8fdc5a") if owned else (Color("#ffe08a") if sim.coins >= cost else Color("#8a7a55"))
		elif which == "yard":
			var nxt: Dictionary = sim.next_yard_spec()
			var spec: Dictionary = sim.yard_spec()
			title = "庭院 Lv.%d · %s" % [sim.yard_level, String(spec.name)]
			note = "已开垦 %d/%d 格 · 按住物件可拖动" % [sim.plots.size(), sim.MAX_PLOTS]
			bg = Color("#1d3324")
			border = Color("#4f8a5c")
			if nxt.is_empty():
				right = "已满级"
				right_col = Color("#8fdc5a")
			else:
				right = "扩到 Lv.%d · %d金" % [sim.yard_level + 1, int(nxt.cost)]
				right_col = Color("#ffe08a") if sim.coins >= int(nxt.cost) else Color("#8a7a55")
		else:
			title = "道路规划 · 自由铺路"
			note = "任意划分道路 · 围栏入口预留"
			bg = Color("#1c2a30")
			border = Color("#4a6a78")
			right = "规划 ›"
			right_col = Color("#9ad1f0")
		draw_rect(r, bg)
		draw_rect(r, border, false, 2.0)
		_text(r.position.x + 12.0, r.position.y + 26.0, title, 16, Color("#ffffff"))
		_text(r.position.x + 12.0, r.position.y + 37.0, note, 11, Color("#8aa892"))
		_text_right(r.end.x - 10.0, r.position.y + 26.0, right, 14, right_col)


func _draw_journal() -> void:
	var lines: Array = sim.log_lines
	var ly := 1014.0
	if lines.is_empty():
		_text(PAD_L, ly, "还没有记录，去菜地看看吧。", 13, Color("#7f9488"))
		return
	var start: int = max(0, lines.size() - 2)
	for k in range(start, lines.size()):
		_text(PAD_L, ly, String(lines[k]), 12, Color("#a8c0ad"))
		ly += 18.0


func _draw_zoom_box() -> void:
	## 像素风木牌缩放控件：木框 + 像素图标（缩小 / 全景 / 放大），无文字比例
	var zb: Rect2 = _zoom_box()
	# 木牌底：深色描边 + 木色 + 高光/暗边 + 四角钉
	draw_rect(zb.grow(3.0), Color("#1d140c"))
	draw_rect(zb, Color("#6b4226"))
	draw_rect(Rect2(zb.position.x, zb.position.y, zb.size.x, 4.0), Color("#8a5a34"))
	draw_rect(Rect2(zb.position.x, zb.position.y + 4.0, zb.size.x, 3.0), Color("#7d4e2c"))
	draw_rect(Rect2(zb.position.x, zb.end.y - 5.0, zb.size.x, 5.0), Color("#4e2f1a"))
	for nail in [zb.position + Vector2(8.0, 8.0), Vector2(zb.end.x - 12.0, zb.position.y + 8.0),
			Vector2(zb.position.x + 8.0, zb.end.y - 12.0), zb.end - Vector2(12.0, 12.0)]:
		draw_rect(Rect2(nail.x, nail.y, 5.0, 5.0), Color("#2a1b10"))
		draw_rect(Rect2(nail.x + 1.0, nail.y + 1.0, 3.0, 3.0), Color("#d9a85a"))
	for b in zoom_rects:
		var r: Rect2 = b.rect
		# 木按钮：描边 + 木面 + 顶部亮条 + 底部暗条
		draw_rect(r.grow(2.0), Color("#1d140c"))
		draw_rect(r, Color("#9a6338"))
		draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, r.size.x - 6.0, 3.0), Color("#c38b52"))
		draw_rect(Rect2(r.position.x + 3.0, r.end.y - 8.0, r.size.x - 6.0, 5.0), Color("#6e4526"))
		draw_rect(Rect2(r.position.x + 3.0, r.position.y + 6.0, 3.0, r.size.y - 14.0), Color("#b07a46"))
		var c: Vector2 = r.get_center()
		match String(b.id):
			"zoom_in", "zoom_out":
				# 像素放大镜：镜圈 + 镜柄 + 加/减号
				_pixel_magnifier(c + Vector2(-3.0, -3.0), 17.0, Color("#ffe6b0"))
				var bar := Color("#fff4d6")
				if String(b.id) == "zoom_in":
					draw_rect(Rect2(c.x - 13.0, c.y - 6.0, 20.0, 5.0), bar)
					draw_rect(Rect2(c.x - 5.0, c.y - 14.0, 5.0, 20.0), bar)
				else:
					draw_rect(Rect2(c.x - 13.0, c.y - 6.0, 20.0, 5.0), bar)
			"zoom_reset":
				# 像素全景：四角取景框 + 中心点
				var col := Color("#ffe6b0")
				var bw := 9.0
				var th := 5.0
				var hx0: float = c.x - 19.0
				var hx1: float = c.x + 19.0
				var hy0: float = c.y - 16.0
				var hy1: float = c.y + 16.0
				draw_rect(Rect2(hx0, hy0, bw, th), col)
				draw_rect(Rect2(hx0, hy0, th, bw), col)
				draw_rect(Rect2(hx1 - bw, hy0, bw, th), col)
				draw_rect(Rect2(hx1 - th, hy0, th, bw), col)
				draw_rect(Rect2(hx0, hy1 - th, bw, th), col)
				draw_rect(Rect2(hx0, hy1 - bw, th, bw), col)
				draw_rect(Rect2(hx1 - bw, hy1 - th, bw, th), col)
				draw_rect(Rect2(hx1 - th, hy1 - bw, th, bw), col)
				draw_rect(Rect2(c.x - 4.0, c.y - 4.0, 8.0, 8.0), col)


func _draw_road_tool() -> void:
	## 道路规划模式：像素木牌工具条（铺路 / 铲路 / 完成）
	if main == null or String(main.road_edit_mode) == "":
		return
	var rb: Rect2 = _road_tool_box()
	draw_rect(rb.grow(3.0), Color("#1d140c"))
	draw_rect(rb, Color("#6b4226"))
	draw_rect(Rect2(rb.position.x, rb.position.y, rb.size.x, 4.0), Color("#8a5a34"))
	draw_rect(Rect2(rb.position.x, rb.end.y - 5.0, rb.size.x, 5.0), Color("#4e2f1a"))
	for nail in [rb.position + Vector2(8.0, 8.0), Vector2(rb.end.x - 12.0, rb.position.y + 8.0),
			Vector2(rb.position.x + 8.0, rb.end.y - 12.0), rb.end - Vector2(12.0, 12.0)]:
		draw_rect(Rect2(nail.x, nail.y, 5.0, 5.0), Color("#2a1b10"))
		draw_rect(Rect2(nail.x + 1.0, nail.y + 1.0, 3.0, 3.0), Color("#d9a85a"))
	var mode: String = String(main.road_edit_mode)
	for b in road_rects:
		var r: Rect2 = b.rect
		var id: String = String(b.id)
		var active: bool = (id == "road_paint" and mode == "paint") or (id == "road_erase" and mode == "erase")
		draw_rect(r.grow(2.0), Color("#1d140c"))
		draw_rect(r, Color("#4f8a4a") if active else Color("#9a6338"))
		draw_rect(Rect2(r.position.x + 3.0, r.position.y + 3.0, r.size.x - 6.0, 3.0),
			Color("#8fdc5a") if active else Color("#c38b52"))
		draw_rect(Rect2(r.position.x + 3.0, r.end.y - 8.0, r.size.x - 6.0, 5.0),
			Color("#33662f") if active else Color("#6e4526"))
		var c: Vector2 = r.get_center()
		match id:
			"road_paint":
				# 像素土路方块 + 加号
				draw_rect(Rect2(c.x - 14.0, c.y - 12.0, 28.0, 24.0), Color("#4a321c"))
				draw_rect(Rect2(c.x - 12.0, c.y - 10.0, 24.0, 20.0), Color("#eec476"))
				draw_rect(Rect2(c.x - 6.0, c.y - 14.0, 12.0, 5.0), Color("#fff4d6"))
				draw_rect(Rect2(c.x - 2.5, c.y - 7.0, 5.0, 14.0), Color("#fff4d6"))
			"road_erase":
				# 像素铲子
				draw_rect(Rect2(c.x - 3.0, c.y - 16.0, 6.0, 19.0), Color("#7b4a26"))
				draw_rect(Rect2(c.x - 9.0, c.y - 19.0, 18.0, 6.0), Color("#c99a5a"))
				draw_rect(Rect2(c.x - 10.0, c.y + 2.0, 20.0, 14.0), Color("#3b3a38"))
				draw_rect(Rect2(c.x - 8.0, c.y + 4.0, 16.0, 10.0), Color("#b8c4cc"))
			"road_done":
				# 像素绿色对勾
				draw_rect(Rect2(c.x - 16.0, c.y - 2.0, 9.0, 7.0), Color("#d8ffae"))
				draw_rect(Rect2(c.x - 9.0, c.y + 4.0, 8.0, 7.0), Color("#d8ffae"))
				draw_rect(Rect2(c.x - 3.0, c.y - 6.0, 8.0, 7.0), Color("#d8ffae"))
				draw_rect(Rect2(c.x + 3.0, c.y - 14.0, 9.0, 8.0), Color("#d8ffae"))
				draw_rect(Rect2(c.x + 10.0, c.y - 18.0, 9.0, 7.0), Color("#d8ffae"))


func _pixel_magnifier(c: Vector2, rad: float, col: Color) -> void:
	## 硬边像素放大镜，避免系统 UI 字体感
	var u := 4.0
	var n: int = int(rad / u)
	for i in range(-n, n):
		for j in range(-n, n):
			var d: float = sqrt(float(i * i + j * j)) * u
			if d <= rad and d >= rad - 5.0:
				draw_rect(Rect2(c.x + float(i) * u, c.y + float(j) * u, u, u), col)
	draw_rect(Rect2(c.x + rad * 0.62, c.y + rad * 0.92 - 2.0, 5.0, 14.0), Color("#1d140c"))
	draw_rect(Rect2(c.x + rad * 0.72, c.y + rad * 0.92 - 1.0, 3.0, 11.0), Color("#ffe6b0"))


func _draw_dialog() -> void:
	if dialog.is_empty():
		return
	var vp: Vector2 = _vp()
	var dbox: Rect2 = _dialog_box()
	draw_rect(Rect2(0.0, 0.0, vp.x, vp.y), Color(0.02, 0.03, 0.025, 0.52))
	draw_rect(Rect2(dbox.position + Vector2(8.0, 10.0), dbox.size), Color(0, 0, 0, 0.35))
	draw_rect(dbox, Color("#14241b"))
	draw_rect(dbox, Color("#c9a24a"), false, 4.0)
	_centered_in(dbox, String(dialog.title), 34, dbox.position.y + 82.0, Color("#ffe08a"))
	_centered_in(dbox, String(dialog.body), 20, dbox.position.y + 136.0, Color("#d6e4d2"))
	for b in (dialog.buttons as Array):
		var r: Rect2 = b.rect
		draw_rect(r, Color("#3f804d") if String(b.id) in ["enter", "yes", "stay", "place"] else Color("#243c2c"))
		draw_rect(r, Color("#6fa97c") if String(b.id) in ["enter", "yes", "stay", "place"] else Color("#4f6e58"), false, 2.0)
		_center_text(r, String(b.label), 22, Color("#ffffff"))


func _draw_overlay() -> void:
	if sim.result == "" or sim.result_ack:
		return
	var vp: Vector2 = _vp()
	var obox: Rect2 = _overlay_box()
	var win: bool = sim.result == "won"
	draw_rect(Rect2(0.0, 0.0, vp.x, vp.y), Color(0.02, 0.03, 0.025, 0.62))
	draw_rect(Rect2(obox.position + Vector2(8.0, 10.0), obox.size), Color(0, 0, 0, 0.35))
	draw_rect(obox, Color("#122119"))
	draw_rect(obox, Color("#c9a24a") if win else Color("#7c4a42"), false, 4.0)
	var title := "丰收的一年！" if win else "花园荒废了"
	var sub := "村民们为你的收成欢呼。" if win else "错过了太多订单，集市不再等你了。"
	_centered_in(obox, title, 42, obox.position.y + 92.0, Color("#ffe08a") if win else Color("#f0a090"))
	_centered_in(obox, sub, 20, obox.position.y + 136.0, Color("#c8d8cc"))
	var lines := [
		"第 %d 年 · 第 %d 周 · %s季" % [sim.year(), sim.week_number(), String(SEASON_CN[sim.season_name()])],
		"完成订单：%d" % sim.orders_done,
		"最终得分：%d  ·  金币：%d" % [sim.score, sim.coins],
	]
	var yy := obox.position.y + 196.0
	for ln in lines:
		_centered_in(obox, String(ln), 22, yy, Color("#e9f4dc"))
		yy += 38.0
	var tip := "可以继续经营，也可以重新开园。"
	if not win:
		tip = "剩余爱心：%d/%d。记得在周末前交付订单。" % [sim.hearts, sim.START_HEARTS]
	_centered_in(obox, tip, 17, yy + 22.0, Color("#8aa892"))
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
