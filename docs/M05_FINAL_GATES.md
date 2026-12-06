# M05 final acceptance — SoT 0.1.60

**IN_PROGRESS. No production combat activation.** This is the current gate, not a rewrite of historical evidence.

## Confirmed evidence
| Evidence | Result |
|---|---|
| v0.1.54 371f577, run 47637149478 | Full prior multiplayer PASS incl reconnect, paid rank and persisted-only combat |
| v0.1.56 d83e3fe, runs 47638640411, 47638640381, 47638640554, 47638640486 | All four workflows PASS; real two-WASM projectile rendering, PostgreSQL training and persisted-only/reconnect PASS |
| v0.1.56 native | 334 source + 43 registry + 23 channel + 48 combat + 60 formula + 17 UI = 525 checks |
| v0.1.58 986a62f, run 47639497628 | M05_CLOSED_DBC_SCOPE_PASS 26; M05_CLOSED_SQL_SCOPE_PASS; M05_MYSQL_EFFECTIVE_SCOPE_PASS 62 128 25 |
| v0.1.59 e7d1bd4, run 47639650913 | Data PASS; M05_ACTIVE_REGISTRY_CHECKS 49 failures=0; shared persisted server composition |
| v0.1.59 e7d1bd4, run 47639650991 | MySQL replay and closed SQL scope PASS |

## Source applicability (closed scope)
- Full TDB335.21081 imported into disposable MySQL 8 and all 62 verified updates executed without filtering or ignoring errors. Before/after 25 effective tables unchanged over 128 linked/rank/required/learn spell IDs; no full TrinityCore process boot claimed.
- Verified actual group rules: 1059/6136 exclusive same effect, 1072/1459 through group1083 exclusive highest, 1097/122 exclusive. No distinct reachable rank chains intersect applicable groups.
- Direct linked removal -5143/-36032 type0 does not change this context: Arcane Blast stack aura is unavailable. Arcane Missiles T10 script requires aura70752/effect70753, neither available. Source reference SpellAuras.cpp:1338, spell_mage.cpp:111ff.
- Closed DBC signature check rejects unknown reachable effects/triggers, reflection/absorption/mana-shield/rating auras. Physical-only Frost Armor school verified. Effective resilience bonus formula implemented, naked value zero from the validated context, not an invented generic fallback.
- The nine trained spells and two starter Mage spells, racial actives/passives and internal payloads/helpers are restricted to Human/Undead Mage level10, naked standing, no spent talents or external auras. Higher-level Remove Curse18, Counterspell24, Spellsteal70 blocked.
- SourceCTFSession owns trusted persisted profile mapping, highest known rank, closed context and actions. Test subclass alone duplicates and transiently grants spells through TrainerPlan. Normal MatchRegistry still loads SOURCE_LOCKED. No public purchase endpoint or test switch in the real registry.

## One-command local automated acceptance
From Windows CMD at repo root:
```cmd
git pull origin master
setup-data.bat
verify-m05.bat
```
Uses pinned Godot 4.3-stable, runs editor import and ten native suites, fails on missing exact PASS marker, nonzero exit or SCRIPT ERROR/Parse Error/ERROR. Does not require Docker or write account data. This also runs on Windows data CI with real generated packs. New CI pending. It does not substitute for real multiplayer or manual acceptance.

## Remaining gates
- Expanded direct-combat browser suite (Frostbolt/Fireball visible flight and aura, movement cast cancellation, Fire Blast cooldown, Frost Nova root) and same-commit full workflows must pass.
- Owner previously reported active combat worked, but no current manual evidence for projectile visuals or Cannibalize. Record targeted Windows 2-client visual/utility checks on accepted SHA.
- Actual creation/consumption of Conjure Food/Water 587/5504/5505 requires inventory semantics. Real training interaction, NPC reputation discount, currency denomination/rewards need an approved source-based economy model. Internal trainer purchase transaction passed; do not claim public purchase flow. No free grants or fabricated currency.
- Generic absorb/reflect/gear/rating/other classes outside verified scope remain unimplemented; no implicit scope expansion or waiver. Geometry, final animation/asset rights, full WSG behavior and load are separate later milestones.
- Normal runtime may not be unlocked before required combat/scope acceptance; no test bypass. M06 is not started.

