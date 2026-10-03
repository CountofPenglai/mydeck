# Battle UI Tactical Fantasy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver the approved tactical fantasy battle screen, persistent movement card, truthful AP contours, eight initial production art assets plus the independently selected Moonlight card and preserved portrait.

**Architecture:** Keep gameplay ownership in the existing controller. Expose a read-only batch movement cost query and draw contours in a separate geometry helper. Reuse card presentation with a non-card movement action, and share a lightweight battle theme across HUD and popups. Root handles independent art generation while the single implementation worker handles code.

**Tech Stack:** Godot 4.7 / GDScript, native Control/StyleBox/Canvas drawing, built-in imagegen PNG assets.

**Spec:** `docs/superpowers/specs/2026-10-03-battle-ui-tactical-fantasy-design.md` (user approved implementation).

## Global Constraints

- 暗黑手绘角色、轻量深灰 UI、浅色规则面板；follow the retained reference in `$artifact-template-mydeck-tactical-fantasy`.
- Small cards and movement action are 84×112, 3:4; safe inset 6, ordinary card gap 8; movement card has light-blue name and NO cost badge.
- Movement is a UI action, never a CardData inserted into a hand; inspection and previews are read-only.
- Contours represent cumulative actual AP budgets including 0 AP when a positive-distance free move exists; preserve path, terrain, flying, modifiers and action legality.
- Preserve existing gameplay and the two pre-existing modified enemy-intent documents. Do not push. Work on `codex/battle-ui-tactical-fantasy`.
- Support 1280×720, 1920×1080, 2560×1080. Detail rules viewport >=144, body font 16, HUD gap >=12. Lower resolutions excluded.
- User steering after first playable sample: battlefield must fill the window, with HUD/detail overlays. Keep regular hex geometry and unchanged game coordinates, provide bounded pan/zoom and reachability of edge cells under overlays. A miniature board contained in HUD safe rect is superseded; do not stretch hexes or add gameplay cells. Latest explicit fine-tuning reduces default map linear scale by5% (0.95 of the previous cover scale); full-window backdrop remains.
- Final art steering: retain the first independent Moonlight card, resize the whole square to 512×512, fit full card artwork, preserve the Moonlight portrait bytes. Retain action focus and secondary simplification; no large-color-block style requirement. Update the personal art template accordingly.
- Godot executable: `/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot`.
- Runtime scene checks: `Godot --headless --path . --scene res://tools/diagnostics/<name>.tscn`; successful exit AND named pass marker required. Actual renderer required for visual evidence.

## Review Focus

- AP=0 with a real free-move modifier remains actionable; origin alone is not an actionable destination (Task 1/2).
- Moving/inspecting the action never enters card selection or changes hand, AP, random state or one-shot bonuses before confirming a destination (Task 2).
- Holes and disconnected reachable regions do not become walkable just to smooth a contour; preview cost equals execution (Task 1).
- Large hand, long title and small supported viewport retain fixed action and complete scrollable rules without overlap (Task 2/4).
- Existing multi-cell units, missing portraits, multiple public intents and modal input remain identifiable without hiding occupied cells or leaking input (Task 1/4).

### Task 1: Movement costs, contours and battlefield tokens

**Files:** Modify `scripts/battle/battle_controller.gd`, `scripts/battle/battle_map_view.gd`; create `scripts/battle/ui/movement_contours.gd`, `scripts/battle/ui/unit_portrait_token.gd` if useful; diagnostics `tools/diagnostics/movement_contours_check.gd/.tscn`.

**Interfaces:** Produce `BattleController.get_movement_ap_costs(unit: BattleUnitState) -> Dictionary` mapping legal cells to integer AP costs using authoritative path cost logic. Produce `MovementContours.build_layers(map_data: BattleMapData, costs: Dictionary, ap_budget: int, origin: Vector2i) -> Array[Dictionary]` with `ap_cost`, `segments` (Array[PackedVector2Array]) and a map-space `label_position`. MapView consumes these in existing MOVE mode and owns cache invalidation; ordinary move entry stays `BattleScene._on_move_pressed()`.

- [x] Add behavior tests before implementation: adjacent two hexes produce 10 exterior edges, single-cell hole boundary remains; 1/2 AP budgets use hand-defined cell maps, a 0-cost positive-distance cell appears at zero budget and origin alone does not. Compare real query vs committed movement AP changes for terrain and status fixtures; snapshot one-shot state.
- [x] Run new scene and capture intended failures; implement batch costs without changing execution rules. Prefer shared authoritative movement cost helpers over duplicate arithmetic.
- [x] Implement contour rendering (thin blue families, unobtrusive labels, faint fill, actual hovered route/cost), invalidation on refresh/state changes and cleanup on mode exit. Do not recompute search every frame or per budget.
- [x] Replace map full-body square textures with circular portrait crops and faction/selection outlines. Keep actual multi-cell footprint visible and inputs unchanged; provide identity fallback for missing portraits. Tidy labels/intent badges without changing public information.
- [x] Verify `movement_contours_check`, `movement_preview_check`, `card_movement_check`, `hex_grid_check`, `battle_flow_check`, `diagnose_battle_load`; strict editor import. Save test evidence and commit only task files.

### Task 2: Shared battle theme, HUD, persistent move action and detail

