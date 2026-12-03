# wangzi（《王子历险记》，Godot 4.7.2）

> 本文件是所有 AI 编程助手（Claude Code、Codex、Cursor、Gemini CLI、Copilot 等）共用的项目说明，也适合新加入的开发者阅读。
> 各工具的专属配置文件（如 `CLAUDE.md`）只引用本文件，不另写内容；项目约定有变化时只改这里。

Godot 路径（macOS）: `/Applications/Godot.app/Contents/MacOS/Godot`（下文简写 `$G`，其他系统换成本机路径）。
已装 godot-ai 编辑器插件（`addons/godot_ai/`），对外提供 MCP 服务（服务名 `godot-ai`），各 AI 工具需在自己的 MCP 配置里接入；必须开着 Godot 编辑器才能用。

## 项目现状

**只有基础框架和一个联机沙盒，没有玩法代码。** 框架已覆盖 demo D1 需要的服务（见下方"框架用法速查"），本机双开联机可以直接跑（`tools/dual.sh`）。

| 文档 | 内容 |
| :--- | :--- |
| `docs/GDD_策划案.md` | 策划总览（v4.1，只按 demo 范围：双人合作闯关，玩家 1 王子、玩家 2 小赤佬；demo 一关《天文社一夜》，结局高考放榜） |
| `docs/levels/01_Demo_天文社一夜.md` | demo 唯一关卡的已定规则，**玩法以它为准**（只记录已确定的内容） |
| `docs/production/01_开发任务拆分.md` | demo 全部开发任务（编号、依赖、规模、角色、里程碑 D1~D3）与待定设计项（DS），分工按编号认领 |
| `docs/production/02_美术资源清单.md` | demo 美术 / 音频资源清单与交付规范 |
| `docs/production/03_玩法原型拆分.md` | demo 需要先单独验证的玩法原型与统一接口契约 |
| `docs/production/04_地图场景编辑计划.md` | 地图决策（v4.3）：按游戏坐标参数化重建的紧凑校园、总平面、门锁与卷帘门、8 路监控、步行时间（建模 `tools/blender/build_campus_v4.py`，布局数据 `data/map/`，拼场景 `tools/build_campus.gd`） |
| `docs/production/05_建筑逐层横截面图.md` | 各栋建筑逐层平面截面图与房间、门锁、卷帘门说明（由 `tools/map/render_floor_sections.py` 生成） |
| `docs/archive/v3.1_搜打撤/` | 改版前的旧策划与制作文档，已归档，不作为开发依据 |

## 目录

