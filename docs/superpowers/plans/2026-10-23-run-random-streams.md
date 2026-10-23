# Non-battle Run Random Streams Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans; user explicitly requested planning and inline execution in this session. Initial implementation was left uncommitted. Follow-up authorization: fix the two review findings, run only related module diagnostics, then commit and push. The verification record below distinguishes the initial run from this follow-up.

**Goal:** Persist five independent run RNG streams and generate adventure content through them without query-time draws.
**Architecture:** RunRandomStreams owns deterministic RNG state. Adventure generators consume explicitly injected streams; immutable content snapshots and operation drafts persist results together with RNG progress. Battle RNG and battlefield generation remain legacy.
**Tech Stack:** Godot 4 / GDScript, JSON saves, existing headless diagnostics.
**Spec:** `docs/superpowers/specs/2026-10-23-run-random-streams-design.md` (approved 2026-10-23).

## Global Constraints

- Enable `map_events`, `enemies`, `card_rewards`, `equipment_rewards`, `shop`; do not implement `battle`.
- Save version 9; decimal strings preserve 64-bit seeds/states; incompatible saves retained until confirmed new run.
- Same version/seed/configuration/actions reproduce results. No draws from UI getters or scenario reconstruction.
- Work in existing checkout, preserving unrelated uncommitted documentation. Follow-up commit/push covers RNG changes and supporting project rules only. Logs and ledger outside repo in `../mydeck-artifacts/`.

## Review Focus

- Save failure after random generation must restore pre-operation content and all consumed streams.
- Repeated pending operation recovery must not double-consume map or shop streams.
- Enemy configuration snapshots must preserve card IDs/counts and restore without a fresh deck roll.
- Event selection getters and distortion milestone getters must be read-only even on first display.
- Legacy battle callers must retain behavior when adding RNG injection; enemy initial decks must not get regenerated at battle setup.

## Task 1: RNG state and save contract

Files: create `scripts/random/run_random_streams.gd`, `tools/diagnostics/run_random_streams_check.gd/.tscn`; modify PartyRunState and AdventureSaveSchema/Store.
Interfaces: `RunRandomStreams.create(seed: int)`, `from_dict(data: Dictionary)`, `to_dict() -> Dictionary`, `get_stream(id: StringName) -> RandomNumberGenerator`, `validate(data: Dictionary) -> bool`.
- [x] RED: diagnostic checks missing module; then checks five-stream independence, same-seed outputs, JSON roundtrip, invalid state rejection and reserved battle unavailability.
- [x] GREEN: SHA-256 stable domain derivation, signed int64 decimal serialization, five owned RNGs; new save fields and validation.
- [x] Verify module diagnostic using Godot headless and no player save slot.

## Task 2: Map and shop transactional generation

Files: map generator, danger/map operation/shop services, run lifecycle; content integration diagnostic.
Interfaces: pass `RunRandomStreams` into map generation; pass map RNG into danger advance; move/shop payload `random_after` holds full stream snapshot.
- [x] RED: same seed produces identical map/stock; prepare leaves run RNG unchanged; apply/recovery consumes once; shop draws isolated from rewards.
- [x] GREEN: map/event stream injection and staged shop/map RNG snapshots, remove dedicated shop fields, use run streams across floors.
- [x] Verify RNG and map/shop diagnostics, including save-failure and duplicate operation cases.

## Task 3: Frozen encounters and danger snapshots

Files: enemy deck rule/state/catalogs/router; encounter content, battle setup/scenario/preview, danger service; create enemy snapshot codec.
Interfaces: optional explicit RNG and deferred-deck construction for catalogs; snapshot deck stores stable IDs/counts. Adventure-only generation requires managed streams; standalone legacy diagnostics and battle callers can keep seed APIs.
- [x] RED: generated encounters have stored decks; repeated preview/build preserve RNG; danger locking advances only enemies; source deck restoration is exact.
- [x] GREEN: inject enemies RNG through actual draws, persist decks and assignments; preview of unlocked danger shows rule/phase only; preserve battle seed derivation.
- [x] Verify encounter, danger and battle setup diagnostics.

## Task 4: Rewards, events and milestone preparation

Files: reward service, session, DistortionCatalog; create `AdventureRandomPreparation` for pre-display result preparation.
Interfaces: reward methods consume explicit run streams, getters return saved candidates; `prepare(run)` initializes current event options and pending distortion choices once before persistence/display.
- [x] RED: card/equipment/map rewards consume only matching streams; first and repeated getter calls are read-only; milestone and event choices survive reload.
- [x] GREEN: replace temporary reward/event seeds, separate reward streams, prepare event/milestone caches at mutation entrypoints; keep shop injection independent.
- [x] Verify content integration diagnostic and related event/equipment/distortion regressions.

## Task 5: Atomic failure handling and end-to-end recovery

Files: session orchestration, dedicated run command draft helper if needed, save validator.
Interfaces: run draft uses serialize/deserialize with cloned content/state; persist before publish, reject invalid candidate without changing live run.
- [x] RED: failing save followed by retry reproduces same rewards and state; restart at move/shop/battle/reward boundaries applies snapshots once; old version files preserved.
- [x] GREEN: complete operation draft boundaries, strict snapshot validation, rollback rejected commands; no silent resetting of RNG.
- [x] Run integrated diagnostic plus whole headless suite.

## Task 6: Review and documentation

- [x] Audit production random calls and classify all remaining local seeds as intentionally deferred battle/standalone diagnostic paths.
- [x] Update skill section 9 with confirmed miscellaneous reward boundary and deferred battlefield scope; no other skill rules changed.
- [x] Fresh whole-change reviewer checks spec, failure/preview boundaries, and preservation of unrelated changes. Fix important findings with regression tests.
- [x] Report test evidence and deferred battle scope; leave uncommitted.