**Files:** Create `scripts/battle/ui/battle_theme.gd`, `scripts/battle/ui/movement_action_card.gd`; modify `scripts/battle/ui/card_face.gd`, `card_inspection_content.gd`, `battle_bottom_hud.gd`, `battle_hud_root.gd`, `battle_detail_panel.gd`, `battle_turn_order_bar.gd`, relevant pile/equipment/picker scripts, `scenes/ui/battle/*.tscn` and battle menu style in `scripts/battle/battle_scene.gd` as needed. Tests: `tools/diagnostics/battle_movement_action_check.gd/.tscn`, update relevant existing HUD geometry diagnostics to approved supported range.

**Interfaces:** Consume Task 1 `get_movement_ap_costs`. Produce `MovementActionCard.bind_action(unit: BattleUnitState, controller: BattleController, interactive: bool, selected: bool) -> void`, signals `move_requested`, `inspect_requested`, `preview_requested`, `preview_ended`; it owns no CardData. `BattleDetailPanel.preview_movement(unit, controller)` creates a read-only movement detail model. `BattleCardFace.bind_action(title: String, texture: Texture2D, selected: bool, available: bool) -> void` hides cost display; ordinary bind_card remains compatible. Expose movement mode selection through current scene state.

- [x] Add failing real scene tests: action stays fixed while hand scrolls, has no cost, clicking enters MOVE without hand/AP changes, right-click/F1 only inspect, disabled action cannot move, an actual free destination works at zero AP. Validate long title and long rules at minimum viewport.
- [x] Build native lightweight slate theme, cream reading panel, thin frames and clear state/focus indicators. Replace baked wood/metal HUD art with native panels. Keep dark portrait art.
- [x] Rework status layout so vital stats, class resource/actions, equipment, enchant/curse and pile entries remain readable; leave hand card size stable. Use screen width intelligently without overlap; fixed movement card is outside hand scroll. Remove old visual move button.
- [x] Wire move action and read-only detail using current movement mode/phase restrictions. Maintain card preview protection, fixed reading, cancellation priority and decorative input passthrough.
- [x] Apply coherent theme to turn order, equipment actions, deployment, card/zone choice and battle menu; ordinary card title/cost stay distinct from special blue action title. Preserve global game theme outside battle.
- [x] Enlarge battle camera to fill the canvas, render a full-bleed background, and support pan/zoom with safe access to extreme cells. Validate zoom anchoring, map/screen roundtrip and HUD input isolation; update the old whole-map containment assertion.
- [x] Verify movement-action scene, `battle_card_layers_check`, `card_detail_text_check`, `battle_hud_layout_check`, `battle_flow_check`, `diagnose_battle_load`; strict import. Commit task-owned files and evidence report.

### Task 3: Production illustrations and battlefield

**Files:** `assets/art/cards/tactical/` (7 PNG), `assets/art/battlefields/ruined_keep_courtyard_tactical.png`, `assets/art/asset_manifest.md`, six actual `.tres` artwork references, current battlefield resource references. Prompt provenance in `docs/art/tactical-fantasy-prompts.md`.

**Interfaces:** Movement asset `res://assets/art/cards/tactical/movement.png`; ordinary art maps to battle_slam, defensive_stance, battle_charge, gather_momentum_whirlwind, ranger_farthest_arrow, druid_moonlit_mend (verify actual titles/rules before prompting). Background keeps current dimensions/aspect and no baked UI/grid.

- [x] Root generates each requested illustration with one built-in call per asset; hand-painted ink/oil, strong small silhouette, restrained detail, no text/frame/UI. Inspect every output and save into project before binding.
- [x] Edit original battlefield toward muted gray-green, reduced ground noise and more even values using original + approved reference. Keep ruin layout and central play space; inspect in-game before deciding any further repaint.
- [x] Bind assets only to their intended actual cards and movement action; preserve gameplay fields. Keep old originals. Document prompts, builtin source paths and final assets.
- [x] Use real renderer to verify crop and legibility in card-face at 84×112 and large inspection. No automated tests for pure raster edits; check imports and real references.

### Task 4: Integrated render, interactions and final review

**Files:** Create `tools/diagnostics/tactical_battle_visual_check.gd/.tscn`, extend narrowly scoped diagnostics for integration, update spec status and plan checkboxes; report `docs/superpowers/reports/2026-10-03-tactical-battle-ui.md`.

**Interfaces:** Use actual game scene, data and UI entry points from Tasks 1/2; deterministic fixture with one long-rule card, large hand, public intents, occupied multi-cell case and movement contours. Save screenshots into `temp/screenshots/tactical_ui/` (ignored).

- [x] Capture actual renderer screenshots at 1280×720, 1920×1080, 2560×1080 for overview/details/move; inspect full frame and text regions, fix defects then rerender affected states.
- [x] Run strict editor load and task diagnostics plus related existing enemy-intent diagnostics and core flow/load checks. Verify mouse/keyboard enter/inspect/cancel/scroll/confirm through real scene handlers. Record any pre-existing failure precisely.
- [x] Have independent code review of final diff for gameplay regressions, preview truth, geometry and scope; fix actionable issues and rerun relevant checks only.
- [x] Record shipped assets, screenshots, checks and any actual remaining limitation. Commit scoped work; leave pre-existing docs unchanged and do not push without current request.