| 路径 | 作用 |
| :--- | :--- |
| `core/app/` | `App` 服务启动（依赖排序）、`Log`、`DebugArgs`、`ServiceGraph` |
| `core/event/` | `Events` 全局事件总线（强类型信号） |
| `core/asset/` | `Assets` 资源寻址加载、`Pool` 对象池、清单、加载组、Provider |
| `core/ui/` | `UI` 管理器、`UIPanel` / `UIView`、层级、显示动画、按压回弹 |
| `core/testing/` | 测试基类 `TestCase` |
| `core/input/` | `Controls` 输入服务、`InputBindings` 默认按键表 |
| `core/time/` | `GameClock` 游戏时钟与计时器 |
| `core/audio/` | `Audio` 音频服务、`NoiseRule` 噪声规则 |
| `core/data/` | `Def` 配置条目基类、`Registry` 配置表 |
| `core/fsm/` | `StateMachine` / `State` 节点式状态机 |
| `core/debug/` | `DebugDraw` 调试绘制、`Console` 调试控制台 |
| `core/flow/` | `SceneFlow` 场景切换 |
| `core/net/` | `Net` 联机服务（两人房间、角色、场景就绪、时钟同步） |
| `core/settings/` | `Settings` 设置服务（读写 `user://settings.cfg`、启动时生效）、`GameSettings` 设置数据（默认值、范围、改键） |
| `game/flow/` | `Flow` 业务流程入口（启动参数、标题界面、联机开局、测试入口进场景） |
| `game/menu/` | 标题界面的动态背景 `TitleBackdrop`（校园实景 + 角色小动作，操场黄昏 / 天文社夜里两个镜头轮换，圆形收缩转场） |
| `game/actors/` | 角色骨架规格 `CharacterRig`（学生 / 班主任 / 保安共用一套动画姿势）、`GuardOutfit` 保安造型 |
| `game/actors/student/` | 学生角色：`StudentModel`（外观 + 动画状态树）、`StudentRig`（骨架换算、头发修正）、`StudentLook` 外观配置、手脚跟随 / 眨眼 / 转头的骨骼修改器 |
| `game/ai/` | AI：`NpcNavigation`（导航网格 + 门的导航连接）、`Npc`（NPC 身体：外观、寻路、过门、同步）、`NpcPerception`（视觉 / 听觉）、`NpcDirector`（按 `data/map/npcs.json` 生成 NPC、调试显示）、`NpcState` 行为状态基类；`guard/` 保安的巡逻、查看 |
| `game/player/` | `PlayerController` 玩家控制（第一 / 第三人称、走跑蹲跳、联机同步）、`PlayerTuning` 参数配置 |
| `game/world/` | 外景 `Surroundings`（围墙外的城市街区，夜里亮灯）；世界里的可交互物：`Toggleable`（可开关物件基类，房主权威 + 联机同步）、`Door` / `DoorBuilder`（门）、`Drawer`（抽屉）、`HingedPart`（模型自带的合页部件，如厕所隔间门）、`CampusLighting`（昼夜光照）、`ScreenGlow`（屏幕光）、`ExitSign`（安全出口灯） |
| `game/timeline/` | 一天的时间轴：`CampusTimeline`（校园钟点、定时事件）、配置 `TimelineDef` / `TimelineSegment` / `TimelineEvent`、右上角钟点 `ClockHud` |
| `game/level/` | 关卡：`GameLevel`（总关卡根节点，生成玩家）、`LevelArea`（分区场景根节点）、`SpawnPoint` 出生点 |
| `game/dev/` | 联机沙盒（原型 PT-01）的灯、学生动画展示 |
| `ui/panels/common/` | 通用面板：Toast / Confirm / Loading |
| `ui/panels/menu/` | 卡通风格菜单：标题界面 `title_menu`、开始游戏（建房 / 加入）`lobby_panel`、设置 `settings_panel`、测试入口 `dev_panel`（场景由 `tools/build_menu_ui.gd` 生成） |
| `ui/widgets/` | 卡通菜单的调色板和控件：`Candy`（颜色、工厂函数）、`CandyIcon` 矢量小图标、`CandySwitch` 开关、`CandySlider` 滑条 |
| `ui/theme/` | 主题：`main_theme.tres` 项目默认（深色，通用面板和 HUD 用）、`cartoon_theme.tres` 菜单用（工具生成，不要手改） |
| `data/` | 配置数据；`asset_manifest.tres` 由工具生成，不要手改 |
| `scenes/main.tscn` | 主场景（空壳；启动后由 `Flow` 切到标题界面） |
| `scenes/menu/` | 标题界面背景场景 `title_backdrop.tscn` |
| `scenes/dev/` | 开发 / 评审用场景（`kit_classroom.tscn` 教室套件预览，由工具生成；`net_sandbox.tscn` 联机沙盒） |
| `scenes/levels/` | 关卡场景；`campus.tscn` 是校园底图，由 `tools/build_campus.gd` 拼装，不要手改；`surroundings.tscn` 是围墙外的外景，由 `tools/build_surroundings.gd` 生成，不要手改，demo 关卡实例化它；`demo/demo_level.tscn` 是 demo 关卡（安全出口牌直接摆在它的 `ExitSigns` 节点下，手动编辑），玩法内容按分区放在 `demo/areas/<id>.tscn`，一人一个分区（分区与负责人见 `data/map/level_areas.json`，规则见 04 文档第六节） |
| `assets/` | 美术资源（按地址组织，规范见 `docs/production/02_美术资源清单.md`）；当前是 Blender 脚本生成的教室样例套件，和参数化重建的校园地块 `env/campus/`（.gltf + 共用贴图 `textures/`） |
| `tools/` | 构建与校验工具（见下） |
| `tests/` | 测试（`tests/**/test_*.gd`）与测试夹具 |
| 以后新增 | `prototypes/` 玩法原型（规范见 production 文档） |

## 常用命令

