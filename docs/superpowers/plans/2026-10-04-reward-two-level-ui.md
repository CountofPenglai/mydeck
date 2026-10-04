# Two-level Reward UI Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans for inline execution of the approved design. No automatic commit or push.

**Goal:** Show a reward overview, open real card/equipment choices in a second level, and collect resource rewards with one click.

**Architecture:** A dedicated adventure reward overlay owns navigation, fixed footer and independent candidate/detail scrolling. It uses existing reward services, card faces and the 346 px inspector. Resource claims are persisted separately from card/equipment claims. User explicitly excluded old-save compatibility.

**Tech Stack:** Godot 4, GDScript, native Controls and existing card resources.

**Spec:** Approved in this conversation on 2026-10-04: overview → choice; click card to claim and return; equipment chooses recipient on the same second level; fixed resources also explicitly claimed. Equipment faces display name, attack range, category and rarity tier.

## Constraints

- Preserve reward candidates, limits, card recipients, RNG and mandatory event choices.
- Native 3:4 equipment/card faces; editable text, 16 px rules, fixed 346 px detail width.
- Support 1280×720, 1920×1080 and 2560×1080; only candidates/rules scroll.
- Back/Esc returns to overview without granting, skipping or rerolling.
- Changes stay local; preserve concurrent enemy work.

## Review Focus

- Repeated resource clicks: never grant the same new reward twice.
- Reload after partial claims: remaining resources and choices persist.
- Equipment receiver full: reject claim, keep candidates and navigation usable.
- Required event choices: cannot bypass them through Continue/Esc.
- Repeated clicks, missing icons and long names/rules: stable, readable and no duplicate grant.

## Tasks

- [x] Resource claims: update `adventure_reward_service.gd` and `adventure_session.gd`; add `claim_reward_resource(key: String) -> bool`. Rewards start unpaid. Verify no auto-credit, exactly-once credit, persistence and skip; no old-save migration.
- [x] Equipment face: create `equipment_card_face.gd`; `bind_equipment(EquipmentData)` uses real data, existing art or a native category symbol. Never present Godot's placeholder icon. Verify all four fields, non-weapon range and long names.
- [x] Reward overlay: create `adventure_reward_screen.gd`; battle and event adapters use existing service methods. Overview lists only actual rewards and their state. Cards are directly claimable; equipment recipient buttons remain in the second level. Fixed Back/Continue and Save-to-menu controls; internal scrolls only.
- [x] Map integration: route pending rewards to the overlay; retain existing special event completion and battle-start semantics. Replace obsolete monolithic reward menus.
- [x] Add `adventure_reward_ui_check` with isolated saves: resource claims/persistence, overview/back/claim, max limits, full bags, event gating, fixed detail dimensions and screenshots at three sizes. Update the old adventure system expectation from card list to overview.
- [x] Run focused diagnostics with real rendering; inspect overview, cards, equipment, long rules and event variants. Run relevant adventure system and danger-event regressions; record outcome below.

## Verification

- Resource claim diagnostic: observed missing entry point fail before implementation; no auto-credit, exactly-once claims, persistence and abandoned resources pass.
- Reward UI diagnostic: real OpenGL rendering PASS at 1280×720, 1920×1080 and 2560×1080, including real pointer clicks, Esc/back, card limits, equipment recipient/full inventory, event gating and save restoration.
- Numeric layout findings fixed: equipment level exceeded safe area; overview minimum height displaced footer; very long equipment names overlapped facts and enlarged the inspector. Dedicated assertions now cover each boundary. Equipment facts reserve actual CJK font metrics before assigning artwork height.
- Adventure system: completed successfully; existing shutdown resource/ObjectDB leak warnings remain.
- Danger event regression: PASS.
- Player inventory/deck regression: real-window PASS. Headless synthetic Esc did not close the deck; the unchanged real-window interaction passed.
- Final fresh review: read-only review of all reward changes, diagnostics and screenshots; ready, no actionable findings. Reviewed once by a fresh agent; no review changes required.

## Asset delivery

- No raster files were imported. Equipment faces reuse real item icons when available and use code-native weapon/armor/accessory emblems instead of the engine placeholder.
- Final UI components live in `scripts/adventure/`; editable text, backgrounds and frames remain separate.
- Verification captures are outside the Godot project at `../art_source_archive/2026-10-04/reward_ui/verification/`.
- Working changes are intentionally uncommitted; no push requested for this implementation.


## Final review scope decisions

- Old saves remain excluded by the user's explicit instruction; no migration was added.
- Bitmap creation was unnecessary for the approved native category fallback. Dedicated equipment illustrations can replace those emblems through the existing icon field.
- Existing shutdown warnings and unrelated enemy-intent commits were kept outside this change. Actual-window player UI and reward UI diagnostics passed.


## Fullscreen follow-up — 2026-10-04

- Reproduced the reported footer clipping on the first opening at native fullscreen (3024×1898, logical viewport 1280×803). Transient wrapped-text minimum height expanded the panel to 905 px; after content settled to a 204 px minimum, the manual layout never reapplied its intended bounds. The footer extended to y=833, outside the logical viewport.
- Reapply panel bounds on deferred `minimum_size_changed`, as well as viewport resize. Final panel is 1120×755 at (80,24); footer y=720–758 remains fully inside the viewport and panel.
- Added `--fullscreen-reward` diagnostic using the real display backend and project scaling: initial opening, second-level return, window/fullscreen transitions and clicking Continue. Observed failure before the change and PASS after it. Captures remain in the external verification directory.
- Added initial-opening assertions to the standard test (before the first artificial resize/reopen) and corrected synthetic pointer coordinates for scaled viewports.
- Fullscreen regression PASS; original real-render reward UI suite PASS at all three supported sizes. No commit or push.