## Targeted owner acceptance after green CI
Stop existing lobby, then `start-m05-test.bat`. Use the previous m05test_a/m05test_b accounts, native clients and 1v1 CTF. Check both see Frostbolt, Fireball and Arcane Missiles travel; confirm target HP changes only on server resolution; confirm Polymorph transform and cast-bar pushback, no SCRIPT ERROR. Repeat using `start-m05-test.bat --cannibalize`: Undead slot9 requires nearby dead enemy, heals at 2-second intervals, movement cancels, cooldown remains after death. No new test accounts or passwords required. Record PASS/FAIL and commit SHA. Do not interpret these restricted test matches as public production combat.

## v0.1.62
v0.1.61 all four workflows SUCCESS, including expanded direct projectile, movement cancellation, instant cooldown, Nova root and paid rank real-WASM tests. New full SQL replay evidence verifies actual spawned trainer-16 city NPCs before/after updates and pinned Faction/FactionTemplate DBC; base Human Stormwind / Undead Undercity reputation 4000, Friendly. Source float32 discounted pricing formula and boundary tests added. No live currency conversion or rewards introduced. New CI pending.

## v0.1.63 — source city trainer service
v0.1.62 MySQL job 146074991859 PASS confirmed spawned NPC 328 Zaldimar Wefhellt and 2128 Cain Firesong, trainer16, initial faction standings 4000 and 5% discount. Pins rechecked by importer. Added private authenticated /train endpoint, distinct copper column (zero initial, legacy gold untouched), locked transactional city receipts, source price/prerequisite checks for all 12 trainer spells. Lobby command binds authenticated account and expected revision, rejects purchases in rooms, blocks competing commands while pending; ambiguous persistence result invalidates cached session. Lobby Trainer tab shows authoritative quote and purchase control; no city geometry or new reward grants. Three utility spells can now be owned but remain unexecutable until inventory is implemented. Native/DB and browser CI pending. SOURCE_LOCKED unchanged.

## v0.1.64 — server conjure creation and trainer network proof
Source-pinned match-local 16-slot backpack (Player.h 23..38), deterministic stacking and partial capacity as Spell::DoCreateItem; no general bags, equip, trade or cross-match persistence. Only actually owned Conjure Food/Water ranks, normal cast/cooldown/mana/interrupt rules, source-derived item quantity. Private backpack and utility spell DTO plus Spellbook buttons. Unowned/unsupported IDs fail closed, normal SOURCE_LOCKED unchanged. Active browser fixture funds only disposable copper, buys ranks and utilities through ordinary authenticated trainer RPC, logs in again, casts owned Conjure and verifies private bag; legacy internal purchase tested separately. Consumption primitive implemented; food/drink regen aura application and full inventory persistence remain separate gates. v0.1.63 data/Foundation passed; new CI pending.

### v0.1.65 UI boundary and consumption evidence
Windows v0.1.64 passed 344 source-runtime assertions but timed out in m05_ui. Separate spellbook intent signal from LobbySession dependency; add UI signal/DTO regression tests and preserve timeout output. Item cooldown/category/expiry source fields now logged from pinned SQL without changing utility pack. Consumption remains blocked until item-side cooldown semantics and aura lifecycle are accepted. CI pending.

### v0.1.66 — verified v0.1.65 CI and consumption source boundary

All four v0.1.65 workflows on 987b40fab6741745e7a3a0e337d6decb63d870c7 completed SUCCESS: data 47648753215, full world 47648753124, foundation 47648753044, lobby/CTF 47648753171. Windows job 146079706426 emitted M05_NATIVE_ACCEPTANCE_PASS suites=10 source_and_combat_assertions=566 (344 source runtime, 49 registry, 23 channel, 48 combat, 60 formulas, 20 UI, 22 other source-policy checks). Active-source job 146079706303 emitted CITY_TRAINING, CONJURE, PROJECTILE, DIRECT_PROJECTILES, MOVEMENT_CANCEL, INSTANT_COOLDOWN, NOVA, PAID_RANK, PERSISTED_ONLY, RECONNECT and ACTIVE_WEB_E2E PASS. Full MySQL job 146079706138 emitted M05_MYSQL_EFFECTIVE_SCOPE_PASS 62 128 25. These close the previously pending automated gates for v0.1.65 only, not owner acceptance.

