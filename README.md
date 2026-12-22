# secret_garden — Quillmead Garden

一个会随时间生长的像素风花园 Android 小游戏（Godot 4.6 / GDScript）。

## 玩法

- **时间**：1x 速度下 1 个游戏日 = 真实 60 秒；1 年 = 春 / 夏 / 秋 / 冬 4 季 × 3 周 × 7 天。支持暂停、2x、4x 与 `+1d` 直接跳到下一天。
- **菜畦（3×3）**：点空地播种当前选中的作物；再点浇水；成熟后点击收获。缺水生长变慢，过季会枯萎，成熟 6 天不收会枯死。
- **作物（7 种）**：Tomato / Carrot / Squash / Spinach / Pumpkin / Onion / Beetroot。左侧清单可点击切换种子。
- **鱼池**：点池水投喂锦鲤（冬季结冰不可投喂），鱼群会聚过来冒泡。
- **樱花树**：春夏秋随季节变化；夏 / 秋季节会掉果子，落地后点击可拾取。
- **风与天气**：风会吹动作物、花瓣、落叶和雪花；每天有约 20% 概率下雨（雨天自动浇水并显示雨丝）。
- **小屋**：点屋门，小人会沿小路走过去，门打开后进入室内场景；室内点木门返回花园。室内装修与玩法为后续扩展预留。
- **存档**：每 5 秒 / 切后台自动保存到 `user://quillmead_save.json`。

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
tests/                   无头自动测试：smoke（模拟核心）、e2e（进出门状态机）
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
# 导出 Android debug APK（需 Android SDK + JDK17 + export_templates 4.6.3）
godot --headless --path . --export-debug "Android" build/QuillmeadGarden.apk
```

## 素材与版权说明

- 花园与室内底图：AI 生成（ImageGen），高分辨率原图保留在 `art_src/`（不参与打包）。
- 作物、锦鲤、角色、粒子、门等动态元素：`world.gd` 内程序化像素绘制。
- 音效与环境音：`audio.gd` 运行时合成，未使用任何第三方游戏音频（如《梦幻西游》等版权音频）。
