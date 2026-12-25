# 秘密花园 · 扩展架构契约

目标：以最小改动把当前单庭院原型接入「大地图 + 多人多房屋 + 平台数据库」，且切换后端不改玩法代码。

## 一、全局坐标与地块

```
世界坐标 (world_x, world_y)  —— 全局连续，单位 = 现有逻辑像素
  └─ Parcel(parcel_x, parcel_y)  —— 地块网格，尺寸 1492 × 995
       origin = (parcel_x * 1492, parcel_y * 995)
        └─ Item(world_x, world_y, w, h, kind, level, owner_id)
```

- 当前玩家庭院 = `Parcel(0, 0)`；相机把它投影到屏幕 `(392, 42)`，因此现有画面与交互零变化。
- 大地图中相邻地块 `Parcel(1,0)`、`Parcel(0,-1)` 等直接按同一公式定位；玩家走出自家栅栏即进入邻居地块，无需重写坐标系统。
- `GARDEN` 常量只允许出现在 `world.gd` 的相机投影层；`sim.gd` 与数据层一律使用 `world` 坐标。

## 二、核心数据模型（JSON / DB 同构）

```json
{
  "schema_version": 7,
  "player": {
    "player_id": "local",
    "display_name": "园主",
    "home_parcel": [0, 0],
    "revision": 1
  },
  "world": {
    "parcels": [
      {
        "parcel_id": "0,0",
        "origin": [0, 0],
        "owner_id": "local",
        "level": 1,
        "roads": ["20,6"],
        "items": [
          {"id": "bed_0", "kind": "bed", "plot": 0,
           "world_x": 958.7, "world_y": 465.4, "w": 158.4, "h": 110.0,
           "owner_id": "local", "level": 1}
        ],
        "houses": [
          {"house_id": "house_local_0", "parcel_id": "0,0",
           "owner_id": "local", "world_x": 620.0, "world_y": 250.0,
           "interior": {"level": 1, "decor": []}}
        ]
      }
    ]
  },
  "economy": {
    "coins": 25, "hearts": 5, "score": 0, "inventory": {},
    "orders": [], "upgrades": {}, "counters": {}
  },
  "sync": {"pending": false, "last_synced_revision": 0}
}
```

- `owner_id`：单机为 `local`；接入平台后为服务端玩家 ID。访问他人地块时 `owner_id != player.player_id`，玩法逻辑据此切只读/访客模式。
- `house` 独立于 `item`：房屋可有多个、可归属不同玩家、可带独立 `interior` 状态，是室内装修与多人互访的锚点。
- `revision`：每次成功保存单调递增，用于云端乐观锁。

## 三、持久化后端抽象

`scripts/save_backend.gd` 提供统一接口，玩法层只依赖此接口：

| 方法 | 说明 |
|---|---|
| `load_state(player_id) -> Dictionary` | 读取完整状态；空档返回 `{}` |
| `save_state(player_id, payload) -> bool` | 写入；本地原子写 `.tmp` + 改名，云端带 `revision` 乐观锁 |
| `backend_name() -> String` | `"local"` / `"cloud"` |

实现：
- `LocalFileBackend`（当前启用）：`user://quillmead_save.json`，`.tmp` + 原子改名 + 残留恢复。
- `CloudHttpBackend`（契约已定义，待平台服务上线接入）：`GET/PUT /v1/players/{player_id}/state`，请求头 `If-Match: <revision>`，请求体含 `client_nonce` 保证幂等；409 冲突时拉取服务端状态并按 `revision` 合并；离线失败置 `sync.pending = true`，本地继续可玩，联网后重放。

## 四、平台数据库表（服务端）

| 表 | 主键 | 关键字段 | 用途 |
|---|---|---|---|
| `players` | `player_id` | `display_name`, `home_parcel_x`, `home_parcel_y`, `revision`, `created_at` | 账号与出生点 |
| `parcels` | `parcel_id` | `owner_id`, `level`, `world_x`, `world_y`, `revision` | 地块归属与等级 |
| `parcel_items` | `item_id` | `parcel_id`, `owner_id`, `kind`, `world_x`, `world_y`, `w`, `h`, `level`, `state_json` | 可移动物件 |
| `parcel_roads` | `parcel_id, tile_key` | `tile_key`, `level` | 自由道路瓦片 |
| `houses` | `house_id` | `parcel_id`, `owner_id`, `world_x`, `world_y`, `interior_json` | 多房屋与室内状态 |
| `inventories` | `player_id, item_key` | `qty` | 背包 / 仓库 |
| `orders` | `order_id` | `player_id`, `week_no`, `items_json`, `reward`, `done` | 每周集市订单 |
| `sync_log` | `id` | `player_id`, `client_nonce`, `revision`, `payload_hash`, `created_at` | 幂等与冲突审计 |

索引：`parcels(owner_id)`、`parcel_items(parcel_id)`、`houses(parcel_id, owner_id)`、`sync_log(player_id, client_nonce)` 唯一。

## 五、迁移策略

- `schema_version` 单调增长，旧档走 `from_dict` 迁移：补 `player`、`world.parcels[0]`、把既有 `yard.items/roads` 平移到 `Parcel(0,0)` 的全局坐标（加 `GARDEN.position` 偏移），经济与进度不清零。
- 服务端下发字段缺失时客户端用默认值补齐，不覆盖已有高版本字段。
