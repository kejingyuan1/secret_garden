extends Control
## 账号与云同步界面（全中文）：登录 / 注册 / 离线游玩 / 邻里只读预览。
## 风格沿用 HUD 的深绿木框 + 金边 + Noto Sans SC，不破坏田园像素基调。

const CN_FONT := preload("res://assets/fonts/NotoSansSC-Regular.otf")

var main
var mode: String = "login"        # login | account | directory
var status_text: String = ""
var status_error: bool = false
var panel: PanelContainer
var content: VBoxContainer
var status_label: Label


func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func open(new_mode: String = "") -> void:
	if new_mode != "":
		mode = new_mode
	elif main != null and main.cloud != null and main.cloud.is_logged_in():
		mode = "account"
	else:
		mode = "login"
	status_text = ""
	status_error = false
	visible = true
	_rebuild()


func close() -> void:
	visible = false


func set_status(text: String, is_error: bool = false) -> void:
	status_text = text
	status_error = is_error
	if status_label != null and is_instance_valid(status_label):
		status_label.text = text
		status_label.add_theme_color_override("font_color", Color("#ff9a8a") if is_error else Color("#a8f0a0"))


func _box_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(3)
	sb.border_color = border
	sb.set_content_margin_all(14)
	return sb


func _make_button(text: String, cb: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 46.0)
	b.add_theme_font_override("font", CN_FONT)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color("#ffffff") if primary else Color("#e6f0dc"))
	b.add_theme_stylebox_override("normal", _box_style(Color("#3f804d") if primary else Color("#243c2c"), Color("#6fa97c") if primary else Color("#4f6e58")))
	b.add_theme_stylebox_override("hover", _box_style(Color("#4f9a5f") if primary else Color("#2f4b38"), Color("#8fdc5a")))
	b.add_theme_stylebox_override("pressed", _box_style(Color("#2f6a40"), Color("#8fdc5a")))
	b.pressed.connect(cb)
	return b