```bash
# 一键测试：刷新类缓存 → 全部测试 → 资源校验（提交前必须通过）
tools/test.sh
# 只跑名字包含关键字的测试
tools/test.sh ui
# 本机双开联机：左窗口建房（王子）、右窗口加入（小赤佬），到齐后自动进联机沙盒；后面可加游戏参数
tools/dual.sh
# 联机冒烟测试（headless，不开窗口）：检查两端玩家、灯状态、位置同步；第二阶段进 demo 关卡检查门的开关、天文社钥匙规则和推电脑桌
tools/net_smoke.sh
# 新增 / 移动 / 删除资源后重新生成资源清单
$G --headless --path . --script res://tools/build_manifest.gd
# 生成主题和通用面板（Toast / Confirm / Loading；已存在的文件不覆盖，加 -- --force 覆盖）
$G --headless --path . --script res://tools/build_ui.gd
# 生成卡通菜单主题和四个菜单面板（主题每次重写；面板已存在的不覆盖，加 -- --force 覆盖），之后重建清单
$G --headless --path . --script res://tools/build_menu_ui.gd -- --force
# 标题界面 / 菜单评审截图（动态背景 + 面板；shots 可选 title,lobby,settings,audio,controls,dev，bg 选背景镜头）
$G --path . --resolution 1600x900 --script res://tools/preview_menu.gd -- --out=/绝对路径/目录 [--shots=title,settings] [--bg=astronomy]
# 标题背景单独截图 / 录帧（--shot 镜头、--t 第几秒、--anim 连续录几秒，录帧时给 Godot 加 --fixed-fps 15）
$G --path . --script res://tools/preview_title.gd -- --out=/绝对路径/out.png [--shot=astronomy] [--t=2,6]
# 校验某个场景能否加载
$G --headless --path . --script res://tools/check_scene.gd -- res://scenes/main.tscn
# Blender 生成教室样例套件和室内家具（电脑桌、办公桌、上下铺、食堂餐桌）（全部重建；后面跟资源名只重建这几件），之后要 --import 和重建清单
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/build_classroom_kit.py -- [desk_student ...]
# 重建预览教室，并截图（截图需要图形环境，不加 --headless）
$G --headless --path . --script res://tools/build_kit_preview.gd
$G --path . --script res://tools/screenshot_scene.gd -- res://scenes/dev/kit_classroom.tscn /绝对路径/out.png
# 校园地图（流程见 docs/production/04_地图场景编辑计划.md 第五节）：Blender 参数化建模（后面跟模块 id 只重建这几块）→ 导入 → 拼场景 → 重建清单 → 出逐层截面图 → 截图
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/build_campus_v4.py -- [模块 id ...]
$G --headless --path . --import && $G --headless --path . --script res://tools/build_campus.gd
$G --headless --path . --script res://tools/build_manifest.gd
python3 -I tools/map/render_floor_sections.py
# 重建校园后检查楼梯能不能走上去（玩家沿路线从 1F 走到 2F / 3F），以及从室外走进各楼入口（台基、台阶）
$G --headless --path . --script res://tools/check_stairs.gd
$G --path . --script res://tools/screenshot_scene.gd -- res://scenes/levels/campus.tscn /绝对路径/out.png 1600 1000 OverviewCamera
# 外景（围墙外的马路、沿街商铺、居民楼、路灯、行道树）：改布局表 data/map/campus_surroundings.json → Blender 建模（后面跟资源名只重建这几件）→ 导入 → 拼外景场景（同时生成评审场景 scenes/dev/surroundings_preview.tscn）→ 重建清单
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/build_surroundings.py -- [res_a ...]
$G --headless --path . --import && $G --headless --path . --script res://tools/build_surroundings.gd
$G --path . --script res://tools/screenshot_scene.gd -- res://scenes/dev/surroundings_preview.tscn /绝对路径/out.png 1600 1000 OverviewCamera
# 天文社道具（Blender，后面跟资源名只重建这几件）→ 导入 → 生成天文社分区场景（覆盖 astronomy.tscn，布局改脚本里的表）
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/build_astronomy_props.py -- [display_cabinet_a ...]
$G --headless --path . --import && $G --headless --path . --script res://tools/build_astronomy_area.gd
# demo 关卡：本机双开直接进关卡；新增分区后生成分区场景初稿（已存在的不覆盖）
tools/dual.sh --level=scenes/levels/demo/demo_level
$G --headless --path . --script res://tools/build_campus.gd -- --seed-areas
# 角色骨骼动画：改了 tools/build_student_anims.gd 里的姿势后重新生成动画库（学生、班主任、保安各一份，后面写 student / teacher / guard 只生成这几份），再重建清单；
# 评审截图（每行一个动画，每列一个外观或时刻；外观写 teacher / guard = 班主任 / 保安）
$G --headless --path . --script res://tools/build_student_anims.gd
$G --path . --script res://tools/preview_students.gd -- /绝对路径/out.png idle,walk,run boy_glasses,teacher,guard 0.25 side
# 昼夜光照评审截图（时段 day / dusk / night，机位 astro,corridor,exit,outside,classroom，外景 gate_out,playground_out,north_out,high_out,overview，不写机位就全拍）
$G --path . --script res://tools/preview_lighting.gd -- /绝对路径/输出目录 night
# 安全出口牌贴图（改了样式后重画；字体用 macOS 自带黑体 / Arial Bold，别的系统退回素材库粗圆）
python3 -I tools/make_exit_sign_texture.py
# 保安制服贴图（素材库男老师贴图换色 + 胡子）
python3 -I tools/make_guard_texture.py
# 校园、分区场景的墙和家具改了之后重新烘焙导航网格（AI 寻路），再重建清单
$G --headless --path . --script res://tools/build_navmesh.gd
# 单个模型在标准灯光下截图
$G --path . --script res://tools/preview_model.gd -- res://assets/env/campus/cuihua.gltf /绝对路径/out.png 515,30,540 500,12,475
```

Blender 建模约定（`tools/blender/kit_lib.py`）：
- 模型正面朝 Blender +Y，导出后就是 Godot 的 -Z；单位米。
- 每件资源烘一张底色图、一张 AO 图，合成一个材质（AO 走 glTF occlusion 通道）。
- 名字带 `-convcolonly` 的对象，导入 Godot 后会变成凸包碰撞体。
- 会动的部件（门扇、柜门、扇叶）做成单独的子对象，枢轴放在合页 / 转轴处。
- glb 里的贴图由 Godot 解出到同目录，命名为 `<资源>_albedo.png` / `<资源>_ao.png`，不要手改。

## 框架用法速查

