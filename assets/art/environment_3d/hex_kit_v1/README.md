# 六边格 3D 地形资源 v1

暗黑手绘西幻方向的轻量 3D 模块：冷灰绿礁岸、灰白旧石圣垒。使用真实 GLB 网格、顶点着色和两种共享程序材质。已接入实际战斗，并保留独立美术预览。固定掩体使用不规则岩体和断壁残垣，六边格只规定占位与连接接口。

正式规范见 [3D 场景美术规范](../../../../docs/art/hex-environment-3d-style.md)。

## 资源

| GLB | 用法 |
| --- | --- |
| `hex_reef_ground` | 六边格礁岸地表，Y=0 |
| `hex_bastion_ground` | 六边格圣垒铺石，Y=0 |
| `hex_shallow_water` | 六边格浅水表面，Y=-0.06 |
| `ground_exposed_edge` | 地块外沿断面，只在暴露边放置 |
| `reef_shore_edge` | 陆地一侧的湿润岸线与小石 |
| `bastion_broken_pillar` | 独立残柱造型 |
| `bastion_rubble` | 独立碎石造型 |
| `reef_water_cistern` | 可破坏储水罐 |
| `reef_rock_cluster` | 不规则永久礁体 |
| `reef_rock_link` | 相邻礁体之间的岩脊 |
| `bastion_ruined_wall` | 永久断墙主体 |
| `bastion_ruin_link` | 相邻断墙之间的碎砌石 |
| `explosive_barrel` | 可破坏炸药桶 |
| `wind_totem` | 风蚀图腾 |
| `elemental_trap` | 元素陷阱 |
| `kraken_arm` | 克拉肯腕足 |
| `hex_magma_fissure` | 熔岩裂隙地面 |

文件均位于 `models/`。完整边界、三角形数和字节数由生成器写入 [manifest.json](manifest.json)。17 个模型共 5,395 个源三角形、666,048 字节原始 GLB；不包含 Godot 导入缓存或场景复制后的开销。

## 打开预览

在 Godot 打开 `tools/art/hex_terrain_preview.tscn`，运行当前场景（F6）。需要真实图形渲染器。

- `1` 总览、`2` 礁岸、`3` 圣垒、`4` 资源陈列、`5` 相邻连接。
- 鼠标左键拖动旋转，滚轮缩放，`R` 恢复当前视角。
- `S` 截图保存到项目外 `../mydeck-artifacts/screenshots/hex-3d-art/`。
- 命令行运行场景并追加 `-- --main-menu-diagnostics --capture-hex-art`，会自动输出五张效果图后退出。

这组画面由 Godot 实际渲染。单独将 GLB 导入其他软件也会保留顶点色与标准 PBR 材质；程序色斑和水纹是 Godot 预览额外应用的共享 ShaderMaterial，不打包在 GLB 内。

## 重建与拼接

在项目根目录运行 `python3 tools/art/build_hex_terrain_kit.py`。脚本只依赖 Python 标准库，使用固定离线种子，重新生成以上 GLB 及统计清单。

六边格半径为 1，Y 向上；逻辑二维坐标映射到 XZ。标准边法线朝 +X，绕 Y 轴旋转 `60° × direction`。轴向方向顺序为 `(1,0)`、`(1,-1)`、`(0,-1)`、`(-1,0)`、`(-1,1)`、`(0,1)`。相邻同类掩体之间只放一个连接件；地面只在暴露边放断面。礁体/残墙主体使用自由轮廓，不按六棱柱制作。实际集成见 `scripts/battle/battle_terrain_renderer_3d.gd`。

当前支持同高度地面、浅水、熔岩裂隙、缺口/深渊边缘、固定掩体和全部七种战斗物件。模型不包含碰撞或规则数据；物件生成和销毁跟随既有结算。高差过渡、专门破碎动画与更丰富的材质仍待后续细化，尚未做性能基准评测。

## 实际战斗

正常运行游戏进入战斗即可使用这套渲染。单独试玩两章模板可运行 `tools/diagnostics/battle_template_visual_check.tscn` 并追加 `-- --main-menu-diagnostics --template-playtest`，按 `1` 切换章节模板；部署和战斗操作使用真实 UI。

渲染器使用私有 SubViewport、固定正交相机和静态 MultiMesh；肖像棋子与 HUD 保留 2D。实际战斗不使用此美术预览的自由旋转相机。
