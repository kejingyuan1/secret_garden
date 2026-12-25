"""秘密花园服务端：SQLite + 标准库 HTTP，零第三方依赖。

启动：python server/app.py [--host 127.0.0.1] [--port 9876]
数据：server/data/quillmead.db（不入库）

设计依据 docs/ARCHITECTURE.md：
- 规范化表满足地块/物件/房屋归属与查询隔离；
- state_snapshots 保存客户端完整状态快照，保证 v8 全字段无损往返，二者在同一事务原子提交；
- 鉴权用 Bearer Token + PBKDF2 密码哈希，服务端强校验 token.player_id 与路径一致，杜绝越权读写；
- 乐观锁 If-Match + client_nonce 幂等，冲突返回 409 与服务端最新状态。
"""
import argparse
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent
DB_PATH = Path(os.environ.get("QUILLMEAD_DB", str(ROOT / "data" / "quillmead.db")))
PBKDF2_ITERS = 120000
TOKEN_TTL = 30 * 24 * 3600
USERNAME_RE = re.compile(r"^[\w\u4e00-\u9fff-]{2,24}$", re.UNICODE)

SCHEMA = """
CREATE TABLE IF NOT EXISTS players (
    player_id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    password_salt TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    home_parcel_x INTEGER NOT NULL DEFAULT 0,
    home_parcel_y INTEGER NOT NULL DEFAULT 0,
    revision INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS parcels (
    parcel_id TEXT PRIMARY KEY,
    owner_id TEXT NOT NULL,
    level INTEGER NOT NULL DEFAULT 1,
    world_x REAL NOT NULL DEFAULT 0,
    world_y REAL NOT NULL DEFAULT 0,
    revision INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX IF NOT EXISTS idx_parcels_owner ON parcels(owner_id);
CREATE TABLE IF NOT EXISTS parcel_items (
    item_id TEXT PRIMARY KEY,
    parcel_id TEXT NOT NULL,
    owner_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    world_x REAL NOT NULL,
    world_y REAL NOT NULL,
    w REAL NOT NULL,
    h REAL NOT NULL,
    level INTEGER NOT NULL DEFAULT 1,
    state_json TEXT NOT NULL DEFAULT '{}'
);
CREATE INDEX IF NOT EXISTS idx_items_parcel ON parcel_items(parcel_id);
CREATE TABLE IF NOT EXISTS parcel_roads (
    parcel_id TEXT NOT NULL,
    tile_key TEXT NOT NULL,
    level INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (parcel_id, tile_key)
);
CREATE TABLE IF NOT EXISTS houses (
    house_id TEXT PRIMARY KEY,
    parcel_id TEXT NOT NULL,
    owner_id TEXT NOT NULL,
    world_x REAL NOT NULL,
    world_y REAL NOT NULL,
    interior_json TEXT NOT NULL DEFAULT '{}'
);
CREATE INDEX IF NOT EXISTS idx_houses_parcel ON houses(parcel_id, owner_id);
CREATE TABLE IF NOT EXISTS inventories (
    player_id TEXT NOT NULL,
    item_key TEXT NOT NULL,
    qty INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (player_id, item_key)
);
CREATE TABLE IF NOT EXISTS orders (
    order_id TEXT PRIMARY KEY,
    player_id TEXT NOT NULL,
    week_no INTEGER NOT NULL DEFAULT 0,
    items_json TEXT NOT NULL DEFAULT '{}',
    reward INTEGER NOT NULL DEFAULT 0,
    done INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS sync_log (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    player_id TEXT NOT NULL,
    client_nonce TEXT NOT NULL,
    revision INTEGER NOT NULL,
    payload_hash TEXT NOT NULL,
    created_at TEXT NOT NULL,
    UNIQUE (player_id, client_nonce)
);
CREATE TABLE IF NOT EXISTS sessions (
    token TEXT PRIMARY KEY,
    player_id TEXT NOT NULL,
    created_at TEXT NOT NULL,
    expires_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS state_snapshots (
    player_id TEXT PRIMARY KEY,
    state_json TEXT NOT NULL,
    revision INTEGER NOT NULL DEFAULT 1
);
"""


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def connect() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, timeout=10.0)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA busy_timeout=5000")
    conn.execute("PRAGMA foreign_keys=ON")
    return conn


