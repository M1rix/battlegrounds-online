# Roadmap & milestones
M00 ACCEPTED (CI + owner 7/7); M01 ACCEPTED (CI + Windows owner smoke; [evidence](M01.md)); M02 ACCEPTED (CI + owner 12/12; [evidence](M02.md)); M03 ACCEPTED (CI + owner 13/13; [evidence](M03.md)); M04 ACCEPTED (CI + owner 18/18; [evidence](M04.md)); M05 IN_PROGRESS ([partial evidence](M05.md)); M06–M10 TODO. See [M00 evidence checklist](M00.md). No implied completion. Each milestone requires code, reproducible evidence, tests and updated SoT/ADR; partial work remains IN_PROGRESS. Dependencies sequential unless noted.

| ID | Deliverable | Acceptance gate |
|---|---|---|
| M00 | Foundation & spikes | Pin Godot patch/templates; project.godot Compatibility, typed GDScript, export presets, CI import/headless smoke; HTTPS-hosted single-thread WASM loads; browser connects to Linux headless over WSS; data source inventory + rights checklist; no client secrets |
| M01 | Data pipeline | Pin source commits/schema; deterministic importer, ID indexes and manifest; verify map 489 and choose audited class + spells/items; reject duplicate IDs/broken refs; golden fixtures; missing asset report; reference WSG timing/rules recorded |
| M02 | Lobby & profile foundation | Auth/session, list/create/join/ready and team slots, chat tabs, basic persistent profile; two browser clients observe same lobby; invalid join/full room/chat flood rejected; reconnect and data version mismatch handled |
| M03 | Hero + multiplayer movement | Placeholder arena, WASD/strafe/RMB/Tab/click, actions 1–9; two clients move and see one another; authoritative collision, speed validation, interpolation/prediction, focus loss; latency test |
| M04 | CTF vertical slice | Two live clients, minimum audited spell combat sufficient to kill carrier, three captures, drop/return/reset/win and disconnect; own flag required; test race cases and result screen; placeholder map labelled |
| M05 | Combat & progression rules | Agreed class/spec subset; cast/channel, auras, CC, dispel/interrupt as applicable, stats and combat formulas with source golden cases; no unsupported spells silently executed; server cheat tests |
| M06 | Equipment/shop/professions/talents | SubViewport preview, verified item catalog, purchase/equip/socket/enchant/talent subset; transactional wallet/reward, no double grant or spend, persistence after restart; loadout lock |
| M07 | Original-style WSG art integration | Legal asset availability, GLB/collision/markers validated, verified WoW timing/rules incl. respawn, map bounds and LOS; hero/weapon/animations work; if unavailable, retain placeholder and mark fidelity blocked |
| M08 | Full match operations | 10v10 target, reconnect/timeout, scoreboard/rewards, match lifecycle and graceful drain; load/chaos/abuse tests with budgets in QUALITY; crash policy verified |
| M09 | Browser MVP release candidate | End-to-end lobby→match→reward→equip→match on target browsers; security and license gates, backup/restore, measured performance, regression tests, no P0/P1; closed test feedback |
| M10 | Desktop exports | Windows/macOS/Linux builds reuse same protocol and content version, connect to same server; platform smoke, input parity and packaging |

## Decision gates
M00: Godot 4.3-stable, server-local HTTP persistence adapter baseline (implementation/driver M02), Linux x86_64 headless + Nginx target topology; production host selection pending before deployment. M01: supported race/class/spec/level, spell IDs and items, data ownership. M02: auth/session/reconnect policy. M04: timer/score/rules parity. M05/M06: economy and talent scope, ranking policy. M07: rights and original assets. M09: public release only with rights clearance; otherwise closed testing with original placeholders subject to applicable rights.

MVP is M09, not M04. M04 is playable technical slice. No invented deadlines, no silent scope expansion.

## Cross-cutting REQUIRED UX gate (owner 2026-12-05)
All implemented/future screens follow WoW WotLK 3.3.5a UI/UX. Retrofit login/lobby/match HUD/results before M05; future equipment, talents, shop etc must implement same interaction/visual contract. See [UI_UX.md](UI_UX.md). Historical M00–M04 acceptance is functional, not proof of visual fidelity.

## Cross-cutting REQUIRED source-data gate
[Source data policy](SOURCE_DATA_POLICY.md) applies to all milestones; no invented gameplay fields/IDs/formulas/effects. Real source-only CTF objective test can proceed with unaudited combat disabled. M05 remains IN_PROGRESS, M06 blocked until proper combat/data acceptance. Historical synthetic tests are regressions, not real-game fidelity.

### M05 continuation (0.1.60)
- M05.1: full 62-update MySQL replay PASS; 128 connected IDs, 25 effective table projections unchanged; closed DBC signatures and relevant SQL applicability PASS for the 26 reachable naked Mage-10 spells/passives/payloads/helpers.
- M05.2: direct and periodic source formulas, restricted hit/crit/resistance/resilience, explicit naked stat context, mana and health regeneration; no generic gear/talent modifier implementation.
- M05.3: rank-aware spell dispatch, auras, CC/DR, pushback, forced motion, channel, racial controls and Cannibalize restricted corpse model; internal transactional acquisition and persistent ownership. Conjure/consumption, trainer interaction/economy and unsupported scope remain blocked.
- M05.4: spellbook, HUD, authoritative projectile rendering passed real WASM v0.1.56; final manual visual acceptance still required.
- M05.5: v0.1.56 full CI PASS; v0.1.59 shared server composition data/native tests PASS. Expanded browser tests and full Windows source acceptance pending. Normal SOURCE_LOCKED and M06 remain gated. See [current acceptance evidence](M05_FINAL_GATES.md).
