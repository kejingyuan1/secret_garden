# secret_garden — 秘密花园（Quillmead Garden）

> 设计基线见 [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md)（游戏设计 / 美术基调 / 可玩性硬指标），扩展架构见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)（大地图 / 多人多房屋 / 平台数据库契约）。所有改动先过这两份文档。

一个会随时间生长、可缩放、可经营的中文像素风花园 Android 游戏（Godot 4.6 / GDScript）。

## 玩法（v11 独立精灵与自由道路版）

- **目标**：经营花园完成每周集市订单；撑满 1 年（84 天）通关；5 颗爱心被漏单扣光则失败。结算弹层可「继续经营」或「新开花园」。
- **时间**：1 个游戏日 = 真实 60 秒；1 年 = 春 / 夏 / 秋 / 冬 4 季 × 3 周 × 7 天。正式版**不含加速/跳天面板**，结算弹层未确认时时间冻结。
- **全屏自适应**：视口采用 `canvas_items + expand`，全面屏手机（如 20:9）不再有左右黑边；多出的区域铺满同季草地纹理（无纯色边），花园居中，HUD 与缩放控件自动贴边。
- **画面缩放与平移**：右下角 `＋ / 复位 / －` 按钮；手机双指捏合缩放、单指拖拽平移；桌面滚轮缩放、按住左键拖拽。缩放范围 0.55×~3.2×（缩小可看全扩建后的大院），HUD 固定在屏幕坐标，世界点击自动做坐标转换。
- **贴地奔跑与绕障**：点空地后农夫沿避开菜畦/鱼池/树的路径跑过去；`tools/make_farmer_anim.py` 基于 AI 不同跑相（跨步 / 腾空收腿 / 反相跨步），其中侧面反相帧由四肢像素块镜像互换生成，产出四方向各 8 帧真逐帧跑动表（左右朝向由水平镜像实现），手脚交替大幅摆动且靴底与地面阴影共用同一锚点；沿自铺道路奔跑速度 +35%。右下角缩放控件为像素木牌 + 像素放大镜/全景图标（无文字、无比例数字）。
- **整圈像素栅栏与前后遮挡（Y 排序）**：四周木栅栏由 `world.gd` 程序化绘制（尖顶木桩 + 双横栏 + 钉点 + 冬季积雪，随季节与庭院等级变化，南门路面与道路瓦片无缝衔接），彻底废弃旧抠图层；按农夫脚底 y 与底部前景栅栏中心排序绘制，站在栅栏后方时栅栏遮挡人物下半身，站在前方时人物盖住栅栏；点栅栏农夫会走到栅栏前并敲响它。
- **返回键确认**：已关闭 `quit_on_go_back`；按返回键或 ESC 先自动存档并弹框「要离开花园吗？」，选「继续玩」或「退出游戏」才执行。
- **庭院升级制度**：6 级庭院（初建小院 9 格 → 南扩小院 12 格 → 宽田庭院 15 格 → 围合大院 18 格 → 庄园庭院 21 格 → 植物庄园 24 格），每级扣金币解锁新一排木框菜畦、外栅栏随之下移、庭院面积真实扩大；升级后镜头自动缩放到能看全整个庭院。新地块与原有 9 块一样支持播种/浇水/收获/入背包。
- **独立精灵与可移动物件**：底图已换为**纯草地**（不含任何道路/物件/栅栏），菜畦、鱼池、樱花树、小屋全部是独立 AI 像素精灵，移动后原位零残留。**长按 0.42 秒**进入拖动：物件虚化、落点实时显示**绿色（可放）/红色（被小屋、栅栏或其它物件挡住）**；松手绿色才弹框确认，红色直接拒绝并回原位；短按或滑动不误拖，门与门前站位随小屋移动。池塘、果树、菜畦、道路均为庭院等级属性，升级自动提升：道路 Lv1→3（土路→碎石→石板）、池塘 Lv1→3（锦鲤 8→10→12 条，池面扩大）、果树 Lv1→3（落果频率与每次掉果数增加）、菜畦 Lv1→3（生长速度每级 +8%）。
- **道路规划 · 任意划分道路**：道路不再画在底图里，而是 32px 像素道路瓦片精灵层（`yard.roads` 稀疏字典）。点商店「道路规划 · 自由铺路」进入编辑模式，右下角像素工具牌可切换「铺路 / 铲路 / 完成」，点任意格子铺设或铲除，即时落盘；移动菜畦后道路留在原地，可单独铲除或重铺。
- **围栏规划入口（未来扩展位）**：点击外栅栏可打开说明弹框；存档中 `yard` 字典已预留 `fence.segments / editable / unlock_level`、`bounds`、`owner`、`multiplayer` 字段，供后续接入大地图、多人庭院与自由圈地。
- **经济与背包**：初始 25 金币 / 5 爱心。收获作物先进入**背包/仓库**，在背包点「交付」供给订单、点「卖出」换金币（4~10c），也可直接点订单卡片一键交付。完成订单发赏金，全部完成再 +5c；落果拾取 +2c。金币和作物都为空时村里接济 4c 防死局。
- **每周订单**：每周一生成 2 单（限定当季作物），周结算时若本周有未完成订单扣 1 爱心（每周最多扣 1），每完成一单回 1 爱心（上限 5）；冬季休耕不派单不扣心。第 1 周为教学单（收成熟甜菜根并交付）。
- **菜畦（3×3）**：点空地播种；点生长中作物浇水；成熟后点击收获入背包。成熟 6 天不收会枯萎；非当季作物会枯萎（除非买温室）。
- **作物（7 种）**：番茄 / 胡萝卜 / 西葫芦 / 菠菜 / 南瓜 / 洋葱 / 甜菜根，各有当季与生长天数（2~5 天）。
- **村舍商店**：`洒水壶 II` 28c 每天自动浇水；`温室` 48c 过季也能种。
- **全场景可点反馈**：
  - **樱花树**：点击树冠晃动，花瓣 / 落叶 / 雪花大量飘散，夏秋掉落可拾取的果子。
  - **小动物**：兔子、麻雀在草地与小路漫步；点击会受惊蹦跳 / 扑翅飞走，带起尘土或羽毛。
  - **鱼池**：点水面投喂锦鲤（群鱼聚拢、涟漪、水花、冒泡）；直接点某条锦鲤会让它摆尾窜开；冬季冰面可敲出冰屑。
  - **屋门**：点击后农夫走到门前、木门打开透出暖光，并**弹框询问「要进小屋看看吗？」**；选择「留在花园」门会关上，选择「进入小屋」淡入室内；室内点木门返回花园。
  - **环境物件**：点烟囱冒炊烟、点藤架落叶、点灌木飞蝴蝶、点花丛飘花瓣、点石灯闪光、点篱笆起微尘；点空地农夫会走过去。
