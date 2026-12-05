# Multiplayer & protocol
Статус: PROPOSED. Протокол приложения v1 — новый, не WoW wire protocol.

## Transport decision
Godot WebSocketMultiplayerPeer over WSS через reverse proxy, native Godot headless server. Web не поддерживает raw UDP/TCP sockets; ENet не baseline. WebRTC deferred: signaling/ICE/TURN complexity оправдана только если measured TCP head-of-line blocking неприемлем. Godot high-level RPC — внутренний engine protocol, поэтому обе стороны на совместимой фиксированной версии. Docs: https://docs.godotengine.org/en/4.3/tutorials/export/exporting_for_web.html ; https://docs.godotengine.org/en/4.3/classes/class_websocketmultiplayerpeer.html ; https://docs.godotengine.org/en/4.3/tutorials/networking/high_level_multiplayer.html .

## Connection lifecycle
CONNECTING → AUTHENTICATING → LOBBY → JOINING → IN_MATCH → RESULTS → LOBBY; DISCONNECTED → RECONNECTING → fresh snapshot or LOBBY. First handshake: protocol_version, content_version, build, short-lived auth token; server rejects mismatch before spawn. Identity bound to authenticated peer, never trusted from payload. TLS, token expiry/revocation, origin allowlist (not auth), no secrets in URL/query/logs. Lobby guest/dev token only behind dev flag. Production auth mechanism TBD M02.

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
