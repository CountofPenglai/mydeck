# Battle Effect Animation Implementation Plan

> Execute inline using executing-plans. User approved implementation; no additional approval, commit or push. Project mydeck-programming testing scope overrides generic baseline/TDD execution rules: implement a small increment before running relevant checks.

**Goal:** Add reusable slash, shield and hit feedback; normal semantic effects wait 0.25 seconds and trigger effects wait zero.

**Architecture:** Resolution entries carry timing/source metadata; the existing runner owns waiting/resumption without a SceneTree dependency. Battle presentation owns a local clock and lightweight shared visual cues. Authoritative damage, strikes and defensive gains emit facts; visual playback never changes rules or RNG. Technical orchestration entries remain instant.

**Spec:** User-approved proposal in this conversation and instruction on 2026-11-01: first slash/shield/hit; normal default 0.25s, triggers 0s. Preserve current ordering, targeting, AP, death, descendant/attack completion and selection semantics. AoE uses one presentation beat, multi-hit semantic steps may have separate beats. No new gameplay rules.

## Constraints

- Read and follow `.agents/skills/mydeck-programming/SKILL.md` and AGENTS.md.
- Work in the existing checkout; preserve concurrent enemy changes. No commits or pushes.
- Temporary logs/screenshots/workspace under `../mydeck-artifacts/`; unique art masters under `../art_source_archive/2026-11-01/battle-vfx/`.
- Shared runtime VFX assets under `assets/art/vfx/`, mostly 128–256 px; added disk assets <2 MB target.
- Local timing, not Engine.time_scale. Headless rule-only controllers retain instant execution; BattleScene enables presentation. Missing visual resources must not strand the runner.
- No gameplay RNG use in visuals. Default trigger timing is exactly zero, no one-frame wait.
- Keep implementation confined to timing, authoritative feedback and presentation; do not refactor enemy policy.

## Tasks

- [x] Timing: extend `battle_resolution_entry.gd`, `card_effect.gd`, and `battle_resolution_runner.gd`; introduce a small focused timing context if needed. Explicit timing metadata distinguishes semantic primary effects, triggers and orchestration. Retain callback return contracts and scoped descendants. `advance_presentation(delta)` resumes the same action after its wait; cancellation/reset clears suspended work.
- [x] Integration: mark real card execution and child semantic effects; preserve zero-time trigger provenance, including immediate equipment hooks. Add a presentation-fact service for actual strikes/damage/defensive gains, wired through existing shared rule paths. Keep the action busy through its final wait, choices and AP finalization.
- [x] VFX: create reusable shared slash texture and native shield/hit primitives. A bounded visual player uses a common clock, snapshots target positions for disappearing entities, and projects current anchors via MapView. Pause/resume and scene teardown cleanly manage both timing and visuals. Render below labels/HUD; no input interception.
- [x] Diagnostics: add focused clock/order tests (zero/normal/fast, nested triggers, after-stage, choice coexistence, reset, invalid targets, RNG equality), integration with real cards, and actual rendering at supported sizes/fullscreen. Exercise input lock, camera movement, effect caps and missing textures. Performance smoke samples: total 10 only.
- [x] Review and delivery: run directly affected flow/choice/attack-scope checks, fresh read-only final review, document actual results and limitations. No whole-project test sweep.

## Review Focus

1. Timer completion cannot release an action before its child triggers, AP finalization or mandatory choice.
2. An immediate trigger that enqueues ordinary effects still inherits zero-time trigger provenance.
3. Synchronous nested attack/descendant contracts and return values must preserve existing behavior.
4. Scene exit/restart must never run an old continuation or retain a visual listener; dead targets still show a hit at the captured location.
5. AoE/multi-hit visuals must report actual results, stay bounded, and never consume gameplay RNG or reconstruct 3D terrain per animation tick.

## Progress / evidence

- Repository inspection complete. Existing enemy action/AP changes belong to concurrent work and are outside this task.
- Relevant code: runner is synchronous but supports selection suspension; hooks mostly enqueue triggers, equipment hooks can execute immediately; current MapView draws 2D tokens over 3D terrain.

- Implementation and final focused checks complete: 10/10 diagnostic scenes pass, including 28 timing assertions and 67 actual-card integration checks. No full-suite run.
- Metal Forward+ captures verified at 1280x720, 1920x1080, 2560x1080 and actual fullscreen 3024x1898. Exactly 10 performance smoke samples; no statistical performance claim.
- One read-only final review completed. Three-hit batching and custom choice duration inheritance fixed with reproducing regressions; original loop trigger ordering and effect-cap behavior retained.
- Minor deferred: object-target Druid elemental armor uses ordinary shield visual duration instead of shortened trigger visual; no extra rule wait.
- Delivery details: `docs/reports/battle-effect-animation.md`. Work retained in current checkout; no commit/push.