- **每日小事与场景收益**：每天确定性刷新 2 项小事（浇水/收获/摇树/喂鱼/铺路/亲近动物/布置庭院），全部完成 +4 金 +1 魅力。摇树春得花瓣、冬得枯枝、夏秋落果；喂鱼有概率得鲜锦鲤；点兔子/麻雀累积好感，每满 5 点产出兔子草蛋/麻雀羽毛并回 1 心；装饰互动累积魅力，每满 10 点村庄赞赏 +3 金。采集资源均在背包卖出，花园手账记录作物图鉴与魅力进度。
- **自主节奏（回屋休息）**：进小屋后点右侧木床可休息到次日，完整结算作物、天气、订单与每日小事；无需开发者加速面板。
- **风与天气**：风会吹动作物、花瓣、落叶和雪花；每天约 20% 概率下雨（雨天显示雨丝并自动浇水）。

## 持久化

存档在 `user://quillmead_save.json`（v8 JSON，含 `player` 身份、`world` 大地图全局地块/物件/房屋契约、`sync` 同步状态、每日小事、采集资源、动物好感、庭院魅力与图鉴，以及背包库存、庭院等级与 `yard` 运行时视图）。持久化统一走 `scripts/save_backend.gd`：本地原子写后端已启用，云端 REST 契约（乐观锁 + 幂等）已定义，切换后端不改玩法代码。触发时机：每次有效点击或拖拽结束立即落盘、有改动 0.5 秒内自动存、每 5 秒定时存、切后台 / 失焦 / 返回键 / 关窗各存一次。写盘用 `.tmp` + 原子改名（主档缺失时自动从 `.tmp` 恢复）。v1~v7 旧档自动迁移并补默认物件与道路布局，进度不清零。

## 服务端与多账号

服务端 `server/app.py`（Python 3.13 标准库 HTTP + MySQL / PyMySQL，无本地文件数据库）：

```bash
pip install -r server/requirements.txt
export MYSQL_HOST=127.0.0.1 MYSQL_PORT=3306 MYSQL_USER=root MYSQL_PASSWORD=... MYSQL_DB=quillmead
python server/app.py --host 0.0.0.0 --port 9876
```

容器化一键部署（MySQL 8.0 持久化卷 + 服务端）：

```bash
cd server && cp .env.example .env && 填好密码
docker compose up -d --build
```

- 左上角「账号 ›」进入登录 / 注册 / 离线游玩；登录后可查看「邻里庭院」并只读预览其他园主的地块。
- 密码 PBKDF2-HMAC-SHA256 加盐存储，Bearer Token 鉴权；服务端强校验 token 与路径 `player_id` 一致，完整存档仅本人可读写。
- 登录态下每次保存先本地分档原子写（`user://quillmead_save_<player_id>.json`），再异步双写云端：`If-Match` 乐观锁 + `client_nonce` 幂等；409 按服务端 revision 合并本地摆放/背包/资源后重试一次；离线时本地继续可玩并标记待同步。
- 数据表与 API 契约见 `docs/ARCHITECTURE.md`。

## 目录

