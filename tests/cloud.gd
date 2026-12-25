extends SceneTree
## 云端账号与同步端到端测试（需服务端运行，默认 http://127.0.0.1:9877）。
## 覆盖：注册/登录、多账号隔离、双写与状态还原、乐观锁 409、访客只读预览。

var _done: bool = false
var _code: int = 0
var _body: Dictionary = {}
var endpoint: String = "http://127.0.0.1:9877"


func _init() -> void:
	call_deferred("_run")


func _capture(code: int, body: Dictionary) -> void:
	_code = code
	_body = body
	_done = true


func _call(cb: Callable) -> void:
	_done = false
	_code = 0
	_body = {}
	cb.call()
	var guard := 0
	while not _done and guard < 900:
		await process_frame
		guard += 1
	assert(_done)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--endpoint="):
			endpoint = a.substr(11)
	get_root().size = Vector2i(1920, 1080)
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.no_save = true
	main.sim.save_path = ""
	var cloud = main.cloud
	var sim = main.sim
	var cap := Callable(self, "_capture")
	cloud.endpoint = endpoint
	var stamp: String = str(Time.get_ticks_msec())

	# [1] 注册两个账号
	await _call(Callable(cloud, "register").bind("qa_" + stamp, "pw1234", "园主甲", cap))
	assert(_code == 201 and String(_body.get("token", "")) != "")
	var tok_a: String = String(_body.token)
	var pid_a: String = String(_body.player.player_id)
	await _call(Callable(cloud, "register").bind("qb_" + stamp, "pw5678", "园主乙", cap))
	assert(_code == 201 and String(_body.get("token", "")) != "")
	var tok_b: String = String(_body.token)
	var pid_b: String = String(_body.player.player_id)
	print("[1] register A=", pid_a, " B=", pid_b)
	assert(pid_a != pid_b)

	# [2] 账号 A 上传完整状态
	cloud.configure(endpoint, tok_a, pid_a, "园主甲")
	sim.cloud_enabled = true
	sim.player.player_id = pid_a
	sim.player.revision = 1
	sim.coins = 66
	await _call(Callable(cloud, "save_state").bind(pid_a, sim.to_dict(), cap))
	assert(_code == 200 and int(_body.get("revision", 0)) == 2)
	print("[2] PUT state rev=", _body.revision)

	# [3] 账号 A 拉取还原，账号 B 越权读取被拒
	await _call(Callable(cloud, "fetch_state").bind(pid_a, cap))
	assert(_code == 200 and int(_body.get("coins", 0)) == 66 and int(_body.get("player", {}).revision) == 2)
	cloud.configure(endpoint, tok_b, pid_b, "园主乙")
	await _call(Callable(cloud, "fetch_state").bind(pid_a, cap))
	assert(_code == 403)
	await _call(Callable(cloud, "fetch_parcel").bind(pid_a, cap))
	assert(_code == 200 and bool(_body.readonly) and String(_body.owner_id) == pid_a)
	print("[3] A fetch ok, B state 403, B parcel readonly ok")

	# [4] 客户端 apply_cloud_state 还原玩法字段
	var state: Dictionary = sim.to_dict()
	state["coins"] = 88
	state["charm"] = 7
	state["player"]["player_id"] = pid_a
	state["player"]["revision"] = 3
	var restored: bool = sim.apply_cloud_state(state)
	assert(restored and sim.coins == 88 and sim.charm == 7 and sim.sync_status == "已同步")
	print("[4] apply_cloud_state coins=", sim.coins, " charm=", sim.charm)

	# [5] 乐观锁：使用旧 revision 再 PUT 应返回 409
	cloud.configure(endpoint, tok_a, pid_a, "园主甲")
	sim.player.player_id = pid_a
	sim.player.revision = 1
	await _call(Callable(cloud, "save_state").bind(pid_a, sim.to_dict(), cap))
	assert(_code == 409 and int(_body.get("server_revision", 0)) == 2)
	print("[5] stale If-Match rejected 409 server_rev=", _body.server_revision)

	# [6] 邻里目录
	await _call(Callable(cloud, "list_directory").bind(cap))
	assert(_code == 200 and (_body.players as Array).size() >= 2)
	print("[6] directory size=", (_body.players as Array).size())
	print("CLOUD DONE")
	quit()
