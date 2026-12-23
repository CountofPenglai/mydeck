# Art Asset Manifest

## Twilight Belt interface · 2026-12-17

| Surface | Game assets | Use |
| --- | --- | --- |
| Title and chapter scenery | [Departure](ui/folio/threshold.webp), [Crescent shore](ui/folio/crescent.webp), [Bastion](ui/folio/bastion.webp) | Three 16∶9 murals. The chapter crop above the party is reused for the journey panels and the battle backdrop. [Masters and briefs](../../../art_source_archive/2026-12-17/folio/) live outside the project. |
| Party register and tokens | [Alan](portraits/warrior_alan_portrait.png), [Lina](ui/folio/lina.webp), [Mira](ui/folio/mira.webp) | Lina and Mira use 520×780 derivatives of the [workshop portrait](../../../art_source_archive/2026-12-15/hero-color-study/lina-verdigris.png) and [earth portrait](../../../art_source_archive/2026-12-15/mira-earth-study/mira-earth-10.png). Mira's [Moonlight portrait](portraits/druid_mira_moonlight.png) and character resource binding are preserved. |
| Starting cards | [猎影穿行](cards/tactical/ranger_shadow_passage.webp), [野性觉醒](cards/tactical/druid_verdant_strike.webp) | Two 512×512 WebPs, selected indigo and wind compositions. The same artwork is used for both orientations of 野性觉醒. |
| Equipment | [Arms](ui/folio/relics_1.webp) and [relics](ui/folio/relics_2.webp) | Two 1536×1024 WebP atlases. 31 items use 32 regions, including a separate reverse image for the star bow. Rewards, stores, the shared pack and inspection pages all use the item texture. [Source sheets](../../../art_source_archive/2026-12-17/inspection/) are archived separately. |
| Potion cards | [掠空袭击](cards/sketches/sky_strike.webp) and [烈焰吐息](cards/sketches/flame_breath.webp) | Two 256×192 WebP sketches, about 19 KiB together. [Original sheet](../../../art_source_archive/2026-12-17/inspection/potion-cards.png). |
| Adventure map | [Map illustration and symbols](adventure/hex_tiles/README.md) | Reusable SVG layers and room icons. |

The [title theme and seven short cues](../audio/folio/) are mono WAVs. The four combat cues mark successful draws, armor gain, damage and healing. [Battle sound source](../../../art_source_archive/2026-12-17/inspection/battle_audio.py) and [interface close-ups](../../../mydeck-artifacts/screenshots/2026-12-17-inspection/index.html) are archived outside the game. [Composition source](../../../art_source_archive/2026-12-17/folio/compose.py) and [in-game gallery](../../../mydeck-artifacts/screenshots/2026-12-17-folio/index.html) are local review material.

## Alan · 2026-12-16

The [fortress portrait](portraits/warrior_alan_portrait.png) with a low steel gorget and the [long-sword figure](battle_units/warrior_alan_battle.png) replace the earlier pair below. The portrait is 512×768 and the transparent figure is 512×512. [Character data](../../resources/characters/sample_warrior_data.tres) and both import UIDs are unchanged. Godot verified the bindings, portrait tokens, turn order, bottom HUD and detail view at 1280×720 and 1920×1080. Full figures remain a separate composition preview. [Selected artwork and previous files](../../../art_source_archive/2026-12-16/hero-release/绘制记录.md) are kept outside the game.

## Twilight mural redraw — 2026-12-15

| Character | Portrait, 512×768 | Full figure, transparent 512×512 | Binding |
| --- | --- | --- | --- |
| 阿兰 | [Portrait](portraits/warrior_alan_portrait.png) | [Figure](battle_units/warrior_alan_battle.png) | [Character data](../../resources/characters/sample_warrior_data.tres) |
| 饥饿鱼人 | [Portrait](portraits/chapter_one/hungry_fish_portrait.png) | [Figure](battle_units/chapter_one/hungry_fish_battle.png) | [Chapter one catalog](../../scripts/enemies/chapter_one_enemy_catalog.gd) |