```
project.godot            Godot 工程配置（1920x1080 横屏自适应 expand，移动端 Vulkan，关闭触摸模拟鼠标与返回键直接退出）
main.tscn                主场景：Main + World + Hud
scripts/sim.gd           模拟核心：日历/季节/菜畦/背包/订单/升级/存档（与绘制解耦）
scripts/world.gd         场景与动态层：四季底图、像素作物/精灵、锦鲤、小动物、树摇、风与粒子、屋门与室内
scripts/hud.gd           左侧信息面板（含背包/仓库/订单/商店/日志）、右下角缩放控件、确认弹框与结算弹层
scripts/world_model.gd   全局世界坐标与玩家/地块/物件/房屋契约
scripts/save_backend.gd  统一存档后端（本地分档原子写 + 云端 REST 契约 + 凭据缓存）
scripts/cloud_client.gd  云端账号与存档 HTTP 客户端（串行请求队列、乐观锁与幂等）
scripts/auth_ui.gd       全中文账号面板（登录/注册/离线/邻里只读预览）
server/app.py            MySQL + 标准库 HTTP 服务端（8 张业务表 + 会话/快照）
server/Dockerfile        服务端容器镜像
server/docker-compose.yml MySQL 8.0 持久化卷 + 服务端一键部署
scripts/audio.gd         OGG 配乐与音效播放
scripts/main.gd          入口：缩放平移、输入分发、确认弹框、存档、截图自检模式
assets/art/              四季纯草地底图（meadow_*.jpg，无任何路/物件）与室内底图；栅栏由 world.gd 程序化绘制
assets/objects/          独立 AI 像素精灵（菜畦/鱼池/小屋/四季树）与三档可平铺道路瓦片
assets/sprites/          农夫、锦鲤、7 种作物与幼苗/生长期 AI 像素精灵图
assets/audio/            原创 3 分钟田园配乐 + 8 个原创音效（OGG）
assets/fonts/            内嵌开源 Noto Sans SC（OFL）
assets/palette.json      从最初基调原图采样的权威色板
tests/                   无头自动测试：smoke / objects / yard / ui / e2e / persist / input / zoom / roads / architecture / p1 / soak / cloud；服务端 API 实测 server_api.py
tools/make_audio.py      原创配乐与音效合成脚本
tools/build_new_assets.py 将 AI 洋红底精灵抠为透明 PNG、派生秋/冬树与道路瓦片
tools/rebuild_meadow.py 从原版底图采样纯草纹理块重建四季草地底图
tools/normalize_art.py  统一精灵像素密度与色阶粒度（美术基调规范化）
tools/process_pending_assets.py 抠图/规范化 11 张补充精灵（秋冬季树与冰池/花丛/野花/动物/落果/栅栏段/道路瓦片）
tools/make_farmer_anim.py 从 AI 跑姿生成农夫正面/背面逐帧跑动精灵表
tools/hidden_shot.py    屏外运行截图自检（不弹出游戏窗口）
```

## 开发 / 运行

需要 Godot 4.6.x（本机：`D:/GODOT/Godot_v4.6.3-stable_win64_console.exe`）。

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/e2e.gd
godot --headless --path . --script res://tests/input.gd
godot --headless --path . --script res://tests/zoom.gd
godot --headless --path . --script res://tests/yard.gd
godot --headless --path . --script res://tests/objects.gd
godot --headless --path . --script res://tests/ui.gd
godot --headless --path . --script res://tests/roads.gd
godot --headless --path . --script res://tests/architecture.gd
godot --headless --path . --script res://tests/p1.gd
godot --headless --path . --script res://tests/persist.gd -- --save=user://persist_test_save.json
godot --headless --path . --script res://tests/soak.gd -- --secs=30 --startday=20
python tests/server_api.py http://127.0.0.1:9876
godot --headless --path . --script res://tests/cloud.gd -- --endpoint=http://127.0.0.1:9876
godot --headless --path . --export-debug "Android" build/QuillmeadGarden.apk
```

## 素材与版权说明

- 纯草地底图：从原版四季底图采样「大块平涂 + 稀疏草簇」纯草纹理块、随机镜像拼贴而成（`tools/rebuild_meadow.py`），零残留且与原画质感一致。物件精灵：AI 生成（ImageGen），洋红底原图保留在 `assets/raw_gen/`（`.gdignore` 不参与打包）；`tools/build_new_assets.py` 用边缘连通域抠出透明精灵，并派生秋/冬树与冬季池面，以及三档道路瓦片。旧整图与旧抠图产物保留在 `art_src/` 不打包。
- 人物、锦鲤、7 种作物与幼苗/生长期贴图：AI 生成的独立像素精灵图（`assets/sprites/`）。
- 小动物（兔子/麻雀）：程序化像素字符画生成的硬边贴图（`world.gd`），零外部素材、放大后仍清晰。
- 粒子、落果、门、天气：`world.gd` 程序化绘制。
- 配乐：`assets/audio/pastoral.ogg`，180 秒原创田园纯音乐（D 大调，72 BPM，长笛+分解和弦+弦垫+贝斯），由 `tools/make_audio.py` 合成，循环通过 `finished` 信号重播。
- 音效：`assets/audio/*.ogg`（点击/播种/浇水/收获/投喂/报时/拒绝/开门），均由 `tools/make_audio.py` 合成；不使用任何第三方游戏音频。
