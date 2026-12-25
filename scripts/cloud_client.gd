extends Node
class_name CloudClient
## 云端存档与账号客户端：把 SaveBackend 的 REST 契约接到真实 HTTP 服务端。
## 请求串行排队（HTTPRequest 同时只处理一条），回调签名 cb(code:int, body:Dictionary)。

const DEFAULT_ENDPOINT := "http://127.0.0.1:9876"

var endpoint: String = DEFAULT_ENDPOINT
var token: String = ""
var player_id: String = ""
var display_name: String = ""
var http: HTTPRequest
var _queue: Array = []
var _current: Dictionary = {}
var _busy: bool = false


func _ready() -> void:
	http = HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_request_completed)


func configure(ep: String, tok: String = "", pid: String = "", name: String = "") -> void:
	endpoint = ep.trim_suffix("/")
	token = tok
	player_id = pid
	display_name = name


func is_logged_in() -> bool:
	return token != "" and player_id != ""


func _enqueue(method: int, path: String, body, extra_headers: Array, cb: Callable) -> void:
	_queue.append({
		"method": method,
		"url": endpoint + path,
		"body": body,
		"headers": extra_headers,
		"cb": cb,
	})
	_pump()


func _pump() -> void:
	if _busy or _queue.is_empty() or http == null:
		return
	_busy = true
	_current = _queue.pop_front()
	var headers: Array = ["Content-Type: application/json", "Accept: application/json"]
	for h in (_current.headers as Array):
		headers.append(String(h))
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var payload: String = ""
	if _current.body != null:
		payload = JSON.stringify(_current.body)
	var err: int = http.request(String(_current.url), PackedStringArray(headers), int(_current.method), payload)
	if err != OK:
		var cb: Callable = _current.cb
		_current = {}
		_busy = false
		if cb.is_valid():
			cb.call(0, {"error": "网络请求未能发出"})
		_pump()


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var cb: Callable = _current.cb
	_current = {}
	_busy = false
	var parsed: Dictionary = {}
	var text: String = body.get_string_from_utf8()
	if text != "":
		var json := JSON.new()
		if json.parse(text) == OK and typeof(json.data) == TYPE_DICTIONARY:
			parsed = json.data
	if result != HTTPRequest.RESULT_SUCCESS:
		response_code = 0
		if parsed.is_empty():
			parsed = {"error": "无法连接服务端"}
	if cb.is_valid():
		cb.call(response_code, parsed)
	_pump()


func register(username: String, password: String, display: String, cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_POST, "/v1/auth/register",
		{"username": username, "password": password, "display_name": display}, [], cb)


func login(username: String, password: String, cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_POST, "/v1/auth/login",
		{"username": username, "password": password}, [], cb)


func me(cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_GET, "/v1/auth/me", null, [], cb)


func fetch_state(pid: String, cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_GET, "/v1/players/%s/state" % pid, null, [], cb)


func save_state(pid: String, payload: Dictionary, cb: Callable) -> void:
	var rev: int = int(payload.get("player", {}).get("revision", 1))
	var body: Dictionary = payload.duplicate(true)
	body["client_nonce"] = "%s_%d_%d" % [pid, rev, Time.get_ticks_msec()]
	_enqueue(HTTPClient.METHOD_PUT, "/v1/players/%s/state" % pid, body,
		["If-Match: %d" % rev], cb)


func list_directory(cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_GET, "/v1/directory", null, [], cb)


func fetch_parcel(pid: String, cb: Callable) -> void:
	_enqueue(HTTPClient.METHOD_GET, "/v1/players/%s/parcel" % pid, null, [], cb)
