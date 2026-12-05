# Multiplayer & protocol
Статус: M04 protocol v4 implemented (lobby + movement + CTF slice); legacy M00 probe v1 retained. Full combat remains PROPOSED. Не WoW wire protocol.

## Transport decision
Godot WebSocketMultiplayerPeer over WSS через reverse proxy, native Godot headless server. Web не поддерживает raw UDP/TCP sockets; ENet не baseline. WebRTC deferred: signaling/ICE/TURN complexity оправдана только если measured TCP head-of-line blocking неприемлем. Godot high-level RPC — внутренний engine protocol, поэтому обе стороны на совместимой фиксированной версии. Docs: https://docs.godotengine.org/en/4.3/tutorials/export/exporting_for_web.html ; https://docs.godotengine.org/en/4.3/classes/class_websocketmultiplayerpeer.html ; https://docs.godotengine.org/en/4.3/tutorials/networking/high_level_multiplayer.html .

## Connection lifecycle
CONNECTING → AUTHENTICATING → LOBBY → JOINING → IN_MATCH → RESULTS → LOBBY; DISCONNECTED → RECONNECTING → fresh snapshot or LOBBY. First handshake: protocol_version, content_version, build, short-lived auth token; server rejects mismatch before spawn. Identity bound to authenticated peer, never trusted from payload. TLS, token expiry/revocation, origin allowlist (not auth), no secrets in URL/query/logs. M02 requires real password authentication (register/login) or memory-only rotating reconnect token; fixture opt-in is data-only, not auth bypass. Browser auth refuses HTTP; native dev is loopback WS only. Production host/origin list, account recovery and abuse hardening pending.

## Envelope & RPC
Use allowlisted typed DTO with validated primitive fields, capped lengths/counts and finite floats. Logical fields: protocol_version, session_id (server-issued), match_id where relevant, seq/command_id, payload. RPC node paths/signatures identical in client/server; sender from MultiplayerAPI, explicit authority, no unsafe object deserialization. Client cannot call server-only events.
| C→S | Fields / validation |
|---|---|
| Hello/Auth | versions, token, expiry, rate limit |
| List/Create/Join/LeaveBattle, Ready | match/map IDs, role, capacity, membership |
| InputFrame | seq, movement vector, yaw, button mask; clamp, monotonic seq, no client position authority |
| TargetSelect | target entity ID; existence/team/visibility |
| CastRequest | command_id, spell_id, target ID or allowed ground pos; validate spell known, life/range/LOS/resource/cooldown |
| InteractFlag | command_id, flag ID; live, distance, state, membership |
| Purchase/Equip/Socket/Enchant/Talent | request_id, item instance/ID and desired operation, expected revision |
| ChatSend | channel, text length, rate limit, authorization |
| Reconnect | short-lived rotated token, last acknowledged sequence |
| S→C | Snapshot, MatchEvent, CastAccepted/Rejected, ProfileSnapshot, BattleList, ChatEvent, MatchResult |
Server responses carry tick/version and command correlation; errors have stable codes (INVALID_TARGET, OUT_OF_RANGE, GCD_ACTIVE, STALE_REVISION, etc.).

## Tick & replication
Initial hypotheses: 30 Hz server movement simulation, 15 Hz snapshots, input ≤30 Hz, interpolation buffer 100–150 ms. Tick order: drain bounded commands → validate movement → simulate movement/collision → resolve casts/auras/damage/death → flags/objectives → result → snapshot/events. Exact ties by server sequence and stable entity ID; combat clock integer ms/ticks, no client wall-clock. Snapshots include entity id, position/yaw, velocity, life/resources, relevant aura/cast state, flag state, acked input seq; delta compression optional after measured baseline. Local prediction/reconciliation replay unacked inputs; remote interpolation; hard snap on teleport/respawn. Server performs range/LOS at authoritative state, no arbitrary rewind in MVP.

WebSocket is reliable ordered TCP; no claim of unreliable channel semantics. Coalesce unsent movement/snapshots, bounded queues, drop stale data before enqueue, monitor buffered amount/lag, do not enqueue endless snapshots to slow peer. Reconnect proposal 30 s reservation; disconnected carrier immediately drops flag; prevent duplicate entity, invalidate old peer. Timeout policy and tick rates to validate under latency/jitter and 20 concurrent players. Transport security, payload size/rate limits, replay resistance, denial-of-service bounds and abuse metrics are acceptance gates.

## M02 implemented RPC contract
Fixed autoload LobbySession path: auth_request(protocol, client_catalog_hash, mode, username, password, race, token), auth_response(code, token, snapshot), command(seq, op, room_id, team, value, message), command_response(seq, code), lobby_snapshot. Auth uses server peer ID; never account ID from command. Commands strictly monotonic per authenticated transport, reset on rotated resume. Room capacity per faction 1/2/5/10; ready waits both teams; M03 adds explicit owner start. 30 s reserve, 1 h active expiry; server restart clears volatile rooms/tokens, DB account/profile survive. Client hash checks actual loaded catalog integrity/version, not proof a client is trustworthy; server-only content changes need shared version design before combat. See M02.md for budgets and tests.

## M03 implemented match protocol
Authenticated input_frame(match_id, seq, x, z, yaw), no client position/velocity/delta. Room owner starts when all online/ready and both factions present; join locked. One validated frame consumed per 30Hz tick, no motion if no queued frame. 45 frames/s accepted rate ceiling, queue 12, client pending cap 24. Snapshot 15Hz, match id/tick/self/ack/target/player positions/yaw/online. Slow peer snapshot skipped before send if outbound buffered bytes >16 KiB. Reliable TCP, no UDP claims. Reconcile replay unacked; remote interpolation three ticks behind latest; disconnected players frozen, resume resets input sequence with same position. Target selection server restricted to online enemy in match, action slot 1–9 acknowledged as not implemented. No combat/range/LOS/CTF. See M03.md for measured tests and limitations.

## M04 protocol v4
create command message allowlist CTF or PRACTICE (empty retains M03 regression mode). Both modes use same authenticated peer binding/sequence/rate validation. Action slot resolves server-only allowlisted spell; interact has no coordinates/target supplied. Match snapshot adds ctf phase/winner/reason/score/timer/flags/generation and per-player hp/mana/cast/gcd/respawn/slow/kills/deaths/captures/returns/event. CTF results 15s, then room and match cleanup; leave also supported. Drop on disconnect before entity removal, reconnect cannot restore carrier. Server verifies exact real client and server catalog SHA-256 pair at startup; protocol v4 rejects old client. This is a release-pinned compatibility pair, not generic semantic content negotiation. Fixtures only when explicit dev fixture and synthetic map. Existing 30/15Hz rates remain; no new public endpoint. No production scale claim.

## RPC v5 source-only contract
Protocol bumped to 5. Match CTF snapshot adds ruleset and own action_slots (id/name/cost/cast/cooldown/enabled). Real source-only clients see SOURCE_LOCKED and disabled abilities; server rejects unaudited actions with SOURCE_NOT_VERIFIED, no resource/state mutation. Fixture hash and explicit --dev-fixture required for synthetic regression. Internal preview has no network entrypoint. Old clients rejected. See SOURCE_DATA_POLICY.md.

## M05 continuation: protocol v5 additive metadata
Lobby snapshot adds source_spellbook (nine audited candidate rows, no learned-state guarantee), not a per-tick combat payload or new RPC. Source lock remains authoritative. Runner-local ci_source_probe export feature plus loopback and explicit m02test query enables real catalog browser test automation without enabling combat or synthetic data. Normal real-catalog export cannot enable bridge from query alone. Both clients use same pinned build.