- **服务**：一个 autoload = 一个服务，脚本里写 `const SERVICE_DEPS: Array[StringName] = [...]` 和 `func setup()`（可 await）。`App` 自动按依赖排序初始化；用到服务前 `await App.wait_ready()`。新服务要加到 `project.godot` 的 `[autoload]`，且排在 `App` 之后。存在名为 `Flow` 且有 `boot()` 的服务时，游戏启动后会调用它（业务流程入口在 `game/flow/flow.gd`）。
- **资源**：业务代码只用地址：`Assets.load("props/desk")`、`Assets.instantiate(...)`、`await Assets.load_group("data/load_groups/xxx")`。地址 = 资源根目录前缀 + 相对路径去扩展名（规则在 `ManifestBuilder.ROOTS`）。`validate_assets` 会拦截 `game/`、`ui/` 里直接 `load("res://assets/...")` 的代码。
- **对象池**：`Pool.prewarm / spawn / recycle / clear_category`；池化节点可实现 `_on_spawn()` / `_on_recycle()`，或挂 `AutoRecycle`。
- **UI**：面板脚本 `extends UIPanel` 并声明 `const PANEL := {"address": "ui/<模块>/<文件名>", "layer": UILayer.POPUP, "cache": true}`；场景放 `ui/panels/<模块>/<文件名>.tscn`；节点用唯一名称 `%Name` + `@onready` 绑定（校验工具会检查）。打开 `UI.open(XxxPanel, 参数)`，关闭 `close()`；快捷 `UI.toast()` / `UI.confirm()`。
- **事件**：跨系统事件在 `core/event/event_bus.gd` 声明成信号并写清参数含义。
- **输入**：`Controls.move_vector()` / `pressed(&"interact")` / `just_pressed(...)`；`want_capture(true)` 捕获鼠标；打开菜单、电脑、控制台时 `block(&"原因")` / `unblock`（联机不暂停世界，只屏蔽本机输入）。默认动作在 `InputBindings.DEFAULTS`。
- **时间**：`GameClock.elapsed`（游戏秒）、`time_scale`、`paused`；`await GameClock.wait(秒)`、`after(秒, cb)`、`every(秒, cb)`（cb 返回 false 停止）、`cancel(id)`。联机时房主走时，`Net` 每秒把客户端对齐。
- **音频与噪声**：`Audio.play_2d(地址)`、`Audio.play_3d(地址, 位置, {"loudness": 米, "source": 节点})`（同时发 `Events.noise_made`）、`Audio.noise(...)`、`play_music / stop_music`、`set_bus_volume`。响度 = 能被听到的最远距离，强度用 `NoiseRule.strength()`。
- **配置表**：配置类 `extends Def`，放 `data/defs/<种类>/<id>.tres`（id 留空用文件名）；`Registry.from_dir(...)`、`find(id)`、`fallback`；`tools/test.sh` 会校验空 id、重复 id。
- **状态机**：节点下挂 `StateMachine`，子节点 `extends State`（节点名 = 状态名），覆盖 `enter / exit / update / physics_update / check_transition`；`transition_to(&"名字", msg)`。
- **场景切换**：`await SceneFlow.change_to("scenes/...", {"group": 加载组地址, "title": 标题})`，失败保留旧场景并返回 false。
- **联机**：`Net.host()` / `join(地址)` / `leave()`；房主 = 玩家 1 = 王子，客户端 = 玩家 2 = 小赤佬；`Net.start_scene(地址)` 两端一起切场景，场景 `_ready` 里 `Net.report_scene_ready(地址)`，房主收到 `scene_all_ready` 后再生成联机对象。世界状态只在房主端改：客户端 `rpc_id(1, ...)` 请求，房主改完广播（写法参考 `game/dev/sandbox_lamp.gd`）。传输目前是 ENet 直连，正式方式见待定设计 DS-01。
- **学生角色**：外观配置 `data/defs/student_looks/*.tres`（身体 / 衣服 / 头发各 1~4），模型来自素材库 `library/models/unit/player/model_student`（本身没有动画）。`StudentModel` 设 `speed` / `stance`（站 / 蹲 / 坐 / 空中）/ `typing` 驱动动画，`play_action(&"interact" | &"wave")` 播上半身动作，`jump()`。动画库 `assets/characters/student/student_anims.tres` 由 `tools/build_student_anims.gd` 生成，不要手改。手脚骨骼原本靠 IK，由 `LimbFollowModifier` 跟随前臂 / 小腿；眼皮由 `FaceModifier` 打开和眨眼。注意 Godot 4.7 的骨骼修改器结果只在修改阶段有效，读最终姿势要在 `modification_processed` 信号里读。
- **玩家**：`PlayerController`（CharacterBody3D），参数在 `data/defs/player_tuning/default.tres`；角色外观按 `ROLE_LOOKS`（王子 = 眼镜男生，小赤佬 = 碎发男生）。低于 `step_height`（0.32 m）的台阶、台基会自动迈上去，不用跳（`StepUp`，NPC 也用它，台阶高 0.35 m）。第一人称能看到自己的身体：`StudentModel.set_first_person(true)` 显示一份删掉头部三角形的身体网格（原网格只投影子），相机水平位置跟着头骨骼走并放在脸的位置（`first_person_forward` 等参数）。按键：WASD、Shift 跑、C / Ctrl 蹲、空格跳、E 交互（发 `interacted` 信号）、G 挥手、V 切第一 / 第三人称。坐下用电脑调 `sit_down(typing)` / `stand_up()`。坐着时身体不转，鼠标只转头（左右各 75°），起身时身体转到视线方向；模型上由 `HeadLookModifier` 按 `StudentModel.look_yaw / look_pitch` 转脖子和头（站着时也会抬头低头，对方能看到），评审截图 `preview_students.gd` 第 6 个参数可指定转头角度。
- **交互（PL-02 雏形）**：玩家准星（相机正前方 2.4 m 射线，含 Area）对准 `interactable` 组的节点时显示提示，按 E 调用它的 `interact(player)`；可交互物实现 `interact_prompt(player) -> String` 和 `interact(player)`，结果按房主权威自己处理（参考 `Door`）。对准的物体会描边（`InteractHighlight`，只在本机显示），提示 UI 是准星圆环 + 键帽胶囊（`InteractPrompt`）。可选接口：`interact_available(player) -> bool`（false 时提示变灰、不显示按键，如锁着的门、有人的座位）、`highlight_target() -> Node`（描哪个节点，默认描自己）、`highlight_xray() -> bool`（嵌在框里的门扇返回 true，描边画在门框上面）。描边做法：原网格挂 overlay 写模板缓冲，再加一份平滑法线副本在屏幕空间往外推固定像素、只画模板外面一圈（和主画面同一遍渲染，不另开视图；平滑法线让方盒子转角不断线）。
- **门**：`GameLevel` 加载时由 `DoorBuilder` 按校园底图的门位标记（`doors` 组，meta：type / facing / lock）往两侧、上方打射线量门洞，生成 `Door`（宽门洞做双开，两侧没墙的通道、卷帘门、小机房铁门不做）。门朝房间里开；开局开着的类型见 `Door.DEFAULT_OPEN`。锁：`key_astronomy` 只有小赤佬能开，`key_small_lab` 锁死，宵禁由时间系统调 `set_locked(true)`。建模里不再建静态门扇，只留门框。
- **可开关物件**：继承 `Toggleable`，覆盖 `can_open(role)`、`interact_prompt(player)`、`_apply_state(open, animate)`；交互、房主判定、RPC 广播都在基类。两端节点路径要一致（按同样顺序、同样名字生成）。
- **抽屉**：家具模型里名字带 `_drawer` 的子物体就是抽屉（Blender 里做成独立子物体，枢轴在面板中心，往 Blender -Y = Godot 本地 +Z 拉出；`Part.bake_offset` 让它烘焙时摆在拉开的位置，内部才不会烘成全黑）。`GameLevel` 加载时 `Drawer.build_all` 自动给全部抽屉加交互；`HingedPart.build_all` 按 `HingedPart.KNOWN`（节点名 + 父节点名）给模型自带的合页部件（素材库厕所隔间门）加开关和碰撞，默认关着、向外开 48°（刚够人侧身进出，人在隔间里也能关）。
- **上厕所**：素材库厕所隔间（`ce_suo_*.glb`）的马桶由 `Seating` 生成座位（`kind = &"toilet"`），提示"上厕所"，坐上去模型换成 `Stance.TOILET`（先播一次 `toilet_sit` 坐上去，再循环 `toilet_use` 托腮）；左下角提示"冲水"，起身时两端各自播 `ToiletFlush`（模型自带的 FlushWater 水面换成旋涡着色器、内壁水流、水花、按钮按下）和冲水音效 `audio/sfx/toilet_flush`（同时发噪声事件，响度 9 m）。音效由 `python3 -I tools/audio/make_toilet_flush.py` 合成。
- **推家具与 WiFi**：家具根节点 meta `pushable = true` 就能推（`Pushable`，`GameLevel` 加载时生成到 `Pushables/*`），`push_with` 是一起走的节点（如椅子，座位由 `Seating.follow_prop` 跟着挪）；站在某一边按 E 抓住（人挪到这条边正中、面朝家具，模型换成 `Stance.PUSH` 推的动作 `push_idle` / `push_walk`），之后身体朝向锁定、只能按 W 往前慢慢推（`Pushable.PUSH_SPEED`），被挡住就停、人也走不动，再按 E 放开；谁在推由房主定，推的人本机移动并把位置发给对方。天文社电脑桌连学校 WiFi：信号源是门外走廊的 `WifiSource` 标记，`WifiSignal.strength(level, 位置)` 给 0~1（门口满格，越往里越弱），电脑（PC-02）用它判断能不能下载。
- **角色骨架**：`StudentModel.rig_id` 选骨架（`CharacterRig`）：`student` 学生（默认）、`teacher` 班主任（素材库女老师 teacher2，拿教鞭）、`guard` 保安（素材库男老师 teacher1 换保安制服贴图，加大檐帽、红袖章、钥匙串、手电筒，见 `GuardOutfit`）。三种骨架用同一套姿势函数各烘一份动画库（`assets/characters/<id>/<id>_anims.tres`）；姿势按学生骨架的"标准骨骼名"写，别的骨架名字不同的写在 `CharacterRig.bone_map`。走跑动画速度按腿长（胯高）换算。成年人（`CharacterRig.adult`）跑步用正常摆臂的 `_pose_run_adult`（学生那套手往后甩、仰头的跑只给学生）。右手拿着东西的（`hold_right`：班主任教鞭、保安手电筒）右手握拳、走跑时右臂收着小幅摆，手腕不翻转：手臂垂着时拇指朝前，东西从虎口一侧伸出，手腕只往拇指一侧翘一个固定角度（`WRIST_TILT`，教鞭 30°、手电 25°）；保安拿手电的手臂走跑都端着不动（灯才稳），另一只手照常摆；东西的朝向靠手臂姿势（`CARRY` 表），跟着手一起摆；跑的时候也不大屈肘（屈肘时前臂朝前、拇指朝上，教鞭会竖起来戳到脸），交互 / 挥手换左手做。
- **AI**：`GameLevel` 加载时生成 `Navigation`（`NpcNavigation`）和 `NPCs`（`NpcDirector`）。
  - 导航：`data/map/campus_navmesh.tres` 由 `tools/build_navmesh.gd` 烘焙，烘焙时门洞都堵上，运行时每扇门一条 `NavigationLink3D`；门能不能过靠导航层：`LAYER_WALK` 地面、`LAYER_DOOR` 没锁的门（NPC 走到门口自己开）、`LAYER_KEY` 上锁的门（只有保安能过），小机房门谁都过不去。
  - 过门：走到门的导航连接时门关着就先开门（另外每帧往前 1.1 m 看有没有关着的门扇，能开就开），等门开好后顺着连接直线走到另一头（高度按比例插值，门槛、门口没做台阶的高坎都能过）。1F 楼梯口的卷帘门也有连接（`NpcNavigation.shutters`，降下时调 `set_shutter_down` 切断）。
  - NPC（`Npc`）：`move_to(点, 跑)` / `stop()` / `face(点)`，房主算、`MultiplayerSynchronizer` 同步位置和动画给客户端；两端按 `data/map/npcs.json` 的顺序生成同名 NPC，状态机（`Brain`，子节点是 `NpcState`）只在房主端跑。
  - 感知（`NpcPerception`）：视锥 + 遮挡射线 + 视距（亮处 / 暗处 / 手电，亮度接口 `light_at` 等灯光系统接），蹲着视距打折；听觉接 `Events.noise_made`，强度按距离衰减、每隔一堵墙再乘 0.45；信号 `saw` / `lost` / `heard`。
  - 保安现在：沿路线往返巡逻 → 听到声音 / 看见人 → 跑过去查看、转一圈 → 回去巡逻（追人、抓人是 AI-08）。班主任先站在讲台（点名 AI-05 等时间轴）。
  - 门扇的碰撞在第 2 层（`Door.COLLISION_LAYER`）：玩家、推的家具、NPC 视线会被门挡，NPC 走路不撞门扇（开着的门扇停在导航网格以外的地方会卡住 NPC）。
  - 测玩家机制的测试里设 `GameLevel.spawn_npcs = false`（或启动参数 `--no-npc`），免得保安走过来挡路。DebugDraw 打开（F3）时画 NPC 视锥、听到的声音、寻路路线和当前状态。
