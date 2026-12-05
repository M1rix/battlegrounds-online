# Architecture Decision Records
Date: 2026-12-05. Status REQUIRED = owner constraint; PROPOSED = suggested baseline awaiting validation. No ADR implies implementation.

| ID | Status | Decision / rationale / trade-off |
|---|---|---|
| ADR-001 | REQUIRED | Godot 4.3+, GDScript, Compatibility, single-thread browser export. Cross-platform shared code; less rendering/CPU headroom. Pin patch and export templates M00. |
| ADR-002 | PROPOSED | Native Godot headless authoritative server, shared domain rules. Simple physics parity and RPC; server memory/CPU costs, benchmark before scaling. Reject peer-hosted authoritative economy due to cheating. |
| ADR-003 | PROPOSED | WSS WebSocketMultiplayerPeer across web/native. Browser compatibility and easy deployment; TCP head-of-line blocking; test latency and revisit WebRTC if thresholds fail. ENet unsuitable for baseline browser. |
| ADR-004 | PROPOSED | Modular monolith runtime with isolated match sessions; no premature services/broker. Lower ops overhead; scaling/process isolation later when measured. |
| ADR-005 | PROPOSED | PostgreSQL persistence via adapter, transactional ledger/idempotency. Server-local HTTP adapter baseline M00; implementation/driver M02; SQLite/local memory only for isolated dev/tests unless approved. Extra deployment cost justified by durable concurrent rewards. |
| ADR-006 | REQUIRED | Data-driven build 12340 IDs and reference server mechanics, no fabricated fidelity. PROPOSED importer + manifest, minimal data packs. Cost: source audit and conversion. |
| ADR-007 | REQUIRED | Keep DBCManager, PlayerProfile, MainLobby, WSGGameMode, WoWHero responsibilities compatible with original concept; PROPOSED extract domain/application rules, no god objects. |
| ADR-008 | PROPOSED | Placeholder-first technical slice, legal gate before shipping third-party assets. Enables code progress while source assets unavailable. Original visual fidelity remains blocked until handoff/rights. |
| ADR-009 | PROPOSED | Server fixed tick 30 Hz, 15 Hz snapshots, client prediction/reconciliation. Simplicity vs bandwidth and TCP latency; tune via QUALITY. |
| ADR-010 | PROPOSED | Initial scope one WSG map and audited subset of class/spells/items, 10v10 target. Narrow scope vs full WoW; no unsupported content advertised. |

New ADR: context, options, decision, status, consequences, validation evidence, supersedes. Mark approved decisions ACCEPTED only after owner confirmation or explicitly delegated technical approval; mark replaced decisions SUPERSEDED and link new ADR. Never rewrite history silently.

## M00 implementation decisions
ADR-001 implementation pin: 4.3-stable + matching official templates. ADR-002/003: local loopback headless + WebSocketMultiplayerPeer, TLS proxy spike; production acceptance pending measurements. ADR-005 proposed baseline: server-local HTTP adapter to private PostgreSQL, transaction-oriented endpoints, implementation language/driver and authentication M02; no persistence in M00. Deployment target Linux x86_64 VM/container + Nginx same-origin HTTPS/WSS, exact production host TBD. Godot/WSS spike verified on CI; production readiness not implied. See [M00.md](M00.md).

## Owner CI policy (REQUIRED)
No GitHub Actions Artifacts: no upload/download. CI logs and exit codes, runner-local outputs only.

## M01 implementation
Offline Python stdlib WDBC importer, typed lazy GDScript catalog facade, separate client/server packs, synthetic web smoke and actual native data smoke. Generated data is not committed. M01 technical catalog verified against pinned DBC and TDB 335.21081 base rows; exact client provenance and post-release SQL update chain not established. Candidate dev scope Human/Undead Mage level 10, rank-one spells 116/133/168/2136, item 35, no talent allocation for first slice. Not final gameplay approval; no executable spell or equippable item enabled yet.

