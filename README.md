# secret_garden — 秘密花园（Quillmead Garden）

一个会随时间生长、可经营的中文像素风花园 Android 游戏（Godot 4.6 / GDScript）。

## 玩法（v2 经营循环）

- **目标**：经营花园完成每周集市订单；撑满 1 年（84 天）通关；5 颗爱心被漏单扣光则失败。结算弹层可「重新开始」或通关后「继续玩」。
- **时间**：1x 下 1 个游戏日 = 真实 60 秒；1 年 = 春 / 夏 / 秋 / 冬 4 季 × 3 周 × 7 天。支持暂停、2x、4x、`+1d` 跳到下一天。结算弹层未确认时时间冻结。
- **经济**：初始 25 金币 / 5 爱心。播种扣种子钱（种子价 2~5c）；收获时优先交付订单，订单完成发放赏金，全部完成再 +5c 周奖励；未被订单需要的作物按出售价直接卖钱（4~10c）；树下落果可拾取换 2c。没钱没作物时每天清晨村里接济 4c 防死局。
- **每周订单（MARKET ORDERS）**：每周一生成 2 单（限定当季作物，数量 2~3 个、或两种作物混合），周结算时若本周有未完成订单扣 1 爱心（每周最多扣 1），每完成一单回 1 爱心（上限 5）；冬季为休耕周不派单也不扣心。第 1 周是教学单（收成熟的 Beetroot）。
- **菜畦（3×3）**：点空地播种当前选中种子；点生长中的作物浇水（不浇只长 35% 速度，次日清晨失效，雨天自动浇）；成熟后点击收获。成熟 6 天不收会枯萎；非当季作物会枯萎（除非买温室）。
- **作物（7 种）**：Tomato / Carrot / Squash / Spinach / Pumpkin / Onion / Beetroot，各有当季与生长天数（2~5 天）。
- **村舍商店（升级）**：
  - `Watering Can II` 28c：每天自动浇水。
  - `Greenhouse` 48c：过季作物也能正常生长（冬季也能种了卖钱）。
- **鱼池**：点池水投喂锦鲤（冬季结冰不可投喂）。
- **樱花树 / 落果**：夏、秋落果，落地后点击拾取。
- **小屋**：点屋门，小人沿小路走过去，门打开后进入室内场景；室内点木门返回花园（室内装修/玩法为后续扩展）。
- **风与天气**：风会吹动作物、花瓣、落叶和雪花；每天约 20% 概率下雨（雨天显示雨丝并自动浇水）。
- **持久化**：存档在 `user://quillmead_save.json`（v2 JSON）。触发时机：每次有效点击立即落盘、有改动 0.5 秒内自动存、每 5 秒定时存、切后台 / 失焦 / 返回键 / 关窗各存一次。写盘用 `.tmp` + 原子改名（主档缺失时自动从 `.tmp` 恢复），不怕杀进程写坏。重启 APP 自动读档续玩（金币、爱心、分数、订单进度、菜畦、升级、季节时间都保留）。v1 旧档自动迁移（补经营默认值并按当前周补开订单，进度不清零）。

## 目录

```
project.godot            Godot 工程配置（1920x1080 横屏，gl_compatibility）
main.tscn                主场景：Main + World + Hud
scripts/sim.gd           模拟核心：日历/季节/菜畦状态机/收成/存档（与绘制解耦）
scripts/world.gd         场景与动态层：四季底图、像素作物、锦鲤、风与粒子、落果、角色、屋门与室内切换
scripts/hud.gd           左侧信息面板：周数、季节进度、提示、速度按钮、作物清单、日志、统计
scripts/audio.gd         程序合成音效与环境音（运行时生成 PCM，无第三方音频素材）
scripts/main.gd          入口：输入分发、存档、截图自检模式
assets/art/              四季花园与室内像素底图（1492x995）
tests/                   无头自动测试：smoke（经营玩法）、e2e（进出门）、persist（双启动持久化）、soak（4x 压力）
```

## 开发 / 运行

需要 Godot 4.6.x（本机：`D:/GODOT/Godot_v4.6.3-stable_win64_console.exe`）。

```bash
# 导入资源
godot --headless --path . --import
# 直接运行（桌面）
godot --path .
# 无头测试
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/e2e.gd
godot --headless --path . --script res://tests/persist.gd -- --save=user://persist_test_save.json
godot --headless --path . --script res://tests/soak.gd -- --secs=30 --startday=20
# 导出 Android debug APK（需 Android SDK + JDK17 + export_templates 4.6.3）
godot --headless --path . --export-debug "Android" build/QuillmeadGarden.apk
```

## 素材与版权说明

- 花园与室内底图：AI 生成（ImageGen），高分辨率原图与 AI 原始精灵大图保留在 `art_src/`（不参与打包）。
- 人物、锦鲤、7 种作物与幼苗/生长期贴图：AI 生成的独立像素精灵图（`assets/sprites/`），随风摆动/朝向/走路起伏由 `world.gd` 驱动。
- 粒子、落果、门、天气：`world.gd` 程序化绘制。
- 配乐：`assets/audio/pastoral.ogg`，约 3 分钟原创田园纯音乐（D 大调，72 BPM，长笛+分解和弦+弦垫+贝斯），由 `tools/make_audio.py` 合成，循环通过 finished 信号重播。
- 音效：`assets/audio/*.ogg`（点击/播种/浇水/收获/投喂/报时/拒绝/开门），均由 `tools/make_audio.py` 合成；不使用任何第三方游戏音频（如《梦幻西游》等版权音频）。