The four images replace previous files at the same paths. The battle map still displays cropped portraits. The full figures are bound as battle sprites and were compared on adjacent hexes in a separate Godot preview. Turn order, portrait tokens, the player HUD and the detail panels were checked at 1280×720 and 1920×1080. Original files, model sheets and prompts are in `../art_source_archive/2026-12-15/reef-pair/`. Captures are in `../mydeck-artifacts/screenshots/2026-12-15-reef-pair/`.

- [猛击 · warrior_006](cards/tactical/battle_slam.png) is a 512×512 opaque sRGB PNG. The original close-up is retained. Only the shield interior now shows the opposing guard’s pale gauntlet entering from the lower right. [Card binding](../../resources/cards/battle_slam.tres), import UID, rules and UI layers are unchanged. This supersedes the October illustration at the same path.
- [Redraw plan](../../docs/art/twilight-mural-redraw-plan.md) and [worklist](../../docs/art/twilight-mural-worklist.md) track the new series. The master, shield detail and production record are kept outside the game in `../art_source_archive/2026-12-15/battle-slam/v3/`. Local captures in `../mydeck-artifacts/screenshots/2026-12-15-slam-v3/` cover five copies in the eight-card starter deck and the inspection panel at 1280×720 and 1920×1080.

The next three opaque 512×512 sRGB PNGs reuse the original paths and import settings. Only the illustrations changed.

| Art | Binding | Read at hand size |
| --- | --- | --- |
| [冲锋](cards/tactical/battle_charge.png) | [warrior_004](../../resources/cards/battle_charge.tres) | The original low, head-on run against gold dust |
| [防御架势](cards/tactical/defensive_stance.png) | [warrior_009](../../resources/cards/defensive_stance.tres) | Eyes above the dark green circular shield |
| [移动](cards/tactical/movement.png) | [Movement action](../../scripts/battle/ui/movement_action_card.gd) | A traveler's raised heel and ripples around stepping stones |

The eight starter cards and the persistent movement action were checked together in the battle HUD at 1280×720 and 1920×1080. Local [production notes and originals](../../../art_source_archive/2026-12-15/starter-actions/绘制记录.md) and [Godot captures](../../../mydeck-artifacts/screenshots/2026-12-15-starter-actions/hand-strip-1920x1080.png) are stored outside the game.

## Hex 3D battle environment — 2026-10-31

- [Style and production reference](../../docs/art/hex-environment-3d-style.md): muted, worn stone volumes adapted to the existing dark painterly fantasy direction.
- [Hex kit v1](environment_3d/hex_kit_v1/README.md): 17 real GLB meshes for reef/bastion floors, irregular rock clusters, ruined walls, adjacency links, water/magma, exposed edges and all seven battle object kinds. Deterministic offline source is `tools/art/build_hex_terrain_kit.py`; no textures or external modeling dependency.
- Source models total 5,395 triangles / 666,048 bytes. Counts describe unique source files, not an instantiated battlefield or runtime performance.
- `tools/art/hex_terrain_preview.tscn` is an independent Godot art viewer with five views; captures/logs go to the shared project-external artifacts directory. Actual battles use `BattleTerrainRenderer3D` through `BattleMapView`; rules and collision remain on the existing hex grid. See [integration report](../../docs/reports/battle-3d-integration.md).

## Current cleanup and delivery state — 2026-10-04

- Project-external originals: `../art_source_archive/2026-10-04/` (relative to the project root). `generation_sources/` holds 35 generated `_raw` originals; `before_resize/` holds 28 enemy portrait originals and their import settings. This archive is outside Git and is not included in a push.
- Enemy detail portraits are now 512×768, downsampled deterministically from 1024×1536 with unchanged aspect ratio and PNG channel type. Battle sprites and player portraits are unchanged.
- 28 unused drafts/legacy assets (including one HTML preview) and their import files were deleted after runtime-path/UID checks. They remain recoverable from the source Git commit recorded in [the exact cleanup manifest](../../docs/art/archive-2026-10-04.json).
- **Moonlight original is exclusively the druid portrait:** `portraits/druid_mira_moonlight.png` remains byte-identical at 1254×1254. Its redundant former `cards/tactical/druid_moonlit_mend.png` copy was removed. The Moonlight card continues to use the separate `cards/tactical/druid_moonlit_mend_card.png`; the portrait is not its runtime artwork or source binding.
- Dynamic overworld symbols and all active assets remain. Earlier unused player portraits are retained under the previous explicit preservation instruction.
- The sections below preserve historical generation context; paths listed there may have been archived or removed. The cleanup manifest, current resource bindings, and this section take precedence.

