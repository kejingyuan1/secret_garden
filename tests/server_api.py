"""服务端 API 实测：注册/登录、账号隔离、乐观锁、幂等、访客只读、状态无损往返。

用法：QUILLMEAD_DB=<临时库> python tests/server_api.py <base_url>
"""
import json
import sys
import urllib.error
import urllib.request

BASE = sys.argv[1].rstrip("/") if len(sys.argv) > 1 else "http://127.0.0.1:9876"


def req(method: str, path: str, body=None, token=None, if_match=None):
    data = json.dumps(body, ensure_ascii=False).encode("utf-8") if body is not None else None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if if_match is not None:
        headers["If-Match"] = str(if_match)
    r = urllib.request.Request(BASE + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(r, timeout=10) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read().decode("utf-8"))


def main():
    code, j = req("GET", "/v1/health")
    assert code == 200 and j["ok"] is True, j
    print("[1] health", j)

    code, a = req("POST", "/v1/auth/register", {"username": "dada", "password": "pw1234", "display_name": "爸爸"})
    assert code == 201 and a["token"] and a["player"]["display_name"] == "爸爸", (code, a)
    code, b = req("POST", "/v1/auth/register", {"username": "neighbor", "password": "pw5678", "display_name": "邻居"})
    assert code == 201 and b["player"]["player_id"] != a["player"]["player_id"], (code, b)
    code, _ = req("POST", "/v1/auth/register", {"username": "dada", "password": "pw1234"})
    assert code == 409
    print("[2] register A/B + duplicate reject", a["player"]["player_id"], b["player"]["player_id"])

    aid, atok = a["player"]["player_id"], a["token"]
    btok = b["token"]
    code, _ = req("GET", "/v1/players/%s/state" % aid)
    assert code == 401
    code, _ = req("GET", "/v1/players/%s/state" % aid, token=btok)
    assert code == 403
    code, _ = req("PUT", "/v1/players/%s/state" % aid, {"client_nonce": "x"}, token=btok, if_match=1)
    assert code == 403
    print("[3] auth + cross-account isolation 401/403/403 ok")

    payload = {
        "schema_version": 8,
        "total_day": 12.5,
        "coins": 77,
        "hearts": 4,
        "charm": 13,
        "resources": {"petal": 2, "fish": 1},
        "daily": {"day": 12, "tasks": [{"kind": "water", "label": "浇水", "goal": 2, "progress": 1}], "claimed": False},
        "inventory": {"tomato": 3},
        "orders": [{"week": 2, "items": {"tomato": 2}, "reward": 15, "done": False}],
        "yard_level": 2,
        "player": {"player_id": "local", "display_name": "爸爸", "home_parcel": [0, 0], "revision": 1},
        "world": {"parcels": [{
            "parcel_id": "0,0", "origin": [0, 0], "owner_id": "local", "level": 2,
            "roads": ["20,6", "21,6"],
            "items": [{"id": "bed_0", "kind": "bed", "plot": 0, "world_x": 566.7, "world_y": 423.4,
                       "w": 158.4, "h": 110.0, "owner_id": "local", "level": 2}],
            "houses": [{"house_id": "house_local", "parcel_id": "0,0", "owner_id": "local",
                        "world_x": 228.0, "world_y": 208.0, "interior": {"level": 1, "decor": []}}],
        }]},
        "sync": {"pending": False, "last_synced_revision": 1},
    }
    code, j = req("PUT", "/v1/players/%s/state" % aid,
                  {"client_nonce": "n1", "state": payload}, token=atok, if_match=1)
    assert code == 200 and j["revision"] == 2 and not j["idempotent"], (code, j)
    code, j2 = req("PUT", "/v1/players/%s/state" % aid,
                   {"client_nonce": "n1", "state": payload}, token=atok, if_match=1)
    assert code == 200 and j2["idempotent"] is True and j2["revision"] == 2, (code, j2)
    code, j3 = req("PUT", "/v1/players/%s/state" % aid,
                   {"client_nonce": "n2", "state": payload}, token=atok, if_match=1)
    assert code == 409 and j3["server_revision"] == 2, (code, j3)
    print("[4] PUT optimistic lock + nonce idempotency ok rev=2")

    code, st = req("GET", "/v1/players/%s/state" % aid, token=atok)
    assert code == 200
    for k, expect in [("coins", 77), ("charm", 13), ("yard_level", 2), ("total_day", 12.5)]:
        assert st[k] == expect, (k, st.get(k))
    assert st["resources"] == {"petal": 2, "fish": 1}
    assert st["daily"]["tasks"][0]["progress"] == 1
    assert st["player"]["player_id"] == aid and st["player"]["revision"] == 2
    assert st["world"]["parcels"][0]["roads"] == ["20,6", "21,6"]
    assert st["world"]["parcels"][0]["items"][0]["world_x"] == 566.7
    print("[5] full-state roundtrip lossless (economy + world + resources + daily) ok")

    code, pv = req("GET", "/v1/players/%s/parcel" % aid, token=btok)
    assert code == 200 and pv["readonly"] is True and pv["owner_id"] == aid
    assert "coins" not in pv and "inventory" not in pv
    assert len(pv["world"]["parcels"][0]["items"]) == 1
    code, directory = req("GET", "/v1/directory", token=btok)
    assert code == 200 and len(directory["players"]) == 2
    code, bad = req("POST", "/v1/auth/login", {"username": "dada", "password": "wrong"})
    assert code == 401
    code, login = req("POST", "/v1/auth/login", {"username": "dada", "password": "pw1234"})
    assert code == 200 and login["player"]["player_id"] == aid
    code, me = req("GET", "/v1/auth/me", token=login["token"])
    assert code == 200 and me["player"]["player_id"] == aid
    print("[6] visitor parcel readonly + directory + login + /me ok")
    print("SERVER_API DONE")


if __name__ == "__main__":
    main()
