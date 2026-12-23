# secret_garden — 秘密花园（Quillmead Garden）

一个会随时间生长、可缩放、可经营的中文像素风花园 Android 游戏（Godot 4.6 / GDScript）。

## 玩法（v6 可移动物件与属性量化版）

- **目标**：经营花园完成每周集市订单；撑满 1 年（84 天）通关；5 颗爱心被漏单扣光则失败。结算弹层可「继续经营」或「新开花园」。
- **时间**：1 个游戏日 = 真实 60 秒；1 年 = 春 / 夏 / 秋 / 冬 4 季 × 3 周 × 7 天。正式版**不含加速/跳天面板**，结算弹层未确认时时间冻结。
- **画面缩放与平移**：右下角 `＋ / 复位 / －` 按钮；手机双指捏合缩放、单指拖拽平移；桌面滚轮缩放、按住左键拖拽。缩放范围 0.55×~3.2×（缩小可看全扩建后的大院），HUD 固定在屏幕坐标，世界点击自动做坐标转换。
- **庭院升级制度**：6 级庭院（初建小院 9 格 → 南扩小院 12 格 → 宽田庭院 15 格 → 围合大院 18 格 → 庄园庭院 21 格 → 植物庄园 24 格），每级扣金币解锁新一排木框菜畦、外栅栏随之下移、庭院面积真实扩大；升级后镜头自动缩放到能看全整个庭院。新地块与原有 9 块一样支持播种/浇水/收获/入背包。
- **可移动物件与属性量化**：菜畦、鱼池、樱花树已从底图拆成独立透明精灵，按住拖动即可自由摆放（位置自动存档，所有点击命中/鱼群游动/落果位置都跟随新坐标）；道路、池塘、果树、菜畦均为庭院等级属性，升级自动提升：道路 Lv1→3（土路→碎石→石板）、池塘 Lv1→3（锦鲤 8→10→12 条，池面扩大）、果树 Lv1→3（落果频率与每次掉果数增加）、菜畦 Lv1→3（生长速度每级 +8%）。点「围栏规划 · 大地图入口」可查看当前全部物件属性。
- **围栏规划入口（未来扩展位）**：商店「围栏规划 · 大地图入口」以及点击外栅栏均可打开说明弹框；存档中 `yard` 字典已预留 `fence.segments / editable / unlock_level`、`bounds`、`owner`、`multiplayer` 字段，供后续接入大地图、多人庭院与自由圈地。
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
- **风与天气**：风会吹动作物、花瓣、落叶和雪花；每天约 20% 概率下雨（雨天显示雨丝并自动浇水）。

## 持久化

存档在 `user://quillmead_save.json`（v5 JSON，含背包库存、庭院等级、`yard.items` 可移动物件坐标与 `yard.attributes` 物件等级）。触发时机：每次有效点击或拖拽结束立即落盘、有改动 0.5 秒内自动存、每 5 秒定时存、切后台 / 失焦 / 返回键 / 关窗各存一次。写盘用 `.tmp` + 原子改名（主档缺失时自动从 `.tmp` 恢复）。v1~v4 旧档自动迁移并补默认物件布局，进度不清零。

## 目录

```
project.godot            Godot 工程配置（1920x1080 横屏，移动端 Vulkan，关闭触摸模拟鼠标）
main.tscn                主场景：Main + World + Hud
scripts/sim.gd           模拟核心：日历/季节/菜畦/背包/订单/升级/存档（与绘制解耦）
scripts/world.gd         场景与动态层：四季底图、像素作物/精灵、锦鲤、小动物、树摇、风与粒子、屋门与室内
scripts/hud.gd           左侧信息面板（含背包/仓库/订单/商店/日志）、右下角缩放控件、确认弹框与结算弹层
scripts/audio.gd         OGG 配乐与音效播放
scripts/main.gd          入口：缩放平移、输入分发、确认弹框、存档、截图自检模式
assets/art/              四季干净基础层（base_*.jpg，物件原位已回填草地）与室内底图
assets/objects/          从底图拆出的四季可移动物件精灵（菜畦/鱼池/树）与锚点清单
assets/sprites/          农夫、锦鲤、7 种作物与幼苗/生长期 AI 像素精灵图
assets/audio/            原创 3 分钟田园配乐 + 8 个原创音效（OGG）
assets/fonts/            内嵌开源 Noto Sans SC（OFL）
tests/                   无头自动测试：smoke / objects / yard / e2e / persist / input / zoom / soak
tools/make_audio.py      原创配乐与音效合成脚本
tools/extract_objects.py 从底图拆出可移动物件并回填草地的零积分处理脚本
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
godot --headless --path . --script res://tests/persist.gd -- --save=user://persist_test_save.json
godot --headless --path . --script res://tests/soak.gd -- --secs=30 --startday=20
godot --headless --path . --export-debug "Android" build/QuillmeadGarden.apk
```

## 素材与版权说明

- 花园与室内底图：AI 生成（ImageGen），高分辨率原图保留在 `art_src/`（不参与打包）；`tools/extract_objects.py` 从原图零积分拆出可移动菜畦/鱼池/树并回填同图草地纹理生成 `base_*.jpg`。
- 人物、锦鲤、7 种作物与幼苗/生长期贴图：AI 生成的独立像素精灵图（`assets/sprites/`）。
- 小动物（兔子/麻雀）：程序化像素字符画生成的硬边贴图（`world.gd`），零外部素材、放大后仍清晰。
- 粒子、落果、门、天气：`world.gd` 程序化绘制。
- 配乐：`assets/audio/pastoral.ogg`，180 秒原创田园纯音乐（D 大调，72 BPM，长笛+分解和弦+弦垫+贝斯），由 `tools/make_audio.py` 合成，循环通过 `finished` 信号重播。
- 音效：`assets/audio/*.ogg`（点击/播种/浇水/收获/投喂/报时/拒绝/开门），均由 `tools/make_audio.py` 合成；不使用任何第三方游戏音频。
