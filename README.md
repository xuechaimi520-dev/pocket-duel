# Pocket Duel — 双人同屏掌机格斗（Godot 4.8 桌面版）

左右各一台复古掌机，上方小屏分屏显示同一场战斗（各自镜头跟随自己的角色），下方摇杆 + 四个按键。
1280×720，GL Compatibility 渲染，全部节点由脚本搭建。

## 街机版

详见[操作、模式与存档说明](docs/街机版说明.md)。首页可直接进入双人对战、单人闯关、人机挑战、自由训练、生存擂台。电脑默认大屏，Tab 切换到双掌机模式，F11 全屏。四位新增像素角色（唐展、哈基米、咕咕嘎嘎、睡衣灭霸）在对战/人机/训练/生存中默认直接解锁，苍雷与赤焰可通过单人闯关解锁或在自由训练中直接试用。

Windows 版可在 Godot 4.8 的项目导出中选择 Windows Desktop，安装匹配的官方导出模板，并先创建 build/windows 目录。桌面版使用 OpenGL 兼容渲染。下面原版的 A/B/C/D 菜单说明指对战大厅。

运行核心机制回归测试时，指定本机 Godot 4.8 程序并切换到项目根目录。预期输出为 ARCADE_CHECKS 47 FAILED 0。两次测试的日志都不应出现 SCRIPT ERROR。完整闯关测试的最后一行应包含 cleared_count=3。

```powershell
$env:PD_NO_SAVE='1'
godot --headless --path . --fixed-fps 60 --quit-after 900 res://tests/arcade_checks.tscn
$env:PD_PLAY_AUTO='all'
godot --headless --path . --fixed-fps 60 --quit-after 30001 res://scenes/stage_play.tscn
```

## 仓库

- GitHub：<https://github.com/D1sTill/pocket-duel>（游戏第一个版本，标签 `v1.0`）
- 克隆后用 Godot 4.8 打开 `project.godot` 即可运行；以下内容不入库：`.godot/`（导入缓存，打开工程自动重建）、
  `build/`（导出的 APK，用下方命令重新导出）、`tools/pixelfx/`（pixelfx 特效库的第三方克隆，重新导出特效时才需要自行 clone）。

## 运行

```powershell
& 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --path 'E:\游戏设计\游戏\pocket-duel'
```

键盘映射：

| | 移动 | 跳 | 蹲 | A | B | C | D |
|---|---|---|---|---|---|---|---|
| 1P | A / D | W | S | J | K | L | I |
| 2P | ← / → | ↑ | ↓ | 小键盘1 | 小键盘2 | 小键盘3 | 小键盘5 |

`F` 切换 2P 画面旋转 180°，`Esc` 返回菜单；首页（菜单）按 `C` 唤出连招表，再按 `C` / `Esc` 或点右上角 `×` 关闭
（`C` 指 1P 的 L 键 / 2P 的小键盘3，字母 C 键也认）。
连招表**分屏显示**：两台掌机的小屏各画一份，× 在各自屏幕的右上角（2P 屏幕翻转时跟着翻）。

## 导出 Android APK

调试包（直接可装手机）：

```powershell
& 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe' --headless --path 'E:\游戏设计\游戏\pocket-duel' --export-debug "Android" 'E:\游戏设计\游戏\pocket-duel\build\PocketDuel-debug.apk'
```

- 产物在 `build/PocketDuel-debug.apk`（约 44 MB），交付目录 `E:\游戏设计\游戏\双人格斗小游戏\PocketDuel-debug.apk` 放同一份。
- 预设：`export_presets.cfg` 的 `"Android"`（非 Gradle 构建，用 Godot 4.8 自带的 `android_debug.apk` 模板；只打 `arm64-v8a`；
  包名 `com.ly.pocketduel`，应用名「双人格斗」，版本 1.0 / code 1，minSdk 24，targetSdk 36）。
- `project.godot` 里与安卓有关的项：`config/icon="res://icon.png"`（`icon.png` 是 512×512 启动图标）、
  `display/window/handheld/orientation=4`（传感器横屏）、`rendering/textures/vram_compression/import_etc2_astc=true`（安卓导出强制要求）。