Generated with Codex built-in image generation on 2026-06-01.

Character style: serious dark Western fantasy with hand-painted oil and ink. The 2026-10 tactical battle redesign pairs retained dark portraits with lightweight slate UI, fine borders and cream reading panels. Older ornate parchment/leather/metal assets listed below remain as legacy sources.

Current battle direction: `docs/superpowers/specs/2026-10-03-battle-ui-tactical-fantasy-design.md` and the personal `artifact-template-mydeck-tactical-fantasy` skill. Older all-dark UI guidance in `non_project_docs/art_style_guide.md` is superseded for battle UI.

## Tactical battle assets — 2026-10-03

Created with the built-in image generator. Exact prompts, edit inputs and original generated paths are retained in `docs/art/tactical-fantasy-prompts.md`. Initial illustrations are separate 1254×1254 PNGs without baked text, card frame or UI; the final independent Moonlight card is resized to 512×512 as requested. Original portrait and battlefield files are retained.

| Asset | Runtime use |
| --- | --- |
| `cards/tactical/battle_slam.png` | 猛击 — `resources/cards/battle_slam.tres` |
| `cards/tactical/defensive_stance.png` | 防御架势 — `resources/cards/defensive_stance.tres` |
| `cards/tactical/battle_charge.png` | 冲锋 — `resources/cards/battle_charge.tres` |
| `cards/tactical/gather_momentum_whirlwind.png` | 蓄势/回旋斩 — `resources/cards/gather_momentum_whirlwind.tres` |
| `cards/tactical/ranger_farthest_arrow.png` | 尽程一矢 — `resources/cards/ranger_farthest_arrow.tres` |
| `portraits/druid_mira_moonlight.png` | Original Moonlight illustration; exclusively the druid portrait, not card artwork |
| `cards/tactical/druid_moonlit_mend_card.png` | 512×512 independent 月光/暗月 card — `resources/cards/druid_moonlit_mend.tres` |
| `cards/tactical/movement.png` | Persistent movement UI action; not a gameplay card or deck entry |
| `battlefields/ruined_keep_courtyard_tactical.png` | 1536×1024 edited keep battlefield: muted gray-green, quieter ground, preserved ruin composition; sample map and ruined-keep prototype |

The illustrations have opaque scene backgrounds by design. Portrait masks and UI frames are drawn independently at runtime. Asset creation does not change card rules, movement costs or battlefield collision data.

## Assets

- `enemies/chapter_two_monsters.svg`
  - 12-panel compact atlas for Chapter 2 military units, aberrations, bosses, and the Triumph Statue.
  - Each panel is `128x128`; `ChapterTwoEnemyCatalog` slices it with `AtlasTexture`.

- `battlefields/ruined_keep_courtyard.png`
  - Top-down-ish 2D no-grid ruined keep courtyard battlefield, open center, grim Western fantasy hand-painted style.
- `cards/scroll_card_background.png`
  - Blank ornate parchment scroll card face, leather and iron trim, no text.
- `portraits/warrior_alan_portrait.png`
  - 1024x1536 portrait of Alan, rugged human warrior in scratched steel armor and worn red cloak.
- `portraits/ranger_lina_portrait.png`
  - 1024x1536 portrait of Lina, hooded elven ranger in practical leather armor.
- `portraits/melee_marauder_portrait.png`
  - 1024x1536 portrait of a brutal melee marauder.
