# my_deck

`my_deck` 是一个使用 Godot 4.8 开发的六边形战棋卡组构筑游戏原型。当前可运行内容以两层冒险 Demo 为主，队伍由战士、游侠和德鲁伊组成，包含大地图探索、战斗、卡牌、装备、诅咒、奖励、商店、营地和存档框架。

## 快速入口

- 主菜单 `res://scenes/main_menu_scene.tscn`（启动场景）
- 冒险地图 `res://scenes/adventure_map_scene.tscn`
- 战斗场景：`res://scenes/battle_scene.tscn`
- 战斗地图主题与设计指南：[battle_map_design_guide.md](docs/design/battle_map_design_guide.md)，供后续关卡开发与场景美术制作参考。
- 全局冒险服务：`res://scripts/adventure/adventure_session.gd`
- 开发约定见 [AGENTS.md](AGENTS.md)。

## 运行项目

用 **Godot 4.8 稳定版** 打开仓库根目录的 `project.godot`。首次打开时等待编辑器导入资源，再按 F5 进入主菜单。选择「开始游戏」进入冒险地图。

项目使用 Forward+ 渲染，基准分辨率为 1280×720，采用 `canvas_items` 拉伸和 `expand` 宽高比。通过游戏内设置切换全屏，预览后 15 秒内未确认会自动回退。项目关闭了 4.8 新增的内置全屏快捷键，避免绕过确认。

### 导入和启动检查

在仓库根目录运行以下命令。macOS 的 Steam 安装可直接使用此路径，其他安装方式请将 `godot` 变量指向实际的编辑器可执行文件。

```sh
godot="$HOME/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot"
logs="../mydeck-artifacts/logs/godot48"
mkdir -p "$logs"
"$godot" --version
"$godot" --headless --path . --import --log-file "$logs/import.log"
"$godot" --headless --path . --log-file "$logs/menu.log" res://tools/diagnostics/main_menu_smoke_check.tscn -- --main-menu-diagnostics
```

Windows Steam 版在 PowerShell 中使用以下命令。

```powershell
$godot = "${env:ProgramFiles(x86)}\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$logs = "../mydeck-artifacts/logs/godot48"
New-Item -ItemType Directory -Force $logs | Out-Null
& $godot --version
& $godot --headless --path . --import --log-file "$logs/import.log"
& $godot --headless --path . --log-file "$logs/menu.log" res://tools/diagnostics/main_menu_smoke_check.tscn -- --main-menu-diagnostics
```

检查导入日志中是否出现脚本或资源加载错误。启动检查使用独立存档，会走完主菜单、新冒险、战斗、返回菜单和继续游戏。导出时使用与编辑器版本匹配的导出模板。

### 检查打包后的战场

本项目在 Godot 4.8 中启用文本资源转二进制时，导出的战场模板丢失了地形行数据，导致无法进入战斗。请保留 `editor/export/convert_text_resources_to_binary=false`。升级引擎或调整导出配置后，可以在上面的 macOS 终端中继续运行以下检查。

```sh
out="$PWD/../mydeck-artifacts/workspaces/godot48-pack"
mkdir -p "$out"
"$godot" --headless --path . --log-file "$logs/export.log" --export-pack "Windows Desktop" "$out/MyDeck.pck"
(
  cd "$out" || exit 1
  "$godot" --headless --main-pack "$out/MyDeck.pck" res://tools/diagnostics/battle_template_integration_check.tscn -- --main-menu-diagnostics
  "$godot" --headless --main-pack "$out/MyDeck.pck" res://tools/diagnostics/main_menu_smoke_check.tscn -- --main-menu-diagnostics
)
```

检查导出日志中是否有脚本错误。两章的战场检查应显示 `failures=0`，主菜单检查应显示 `MAIN_MENU_SMOKE: PASS`。这两项读取导出的资源包，Windows 可执行文件仍需在 Windows 上验证。

## 冒险、卡牌与敌人设计

章节背景与分支见[黄昏带世界观与冒险路线](docs/design/twilight_belt_world_and_routes.md)。

| 主题 | 当前内容 | 已生效改动 | 后续工作 |
| --- | --- | --- | --- |
| 冒险 | [祭坛、诅咒与隐藏宝箱](docs/design/altars_and_druid_purification.md) | — | [冒险更新计划](docs/design/PLAN.md) |
| 事件 | [现行受咒事件](docs/design/altars_and_druid_purification.md#scout-curses) | — | [新月河岸](docs/design/EVENT_PLAN.md#chapter-one) · [失落圣垒](docs/design/EVENT_PLAN.md#chapter-two) |
| 卡牌 | [图鉴、牌组与裁定](docs/card_lists/README.md) | [卡牌日志](docs/card_lists/CHANGELOG.md) | [卡牌计划](docs/card_lists/PLAN.md) |
| 敌人 | [两章编队、招式与预警](docs/enemies/README.md) | [敌人日志](docs/enemies/CHANGELOG.md) | [敌人计划](docs/enemies/PLAN.md) |

职业运营另见[五层天赋](docs/design/talents.md)、[共享背包与营地回收](docs/design/shared_inventory_and_warrior_salvage.md)、[药剂调制](docs/design/consumables_and_ranger_brewing.md)与[祭坛净化](docs/design/altars_and_druid_purification.md)。

## 目录

| 路径 | 作用 |
| --- | --- |
| `assets/` | 卡牌、角色、战场和 UI 美术资源 |
| `scenes/` | 主菜单、大地图与战斗场景 |
| `scripts/adventure/` | 地图生成、冒险会话、奖励、商店、事件、存档 |
| `scripts/battle/` | 回合、行动队列、六边网格、寻路、伤害、打击和战斗 UI |
| `scripts/cards/` | 卡牌数据、效果、条件和职业卡牌实现 |
| `scripts/characters/` | 角色静态数据、持久状态、装备栏和职业资源 |
| `scripts/items/` | 装备数据、运行时状态和武器效果 |
| `scripts/curses/` | 诅咒定义、实例、生命周期和冒险队伍状态 |
| `scripts/status/` | 战斗状态及事件 hook 实现 |
| `resources/` | Godot `.tres` 配置资源，禁止写入战斗期临时状态 |
| `tools/diagnostics/` | 可独立运行的无头回归诊断场景 |
| `../mydeck-artifacts/` | 项目外统一存放临时截图、诊断日志、草稿和审查工作区，见 [临时文件约定](temp/README.md) |
| `docs/` | 玩法记录、实施计划、验证报告和美术规范 |

## 开发约束

- `CardData`、`EquipmentData` 等共享 Resource 只保存配置；战斗层数、冷却、弹仓和临时加值放入运行时状态。
- 玩家、AI、回合开始和回合结束等主要行动进入 `BattleResolutionRunner`，嵌套效果通过效果队列结算。
- 地图坐标、距离和范围统一使用六边格 `Vector2i` 与整数距离。
- 修改系统时同步更新相关资源、UI、存档字段和专项诊断。
- 开发与诊断遵循 [项目工作约定](AGENTS.md)。
