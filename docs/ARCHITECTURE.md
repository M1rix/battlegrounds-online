# Architecture
Статус: PROPOSED baseline, обязательные platform/security constraints из SOT.

## Runtime topology
Browser/desktop Godot client → HTTPS/WSS reverse proxy → native Godot Linux headless authoritative server → persistence adapter.
MVP: один deployable server, логически отдельные LobbyService, MatchRegistry, MatchSession, ProfileService, ChatService; один процесс может обслуживать несколько изолированных матчей по результатам нагрузочного теста. Не вводить микросервисы, Redis, Kafka без измеренной причины. Сервер Godot, не подключение к WoW realm и не эмуляция оригинального сетевого протокола. WebSocket transport общий для платформ. Выбор persistence: PostgreSQL для публичного/закрытого сетевого MVP с транзакциями; memory repository только для тестов/spike. M02: private HTTP adapter Python/psycopg 3.2.3 + PostgreSQL 16. Godot остаётся авторитетным процессом; адаптер не решает gameplay. Серверные зависимости не входят в WASM.

## Структура (реализованные и целевые пути)
- project.godot, export_presets.cfg
- autoload/DBCManager.gd — read-only facade нормализованных таблиц, индекс по ID, manifest compatibility; без gameplay side effects.
- autoload/PlayerProfile.gd — клиентский read model и сигналы; не источник истины для денег, экипировки, stats.
- autoload/NetworkSession.gd — legacy M00 probe v1; autoload/LobbySession.gd — fixed M04 RPC v4, transport/session lifecycle.
- server/lobby/LobbyState.gd — bounded domain state, injected clock; LobbyHost.gd — native server application adapter and private async HTTP auth orchestration.
- server/persistence/adapter.py, schema.sql — account/profile transactions and password validation; deploy/compose.m02.yml + tools/start_lobby.py — local composition root.
- scenes/lobby/MainLobby.tscn + LobbyController.gd — только presentation и отправка intent.
- scenes/maps/WarsongGulch.tscn + WSGGameMode.gd — server state machine отдельно от visual map.
- scenes/hero/Hero.tscn + WoWHero.gd — CharacterBody3D, ввод/камера/visual adapter; server movement отдельно.
- domain/{combat,character,equipment,battleground,profile}/ — typed rules, entities, value objects, no UI/network calls.
- application/{match,profile,lobby,chat}/ — use cases, command validation, transaction boundaries.
- infrastructure/{network,persistence,data}/ — adapters; interface contracts through typed classes.
- server/ — bootstrap, authoritative tick, session registry; excluded from client export where possible.
- data/dbc/ — локальные извлечённые JSON (не коммитить до разрешения прав).
- data/generated/ — нормализованные versioned datasets, minimal client subset; rights gate.
- assets/{maps,characters,items,icons,fx}/, tools/import/, tests/{unit,integration,web}/, deploy/, docs/.

Direction: presentation → application → domain; infrastructure реализует ports, composition root wires dependencies. Domain не зависит от scene tree, frame delta, HTTP, persistence; время и RNG передаются явно. Shared rules могут использоваться для client preview/prediction, но server resolves final state. GDScript: typed params/return/member, enum states, typed arrays; JSON Dictionary проверять на границе; без динамического RPC по произвольному имени, глобального mutable state в autoload, циклических зависимостей и node-path spaghetti.

## Persistence and ownership
M02 stores accounts and one base profile (race, class, level, rating, honor, gold, revision); account + profile created in one DB transaction; balances read-only at M02. Later model:
Account, Character, InventoryItem(instance_id, item_id), EquippedSlot, Socket, Enchant, TalentBuild, Wallet ledger, MatchResult, RewardGrant. Unique constraints: character+slot, item instance+socket, match_id+character_id+reward_kind. Purchase/equip/enchant/reward — транзакции, ownership, revision, idempotency key; negative balance невозможен; ledger append-only, balance reconciled. Match state живёт в памяти; result и reward фиксируются идемпотентно до уведомления. Crash active match: abort без награды за незавершённую игру (PROPOSED), audit reason. Reconnect в рамках процесса восстанавливает authoritative snapshot. Не сохранять пароль/секрет/DB credentials в client.

## Deployment
TLS proxy (HTTPS/WSS same origin предпочтительно), versioned web artifacts, server artifact headless, health/readiness, migration before startup, logs/metrics without tokens. Graceful drain: запрет новых матчей, завершить активные либо abort по documented timeout. Backup/restore test before MVP. Browser single-thread build — platform gate; сервер может работать native, concurrency строго измерять.

