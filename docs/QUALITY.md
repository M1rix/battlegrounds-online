# Quality, security & performance
## Test pyramid
Unit (headless GDScript test harness, framework selection M00): cooldown boundaries, cast/GCD, effect handlers, resource clamps, aura stacking, stats, item slot/socket, CTF transitions and idempotency. Use fake clock and seeded RNG. Integration: two peers + server, auth, join/leave, spoofed actor/target, impossible speed, wall LOS, repeated cast/reward/purchase, concurrent captures, disconnect carrier, reconnect old token, persistence transaction rollback and process restart. Web E2E: actual exported WASM in Chromium/Firefox; Safari desktop if available, document exceptions; no claim based only on editor. Desktop deferred M10. Test fixture provenance and content version recorded. CI fails on parse/import errors, tests, broken references, export failures, leaked secrets/unauthorized assets. Framework and CI runner version pinned at M00.

## Initial measurable budgets (PROPOSED, revise with benchmark)
Target: desktop browser, 1080p, named mid-range hardware/reference network recorded M00; warm vs cold cache differentiated. No mobile SLA. Browser 60 FPS target (p95 frame <=16.7 ms), minimum playable 30 FPS under 20-player representative fight; p95 frame <=33.3 ms. Initial lobby download <=25 MB compressed, total first playable map load <=100 MB compressed including engine/templates (measure and adjust explicitly). Browser memory target <=512 MB JS+WASM observable footprint where measurable, document browser measurement limits. Server 30 Hz tick p95 <=25 ms at 20 players; p99 <=33.3 ms; snapshot target 15 Hz; client average inbound <=80 KB/s per player under representative fight, measure actual TLS traffic. Test RTT 50/100/200 ms, jitter 30 ms and simulated 1% network loss (TCP retransmissions); record correction frequency, action response latency and queue growth. 30-min soak, no unbounded queues/memory, no duplicated rewards. Baseline metrics, hardware, browser versions, scenes and commands committed. These are engineering targets, not achieved results.

## Threat model and gates
Client untrusted; authoritative state, rate/size limits, authenticated and authorized commands, replay/idempotency, finite input, bounded memory, no RPC object deserialization, no DB access from clients, TLS, secrets outside repo, sanitized chat (control characters/links rendered safely), moderation/mute/report plan, audit of money and rewards. Dependency/license review and backup restore. Log structured session/match IDs (no secrets), command reject reasons, tick latency, queue backlog, memory, reconnect and match outcomes; alerts on resource exhaustion and reward errors. Minimal privacy data retention policy before public launch.
Definition of done: review, automated reproducible green tests and actual platform evidence, acceptance criteria met, docs and migration/rollback updated; no critical security/data loss/playability bugs. Open deviations must be recorded with owner and exit criterion.

## M02 verification
CI: actual Chromium exported WASM, HTTPS/WSS, UI mouse/keyboard registration, multiple isolated browser contexts, authoritative state checks, PostgreSQL process restart and password-hash check, native Windows Godot and CMD launcher checks. Test-only bridge is gated by original synthetic catalog and explicit query. No Actions Artifacts. Full Docker Desktop setup and owner visual acceptance remain local checks. See M02.md for evidence and limitations.

## M03
Shared motor/arena/prediction tests (60 checks on Windows/Linux). Actual browser WASM test uses authenticated sessions, physical keyboard/mouse for controls and synthetic fixture-gated bridge for reproducible motor/abuse/latency scenarios. TCP delay relay 75ms each direction, not network bandwidth/loss or production RTT benchmark. Test results and incomplete gates documented in M03.md. No Actions Artifacts.

## M04 verification
50 deterministic CTF/combat checks, native Windows/Linux, real server catalog/cast gate with normalized DBC mana percentages and matching cross-platform SHA-256. Full Chromium WASM two-client CTF scenario with synthetic fixture data; real F input, normal movement and command RPCs, no injected match state. End-to-end proof separately from unit gates; result screen shown on both clients and auto cleanup required. No GitHub Actions Artifacts. See M04.md for actual evidence.

## REQUIRED UI/UX regression gate
Every new screen follows WoW WotLK composition and interactions (UI_UX.md); verify logical viewport 960×540 and desktop aspect ratios, real click/key navigation, resource/target/action visibility, minimap/objectives, chat focus, dialogs, disabled unavailable content, no input regression or invented state. Visual owner acceptance separate from functional CI, no screenshots transferred as Actions Artifacts.

## M05 partial gates
48 independent combat/golden checks; 35 real-source preview checks in native Godot; pinned source data generated on Windows/Linux; old CTF real WASM multiplayer regression and WoW HUD/chat tests preserved. Full M05 live profile, end-to-end combat/auras/CC/interrupt/dispel and visual acceptance remain unverified. No Artifacts. See M05.md.

## Source-only acceptance
Every gameplay rule or definition requires pinned DBC/TDB/core provenance, joins and verified handlers, explicit blocked status for unsupported, golden tests and authoritative multiplayer checks. No production fallback to fixtures. Separate real-catalog source lock test and synthetic regressions; fail if unverified skill changes HP/mana/GCD/cooldown. Check export boundary excludes server combat rules and no Actions Artifacts. See SOURCE_DATA_POLICY.md.

## M05 continuation evidence
55/55 formula checks Windows and 48/48 real-source runtime/CC checks Linux at ced9bdc; native Windows data and foundation regression green. Strict source lock real-catalog two-browser E2E passed at b9d1cbd (47554972215). Latest combined browser regression and spellbook checks recorded separately; no live combat acceptance. No Actions Artifacts. See M05_CONTINUATION.md.

## M05 continuation 0.1.20
94 source runtime checks verified on de29d34; six native aura UI checks verified Windows on 80e5149. Previous full network regression on 630c9d7 passed real catalog lock and synthetic M02–M04. Final-head runs recorded in M05_CONTINUATION.md. None constitutes active source combat acceptance. No Actions Artifacts.

## M05 0.1.21 evidence
120 source runtime checks, 22 policy checks, 12 source-audited trainer candidates; previous final M00–M04 and real locked-catalog browser regression passed. See exact per-commit runs in M05_CONTINUATION.md. No active source multiplayer acceptance, no unlock.

## M05 0.1.22
164 real-source preview checks passed; acquisition and spell extension packs verified across Windows/Linux. Previous full locked network regression passed, final code CI snapshot in M05_CONTINUATION.md. Active source combat not accepted. No Actions Artifacts.

## M05 0.1.23 evidence
189 real-source runtime checks, deterministic trigger pack Windows/Linux SHA, Windows data/native success. Prior completed locked network regression and latest CI snapshot in M05_CONTINUATION.md. No active source multiplayer acceptance. No Actions Artifacts.

## M05 source channel clock
M05_CHANNEL_PASS (22/22) and M05_SOURCE_RUNTIME_PASS (189/189) on code f1002ef / run 47617155903. Windows data hash gate passed. Full channel execution and final browser run not inferred from these tests. No Artifacts.