func _make_input(placeholder: String, secret: bool = false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.custom_minimum_size = Vector2(0.0, 44.0)
	e.add_theme_font_override("font", CN_FONT)
	e.add_theme_font_size_override("font_size", 17)
	e.add_theme_stylebox_override("normal", _box_style(Color("#0f1c14"), Color("#3a5642")))
	e.add_theme_stylebox_override("focus", _box_style(Color("#14261a"), Color("#8fdc5a")))
	return e


func _make_label(text: String, size: int = 18, col := Color("#e8f4da")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", CN_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.025, 0.72)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var box := PanelContainer.new()
	box.position = Vector2((vp.x - 760.0) * 0.5, (vp.y - 520.0) * 0.5)
	box.custom_minimum_size = Vector2(760.0, 520.0)
	box.add_theme_stylebox_override("panel", _box_style(Color("#14241b"), Color("#c9a24a")))
	add_child(box)
	panel = box

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	box.add_child(content)

	content.add_child(_make_label("秘密花园 · 账号与云同步", 28, Color("#ffe08a")))
	status_label = _make_label(status_text, 15, Color("#ff9a8a") if status_error else Color("#a8f0a0"))
	content.add_child(status_label)
	var sep := HSeparator.new()
	content.add_child(sep)

	match mode:
		"login":
			_build_login()
		"account":
			_build_account()
		"directory":
			_build_directory()

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var back := _make_button("返回花园", Callable(self, "_on_back"))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(back)
	if mode == "directory":
		var to_acc := _make_button("账号主页", Callable(self, "_open_account"))
		to_acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(to_acc)
	content.add_child(row)


func _build_login() -> void:
	var srv := _make_input("服务器地址（电脑本机默认 http://127.0.0.1:9876）")
	srv.text = main.cloud.endpoint if main != null and main.cloud != null else "http://127.0.0.1:9876"
	var u := _make_input("账号（2~24 位中文 / 字母 / 数字）")
	var p := _make_input("密码（至少 4 位）", true)
	var n := _make_input("昵称（注册时用，可留空）")
	for e in [srv, u, p, n]:
		content.add_child(e)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	var login_btn := _make_button("登录", Callable(self, "_on_login").bind(srv, u, p), true)
	login_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reg_btn := _make_button("注册", Callable(self, "_on_register").bind(srv, u, p, n))
	reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(login_btn)
	row1.add_child(reg_btn)
	content.add_child(row1)
	content.add_child(_make_button("离线游玩（保留本地存档）", Callable(self, "_on_offline").bind(srv)))
	content.add_child(_make_label("手机连接电脑服务端时，填电脑局域网地址并在启动服务端时指定 --host 0.0.0.0。", 13, Color("#8aa892")))


func _build_account() -> void:
	var cloud = main.cloud
	content.add_child(_make_label("当前账号：%s（%s）" % [cloud.display_name, cloud.player_id], 19, Color("#ffe08a")))
	content.add_child(_make_label("同步状态：%s" % main.sim.sync_status, 16, Color("#a8f0a0")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var dir_btn := _make_button("邻里庭院", Callable(self, "_open_directory"), true)
	dir_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sync_btn := _make_button("立即同步", Callable(self, "_on_sync_now"))
	sync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(dir_btn)
	row.add_child(sync_btn)
	content.add_child(row)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	var switch_btn := _make_button("切换账号", Callable(self, "_on_switch"))
	switch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var logout_btn := _make_button("退出登录", Callable(self, "_on_logout"))
	logout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(switch_btn)
	row2.add_child(logout_btn)
	content.add_child(row2)


func _build_directory() -> void:
	content.add_child(_make_label("邻里庭院（只读预览）", 20, Color("#ffe08a")))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 300.0)
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	main.cloud.list_directory(Callable(self, "_on_directory_loaded").bind(list))


func _on_directory_loaded(code: int, body: Dictionary, list: VBoxContainer) -> void:
	if not visible or not is_instance_valid(list):
		return
	if code != 200:
		set_status("读取邻里列表失败：%s" % String(body.get("error", "网络错误")), true)
		return
	var players: Array = body.get("players", [])
	for p in players:
		var pid: String = String(p.get("player_id", ""))
		if pid == main.cloud.player_id:
			continue
		var row := HBoxContainer.new()
		var info := _make_label("%s · 地块 %s" % [String(p.get("display_name", "")), String(p.get("home_parcel", [0, 0]))], 16)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		row.add_child(_make_button("访问", Callable(self, "_on_visit").bind(pid)))
		list.add_child(row)
	if list.get_child_count() == 0:
		list.add_child(_make_label("还没有其他园主注册，注册一位邻居即可互访。", 14, Color("#8aa892")))


func _apply_endpoint(srv: LineEdit) -> void:
	var ep: String = srv.text.strip_edges().trim_suffix("/")
	if ep == "":
		ep = main.cloud.DEFAULT_ENDPOINT
	main.cloud.endpoint = ep
	# 记住地址，下次打开仍指向同一服务端
	var auth: Dictionary = SaveBackend.load_auth()
	auth["endpoint"] = ep
	SaveBackend.save_auth(auth)


func _on_login(srv: LineEdit, u: LineEdit, p: LineEdit) -> void:
	var username: String = u.text.strip_edges().to_lower()
	var password: String = p.text
	if username == "" or password == "":
		set_status("请填写账号和密码。", true)
		return
	_apply_endpoint(srv)
	set_status("正在登录…")
	main.cloud.login(username, password, Callable(main, "_on_auth_response"))


func _on_register(srv: LineEdit, u: LineEdit, p: LineEdit, n: LineEdit) -> void:
	var username: String = u.text.strip_edges().to_lower()
	var password: String = p.text
	var display: String = n.text.strip_edges()
	if username == "" or password == "":
		set_status("请填写账号和密码。", true)
		return
	_apply_endpoint(srv)
	set_status("正在注册…")
	main.cloud.register(username, password, display, Callable(main, "_on_auth_response"))


func _on_offline(srv: LineEdit) -> void:
	_apply_endpoint(srv)
	main.auth_offline()
	close()


func _on_back() -> void:
	close()


func _open_account() -> void:
	open("account")


func _open_directory() -> void:
	open("directory")


func _on_sync_now() -> void:
	main.sim.save_game()
	set_status("已发起同步：%s" % main.sim.sync_status)


func _on_switch() -> void:
	main.auth_logout()
	open("login")


func _on_logout() -> void:
	main.auth_logout()
	close()


func _on_visit(pid: String) -> void:
	set_status("正在读取 %s 的庭院…" % pid)
	main.cloud.fetch_parcel(pid, Callable(self, "_on_parcel_loaded"))


func _on_parcel_loaded(code: int, body: Dictionary) -> void:
	if code != 200:
		set_status("读取庭院失败：%s" % String(body.get("error", "网络错误")), true)
		return
	var name: String = String(body.get("display_name", "邻居"))
	var parcels: Array = body.get("world", {}).get("parcels", [])
	var items := 0
	var roads := 0
	if not parcels.is_empty():
		items = (parcels[0] as Dictionary).get("items", []).size()
		roads = (parcels[0] as Dictionary).get("roads", []).size()
	set_status("访问 %s 的庭院（只读）：等级 Lv.%d · 物件 %d · 道路 %d" % [name, int(body.get("yard_level", 1)), items, roads])