- **昼夜光照（TL-05 的画面部分）**：`GameLevel` 加载时生成 `Lighting`（`CampusLighting`），`set_phase(&"day" | &"dusk" | &"night", 过渡秒数)` 切时段。平时跟时间轴自动切（事件表里的光照事件，见下面"时间轴"）；手动切（`--phase=night`、控制台 `phase night 5`）之后不再跟，`phase auto` 恢复；`brightness 1.2` 调夜间亮度。
  - 运行时改光照，不改 `campus.tscn`：环境资源先复制一份；太阳在夜里变成冷蓝月光（从窗户投进走廊），天空压暗，环境光换成很弱的蓝色（`night_brightness` 调，保证暗处看得清轮廓）。
  - 夜里打开体积雾（手电、屏幕照出光柱）、泛光、自动曝光（盯着屏幕再看暗处要缓一会儿），全屏调色 `night_grade.gdshader`（暗部去饱和偏蓝、暗处颗粒、暗角，在 HUD 下面）。色调映射沿用 Filmic。
  - 夜灯：`NIGHT_GROUP` 组里的 Light3D 夜里才显示、有 `set_night(on)` 的会被调用。保安手电光束 `FlashlightBeam`（位置跟灯头，方向按身体朝前下方，不跟手腕晃）；有屏幕的家具（`CampusLighting.SCREENS`）挂 `ScreenGlow`（画面颜色、亮度在变，电脑关机设 `powered = false`）；出口牌 `ExitSign` 见下一条。
  - 出口牌：场景 `assets/props/signs/exit_sign.tscn`（灯箱 `Shell`、发光面板 `Face`、夜里才亮的绿光 `Light` 都是场景里保存的真实节点；面板贴图 `python3 -I tools/make_exit_sign_texture.py` 画：不带箭头 / 箭头朝左 / 朝右三张，对应根节点上的三个面板材质）。关卡里的出口牌全部直接摆在 `scenes/levels/demo/demo_level.tscn` 的 `ExitSigns` 节点下，**在编辑器里打开 demo 关卡，对着墙手动拖动、复制（Ctrl+D）、删除**，新加一块把 `exit_sign.tscn` 拖到 `ExitSigns` 下；面板正面朝本地 +Z、背面贴墙，检查器里 `arrow` 切箭头、`low` 勾上 = 贴在下面墙角的低位牌（夜里灯照它前面的地）。`CampusLighting` 只收集（`ExitSign.GROUP`），夜里打开它们的绿光。
  - 亮度：`light_at(位置)` 给 AI 视觉（`NpcDirector` 生成 NPC 时接到 `NpcPerception.light_at`），白天 1，夜里按 `LIGHT_GROUP` 组里节点的 `brightness_at(位置)` 算；天文社灯、教室灯（IA-04 / IA-06）做好后加进这个组。
  - 光照是本机画面，不做联机同步：两端各自按时间轴切。