def init_db() -> None:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with connect() as conn:
        conn.executescript(SCHEMA)


def hash_password(password: str, salt: str) -> str:
    return hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), bytes.fromhex(salt), PBKDF2_ITERS).hex()


def make_token() -> str:
    return secrets.token_urlsafe(32)


def public_player(row: sqlite3.Row) -> dict:
    return {
        "player_id": row["player_id"],
        "username": row["username"],
        "display_name": row["display_name"],
        "home_parcel": [row["home_parcel_x"], row["home_parcel_y"]],
        "revision": row["revision"],
    }


def auth_player(conn: sqlite3.Connection, handler: BaseHTTPRequestHandler) -> sqlite3.Row | None:
    header = handler.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        return None
    token = header[7:].strip()
    row = conn.execute(
        "SELECT p.* FROM sessions s JOIN players p ON p.player_id = s.player_id "
        "WHERE s.token = ? AND s.expires_at > ?",
        (token, int(time.time())),
    ).fetchone()
    return row


def write_state_tables(conn: sqlite3.Connection, player_id: str, payload: dict, revision: int) -> None:
    """按 ARCHITECTURE.md 规范化落库；与快照在同一事务内提交。"""
    economy = payload.get("economy", {})
    if not isinstance(economy, dict):
        economy = {}

    def val(key, default):
        return economy.get(key, payload.get(key, default))

    home = payload.get("player", {}).get("home_parcel", [0, 0])
    conn.execute(
        "UPDATE players SET home_parcel_x=?, home_parcel_y=?, revision=? WHERE player_id=?",
        (int(home[0]), int(home[1]), revision, player_id),
    )
    world = payload.get("world", {})
    parcels = world.get("parcels", []) if isinstance(world, dict) else []
    conn.execute("DELETE FROM parcel_items WHERE owner_id=?", (player_id,))
    conn.execute("DELETE FROM parcel_roads WHERE parcel_id IN (SELECT parcel_id FROM parcels WHERE owner_id=?)", (player_id,))
    conn.execute("DELETE FROM houses WHERE owner_id=?", (player_id,))
    conn.execute("DELETE FROM parcels WHERE owner_id=?", (player_id,))
    for p in parcels:
        if not isinstance(p, dict):
            continue
        pid = str(p.get("parcel_id", "0,0"))
        origin = p.get("origin", [0, 0])
        conn.execute(
            "INSERT OR REPLACE INTO parcels(parcel_id, owner_id, level, world_x, world_y, revision) VALUES(?,?,?,?,?,?)",
            (pid, player_id, int(p.get("level", 1)), float(origin[0]), float(origin[1]), revision),
        )
        for tile in p.get("roads", []):
            conn.execute(
                "INSERT OR REPLACE INTO parcel_roads(parcel_id, tile_key, level) VALUES(?,?,?)",
                (pid, str(tile), int(p.get("road_level", 1))),
            )
        for it in p.get("items", []):
            if not isinstance(it, dict):
                continue
            conn.execute(
                "INSERT OR REPLACE INTO parcel_items(item_id, parcel_id, owner_id, kind, world_x, world_y, w, h, level, state_json) "
                "VALUES(?,?,?,?,?,?,?,?,?,?)",
                (
                    str(it.get("id", "")), pid, player_id, str(it.get("kind", "")),
                    float(it.get("world_x", 0)), float(it.get("world_y", 0)),
                    float(it.get("w", 0)), float(it.get("h", 0)),
                    int(it.get("level", 1)), json.dumps(it, ensure_ascii=False),
                ),
            )
        for hs in p.get("houses", []):
            if not isinstance(hs, dict):
                continue
            conn.execute(
                "INSERT OR REPLACE INTO houses(house_id, parcel_id, owner_id, world_x, world_y, interior_json) VALUES(?,?,?,?,?,?)",
                (
                    str(hs.get("house_id", "")), pid, str(hs.get("owner_id", player_id)),
                    float(hs.get("world_x", 0)), float(hs.get("world_y", 0)),
                    json.dumps(hs.get("interior", {}), ensure_ascii=False),
                ),
            )
    conn.execute("DELETE FROM inventories WHERE player_id=?", (player_id,))
    inv = val("inventory", {})
    if isinstance(inv, dict):
        for key, qty in inv.items():
            if int(qty) > 0:
                conn.execute(
                    "INSERT INTO inventories(player_id, item_key, qty) VALUES(?,?,?)",
                    (player_id, str(key), int(qty)),
                )
    conn.execute("DELETE FROM orders WHERE player_id=?", (player_id,))
    for idx, o in enumerate(val("orders", [])):
        if not isinstance(o, dict):
            continue
        oid = "%s_%d" % (player_id, idx)
        conn.execute(
            "INSERT INTO orders(order_id, player_id, week_no, items_json, reward, done) VALUES(?,?,?,?,?,?)",
            (
                oid, player_id, int(o.get("week", 0)),
                json.dumps(o.get("items", {}), ensure_ascii=False),
                int(o.get("reward", 0)), 1 if o.get("done") else 0,
            ),
        )
    conn.execute(
        "INSERT OR REPLACE INTO state_snapshots(player_id, state_json, revision) VALUES(?,?,?)",
        (player_id, json.dumps(payload, ensure_ascii=False, separators=(",", ":")), revision),
    )