## Verification commands

Godot executable (verified 4.7.2): `/Users/zhengce/Library/Application Support/Steam/steamapps/common/Godot Engine/Godot.app/Contents/MacOS/Godot`.

- Import: Godot `--headless --path . --editor --quit --log-file ../mydeck-artifacts/logs/run-rng/import.log`.
- Targeted: Godot `--headless --path . tools/diagnostics/run_random_streams_check.tscn -- --main-menu-diagnostics`; equivalent content integration scene.
- All nonvisual scenes: `sh tools/diagnostics/run_headless_checks.sh <Godot> ../mydeck-artifacts/logs/run-rng/final --seed-end=10` (320 fixed-size maps plus 20 system-check maps; default larger sweeps remain available).
- Expected: exit 0, diagnostic PASS, no script/parse errors; report every failing suite by name.

## Implementation notes and decisions

- Four small modules own RNG state, frozen enemy decks, pre-display preparation, and transactional run publication respectively. Session orchestrates commands; BattleController only preserves locked starting decks and legacy battle RNG consumption positions.
- Valid passive enemies may have empty frozen decks; initialization must not interpret that as permission to reroll.
- Snapshot generation reuses catalog deck recipes without loading portraits or combat-unit state. Same recipe results and RNG consumption were compared against full enemy construction in both chapters.
- Registry validation memoizes successful IDs within one traversal only, avoiding repeated instantiation for full-map snapshots without weakening unknown-ID rejection.
- Legacy seed helpers remain only for standalone diagnostics and deferred battle callers. Five managed streams are explicitly injected into production adventure generation. Battle RNG/battlefield algorithms, balance, and preexisting design-only changes were not part of the independent review; no whole-run battle replay claim.
- The optional topology sweep was bounded to ten seeds for this verification; the larger default seed set is not claimed tested. Reproduction is confirmed only on the tested Godot version, not across engine RNG changes.
- Independent read-only review found two P2 save-contract gaps (missing frozen decks and unsupported RNG-protocol overwrite). Both received reproducing diagnostics and fixes. Other regression fixes preserve valid StringName card IDs, validate test fixtures before disk-failure probes, and isolate template integration tests from player save slots and death-summon behavior.
- No deferred minor findings. Existing diagnostic exit-time Resource/ObjectDB/RID retention warnings are separate from script/assertion results and remain outside this RNG change.
- No commits or pushes. Existing design documents and working-tree changes are preserved.

## Verification result — 2026-10-23

- Godot 4.7.2 headless import completed with no parse/script errors; `git diff --check` clean.
- Full 112-scene run against final production code: **111 passed, 1 failed** (`main_menu_smoke_check`). Its randomized fixture converted a noncombat neighbor into combat without freezing the new encounter, then waited for a scene change that never occurred.
- Updated only that diagnostic to populate its new encounter and fail immediately on rejected transitions. Targeted rerun: **MAIN_MENU_SMOKE: PASS, exit 0**. Therefore all **112 diagnostic scenes have passing evidence** (full run + the corrected fixture rerun), not a claim that the original aggregate exit was zero.
- Full-run logs: `../mydeck-artifacts/logs/run-rng/final/`; aggregate: `../mydeck-artifacts/logs/run-rng-final.log`; corrected smoke: `../mydeck-artifacts/logs/run-rng-menu-smoke-final.log`.
- Coverage includes 320 maps across both chapters/all sizes plus 20 system-check maps; seed/state precision, five-stream independence, actual reward isolation, frozen deck equality after battle setup, passive empty decks, pure queries, save failure/retry, unknown-protocol preservation, recovery and gameplay regressions.
- New focused diagnostics: `run_random_streams_check`, `run_random_content_check`, `run_random_transaction_check`. No player save was used as a fixture; diagnostic stores and the memory-store template fixture isolate persistence.

## Review fixes and targeted verification — 2026-10-23

- User clarified that old-version compatibility is not a requirement at the current stage. These fixes concern current-version snapshot integrity and failed-save atomicity only; no compatibility migration was added.
- Require all three danger-convertible events to retain their frozen `danger_encounter`, including before danger 18. Missing snapshots are rejected by the schema used by the public load/save boundary instead of being regenerated.
- Seal/transfer camp commands now use `AdventureRunCommand`, committing character ownership/state, costs, milestone choices and RNG together. Failed saves return failure without changing live state; retry matches a clean successful attempt.
- Added regression cases for every danger-event type at danger 0/18, and both camp actions: failed write, exact-once costs, unchanged live references, retry determinism, invalid repeat and choice persistence after reload.
- First targeted pass: 4 passed, 2 failed. Corrected a test that mistakenly treated the private deserializer as a full schema gate, and a hand-built danger-event fixture missing its mandatory frozen snapshot. Also normalized the related event fixtures in session/system diagnostics.
- Final related-module verification: **7 distinct scenes passed, 0 failures**: `run_random_streams_check`, `run_random_content_check`, `run_random_transaction_check`, `adventure_hex_save_check`, `adventure_danger_event_check`, `adventure_hex_session_check`, `adventure_system_check` (10-seed bound). Session was rerun after its fixture adjustment.
- Logs: `../mydeck-artifacts/logs/run-rng-fixes-final/`. No tests ran before this fix implementation. No full suite was run for this follow-up; earlier full-suite evidence is historical, not a full-suite claim for the final tree.
- Focused independent review confirmed both production fixes close the original P2 findings. Test-layer feedback was addressed; `git diff --check` passed.