- **时间轴（TL-01 / TL-02）**：`GameLevel` 加载时生成 `Timeline`（`CampusTimeline`），开局（单机直接开始，联机在开局 RPC 里两端一起）从 17:05 走到 06:00。
  - 配置 `data/defs/timeline/demo.tres`（`TimelineDef`，编辑器里直接改）：`segments` 各阶段（放学 / 晚自习 / 熄灯后 / 天亮）的开始钟点和用多少分钟游戏时间走完（现在是 6 / 10 / 22 / 4 分钟，共 42 分钟，待 DS-03 定稿）；`events` 定时事件表：钟点、提示文字、光照时段与过渡分钟、卷帘门（门位 lock `curfew_22` 宿舍楼 / `curfew_23` 教学楼，降下或升起）。钟点早于 17:05 的算第二天。
  - 钟点是 `GameClock` 的函数（联机由房主同步），两端算出来一样；事件两端各自触发：`event_fired(事件, 晚了几分钟)` + `Events.timeline_event(id)`（点名、软件更新等以后按 id 接，改世界状态的接收方自己判断房主）。`GameLevel` 接了光照、卷帘门（现在只切断导航连接，卷帘门实物是 IA-05）、提示（`UI.toast`）。
  - 跳钟点只能往后、只有房主能跳（偏移广播给客户端），中间的事件按顺序补触发：控制台 `time`（查看）/ `time 22:00`，启动参数 `--clock=22:00`。右上角 `ClockHud` 显示钟点和阶段名（正式 HUD UI-03 做好后挪过去）。
