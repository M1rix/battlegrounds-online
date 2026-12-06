# WoW WotLK 3.3.5a — UI/UX contract
Status: REQUIRED (owner 2026-12-05). Supersedes Tanki Online visual design. M04 functional acceptance retained; visual retrofit separate.

| Surface | Required reference | Current retrofit target |
|---|---|---|
| Login / account | centered fantasy panel, clear focus and realm/session state | original dark/gold frame, account/race/registration/reconnect |
| PvP lobby | PvP window, list/detail, selected rows, character and chat windows | create/join/ready preserved, compact controls, bottom navigation |
| Character | character paper doll, equipment slots, stats and inventory | preview and read-only stats; empty disabled equipment slots until M06 |
| Match | player/target unit frames, HP/Mana, name/level, cast bar, bottom action bar | actual snapshot-driven frames, original icons, GCD, cooldown where data available |
| Map | upper-right minimap with player/flag position | tactical diagram of placeholder arena, not original WSG map art |
| Objective | upper-center score/time/flag status | snapshot-derived |
| Chat | lower-left chat tabs, input focus blocks hotkeys | General/LFG, combat feedback when implemented |
| Result | centered PvP result window, score, player statistics, return | terminal server score, result countdown |
| Future | shop, bags, talents, professions, settings, tooltips | M05–M09 as specified; unavailable features labelled |

Original visuals only: dark stone/metal framing, bronze/gold edging, crimson buttons, green HP, blue mana, gold cast feedback; own vector spell symbols. No Blizzard textures, logos, fonts or UI files imported. Actual portrait rigs, original art, complete bags/talents, optional UX polish and localization remain gaps. All current/future screens must follow this reference; do not claim 1:1 pixel fidelity. Native Windows and Web share the same Godot layout.

Acceptance: login controls clickable; PvP actions and chat usable; unit frames and resource bars reflect server state, target clears on invalidation; minimap follows authoritative player/flags; GCD/cast/cooldown shown only from known data; action hotkeys and mouse targeting unaffected; results visible for both teams; disabled unimplemented content; no parse/runtime errors; regression M00–M04. CI functional evidence and owner visual review recorded separately. No CI Artifacts.

## Implementation retrofit
Shared WowTheme.gd, UnitFrame.gd, ArenaMinimap.gd and original SVG spell icons; login centered panel; PvP windows, selected tabs, state-aware actions, read-only paper doll with locked slots; in-match player/target frames and resource bars, north-oriented minimap, objective score/flag timer, bottom action bar and server-derived cast/GCD/cooldown indicators; general/LFG/combat feedback tabs, focus-safe keyboard input, result dialog with score and own stats. No protected UI resources. CTF snapshot gains optional own cast_start and cooldown_end fields only; no combat rule changes. Combat feedback is a bounded local view of latest server event, not a complete event stream. Faction monograms are temporary portraits; spell icons original approximations; paper doll has no working inventory until M06. Owner visual acceptance pending. Automated checks assert UI values, non-overlapping visible HUD regions and chat keyboard focus in real browser play. CI evidence tracked below.

## CI evidence
Tested code commit 963809b9f09c2718ea408a8e3ae8bb524a42d500. [M02 lobby, M03 arena and M04 CTF](https://github.com/M1rix/battlegrounds-online/actions/runs/47527608454): in_progress/pending; [M01 data pipeline](https://github.com/M1rix/battlegrounds-online/actions/runs/47527608524): completed/success; [Foundation regression](https://github.com/M1rix/battlegrounds-online/actions/runs/47527608515): completed/success. Jobs: lobby=in_progress/pending; windows-lobby=completed/success. Windows logs confirm M02_WINDOWS_NATIVE_PASS, M03_WINDOWS_MOTOR_PASS, M04_CTF_CHECKS 50 failures=0 and M04_WINDOWS_PASS; real catalog M04_REAL_CAST_PASS and cross-platform M01 hashes unchanged. Initial import failed due to collision with native Godot Skin class; renamed WowStyle, subsequent import passes. Full browser UI gates require actual final run evidence; owner visual acceptance remains pending. No Actions Artifacts.

## Regression follow-up (M05)
UI E2E failure in 47527608454 was a drop auto-return race in test timing; returner now positioned before death. Actual two-browser CTF and WoW HUD/chat checks passed in 47546769228 and 47547336198. Owner visual acceptance remains pending. Source combat preview not yet exposed to UI; M05 requires dedicated source-derived buff/debuff and ability feedback tests before switching default.

## Source-only HUD
Real CTF uses server slot metadata for names, cost and enabled state. SOURCE_LOCKED banner indicates combat not yet verified; unavailable spells disabled with explicit reason, no fake tooltip stats. Fixture shows TEST FIXTURE. Unverified rank label removed. See SOURCE_DATA_POLICY.md.

## M05 spellbook
Original dark/gold two-page read-only SpellbookPanel, P opens and Escape closes in match; list/details from authoritative server candidate metadata. Explicit blocked/required-level reasons; no invented cost or learned-state claim. Modal guards world input. Not yet full learned spellbook, drag/drop, aura icons or live CC feedback; owner visual acceptance and final browser gate required.

## M05 aura frame extension
UnitFrame includes a read-only aura strip (own/selected target). Icon/label, positive/debuff border, remaining server tick time, tooltip and overflow indicator; empty or expired DTO entries hidden. Original visual symbols remain placeholders, not original client art. Native UI test covers active/expired/empty aura DTOs; locked real browser gate asserts no fake player auras. Active source combat browser visuals cannot be accepted while SOURCE_LOCKED is active.

## Owner locked-runtime UI acceptance — 2026-12-06
Owner reported Windows two-client manual checklist 11/11 PASS: connection, login/lobby, match/Ready, movement/targeting, P/Escape spellbook, chat focus, HP/mana, no overlap, CTF, SOURCE_LOCKED, no SCRIPT ERROR. This accepts the currently locked UX, not active source casts, aura effects, channel bar or racial ability visuals. Exact checklist and headless evidence in M05_CONTINUATION.md.

## Active preview owner retest — 2026-12-06
Owner reports previously listed mechanics now work, while animations and visible projectiles are absent. Record this as qualitative functional retest, not full visual acceptance. Proposed Combat Presentation uses authoritative server events for cast/launch/impact, aura and control feedback, original VFX/animations/audio and combat text. Visual playback cannot decide damage or hit results. No protected assets; no claim of completed presentation or full M05 acceptance.