- 导出排除 `tools/*, README.md, art/chars/*/portrait_src.png, art/stages/gen/*`（运行时用不到，省约 6 MB）。
- 环境（已配好，换机器时照做）：
  - Godot 4.8 Steam 版是自包含模式，编辑器设置读 `D:\steam\steamapps\common\Godot Engine\editor_data\editor_settings-4.8.tres`：
    `export/android/java_sdk_path = "C:/Users/asus/.jdks/jbr-17.0.14"`（JDK 17）、
    `export/android/android_sdk_path = "C:\Users\asus\AppData\Local\Android\Sdk"`、
    `export/android/debug_keystore = "D:/steam/steamapps/common/Godot Engine/editor_data/keystores/debug.keystore"`（口令 `android`）。
  - Android SDK 需含 Godot 4.8 校验的 4 个包：`platform-tools`、`build-tools/36.1.0`、`platforms/android-36`、`cmdline-tools/latest`
    （缺哪个会报「找不到 Android SDK 包 'xxx'」，从 dl.google.com 官方 zip 解压到对应目录即可）。
  - 调试 keystore 用 JDK 的 keytool 生成：`-keyalg RSA -alias androiddebugkey -keypass android -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12`。
- 装手机：把 APK 传到手机点开（允许「安装未知来源应用」），或开 USB 调试后
  `& 'C:\Users\asus\AppData\Local\Android\Sdk\platform-tools\adb.exe' install -r 'E:\游戏设计\游戏\双人格斗小游戏\PocketDuel-debug.apk'`。
- 正式发布版：自建 release keystore 后填进预设 `keystore/release*`，再把 `--export-debug` 换成 `--export-release`（release 留空会回退用调试签名）。
- 已知限制：只有 `arm64-v8a`（64 位 ARM 手机，Android 7.0+）；没拦截系统返回键，按返回键会直接退出应用。

## 目录

```
pocket-duel/
├─ project.godot            1280x720 逻辑分辨率 + 安卓横屏 / ETC2 / 图标
├─ export_presets.cfg       Android 导出预设（预设名 "Android"）
├─ icon.png                 512×512 启动图标（奶蛙 + 蓝红分割底）
├─ scenes/main.tscn         主场景
├─ scenes/stage_tree.tscn   单人闯关关卡树
├─ scenes/stage_play.tscn   单人教学 / Boss 战场景
├─ scripts/
│  ├─ main.gd               两个 SubViewport 共享同一 World2D + 触控路由 + 调试分支
│  ├─ core/                 sfx.gd  player_input.gd  ui_kit.gd  campaign.gd(通关存档)
│  ├─ campaign/             stage_lessons.gd(3 关 16 课配置)  stage_play.gd(教学流程/敌人 AI/触控)
│  │                        unlock_data.gd(角色解锁 + Boss 占位)  stage_tree_data.gd(关卡树节点)
│  ├─ fight/                fight_world.gd(回合/选人/选图/判定/飞弹/特效)
│  │                        fighter.gd(状态机 + 招式表 + 搓招 + 克制)
│  │                        stage.gd stage_data.gd(自动生成) roster.gd(自动生成)
│  │                        camera_rig.gd(各自镜头) ai.gd(人机)
│  └─ ui/                   console.gd(掌机外壳 + 摇杆 + 按键 + 屏幕坐标换算)
│                           hud.gd(小屏内 HUD / 菜单 / 选人 / 选图 / 连招表)
│                           play_hud.gd(教学场景 HUD：胶囊 / 触控 / 结算)  stage_tree.gd(关卡树)
├─ art/
│  ├─ chars/p1..p7/         sheet.png + config.json + portrait.png（奶蛙 / 苍雷 / 赤焰 / 唐展 / 哈基米 / 咕咕嘎嘎 / 睡衣灭霸）
│  ├─ stages/               roof.png club.png bamboo.png（最终背景）
│  │                        gen/*.png（生图远景，gen_stage_art.py 的输入）
│  ├─ fx/  title/  src/     fx_sheet.png（旧特效：尘土 / 声波飞弹）+ pixelfx/*.png|json（新特效图集）
├─ audio/  fonts/
├─ pixelproto/arena/        pixelcore 原型沙盒（旧版平台碰撞的数据源，现已不用）
└─ tools/                   gen_stages.py gen_stage_art.py gen_roster.py gen_char_frames.py
                            install_frog_frames.py build_frog_sheet.py gen_sfx.py make_laugh.py
                            make_portraits.py（立绘抠图 → 选人头像）
                            pixelfx_export.py（pixelfx 特效 → art/fx/pixelfx）+ pixelfx/（第三方克隆，.gdignore）
```