- **外景（Surroundings）**：围墙外一圈城市街区，demo 关卡实例化 `scenes/levels/surroundings.tscn`。布局 `data/map/campus_surroundings.json`（路网 roads、斑马线、绿地 lots、楼排 rows / singles、远处素材库城市楼 library、行道树 trees、路灯 lamps、挡墙 barriers）；模型 `assets/env/surroundings/*.gltf` 由 `tools/blender/build_surroundings.py` 原创参数化建（居民楼 res_a/b/c、高层 tower_a/b、沿街商住楼 shops_a~d、路灯、行道树、地面），贴图沿用校园贴图库；天际线用素材库 `assets/library/models/content/building/a1/a2/a3/a5.glb`（D3 前要确认授权）。模型尺寸和窗户位置写在 `data/map/surroundings_models.json`。
  - 不建碰撞，只在校门外沥青路外沿有挡墙（导航网格因此只动了沥青路四个角）；外景不进校园（`tests/game/test_surroundings.gd` 检查）。翻墙点 W1 以后要让人翻出去的话，需要给墙外人行道加碰撞和外沿挡墙。
  - 性能：只有第一排沿街楼投影；树、路灯、亮窗按 64 m 一格做 MultiMesh。**MultiMesh 的实例数据存在节点 meta `buffer` 里、加载时由 `Surroundings` 填进去**：`--headless` 下 MultiMesh 缓冲区存不住，用 buffer 填时也不会重算包围盒，所以生成工具同时写 `custom_aabb`。本机 1600×900 全景多 1.5~2.6 ms/帧（多约 1000 次绘制）。
  - 夜里：`Surroundings` 在 `CampusLighting.NIGHT_GROUP` 里，`set_night` 显示 `Night`（约 16% 的窗户亮、24 小时小店门面、路灯发光面、校园附近 34 盏路灯聚光灯不带阴影、高楼航空障碍灯慢闪）。
