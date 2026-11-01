# Enemy decision geometry reuse

> **For agentic workers:** Use superpowers:executing-plans for this coupled change, followed by one fresh review.

**Goal:** Remove repeated landing/path calculations from one enemy decision without changing its legal candidates, order, scoring, random draws, execution checks, or animation intervals.

**Spec:** User approval in this chat, 2026-11-01: reuse landing and path results within the same decision; retain execution-time validation; preserve AI rules and animation duration. Diagnostic evidence is in `../mydeck-artifacts/logs/enemy-turn-delay/`.

**Architecture:** A synchronous `BattlePlanningQueries` scope is attached to the controller only while an AI query runs. Landing collections memoize the exact query context (excluding the selected landing, which these collectors do not inspect); path queries resume the existing deterministic `BattlePathfinder.Search` per unit/origin. Results are copied on return. Scope exit releases every cached result before submission or effect resolution.

**Tech Stack:** Existing Godot 4 / GDScript, no assets or dependencies.

## Constraints and review focus

- No pruning, new search budget, order change, scoring change, or RNG consumption.
- Execution retains AP, hand, target, occupancy, and movement revalidation.
- Projection contexts and equipment slots must not share incompatible landing results.
- Cached arrays must not be mutable aliases; cached empty results must work.
- No cache persists through an action, trigger, draw, status change, or new decision.
- Flying, surface stops, blocked landings, and exact equal-length paths retain existing semantics.
- Work against the current uncommitted workspace (including the approved animation work); preserve unrelated edits. No commit/push requested. Temporary records stay in the project sibling directory.
- Follow project testing order: implement a small change before running relevant checks. Do not run baseline/full-suite tests. Reuse the previous diagnostic as the performance baseline; at most 10 new performance samples.

## Task 1: Shared decision-local queries

Files: new `scripts/battle/battle_planning_queries.gd`; controller scope reference; `battle_card_path_movement.gd`, `charge_movement_rules.gd`, `enemy_retreat_shot_effect.gd`; AI wrappers in `enemy_intent_scheme_planner.gd`, `enemy_opening_movement_planner.gd`, `enemy_behavior_rules.gd` and legacy `enemy_intent_planner.gd::choose_action`.

- [x] Add `BattlePlanningQueries.evaluate(controller, callback)` to enter/reuse a synchronous scope and restore it after the callback.
- [x] Reuse exact path search state with existing traversal/tie-breaking; memoize ordered landing arrays with context-complete keys and defensive copies.
- [x] Wrap only read-only AI computation; do not wrap action submission, queued callbacks, or triggers.
- [x] Verify with a focused diagnostic: cached/raw paths and candidates, empty results, context separation, copy isolation, nested scope cleanup, fresh scopes after map/status/target/hand/AP changes, fixed-seed decision/RNG equivalence, and stale-plan execution refusal.

## Task 2: Integration and performance evidence

- [x] Run affected checks: charge landings, special/generic enemy schemes, enemy AP execution, and effect timing/integration boundaries as needed.
- [x] Run the same 5 fixtures × animation on/off (10 total) from the previous diagnostic. Compare decisions/actions where available, final health/cell/hand/RNG, timings, and requested animation intervals.
- [x] Review the task-only diff independently; address correctness findings with targeted checks. Record results without claiming statistical performance guarantees.
