# Warsong Gulch — CTF
Map 489 / PVPZone03; reference WoW 3.3.5a, not current retail.
Reference code: https://335.trinitycore.net/d0/da6/battlegroundws_8cpp_source and https://335.trinitycore.net/d5/db2/battlegroundws_8h_source ; pin actual TrinityCore 3.3.5 commit before fidelity tests.

## Match lifecycle
WAITING → PREPARATION → ACTIVE → FINISHED → CLOSED (or ABORTED). Server creates teams Alliance/Horde, capacity proposal 10 per team, dev smaller configurable rooms clearly labelled. Gates closed during preparation; no movement across boundaries, casts/flag events governed by phase. ACTIVE starts server clock. Win immediately at 3 captures. Reference timeout 25 min, ties / last capture and no-score outcome, gate countdown, graveyard waves, carrier debuff, anti-exploit rules require source verification in M01/M04; proposed reference parity before full MVP. Dev slice may use documented shorter timer. Score cannot change once terminal.

## Flag aggregate
Each flag has owner_team, state (AT_BASE/CARRIED/DROPPED plus RESPAWNING for capture reset), carrier_id nullable, dropped_pos nullable, generation, deadline. One logical flag each; carrier at most one enemy flag; scores 0..3. Transitions server-only:
| From | Event & preconditions | To / side effect |
|---|---|---|
| AT_BASE | living enemy within interaction radius, active match | CARRIED; set carrier |
| DROPPED | living enemy in range | CARRIED; clear return timer |
| DROPPED | living owner-team player in range or timer expires | AT_BASE; clear dropped pos |
| CARRIED | death, disconnect, manual drop if supported | DROPPED at validated location; if invalid/outside map, return safely |
| CARRIED | carrier at own base and own flag AT_BASE | capture once; score+1, clear carrier; reset flags per verified capture delay |
| RESPAWNING | server reset timer | AT_BASE |
On third capture finish atomically instead of scheduling another active objective. PROPOSED initial reference timers: verify drop return / respawn against pinned source, no constants invented. Reference capture reset delay is 23 s in cited TrinityCore header; implement after pin. Simultaneous requests, death+capture in same tick, timer+pickup resolved once in server order using generation/seq. Duplicate capture impossible. Client flag meshes follow replicated state only, never award score.

## Map contract
WarsongGulch.glb with validated collision meshes (-col or explicit generated StaticBody3D; verify suffix import behavior); marker nodes Spawn_Alliance, Spawn_Horde, Flag_Base_Alliance, Flag_Base_Horde; additional Graveyard_Alliance/Horde, gate nodes and capture volumes required before full parity. Map manifest specifies coordinates, world bounds, units, nav/collision layers and marker names; no guessed coordinates. Godot meters vs WoW yards conversion documented once; gameplay ranges use verified conversion. Server loads collision/markers without render assets. Test routes, ramps, bridges, wall collision, LOS, spawn orientation and flag locations. Placeholder symmetric arena for M00–M04 only, explicitly not original map.

## M01 historical reference audit
Pinned [core 0a2fca1aed4f2926c73f906769ff92918f7e2dbd](https://github.com/TrinityCore/TrinityCore/tree/0a2fca1aed4f2926c73f906769ff92918f7e2dbd), BattlegroundWS.h/.cpp. Verified: 3 captures, 23 s capture reset, 10 s dropped return, 25 min active (27 min elapsed includes preparation); 0:0 draw, equal nonzero score last capturing team wins, otherwise higher score. Both flags held: Focused Assault 10 min (46392), Brutal Assault 15 min (46393). No code copied. Graveyard wave, disconnect parity and SQL capacity still to validate.

M01 SQL base battleground_template ID 2 verified: minimum 5 and maximum 10 players per team; levels 10–80. Technical 1v1/2v2 sessions are explicit development overrides, not original queue limits.

## M04 implementation
Original primitive 36x36m flat placeholder: Alliance flag (-4,12), Horde (-4,-12) in XZ; radius 1.5m. F/interact picks enemy base/dropped flag or returns own dropped flag, automatic capture in own base if own flag AT_BASE. Server 30Hz tick, 300 ticks dropped return, 690 reset both flags after nonterminal capture, 45000 active timeout. 3 captures terminal; timeout higher score or last capture if equal nonzero, scoreless draw. Death/disconnect/leave drops; rejoin preserves character but not flag. Tick order and terminal score freeze in M04.md. Dev match starts ACTIVE immediately when owner starts ready room; no preparation/gates/carrier debuffs/graveyard waves/forfeit rule yet. Result shown 450 ticks then auto return to lobby; no reward. No original WSG assets or claim of exact reference parity.
