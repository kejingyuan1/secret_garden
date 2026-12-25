"""秘密花园服务端：MySQL + 标准库 HTTP（PyMySQL 驱动）。

启动：python server/app.py [--host 0.0.0.0] [--port 9876]
连接参数（环境变量）：MYSQL_HOST / MYSQL_PORT / MYSQL_USER / MYSQL_PASSWORD / MYSQL_DB
平台部署时 PORT / HOST 由运行环境注入；不使用 SQLite 或本地文件数据库。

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
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

import pymysql
import pymysql.cursors

PBKDF2_ITERS = 120000
TOKEN_TTL = 30 * 24 * 3600
USERNAME_RE = re.compile(r"^[\w\u4e00-\u9fff-]{2,24}$", re.UNICODE)

MYSQL_HOST = os.environ.get("MYSQL_HOST", "127.0.0.1")
MYSQL_PORT = int(os.environ.get("MYSQL_PORT", "3306"))
MYSQL_USER = os.environ.get("MYSQL_USER", "root")
MYSQL_PASSWORD = os.environ.get("MYSQL_PASSWORD", "")
MYSQL_DB = os.environ.get("MYSQL_DB", "quillmead")

SCHEMA = [
    """CREATE TABLE IF NOT EXISTS players (
        player_id VARCHAR(64) PRIMARY KEY,
        username VARCHAR(64) NOT NULL UNIQUE,
        display_name VARCHAR(64) NOT NULL,
        password_salt VARCHAR(64) NOT NULL,
        password_hash VARCHAR(128) NOT NULL,
        home_parcel_x INT NOT NULL DEFAULT 0,
        home_parcel_y INT NOT NULL DEFAULT 0,
        revision INT NOT NULL DEFAULT 1,
        created_at VARCHAR(64) NOT NULL
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS parcels (
        parcel_id VARCHAR(64) PRIMARY KEY,
        owner_id VARCHAR(64) NOT NULL,
        level INT NOT NULL DEFAULT 1,
        world_x DOUBLE NOT NULL DEFAULT 0,
        world_y DOUBLE NOT NULL DEFAULT 0,
        revision INT NOT NULL DEFAULT 1,
        KEY idx_parcels_owner (owner_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS parcel_items (
        item_id VARCHAR(64) PRIMARY KEY,
        parcel_id VARCHAR(64) NOT NULL,
        owner_id VARCHAR(64) NOT NULL,
        kind VARCHAR(64) NOT NULL,
        world_x DOUBLE NOT NULL,
        world_y DOUBLE NOT NULL,
        w DOUBLE NOT NULL,
        h DOUBLE NOT NULL,
        level INT NOT NULL DEFAULT 1,
        state_json LONGTEXT NOT NULL,
        KEY idx_items_parcel (parcel_id),
        KEY idx_items_owner (owner_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS parcel_roads (
        parcel_id VARCHAR(64) NOT NULL,
        tile_key VARCHAR(32) NOT NULL,
        level INT NOT NULL DEFAULT 1,
        PRIMARY KEY (parcel_id, tile_key)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS houses (
        house_id VARCHAR(64) PRIMARY KEY,
        parcel_id VARCHAR(64) NOT NULL,
        owner_id VARCHAR(64) NOT NULL,
        world_x DOUBLE NOT NULL,
        world_y DOUBLE NOT NULL,
        interior_json LONGTEXT NOT NULL,
        KEY idx_houses_parcel (parcel_id, owner_id),
        KEY idx_houses_owner (owner_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS inventories (
        player_id VARCHAR(64) NOT NULL,
        item_key VARCHAR(64) NOT NULL,
        qty INT NOT NULL DEFAULT 0,
        PRIMARY KEY (player_id, item_key)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS orders (
        order_id VARCHAR(128) PRIMARY KEY,
        player_id VARCHAR(64) NOT NULL,
        week_no INT NOT NULL DEFAULT 0,
        items_json LONGTEXT NOT NULL,
        reward INT NOT NULL DEFAULT 0,
        done TINYINT NOT NULL DEFAULT 0,
        KEY idx_orders_player (player_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS sync_log (
        id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        player_id VARCHAR(64) NOT NULL,
        client_nonce VARCHAR(128) NOT NULL,
        revision INT NOT NULL,
        payload_hash VARCHAR(64) NOT NULL,
        created_at VARCHAR(64) NOT NULL,
        UNIQUE KEY uk_sync_nonce (player_id, client_nonce)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS sessions (
        token VARCHAR(128) PRIMARY KEY,
        player_id VARCHAR(64) NOT NULL,
        created_at VARCHAR(64) NOT NULL,
        expires_at BIGINT NOT NULL,
        KEY idx_sessions_player (player_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
    """CREATE TABLE IF NOT EXISTS state_snapshots (
        player_id VARCHAR(64) PRIMARY KEY,
        state_json LONGTEXT NOT NULL,
        revision INT NOT NULL DEFAULT 1
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4""",
]


def connect(db: str = MYSQL_DB) -> pymysql.connections.Connection:
    return pymysql.connect(
        host=MYSQL_HOST, port=MYSQL_PORT, user=MYSQL_USER, password=MYSQL_PASSWORD,
        database=db, charset="utf8mb4", autocommit=False, connect_timeout=10,
        cursorclass=pymysql.cursors.DictCursor,
    )


@contextmanager
def db_session():
    conn = connect()
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def init_db() -> None:
    with connect(db=None) as conn:
        with conn.cursor() as cur:
            cur.execute(
                "CREATE DATABASE IF NOT EXISTS `%s` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
                % MYSQL_DB.replace("`", "``")
            )
    with db_session() as conn:
        with conn.cursor() as cur:
            for ddl in SCHEMA:
                cur.execute(ddl)


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def hash_password(password: str, salt: str) -> str:
    return hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), bytes.fromhex(salt), PBKDF2_ITERS).hex()


def make_token() -> str:
    return secrets.token_urlsafe(32)


def public_player(row: dict) -> dict:
    return {
        "player_id": row["player_id"],
        "username": row["username"],
        "display_name": row["display_name"],
        "home_parcel": [int(row["home_parcel_x"]), int(row["home_parcel_y"])],
        "revision": int(row["revision"]),
    }


def auth_player(cur: pymysql.cursors.DictCursor, handler: BaseHTTPRequestHandler):
    header = handler.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        return None
    token = header[7:].strip()
    cur.execute(
        "SELECT p.* FROM sessions s JOIN players p ON p.player_id = s.player_id "
        "WHERE s.token = %s AND s.expires_at > %s",
        (token, int(time.time())),
    )
    return cur.fetchone()


def write_state_tables(cur: pymysql.cursors.DictCursor, player_id: str, payload: dict, revision: int) -> None:
    """按 ARCHITECTURE.md 规范化落库；与快照在同一事务内提交。"""
    economy = payload.get("economy", {})
    if not isinstance(economy, dict):
        economy = {}

    def val(key, default):
        return economy.get(key, payload.get(key, default))

    home = payload.get("player", {}).get("home_parcel", [0, 0])
    cur.execute(
        "UPDATE players SET home_parcel_x=%s, home_parcel_y=%s, revision=%s WHERE player_id=%s",
        (int(home[0]), int(home[1]), revision, player_id),
    )
    world = payload.get("world", {})
    parcels = world.get("parcels", []) if isinstance(world, dict) else []
    cur.execute("DELETE FROM parcel_items WHERE owner_id=%s", (player_id,))
    cur.execute("DELETE FROM parcel_roads WHERE parcel_id IN (SELECT parcel_id FROM parcels WHERE owner_id=%s)", (player_id,))
    cur.execute("DELETE FROM houses WHERE owner_id=%s", (player_id,))
    cur.execute("DELETE FROM parcels WHERE owner_id=%s", (player_id,))
    for p in parcels:
        if not isinstance(p, dict):
            continue
        pid = str(p.get("parcel_id", "0,0"))[:64]
        origin = p.get("origin", [0, 0])
        cur.execute(
            "INSERT INTO parcels(parcel_id, owner_id, level, world_x, world_y, revision) "
            "VALUES(%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE "
            "owner_id=VALUES(owner_id), level=VALUES(level), world_x=VALUES(world_x), "
            "world_y=VALUES(world_y), revision=VALUES(revision)",
            (pid, player_id, int(p.get("level", 1)), float(origin[0]), float(origin[1]), revision),
        )
        for tile in p.get("roads", []):
            cur.execute(
                "INSERT INTO parcel_roads(parcel_id, tile_key, level) VALUES(%s,%s,%s) "
                "ON DUPLICATE KEY UPDATE level=VALUES(level)",
                (pid, str(tile)[:32], int(p.get("road_level", 1))),
            )
        for it in p.get("items", []):
            if not isinstance(it, dict):
                continue
            cur.execute(
                "INSERT INTO parcel_items(item_id, parcel_id, owner_id, kind, world_x, world_y, w, h, level, state_json) "
                "VALUES(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE "
                "parcel_id=VALUES(parcel_id), owner_id=VALUES(owner_id), kind=VALUES(kind), "
                "world_x=VALUES(world_x), world_y=VALUES(world_y), w=VALUES(w), h=VALUES(h), "
                "level=VALUES(level), state_json=VALUES(state_json)",
                (
                    str(it.get("id", ""))[:64], pid, player_id, str(it.get("kind", ""))[:64],
                    float(it.get("world_x", 0)), float(it.get("world_y", 0)),
                    float(it.get("w", 0)), float(it.get("h", 0)),
                    int(it.get("level", 1)), json.dumps(it, ensure_ascii=False),
                ),
            )
        for hs in p.get("houses", []):
            if not isinstance(hs, dict):
                continue
            cur.execute(
                "INSERT INTO houses(house_id, parcel_id, owner_id, world_x, world_y, interior_json) "
                "VALUES(%s,%s,%s,%s,%s,%s) ON DUPLICATE KEY UPDATE "
                "parcel_id=VALUES(parcel_id), owner_id=VALUES(owner_id), world_x=VALUES(world_x), "
                "world_y=VALUES(world_y), interior_json=VALUES(interior_json)",
                (
                    str(hs.get("house_id", ""))[:64], pid, str(hs.get("owner_id", player_id))[:64],
                    float(hs.get("world_x", 0)), float(hs.get("world_y", 0)),
                    json.dumps(hs.get("interior", {}), ensure_ascii=False),
                ),
            )
    cur.execute("DELETE FROM inventories WHERE player_id=%s", (player_id,))
    inv = val("inventory", {})
    if isinstance(inv, dict):
        for key, qty in inv.items():
            if int(qty) > 0:
                cur.execute(
                    "INSERT INTO inventories(player_id, item_key, qty) VALUES(%s,%s,%s)",
                    (player_id, str(key)[:64], int(qty)),
                )
    cur.execute("DELETE FROM orders WHERE player_id=%s", (player_id,))
    for idx, o in enumerate(val("orders", [])):
        if not isinstance(o, dict):
            continue
        oid = ("%s_%d" % (player_id, idx))[:128]
        cur.execute(
            "INSERT INTO orders(order_id, player_id, week_no, items_json, reward, done) "
            "VALUES(%s,%s,%s,%s,%s,%s)",
            (
                oid, player_id, int(o.get("week", 0)),
                json.dumps(o.get("items", {}), ensure_ascii=False),
                int(o.get("reward", 0)), 1 if o.get("done") else 0,
            ),
        )
    cur.execute(
        "INSERT INTO state_snapshots(player_id, state_json, revision) VALUES(%s,%s,%s) "
        "ON DUPLICATE KEY UPDATE state_json=VALUES(state_json), revision=VALUES(revision)",
        (player_id, json.dumps(payload, ensure_ascii=False, separators=(",", ":")), revision),
    )


def build_full_state(cur: pymysql.cursors.DictCursor, player_id: str) -> dict:
    cur.execute("SELECT state_json, revision FROM state_snapshots WHERE player_id=%s", (player_id,))
    row = cur.fetchone()
    if row is None:
        return {}
    state = json.loads(row["state_json"])
    state["revision"] = int(row["revision"])
    state["schema_version"] = int(state.get("schema_version", 8))
    return state


def _json_text(obj) -> str:
    return json.dumps(obj, ensure_ascii=False)


class Handler(BaseHTTPRequestHandler):
    server_version = "QuillmeadServer/1.0"

    def log_message(self, fmt: str, *args) -> None:
        print("[HTTP] %s - %s" % (self.address_string(), fmt % args), flush=True)

    def _send(self, code: int, obj: dict) -> None:
        body = _json_text(obj).encode("utf-8")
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
            with db_session() as conn:
                with conn.cursor() as cur:
                    cur.execute("SELECT COUNT(*) AS n FROM players")
                    n = int(cur.fetchone()["n"])
            self._send(200, {"ok": True, "db": "mysql", "players": n})
            return
        try:
            with db_session() as conn:
                with conn.cursor() as cur:
                    me = auth_player(cur, self)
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
                        cur.execute("SELECT * FROM players ORDER BY created_at")
                        self._send(200, {"players": [public_player(r) for r in cur.fetchall()]})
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
                        state = build_full_state(cur, pid)
                        if not state:
                            self._send(404, {"error": "尚未上传存档"})
                            return
                        self._send(200, state)
                        return
                    state = build_full_state(cur, pid)
                    if not state:
                        self._send(404, {"error": "对方尚未上传庭院"})
                        return
                    cur.execute("SELECT display_name FROM players WHERE player_id=%s", (pid,))
                    nm = cur.fetchone()
                    self._send(200, {
                        "owner_id": pid,
                        "display_name": nm["display_name"] if nm else "邻居",
                        "world": state.get("world", {}),
                        "yard_level": state.get("yard_level", 1),
                        "readonly": pid != me["player_id"],
                    })
        except pymysql.Error as e:
            self._send(503, {"error": "数据库暂不可用", "detail": str(e)})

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
        try:
            with db_session() as conn:
                with conn.cursor() as cur:
                    if path == "/v1/auth/register":
                        cur.execute("SELECT 1 FROM players WHERE username=%s", (username,))
                        if cur.fetchone():
                            self._send(409, {"error": "该账号已注册"})
                            return
                        pid = "p_" + secrets.token_hex(6)
                        salt = secrets.token_hex(16)
                        display = str(body.get("display_name", "")).strip()[:20] or username
                        cur.execute(
                            "INSERT INTO players(player_id, username, display_name, password_salt, password_hash, created_at) "
                            "VALUES(%s,%s,%s,%s,%s,%s)",
                            (pid, username, display, salt, hash_password(password, salt), now_iso()),
                        )
                        cur.execute("SELECT * FROM players WHERE player_id=%s", (pid,))
                        row = cur.fetchone()
                        code = 201
                    else:
                        cur.execute("SELECT * FROM players WHERE username=%s", (username,))
                        row = cur.fetchone()
                        if row is None or not hmac.compare_digest(hash_password(password, row["password_salt"]), row["password_hash"]):
                            self._send(401, {"error": "账号或密码错误"})
                            return
                        code = 200
                    token = make_token()
                    cur.execute(
                        "INSERT INTO sessions(token, player_id, created_at, expires_at) VALUES(%s,%s,%s,%s)",
                        (token, row["player_id"], now_iso(), int(time.time()) + TOKEN_TTL),
                    )
                    self._send(code, {"token": token, "player": public_player(row)})
        except pymysql.Error as e:
            self._send(503, {"error": "数据库暂不可用", "detail": str(e)})

    def do_PUT(self) -> None:
        path = urlparse(self.path).path
        m = re.fullmatch(r"/v1/players/([^/]+)/state", path)
        if not m:
            self._send(404, {"error": "接口不存在"})
            return
        pid = m.group(1)
        body = self._read_json()
        try:
            with db_session() as conn:
                with conn.cursor() as cur:
                    me = auth_player(cur, self)
                    if me is None:
                        self._send(401, {"error": "需要登录"})
                        return
                    if pid != me["player_id"]:
                        self._send(403, {"error": "无权写入其他账号的存档"})
                        return
                    nonce = str(body.get("client_nonce", "")).strip()[:128]
                    if not nonce:
                        self._send(400, {"error": "缺少 client_nonce"})
                        return
                    cur.execute(
                        "SELECT revision FROM sync_log WHERE player_id=%s AND client_nonce=%s",
                        (pid, nonce),
                    )
                    if cur.fetchone() is not None:
                        self._send(200, {"revision": int(me["revision"]), "idempotent": True, "state": build_full_state(cur, pid)})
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
                            "state": build_full_state(cur, pid),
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
                    write_state_tables(cur, pid, payload, new_rev)
                    cur.execute(
                        "INSERT INTO sync_log(player_id, client_nonce, revision, payload_hash, created_at) "
                        "VALUES(%s,%s,%s,%s,%s)",
                        (pid, nonce, new_rev, payload_hash, now_iso()),
                    )
                    self._send(200, {"revision": new_rev, "idempotent": False, "state": payload})
        except pymysql.Error as e:
            self._send(503, {"error": "数据库暂不可用", "detail": str(e)})


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default=os.environ.get("HOST", "0.0.0.0"))
    ap.add_argument("--port", type=int, default=int(os.environ.get("PORT", "9876")))
    args = ap.parse_args()
    init_db()
    srv = ThreadingHTTPServer((args.host, args.port), Handler)
    print("Quillmead server listening on http://%s:%d (mysql=%s:%d/%s)" % (
        args.host, args.port, MYSQL_HOST, MYSQL_PORT, MYSQL_DB), flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()


if __name__ == "__main__":
    main()