## M02 audit
Native authority + private persistence preserves separation of responsibilities without introducing an independent gameplay service. Server state uses bounded typed GDScript methods and dictionaries at DTO boundaries; further split into match/character domain types as rules grow. M02 full snapshots are bounded, not bandwidth-optimized. Exact current risks, acceptance and follow-ups: [M02.md](M02.md). Production endpoint/real TLS certs, role separation, versioned migrations and public abuse controls are not complete.

## M03 movement audit
Shared pure domain/movement/ArenaRules.gd (planar XZ motor, fixed step and collision), Prediction.gd (bounded replay); server/match/ArenaSession.gd and MatchRegistry.gd own authoritative matches. LobbyHost orchestrates transitions and peer binding. PracticeArena scene only input/camera/HUD/rendering; Hero CharacterBody3D is visual/picking, not authoritative movement. No client coordinates or delta time accepted. Match state not persisted; reconnect retains in-process entity; leaving releases it. Full 3D physics/LOS and original geometry not implemented. See M03.md.

## M04 audit
MatchRegistry composes separate Practice ArenaSession and CTFSession. CTFSession owns match combat/score/clock; FlagState aggregate owns flag transitions/deadlines/generation; SpellBook loads pinned server-only data. LobbyHost orchestrates routing, authenticated command gates, lifecycle cleanup. PracticeArena presentation derives flag positions, HP/mana, casts, score/result from snapshots, not from client simulation. Shared FlagRules contains technical coordinates and timing only, never authoritative state. Single-threaded serial RPC/physics handling prevents double capture; fixed tick ordering (movement, timers, respawn, periodic damage, cast completion, captures, timeout), instant casts/interactions serialized in RPC order. CTFSession still mixes combat and objective orchestration; extract typed Combatant/SpellExecution/AuraScheduler before M05 expands scope. No new datastore, rewards or distributed locking. See M04.md.

## M05 architecture audit (partial)
CTFSession delegates combat lifecycle to CombatEngine and listens to died signal for objective drop. Combatant wraps shared authoritative player state, so no duplicated mutable HP/mana; this is a transitional Dictionary adapter. SpellExecutor orchestrates allowlisted definitions and TargetValidator; CastController, CooldownManager, AuraEngine, DamageResolver and StatCalculator separate policies. SourceRules validates pinned server-only data; SourceAuraState holds preview instances. Remaining debt: two rule profiles in same executor, typed event/value objects, bounded effect/impact scheduling, source spell effect dispatch and full modifier ordering, full RNG event replay. No server dependency in exported client, no new RPCs. See M05.md.

## M05 continuation audit
CombatCoefficients validates pinned positional-table pack. DamageResolver pure formula functions accept explicit context/rolls, ManaRegeneration and DiminishingReturns track isolated state with caller-provided clock, CrowdControlState owns isolated break/expiry tests. Live executor integration, typed context boundary and authoritative scheduling remain open. Spellbook DTO is read-only server projection, not a learning or cast authority. No client access to source preview. Browser test bridge is available with synthetic catalog or a runner-local ci_source_probe export on loopback and explicit query; never in normal real-catalog export.

## M05 source preview integration (0.1.20)
SourceResolution holds explicit trusted test modifiers and pinned DBC/profile context, resolves direct magic and periodic snapshot events; SourceManaSchedule uses an independent fractional state per unit and monotonic tick clock. CrowdControlState root and DR lifecycle integrated through a validated-event test seam; CTF only receives primitive own/target aura read model. UnitFrame renders DTO data; no client simulation of gameplay effects. Full live source context factory, learned state, complete spell effects and network activation still blocked. Existing raw fixture/preview paths restricted to tests.

## M05 CC cast integration
SourceRules retains separate CC definitions; SpellBook.load_cc_preview is an internal test profile, not lobby mode. SpellExecutor resolves and routes CC impacts; CombatEngine owns lifecycle and movement control; CastController applies bounded direct-damage pushback. Acquisition audit is offline and never mutates player learned state. Remaining split between raw preview and explicit resolved test context is architectural debt, not final live combat design.

## M05 character preview
AcquisitionCatalog is verified immutable read model; LearnedSpellState validates a supplied isolated ownership snapshot; RacialModifiers derives a scoped stat/hit projection; SpellExtension loads pinned rank-two handlers. SpellExecutor rechecks ownership before execution and source rank aura replacement uses chain metadata. No persisted acquisition or full dynamic stat projection yet. All new profiles are internal tests, no new RPC.

## Dynamic stat projection (M05)
StatCalculator derives projected intellect/mana/crit/regen from immutable audited base and active aura. SpellExecutor updates SourceResolution profile on change; SourceManaSchedule reads current projected rate and retains fractional state. CTF remains independent. Current scope is intellect only, not a generalized equipment or talent engine. Trigger catalog is offline evidence, no channel/active racial authorization.