## M02 architecture audit / decisions
Native Godot remains authoritative for lobby rooms, slots, chat and session state. Server-local Python HTTP persistence adapter with psycopg and PostgreSQL; no DB/public adapter access from browser. Account/password authentication (scrypt salted hash), memory-only rotating reconnect token, 30-second disconnect reservation, no shared client identity claims. Separate client manifest hash handshake, test-only synthetic fixture permitted explicitly. Auth and gameplay commands separated. No broker, microservice mesh, or client-side wallet mutation. Windows launcher uses Docker Compose for adapter/DB and native Godot for server. Production hardening, account recovery, MFA, moderation, deployment and combat deferred. Technical decisions delegated; owner review invited.

M02 decisions implemented: separate legacy NetworkSession v1 vs LobbySession v2 to preserve regression probe; fixed account scope (one Human/Undead Mage level 10, zero initial balances, Recruit UI label). Private HTTP adapter serializes expensive password work, bounded Godot pending auth; local Docker Compose DB volume retained. Browser WSS mandatory; origin allowlist local CI; native WS loopback. Server-only catalog compatibility needs unified content ID before combat; no production readiness implied. Owner technical decision review and manual acceptance pending.

## M03 decisions (technical baseline)
Shared fixed-step XZ motor rather than engine physics replay: deterministic and testable, current arena is flat with rectangular static obstacles and no player-player collision. Proposed speed 6 m/s, reverse 3.6 m/s, 36x36m practice area; not original WSG or WoW balance. Server 30Hz/15Hz snapshots, replay plus interpolation, protocol v3, explicit room-owner start, no midmatch joins. In-process reconnect preserves position. No reward or combat yet. Native Godot 4.3 unchanged. General 3D geometry/movement and benchmark gates deferred. Owner review pending.

## M04 decisions
Preserve Practice mode and use CTFSession specialization; explicit mode on create. Server-only catalog pin pair (client unchanged, server importer 1.2.0 adds ManaCostPct and ManaCostPerLevel); protocol v4. Prototype HP/mana/damage/effects documented in COMBAT.md; spell timings and range/cost metadata use real DBC. Unsupported Frost Armor fails closed. Explicit interaction key F, own flag prerequisite, death/disconnect drop, verified 10/23/1500s reference timings, simplified immediate active and 10s respawn; 15s result cleanup. No reward/ledger changes. Extract combat domain before adding complex auras/stats. Owner manual acceptance remains pending.

## ADR-011 — REQUIRED (owner 2026-12-05): WoW UI/UX everywhere
Supersedes Tanki Online visual lobby reference in SoT/PRODUCT; room/session flow retained, not Tanki styling. Use shared original WoW-inspired theme and reusable unit frames, resource bars, action slots and PvP windows. No protected game art without rights, no fabricated live UI data. Existing M00–M04 functional acceptance historical and unchanged; visual re-acceptance separate from functional acceptance. All future milestones include the [UI_UX.md](UI_UX.md) gate.

## M05 decisions (partial)
Preserve existing Mage level 10 and M04 compatibility CTF; source-derived raw-effect preview remains opt-in internal test, not advertised as live gameplay. Use pinned combat.json generated locally, no client hash changes. Actual source formulas only where proven; unsupported level/effect families remain disabled. Do not conflate raw base effect with final damage. Final level/spec selection, full formula validation and network acceptance pending.

## REQUIRED owner decision — source-only gameplay
2026-12-05: supersedes prior M04 compatibility decision for real runtime. Real SpellBook validates three pinned packs and sets SOURCE_LOCKED; only synthetic fixture with explicit startup flag and exact hash can run M04 synthetic effects. Internal raw preview test only. RPC v5 adds authoritative slot metadata and rule status. Missing/unverified mechanics disabled, no fake defaults. See SOURCE_DATA_POLICY.md.