## 流程

菜单（A 双人 / B 人机 / C 连招表 / D 翻转 2P）→ 选角色（3 名）→ 选地图（3 张）→ 三局两胜。
连招表由 `hud.gd` 画在每块小屏里（`FightWorld.combo_sheet_open` 控制开关），两屏各一份、各自朝向自己的玩家；
打开期间菜单的 A / B / D 不响应。

**单人闯关**（`scenes/stage_tree.tscn` → `scenes/stage_play.tscn`）：3 关 16 节课，每关「教学课 + 守关 Boss」，
详见 [docs/单人闯关关卡设计.md](docs/单人闯关关卡设计.md)。双人对战的角色靠通关单人闯关解锁：
奶蛙初始可用，通关天台解锁苍雷、通关地下拳馆解锁赤焰；3 位关卡 Boss（铁桩 / 黑曜 / 青岚）先在选人界面下方占位，
暂不可选，后续补齐图集与招式后入池。通关进度存在 `user://campaign.cfg`（`scripts/core/campaign.gd`）。

**地图规则**：双方各选一张。选不同则第 1 局用 1P 的、第 2 局用 2P 的，打到第 3 局从这两张里随机；选同一张则三局同图。

## 招式与克制

基础：A 轻拳（连按三连击）、B 重踢、C 必杀（能量满）、D 防御、↓+D 下蹲防御。

| 招式 | 输入 | 段位 | 备注 |
|---|---|---|---|
| 轻拳三连 | A A A | 中 | 连段中按 B 可派生重踢 |
| 重踢 | B | 中 | 击飞 |
| 扫堂腿 | ↓ + A | 下 | 破站立防御 |
| 下段重踢 | ↓ + B | 下 | 破站立防御 |
| 空中飞踢 / 重踢 | 空中 A / B | 上 | 破下蹲防御 |
| 升龙拳 | ↓ + 前 + A | 上 | 出手时升空 |
| 旋风腿 | ↓ + 前 + B | 中 | 三段命中 |
| 突进踢 | ↓ + 后 + B | 中 | 朝推的方向突进 |
| 气弹 | ↓ + 后 + A | 中 | 消耗 30 能量 |
| 必杀 | C | 中 | 消耗 100 能量 |

**克制**：
- 站立防御挡住中段 / 上段，被**下段**打穿；
- 下蹲防御挡住中段 / 下段，被**上段**打穿；
- 在对手出招前摇里命中 = **COUNTER**（伤害 ×1.25）；
- 对手处于硬直中继续命中 = **连击**，连击数与总伤害显示在 HUD，伤害随连击递减（最低 45%）。

搓招窗口 0.45 秒；键盘可以只按「下 → 前」跳过斜向。指令里的 **前 / 后 = 按下 ↓ 那一刻的朝向**（见下方"朝向"）。

## 朝向

朝向由**最近一次水平摇杆 / 方向键输入**决定（推哪边面向哪边），不再自动面向对手。
**所有招式都朝最后推的方向打出**——普通踢、蹲踢、空中踢、搓招都一样。

- 出招前先按摇杆定朝向：推摇杆和按攻击键在同一帧也能朝摇杆方向打出去。
- 连段取消接招时同样重新瞄准，所以连段中途可以转身朝另一边踢。
- 蹲着（按住 ↓）时推摇杆同样会转身，蹲踢也能指向摇杆方向。
- 受击、浮空、KO 期间朝向锁定；空中可以转身。
- 搓招指令里的"前 / 后"按**按下 ↓ 那一刻的朝向**解释：
  - 面向右时 ↓←+B = 突进踢，朝**左**踢出（朝摇杆方向，而不是朝对手）；
  - 面向左时 ↓←+A 里 ← 是"前" → 升龙拳，朝左打出。
  - 想让某个指令招式朝另一边：先推摇杆转到那一边，再搓。