def build_full_state(conn: sqlite3.Connection, player_id: str) -> dict:
    row = conn.execute("SELECT * FROM state_snapshots WHERE player_id=?", (player_id,)).fetchone()
    if row is None:
        return {}
    state = json.loads(row["state_json"])
    state["revision"] = int(row["revision"])
    state["schema_version"] = int(state.get("schema_version", 8))
    return state


class Handler(BaseHTTPRequestHandler):
    server_version = "QuillmeadServer/1.0"

    def log_message(self, fmt: str, *args) -> None:
        print("[HTTP] %s - %s" % (self.address_string(), fmt % args), flush=True)

    def _send(self, code: int, obj: dict) -> None:
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Authorization, Content-Type, If-Match")
        self.send_header("Access-Control-Allow-Methods", "GET, PUT, POST, OPTIONS")
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self) -> dict:
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if n <= 0 or n > 8 * 1024 * 1024:
                return {}
            obj = json.loads(self.rfile.read(n).decode("utf-8"))
            return obj if isinstance(obj, dict) else {}
        except (ValueError, UnicodeDecodeError, OSError):
            return {}

    def do_OPTIONS(self) -> None:
        self._send(204, {})

    def do_GET(self) -> None:
        path = urlparse(self.path).path
        if path == "/v1/health":
            with connect() as conn:
                n = conn.execute("SELECT COUNT(*) FROM players").fetchone()[0]
            self._send(200, {"ok": True, "db": "sqlite", "players": n})
            return
        with connect() as conn:
            me = auth_player(conn, self)
            if path == "/v1/auth/me":
                if me is None:
                    self._send(401, {"error": "未登录或登录已过期"})
                    return
                self._send(200, {"player": public_player(me)})
                return
            if me is None:
                self._send(401, {"error": "需要登录"})
                return
            if path == "/v1/directory":
                rows = conn.execute("SELECT * FROM players ORDER BY created_at").fetchall()
                self._send(200, {"players": [public_player(r) for r in rows]})
                return
            m = re.fullmatch(r"/v1/players/([^/]+)/(state|parcel)", path)
            if not m:
                self._send(404, {"error": "接口不存在"})
                return
            pid, mode = m.group(1), m.group(2)
            if mode == "state":
                if pid != me["player_id"]:
                    self._send(403, {"error": "无权读取其他账号的完整存档"})
                    return
                state = build_full_state(conn, pid)
                if not state:
                    self._send(404, {"error": "尚未上传存档"})
                    return
                self._send(200, state)
                return
            # parcel：访客只读公开地块信息，不暴露经济与背包
            state = build_full_state(conn, pid)
            if not state:
                self._send(404, {"error": "对方尚未上传庭院"})
                return
            self._send(200, {
                "owner_id": pid,
                "display_name": conn.execute("SELECT display_name FROM players WHERE player_id=?", (pid,)).fetchone()[0],
                "world": state.get("world", {}),
                "yard_level": state.get("yard_level", 1),
                "readonly": pid != me["player_id"],
            })

    def do_POST(self) -> None:
        path = urlparse(self.path).path
        body = self._read_json()
        if path not in ("/v1/auth/register", "/v1/auth/login"):
            self._send(404, {"error": "接口不存在"})
            return
        username = str(body.get("username", "")).strip().lower()
        password = str(body.get("password", ""))
        if not USERNAME_RE.match(username):
            self._send(400, {"error": "账号需为 2~24 位中文、字母、数字、下划线或连字符"})
            return
        if len(password) < 4:
            self._send(400, {"error": "密码至少 4 位"})
            return
        with connect() as conn:
            if path == "/v1/auth/register":
                if conn.execute("SELECT 1 FROM players WHERE username=?", (username,)).fetchone():
                    self._send(409, {"error": "该账号已注册"})
                    return
                pid = "p_" + secrets.token_hex(6)
                salt = secrets.token_hex(16)
                display = str(body.get("display_name", "")).strip()[:20] or username
                conn.execute(
                    "INSERT INTO players(player_id, username, display_name, password_salt, password_hash, created_at) "
                    "VALUES(?,?,?,?,?,?)",
                    (pid, username, display, salt, hash_password(password, salt), now_iso()),
                )
                row = conn.execute("SELECT * FROM players WHERE player_id=?", (pid,)).fetchone()
                code = 201
            else:
                row = conn.execute("SELECT * FROM players WHERE username=?", (username,)).fetchone()
                if row is None or not hmac.compare_digest(hash_password(password, row["password_salt"]), row["password_hash"]):
                    self._send(401, {"error": "账号或密码错误"})
                    return
                code = 200
            token = make_token()
            conn.execute(
                "INSERT INTO sessions(token, player_id, created_at, expires_at) VALUES(?,?,?,?)",
                (token, row["player_id"], now_iso(), int(time.time()) + TOKEN_TTL),
            )
            self._send(code, {"token": token, "player": public_player(row)})

    def do_PUT(self) -> None:
        path = urlparse(self.path).path
        m = re.fullmatch(r"/v1/players/([^/]+)/state", path)
        if not m:
            self._send(404, {"error": "接口不存在"})
            return
        pid = m.group(1)
        body = self._read_json()
        with connect() as conn:
            me = auth_player(conn, self)
            if me is None:
                self._send(401, {"error": "需要登录"})
                return
            if pid != me["player_id"]:
                self._send(403, {"error": "无权写入其他账号的存档"})
                return
            nonce = str(body.get("client_nonce", "")).strip()
            if not nonce:
                self._send(400, {"error": "缺少 client_nonce"})
                return
            existing = conn.execute(
                "SELECT revision FROM sync_log WHERE player_id=? AND client_nonce=?",
                (pid, nonce),
            ).fetchone()
            if existing is not None:
                self._send(200, {"revision": int(me["revision"]), "idempotent": True, "state": build_full_state(conn, pid)})
                return
            try:
                if_match = int(self.headers.get("If-Match", "-1"))
            except ValueError:
                if_match = -1
            current_rev = int(me["revision"])
            if if_match != current_rev:
                self._send(409, {
                    "error": "版本冲突，请合并后重试",
                    "server_revision": current_rev,
                    "state": build_full_state(conn, pid),
                })
                return
            new_rev = current_rev + 1
            payload = body.get("state", body)
            payload["player"] = dict(payload.get("player", {}))
            payload["player"]["player_id"] = pid
            payload["player"]["revision"] = new_rev
            payload["revision"] = new_rev
            payload["schema_version"] = int(payload.get("schema_version", 8))
            payload.pop("client_nonce", None)
            payload_hash = hashlib.sha256(json.dumps(payload, ensure_ascii=False, sort_keys=True).encode("utf-8")).hexdigest()
            write_state_tables(conn, pid, payload, new_rev)
            conn.execute(
                "INSERT INTO sync_log(player_id, client_nonce, revision, payload_hash, created_at) VALUES(?,?,?,?,?)",
                (pid, nonce, new_rev, payload_hash, now_iso()),
            )
            self._send(200, {"revision": new_rev, "idempotent": False, "state": payload})


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=9876)
    args = ap.parse_args()
    init_db()
    srv = ThreadingHTTPServer((args.host, args.port), Handler)
    print("Quillmead server listening on http://%s:%d (db=%s)" % (args.host, args.port, DB_PATH), flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()


if __name__ == "__main__":
    main()
