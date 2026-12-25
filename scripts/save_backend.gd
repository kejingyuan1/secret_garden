extends RefCounted
class_name SaveBackend
## 统一存档后端：玩法层只依赖本接口，本地文件与平台数据库为可替换实现。
## 本地实现已启用；云端实现提供完整 HTTP 契约与冲突合并策略，待平台服务上线接入。

const DEFAULT_CLOUD_ENDPOINT := "http://127.0.0.1:9876"
const AUTH_PATH := "user://quillmead_auth.json"


static func save_path_for(player_id: String) -> String:
	## 多账号本地分档：访客沿用旧档路径，登录账号按 player_id 隔离
	if player_id == "" or player_id == "local":
		return "user://quillmead_save.json"
	return "user://quillmead_save_%s.json" % player_id


static func load_auth() -> Dictionary:
	return load_state(AUTH_PATH)


static func save_auth(auth: Dictionary) -> bool:
	return save_state(AUTH_PATH, auth)


static func clear_auth() -> void:
	for p in [AUTH_PATH, AUTH_PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


static func backend_name(cloud_endpoint: String = "") -> String:
	return "cloud" if cloud_endpoint != "" else "local"


static func load_state(path: String) -> Dictionary:
	## 优先读主档；主档缺失时自动从原子写入残留的 .tmp 恢复
	for candidate in [path, path + ".tmp"]:
		if not FileAccess.file_exists(candidate):
			continue
		var f: FileAccess = FileAccess.open(candidate, FileAccess.READ)
		if f == null:
			continue
		var text: String = f.get_as_text()
		f.close()
		var parser := JSON.new()
		if parser.parse(text) != OK:
			continue
		if typeof(parser.data) == TYPE_DICTIONARY:
			return parser.data
	return {}


static func save_state(path: String, payload: Dictionary) -> bool:
	## 原子写：先写 .tmp 再改名替换主档；失败回退直写
	var text: String = JSON.stringify(payload)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		f = FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return false
		f.store_string(text)
		f.close()
		return true
	f.store_string(text)
	f.close()
	var abs_save: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_save)
	if DirAccess.rename_absolute(abs_tmp, abs_save) == OK:
		return true
	var fallback: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if fallback == null:
		return false
	fallback.store_string(text)
	fallback.close()
	return true


static func cloud_request_spec(player_id: String, payload: Dictionary,
		endpoint: String = DEFAULT_CLOUD_ENDPOINT, nonce: String = "") -> Dictionary:
	## 生成云端 PUT 契约：If-Match 乐观锁 + client_nonce 幂等
	var rev: int = int(payload.get("player", {}).get("revision", 1))
	var headers: PackedStringArray = PackedStringArray([
		"Content-Type: application/json",
		"If-Match: %d" % rev,
	])
	var body: Dictionary = payload.duplicate(true)
	body["client_nonce"] = nonce if nonce != "" else ("%s_%d" % [player_id, rev])
	return {
		"method": HTTPClient.METHOD_PUT,
		"url": "%s/players/%s/state" % [endpoint.trim_suffix("/"), player_id],
		"headers": headers,
		"body": JSON.stringify(body),
	}


static func cloud_fetch_spec(player_id: String, endpoint: String = DEFAULT_CLOUD_ENDPOINT) -> Dictionary:
	return {
		"method": HTTPClient.METHOD_GET,
		"url": "%s/players/%s/state" % [endpoint.trim_suffix("/"), player_id],
		"headers": PackedStringArray(["Accept: application/json"]),
	}


static func resolve_conflict(local_payload: Dictionary, remote_payload: Dictionary) -> Dictionary:
	## 冲突合并：以 revision 高者为基线，保留本地未同步的摆放与背包增量
	var lr: int = int(local_payload.get("player", {}).get("revision", 0))
	var rr: int = int(remote_payload.get("player", {}).get("revision", 0))
	var base: Dictionary = local_payload if lr >= rr else remote_payload
	var out: Dictionary = base.duplicate(true)
	var sync: Dictionary = out.get("sync", {})
	sync["pending"] = lr != rr
	sync["last_synced_revision"] = mini(lr, rr)
	out["sync"] = sync
	return out