New importer gate and mutation tests: 8c4fd9b and f84ade3. Pinned SQL item rows: 5349/433 category 11, 5350/430 and 2288/431 category 59; each has explicit spell cooldown 0, category cooldown 1000 ms, charge -1, stack 20. Item required levels 1/1/5. No change to existing utility pack hash. Core SpellHistory.cpp:641ff prioritizes item cooldowns, falling back to DBC only if both item cooldown values are negative; 60000 ms DBC category cooldown is not the effective item-use cooldown here. Spell.cpp:4666ff consumes one item when negative charges are exhausted. Player.cpp:2175ff adds food aura modifier *0.4 to out-of-combat health regen and applies seated multiplier 1.5; Unit.cpp:3384 and 10277 handle seating and standing aura removal. spell_generic.cpp:263ff differentiates arena drink ramp from non-arena use. These are source audit findings, not new executed runtime mechanics.

Remaining implementation: food/drink aura and seating lifecycle, item-use authority and cooldown state, inventory persistence/expiry and economy acquisition/reward decision; no general gear/talent modifier implementation. Need effective SQL item projection verification and golden/runtime/network tests before consumption activation. Manual owner visual and Cannibalize acceptance still pending. New commits CI not yet confirmed. SOURCE_LOCKED remains mandatory.

### v0.1.67 — owner visual and direct-combat acceptance

Owner reported Windows manual acceptance on 2026-12-06, following the v0.1.66 runbook:

| Check | Owner result |
|---|---|
| Frostbolt visible projectile | PASS |
| Fireball visible projectile and periodic damage | PASS |
| Arcane Missiles sequential projectiles | PASS |
| Polymorph visual transformation | PASS |
| Cast pushback on damage | PASS |
| Movement cancels cast | PASS |
| Frost Nova root | PASS |
| Fire Blast instant damage and cooldown | PASS |
| Reconnect to active match | PASS |

Owner-reported result: 9/9 PASS. Exact locally tested SHA and local verify-m05 output were not included in the report; do not claim commit-specific manual evidence. Cannibalize is not included and remains pending.

Separately verified v0.1.66 commit 1da191bf8a64451f614fa501539fe96b40c9e383: all four workflows SUCCESS (foundation 47663638272, data 47663638290, SQL replay 47663638266, lobby/CTF 47663638261). The consumption source signature changes therefore pass CI; consumption execution and persistent inventory/economy remain open. Normal SOURCE_LOCKED and M05 IN_PROGRESS unchanged.

### v0.1.68 — owner Cannibalize acceptance

Owner reported the following Windows manual results on 2026-12-06:

| Check | Owner result |
|---|---|
| Cannibalize works near an enemy corpse | PASS |
| Restores health every two seconds | PASS |
| Movement cancels Cannibalize | PASS |
| Cooldown survives death | PASS |
| No nearby corpse rejects Cannibalize | PASS |

Cannibalize 5/5 PASS; combined with v0.1.67 direct-combat/visual/reconnect report, targeted owner acceptance is 14/14 PASS. Exact local tested SHA and local verify-m05 output were not provided; evidence is owner-reported, not independent or commit-specific. No repeated manual check requested for unchanged behavior. This closes the targeted owner combat/utility checklist, not all future manual acceptance of yet-unimplemented functionality. Food/drink use, persistent inventory, source-based economy and final runtime/regression gates remain open. Normal SOURCE_LOCKED unchanged; M05 IN_PROGRESS.

### v0.1.69 — closed non-arena consumption domain

Added SourceConsumption domain model and native golden checks: explicit level-10 context, item charge consumption, item category cooldown, food/drink exclusivity, duration and standing removal. DBC use spells are read via the existing pinned utility pack, item signatures are validated by the importer and now directly against effective MySQL rows before/after the full update replay. WSG non-arena semantics: spell_gen_arena_drink sets the flat MP5 aura to the dummy effect amount outside arenas (42/104); food amount 17, Player::RegenerateHealth adds amount * 0.4 before seated * 1.5. Player::UpdateManaRegen applies MP5/5 to both interrupted and normal mana regen; use source scheduler, not a separate heal-per-second approximation. Item 5349 category11, 5350/2288 category59, 1000ms shared cooldown, consume one charge. SourceManaSchedule and SourceHealthSchedule accept the explicit internal state. Golden checks use the pinned real pack. No new public item-use RPC, no activation by ordinary gameplay yet. Movement/turn/hostile hit/control/death lifecycle and UI/browser E2E, persistent inventory and economy remain open. No local Godot execution available in this session; CI pending. SOURCE_LOCKED remains.

### v0.1.70 — consumption integration candidate