- 按住防御（D）时自动面向对手，否则背对对手时防御无效。
- 被击中后自动面向攻击者。
- 图集里"朝左画"的帧（角色 config 的 `flip_frames`，奶蛙的 17 号高位重踢）显示时翻转方向与朝向相反，
  所以画面上的脚也永远朝摇杆方向，不会朝身后踢。

## 舞台

三张地图都带上下层级：实心块四面挡人，单向平台可从下方穿过、站在上面按 ↓+跳 穿透下落。
平台不再另外画砖块，能站、能挡的全是地图背景里自带的凹凸面（岩石 / 木箱 / 铁桶 / 空调外机 / 屋顶边沿 / 墙裙），
矩形在 `tools/gen_stages.py` 的 `RELIEF` 里。
镜头没有屏幕锁，两人拉开时自动拉远到能同时框住双方（最小缩放 0.28）。

## 调试（环境变量）

| 变量 | 作用 |
|---|---|
| `PD_DEBUG=flow` | 脚本走完 菜单→选人→选图→三局两胜，阶段切换时截图 |
| `PD_DEBUG=moves` | 2P 不动，1P 依次打出全部招式（含搓招 / 下段 / 空中） |
| `PD_DEBUG=guard` | 验证防御高低段克制（4 个用例） |
| `PD_DEBUG=counter` | 验证 COUNTER |
| `PD_DEBUG=facing` | 验证朝向跟随摇杆 + 招式朝摇杆方向打出（每次出招自动截一张 `atk_*.png`；重踢两脚会再补一张 `atk_重踢_b_*.png`） |
| `PD_DEBUG=poses` | 冻结状态机，把 1P 依次摆成 22 个动画的最后一帧并截图（检查帧图集） |
| `PD_DEBUG=climb` | 1P 一路向左 + 一直按住跳（看能不能翻上左侧的岩石 / 箱子） |
| `PD_DEBUG=maps` | 打印回合地图规则抽样结果 |
| `PD_DEBUG=combo` | 开场就打开连招表，第 200 帧模拟点 1P 小屏右上角的 ×（验证分屏显示与关闭） |
| `PD_DEBUG=fx` | 特效验证：1P、2P 依次打 轻击命中 / 轻击被防 / 重击命中 / 必杀飞弹，场上有特效或飞弹时每 2 帧截一张 `fx_*.png` |
| `PD_DEBUG=stage` | 地图验证：两名角色依次站上每块凹凸面的顶面，实心块再从两侧往里推，打印落点并截 `stage_*.png`（配合 `PD_MAP`） |
| `PD_PFX=0` | 关掉 pixelfx 特效，全部退回旧的 `fx_sheet.png`（配合 `PD_DEBUG=fx` 做前后对比） |
| `PD_DEBUG=ai/ko/special/vs/touch` | 人机互殴 / 低血量 / 反复放必杀 / 直接开打 / 打印触控 |
| `PD_MAP=roof\|club\|bamboo` | 指定开局地图 |
| `PD_CHAR=p1..p3` | 指定双方角色 |
| `PD_SHOT_DIR` / `PD_FRAMES` | 截图目录 / 运行帧数 |
| `PD_DEBUG=select` | 直接打开选人界面，第 60 帧截图 `select.png` 并退出（验证解锁卡片与 Boss 占位行） |
| `PD_UNLOCK_ALL=1` | 双人对战全部角色视为已解锁（测双人流程 / 看全解锁选人界面） |
| `PD_NO_SAVE=1` | 不写通关存档（测试用） |
| `PD_TREE_AUTO=1` | 关卡树自动进入第 1 关 |
| `PD_PLAY_STAGE=roof\|club\|bamboo` | 直升指定单人关卡（`res://scenes/stage_play.tscn`） |
| `PD_PLAY_AUTO=1\|all` | 自动点胶囊并按脚本打完全部课（`all` 三关连打后退出） |
| `PD_PLAY_LOG=1` | 打印教学战斗日志与 Boss 状态 |