- `portraits/ranged_cultist_portrait.png`
  - 1024x1536 portrait of a sinister ranged cultist marksman.
- `battle_units/warrior_alan_battle.png`
  - 1024x1024 semi-top-down battle unit image of Alan.
- `battle_units/ranger_lina_battle.png`
  - 1024x1024 semi-top-down battle unit image of Lina.
- `battle_units/melee_marauder_battle.png`
  - 1024x1024 semi-top-down battle unit image of the melee marauder.
- `battle_units/ranged_cultist_battle.png`
  - 1024x1024 semi-top-down battle unit image of the ranged cultist; regenerated once to correct bowstring anatomy.
- `ui/discard_button.png`
  - 256x256 discard pile UI button matching the existing stone, leather, parchment, and brass-trim battle HUD style.
- `ui/ap_orb_full.png`
  - 128x128 transparent green AP orb used to mark available AP inside the existing empty AP slot frame.
- `ui/battle_hud/bottom_wood_panel.png`
  - Wide worn-oak, black-iron, and brass HUD backing used by the responsive battle bottom panel.
- `ui/battle_hud/panel_frame.png`
  - General dark leather and iron frame used for compact battle tools such as deployment.
- `ui/battle_hud/detail_frame.png`
  - Redrawn portrait parchment with an evenly lit low-contrast center, thin gunmetal edge and restrained brass hairline; used by the unified battle detail inspector with 24px NinePatch margins.
- `ui/battle_hud/turn_order_rail.png`
  - Wide iron, leather, and brass rail behind the locked-round action order.
- `ui/battle_hud/command_icons.png`
  - Transparent three-command strip for move, attack, and end-turn controls.
- `ui/battle_hud/current_unit_ring.png`
  - Transparent amber portrait ring for the current acting unit.
- `ui/battle_hud/turn_ally_frame.png`
  - Transparent emerald allied turn-order portrait frame.
- `ui/battle_hud/turn_enemy_frame.png`
  - Transparent crimson enemy turn-order portrait frame.
- `ui/battle_hud/*_raw.png`
  - Chroma-key generation sources retained for the command strip and portrait frames.
- `cards/monster_card_basic.svg`
  - Compact dark teal prototype artwork shared by the eight basic monster cards.
- `cards/monster_card_mutation.svg`
  - Crimson-violet prototype artwork shared by the eight mutation cards.
- `cards/temporary_jinx.svg`
  - Prototype curse artwork for temporary monster-generated jinx cards.
- `enemies/chapter_one_monsters.svg`
  - Ten-cell 128px badge atlas for the Chapter One monster roster; used by both battle tokens and the compact inspect panel.

Raw generated sources formerly kept beside final files with `_raw` suffix are now in the project-external `generation_sources/` archive described above.

## Source Location

Original generated files were left in the default Codex generated image directory:

`C:\Users\G5 GD\.codex\generated_images\019e71aa-b729-7b70-845d-f95144a6f0c9`

The 2026-07-31 battle HUD source generations are stored in:

`C:\Users\G5 GD\.codex\generated_images\019f3b55-7444-7040-b579-7d643adc524b`

2026-10-03 用户追加选择：月光插画作为德鲁伊米拉的角色大图，且“月光的立绘版本不改”。原 PNG 逐字节复制为独立 `portraits/druid_mira_moonlight.png`（1254×1254），`resources/characters/sample_druid_data.tres` 的 `portrait` 使用此文件。角色详情、行动序、底栏与地图头像保持同一身份；以后卡图调整不能修改这张立绘，旧 `portraits/druid_mira_portrait.png` 也保留。

卡图制作标准（用户最终确认）：突出关键动作，次要服装、背景和杂物可简化或适度虚化；保持自然手绘，不采用大色块风格要求。月光卡图使用独立初版双手与月牙构图，整图等比缩到 512×512，保存为 `cards/tactical/druid_moonlit_mend_card.png`，卡牌资源单独引用；月光立绘原图不改。小卡与详情均完整等比显示插画，按 84×112 的动作辨识度验收。