Connected the consumption model to restricted SourceCTFSession, authenticated consume command and own backpack buttons. Normal Arena/CTF remains fail-closed. Food/drink auras project to unit frames, source health/mana scheduler applies their verified modifiers, movement/turn/hostile damage/accepted actions and death clear seated effects; category cooldown survives death. Accepted non-item spell actions explicitly stand the player as a restricted client input adaptation. Two-WASM test now conjures and consumes food and water, checks private counts, coexistence and movement cancellation; strict source policy also rejects consumption. CI and local execution are not yet verified. No persistent inventory or live economy changes; no normal unlock.

### v0.1.71 — durable inventory boundary candidate

Private PostgreSQL inventory state/slots/operation receipts with source provenance, independent revision, profile row lock, single-writer 60-second technical lease and exactly-once mutation replay. No client quantities or arbitrary bag replacement. Conjure requires persisted spell ownership, consumes one charge, deterministic source stacking and partial capacity, source expiry after strictly more than 900 whole offline seconds (Player::_LoadInventory, Player.cpp:18265). Last heartbeat is a conservative crash fallback; lease TTL is technical. Importer asserts projection and pin match. Python unit and isolated real PostgreSQL concurrency, rollback, replay, expiry tests added. /inventory requires the existing private adapter token. Runtime open/touch/close and durable operation bridge remain unconnected; normal combat stays locked. CI pending.

### v0.1.72 — durable source inventory runtime candidate and economy audit

The first consumption CI at a99e331 failed closed: Windows native `m05_source.gd` rejected the new signature context and subsequent checks hit a null reference; active source browser timed out waiting for a verified match. Commit 2344fcd normalizes JSON array numeric types without accepting fractional values, makes dependent native checks stop on a rejected context, and obtains the inventory lease timestamp after the row lock. On that SHA data pipeline (including full Windows native acceptance) run 47668459565, Foundation 47668459558, and full MySQL 47668459505 succeeded. Earlier real PostgreSQL isolated inventory transaction test step in job 146139946131 succeeded. Do not report the earlier failed workflows as passing.

Commit ae4782b connects the private adapter to the isolated persisted-source harness only. Login opens the single-writer inventory session, authenticated disconnect reservation retains it, periodic heartbeat renews it, logout/expiry closes it. Cast/item actions project a bounded operation and wait for the matching committed revision, quantity and bag before showing items or granting a consumption aura. Death, disconnect, standing or damage during pending consumption cancels its aura without refunding a committed item; the asynchronous commit boundary is a technical adaptation, not claimed original server timing. Ambiguous/invalid response invalidates the session instead of guessing. Transient grants never get this adapter bridge. Added two-WASM cross-match persistence and independent actual SQL row/revision assertions in disposable CI; workflow explicitly requires M05_INVENTORY_PERSISTED_WEB_PASS. Latest same-commit full CI not yet confirmed. No normal source activation.

**Economy source audit, pinned TrinityCore 0a2fca1aed4f2926c73f906769ff92918f7e2dbd:**
- worldserver.conf.dist:834–839 gives StartPlayerMoney=0 copper by default; Player.cpp:564 reads that config at character creation. No approved nonzero starting-money override.
- BattlegroundWS.cpp:311–336 capture reputation factions 890/889 and GetBonusHonorFromKill(2); 732–742 ordinary/holiday reputation and win/end kill multipliers; 360–369 extra direct score-limit winner honor; 755–766 end honors. Battleground.cpp:633–655 applies team eligibility and reputation modifiers; 745–789 conditional random/holiday honor/arena points. These are not copper payments.
- Battleground.cpp:806–810 uses bracket maximum level (capped 80), not the player's current level; Formulas.h:34–43 computes ceil(multiplier * level * 1.55f) with source script hook. Player.cpp:6746–6895 has arena/inactive/no-credit/group/rate/token conditions and ModifyHonorPoints, not ModifyMoney for the honor award.
- Current 1v1 prototype lacks full WSG participation/bracket/holiday/reward conditions. Do not grant original WSG rewards from this technical match or convert honor to copper. No verified source copper earning path in the agreed PvP-only runtime. Paid NPC training is implemented but remains unaffordable for zero-copper characters without an approved source-based acquisition model. A new quest, vendor flow, or nonzero starting configuration is not silently authorized by the audit. Wallet/rewards remain M05/M06 decision gate.

Remaining: latest real WASM/Windows and PostgreSQL runtime acceptance, targeted manual tests for the new consumption/persistence behavior, source acquisition/economy decision, and only then normal registry activation with unsupported contexts still fail-closed. SOURCE_LOCKED remains.