## 特效（pixelfx）

命中 / 防御 / 重击 / 气弹用的是 [patch-gg/pixelfx](https://github.com/patch-gg/pixelfx)（MIT）的代码绘制特效：
导出成图集，由 `fight_world.gd` 播放。奶蛙的声波飞弹和落地尘土仍是旧的 `art/fx/fx_sheet.png`。

| 游戏里的特效 | pixelfx 特效 | 图集（`art/fx/pixelfx/`） | 播放 |
|---|---|---|---|
| 轻击命中 `hit` | `impacts/hit-spark` | `hit-spark` | 原速，0.30 秒截尾 |
| 重击 / COUNTER / 飞弹命中 `heavy` | `impacts/crit-hit` | `crit-hit` | 1.8 倍速（0.5 秒） |
| 防御 `block` | `impacts/shield-block` | `shield-block` | 2.2 倍速（0.5 秒） |
| 气弹 / 必杀（苍雷 / 赤焰） | `projectiles/plasma-shot` 换色 | `plasma-blue` / `-red` | 原速循环；缩放 3（气弹 2） |

- 表在 `fight_world.gd` 顶部：`PIXFX`（特效名 → 图集名、倍速、缩放、锚点、最长秒数）、
  `PIXFX_PROJ`（角色 id → 飞弹图集）、`PIXFX_PROJ_CFG`。锚点是帧内像素坐标，对准命中点。
- 缩放统一 3 倍，和角色（64×64 放大 3 倍）的像素一样大。护盾图集默认罩在角色右侧，
  `_apply_hit` 里传 `not flip`，让它朝向攻击来的方向。
- 开关：`FightWorld.use_pixelfx = false`（或环境变量 `PD_PFX=0`）全部退回旧特效。
- 导出：`python tools\pixelfx_export.py [名字...]`（需要 Node）。图集清单与换色参数在脚本的 `EFFECTS` 里，
  特效 id 见 `tools/pixelfx/docs/CATALOG.md`。导出后用 Godot 打开一次工程重新导入。
  脚本会把 pixelfx 的预乘 alpha 还原成直通 alpha，否则光晕在游戏里会变成一圈黑晕。
- `tools/pixelfx/` 是 pixelfx 的浅克隆（带 `.gdignore`，Godot 不扫描它）；删掉后重新导出会提示 clone 命令。

## 素材重新生成

```powershell
python tools\gen_stages.py       # RELIEF（地图凹凸面）→ scripts/fight/stage_data.gd（平台碰撞）
python tools\gen_stage_art.py    # 生图远景对齐地面线（天台另贴一台外机）→ art/stages/*.png
python tools\install_frog_frames.py # 单帧 PNG → art/chars/p1/sheet.png + config.json（奶蛙，见下）
python tools\build_custom_chars.py # 根据 art/chars/p4..p7/source.png 生成 4 位新角色图集、头像与配置
python tools\gen_roster.py       # p2/p3 图集 + config.json + scripts/fight/roster.gd（聚合 p1..p7）
python tools\make_portraits.py   # 苍雷 / 赤焰立绘抠图 + 奶蛙头像 → art/chars/<id>/portrait.png
python tools\gen_char_frames.py  # 姿势表 / 画法（被 gen_roster.py 调用）+ 特效图集
python tools\gen_sfx.py          # 音效与背景循环
python tools\pixelfx_export.py   # pixelfx 特效 → art/fx/pixelfx/*.png|json（见上方"特效（pixelfx）"）
```

改平台：改 `tools/gen_stages.py` 里的 `RELIEF`（坐标是舞台坐标：x 不变，y = 背景像素 y − 900）后重跑
`gen_stages.py` 与 `gen_stage_art.py`（后者负责 `SHIFT` 里的底图位移和天台那台外机）。
换远景：覆盖 `art/stages/gen/<id>.png`（必要时调 `gen_stage_art.py` 里的 `ANCHOR` / `SHIFT`，并重新量 `RELIEF`）后重跑 `gen_stage_art.py`。
改奶蛙单帧后：跑 `install_frog_frames.py` → `gen_roster.py` → `make_portraits.py` → 用 Godot 打开一次工程（重新导入贴图）。

### 奶蛙（p1）帧图集

`art/chars/p1/sheet.png` 为 6 列 × 6 行 = 34 帧（64×64），帧号与 `E:\像素素材\奶蛙\单帧\frame_XX.png` 一一对应。
`tools/install_frog_frames.py` 负责把它装进游戏：

1. 读单帧目录（默认 `E:\像素素材\奶蛙\单帧`，可用 `--src` 或环境变量 `FROG_SRC` 换目录）；
2. 缺 `frame_33.png` 时自动补一张**跑步换脚帧**：把 `frame_02` 的腿部区域（第 46 行以下）绕 x=31 左右镜像，
   得到"另一只脚迈到前面"的姿势，像素全部来自改过的素材；
3. **脚底对齐**：每帧最下面一行像素对齐到第 60 行基线（30 / 31 两帧本来就故意低 1 像素），
   只往上挪、不往下拉，不改任何像素颜色，也不改单帧 PNG 本身；
4. 拼图集，写 `art/chars/p1/sheet.png`、`config.json`（只改 `run` 动画），并同步一份到素材目录
   （`奶蛙_图集_6列x6行_36帧.png` / `奶蛙_config.json` / `奶蛙_图集_放大预览x4.png`）。

**直接改了图集时**：脚本每次同步都会把素材目录图集的文件指纹记进 `config.json`（`atlas_sha1`）。
下次运行时指纹对不上，说明图集被直接改过（单帧里没有这些改动），脚本会停下来、不覆盖任何文件：

```powershell
python tools\install_frog_frames.py --from-atlas   # 保留图集里的改动：把图集里变了的帧回写进单帧，再重拼
python tools\install_frog_frames.py --force        # 放弃图集里的改动：照样按单帧重拼
```

`--from-atlas` 只会改写单帧里与图集对不上的帧（比对前先做脚底对齐，不会把只是被上移过的帧当成改动）。

跑步动画：`frames [2, 3, 33, 3]`，12fps 循环（右脚迈出 → 并腿 → 左脚迈出 → 并腿）。
`frame_04` 不再出现在跑步里，仍被突进踢 `dashkick`（`[4, 22]`）使用。

重踢（B）：`frames [29, 16, 17]` —— 蓄力 → 侧踢 → 高位重踢。17 号帧在图集里是朝左画的，
`config.json` 的 `"flip_frames": [17]` 让它显示时翻转方向与朝向相反，两脚都朝摇杆方向踢。

最初的 33 帧由 `tools/build_frog_sheet.py` 从两张 AI 姿势图集切出（现在只在需要从头重切时才用）：

- `art/src/frog_sheet_src2.png`（6×4 = 24 个姿势）：待机 / 深蹲 / 跑步×3 / 起跳 / 翻滚 / 下蹲 / 站立防御 /
  下蹲防御 / 受击 / 仰面浮空 / 倒地 / 胜利 / 轻拳 / 连拳 / 侧踢 / 重踢 / 扫堂腿 / 空中飞踢 / 升龙拳 /
  旋风腿 / 突进踢 / 大笑
- `art/src/frog_sheet_src3.png`（3×2 = 6 个姿势）：下落 / 气弹 / 受击2 / 胜利2 / 呼吸 / 蓄力
  （脚本会去掉速度线、火球等装饰，并按主图集的待机姿势校色、对齐角色大小）
- 另加 3 个派生帧：待机呼吸、大笑抖动、轻拳前摇

动画映射（`config.json`）：`idle run crouch block crouchblock jump fall hit launch ko win` +
`light1 light2 light3 heavy sweep air upper spin dashkick special cast`。
每个攻击动画的第 0 帧是**前摇**（持续到出手时刻 `a0`），之后各帧铺满剩余时间。

其他角色没有 `fall / crouchblock / dashkick / cast` 专用帧时，`fighter.gd` 的 `ANIM_FALLBACK` 会回退到
`jump / block / heavy / special`。