- **标题界面与菜单**：不带联机参数启动时 `Flow.open_menu()` 先切到背景场景 `scenes/menu/title_backdrop`（`TitleBackdrop`，镜头表 `SHOTS`：机位、光照时段、钟点牌文字、角色走位和小动作；换镜头发 `shot_changed`），再打开 `TitleMenu`（NORMAL 层）。开始游戏 → `LobbyPanel`（建房 / 加入，到齐后房主按开始 `Net.start_scene(Flow.menu_level())`，默认 demo 关卡，`--level` 可改；关掉界面时离开房间，`Flow.entering_game` 时除外）；测试（只在调试版本显示）→ `DevPanel`：单人进入 `Flow.enter_solo(地址, {"no-npc": true, "clock": "22:00", ...})`（键就是启动参数名，写进 `DebugArgs.set_value`）、联机进入、预览场景 `Flow.enter_preview`（Esc 回标题）。菜单界面用 `cartoon_theme.tres`（字体素材库方正粗圆，D3 前要确认授权），运行时生成的行用 `Candy.button / label / chip / icon_button` 和主题类型变体（见 `ui/widgets/candy.gd` 开头）。
- **设置**：`Settings`（autoload）启动时读 `user://settings.cfg` 并生效（工具 / 测试脚本不读，保持默认）；改设置 `var s := Settings.current.duplicate_settings(); s.set_value("audio/music", 0.5); Settings.commit(s)`（生效 + 存盘，发 `changed`）。生效范围：窗口模式 / 大小（headless 或命令行带 `--resolution` / `--position` 时不改，双开布局不受影响）、垂直同步、帧率上限、阴影图尺寸和软阴影质量、抗锯齿、渲染精度（根视口，<100% 用 FSR）、各总线音量（音效同时管 Voice）、改键（`InputBindings.apply_primary`：只换 `REBINDABLE` 动作的第一个键盘 / 鼠标键，手柄不动）。读设置：`Settings.mouse_sensitivity()`（乘在 `PlayerTuning.mouse_sensitivity` 上）/ `invert_y()` / `fov()`（本机玩家相机）/ `night_brightness()`（`GameLevel` 接到 `CampusLighting.set_night_brightness`）。新增设置项：`GameSettings.DEFAULTS` 加默认值、`RANGES` 或 `OPTIONS` 加范围、`ROWS` 加一行（设置界面自动出控件），再在 `Settings._apply_*` 里生效。按键提示的键帽文字用 `InputBindings.primary_text(动作)`。
- **调试**：`DebugDraw.line / circle / sphere / sector / text_3d / screen`（F3 开关，`--debug-draw` 默认开）；`Console`（`` ` `` 键打开）内置 help / clock / scale / pause / resume / skip / draw / net（关卡里另有 time / phase / brightness），系统用 `Console.register(名字, 回调, 说明)` 加命令。
- **调试参数**：`-- --debug`（DEBUG 日志）、`--quiet`、`--time-scale=40`、`--debug-draw`、`--host`、`--join[=地址]`、`--port=7777`、`--level=场景地址`、`--no-npc`（不生成 NPC）、`--clock=22:00`（开局跳到某个钟点）、`--phase=night`（手动固定光照时段）、`--exit-after=秒`、`--smoke`（联机冒烟）；业务参数用 `DebugArgs.get_*` 读取。

## 约定与踩过的坑

- **二进制资源走 Git LFS**（规则在 `.gitattributes`：`*.glb`、`assets/` 下的贴图、`.gltf` / `.bin`、音频、字体等）。克隆前先装 `git lfs`（macOS：`brew install git-lfs && git lfs install`），否则拿到的只是指针文件；新增二进制类型时先补 `.gitattributes` 再提交。文档配图不走 LFS。

- **`class_name` 可以用**，但新增或改名后要先跑 `$G --headless --path . --import` 刷新类缓存（`tools/test.sh` 已自动做）。autoload 脚本本身不要写 `class_name`。
- **工具脚本（`extends SceneTree`）在 `_init` 阶段不能引用 autoload**（`App`、`UI` 等，也包括会间接引用它们的类型如 `UIPanel`），否则编译失败；需要时把逻辑放进 `call_deferred`，或用 `root.get_node("App")`。工具脚本里不要声明名为 `root` 的成员。
- **资源加载默认在主线程逐帧进行**。含碰撞形状的场景用后台线程加载会和物理服务器抢 RID（报 `Attempting to initialize the wrong RID`）；`ThreadedAssetProvider` 只用于纹理、音频等不建物理对象的资源。
- 大场景模型导出成 `.gltf` + `.bin` + 外部贴图（`export_keep_originals`），不要用内嵌 JPEG 的 glb：headless 导入时内嵌 JPEG 解不出来，材质会全白。
- `StringName` 的 `<` 不是字典序，排序要转成 `String`。
- `class_name` 不要和 Godot 自带类重名（如 `Noise` 是噪声纹理的基类，噪声规则因此叫 `NoiseRule`）；脚本里成员变量也不要和要覆盖的回调同名（如 `_input`）。
- 测试函数里出现脚本运行错误时，函数会中断但不记断言失败；`tools/test.sh` 遇到 `SCRIPT ERROR` 也会判失败。
- 生成场景的脚本必须给每个子节点设 `owner`，否则不会被保存。
- **Blender 建模的双面片不要用"同一组顶点反向再加一次"**：`MeshAcc.build` 会合并 0.5 mm 内的顶点，Blender 再把顶点相同的两个面当成重复面删掉一个，结果只剩一面（楼梯斜坡碰撞因此只剩朝下的面，人走不上去）。用 `campus_arch.poly2`（反面沿法线挪开几毫米）。
- **Godot 只按 `.gltf` 文件本身判断要不要重新导入**，只改几何（`.bin` 变、`.gltf` 不变）时别人拉下来还用旧模型、旧碰撞；`mc_lib.export_gltf` 因此把 `.bin` 的哈希写进 `.gltf` 的 `asset.extras.bin_sha1`。本机遇到导入没更新，删掉 `.godot/imported/<名字>.gltf-*` 再 `--import`。
- **碰撞面要朝外**：校园碰撞是单面三角网格，法线朝里的面从外面碰不到，人会走进去卡住（围墙就出过这个问题：`MeshAcc.obox` 侧面绕序写反）。新写建模函数后从两边打射线检查一下。
- **图书馆模块（`build_library`，含广场、校门）建模时外观盒子会自动同时生成碰撞**（高 > 15 cm、底在 4 m 以内，铺装 / 草地 / 台阶踏步除外）；其他模块的外观和碰撞仍要各自加，加了外观的实心构件别忘了 `box(col, ...)`。
- **共面闪烁**：校园建模导出前会自动处理"朝向相同、完全共面、互相重叠、材质不同"的面（`campus_arch.fix_coplanar`，小面保留、大面缩进 4 mm）。家具套件没有这道处理，拼盒子时外表面不要和别的盒子的面重合（例如沙发扶手要比底座宽出一点）。
- **多人编辑关卡只改自己的分区场景**（`scenes/levels/demo/areas/<id>.tscn`）：`.tscn` 两人同时改基本无法合并，`campus.tscn` 更是每次重新生成。
- `class_name` 别叫 `Level`：`Log` 里有同名枚举 `Log.Level`，会编译失败（关卡根节点因此叫 `GameLevel`）。
- 缓存面板（`cache: true`）跨测试保留，测试里按增量断言。
- **删除 / 移动文件前先确认已提交到 git**：未跟踪的文件误删无法恢复。批量移动不要用 `git mv -k`（对未跟踪文件会静默跳过，后续删除命令会把没移走的文件一起删掉）。
- Godot 编辑器开着时不要直接改 `project.godot`（编辑器保存时会覆盖）：autoload、主场景等用 godot-ai MCP 的 `autoload_manage` / `project_manage` 改，或先关编辑器再改。

## 分工原则（Godot CLI 与 godot-ai MCP）

| 任务 | 用什么 |
|---|---|
| 批量 / 脚本化生成场景、校验、测试、导出 | Godot CLI（headless） |
| 在开着的编辑器里看效果、截图、微调节点 | godot-ai MCP |

MCP 要点：给节点设 Mesh 等资源不能用 `node_set_property` 传字典（会报 `WRONG_TYPE`），要用 `resource_manage(op="create", ...)`；改完 `scene_save`；节点路径相对场景根。
