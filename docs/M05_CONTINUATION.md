# M05 continuation — 2026-12-05
Status: IN_PROGRESS. SoT 0.1.18. Code commit ced9bdce9016e76458bdbd68623605a3af0ea785. No production combat unlock.

## Source audit
Pinned core 0a2fca1aed4f2926c73f906769ff92918f7e2dbd; DBC b21c94991a28d3fde14f2e73b993fa74492063b7; TDB release 08d5290080aaef2b8f0c06122c158c2d238f4885. Compare TDB release to core: 127 commits, 292 changed paths, 62 added world SQL files. tools/import_data/world_updates.sha1 pins each file; audit_world_updates.py fetches and verifies the bytes and scoped reference classification. All 62 individually reviewed, 10 files mention relevant table families. No direct modifications of selected spell IDs 116,133,168,2136,122,118,2139,475,30449,6136 found in scoped reviewed references. This is not an exhaustive dependency analysis, effective database reconstruction or execution of update SQL. Base TDB selected rows remain the source for current catalog.
Three positional one-float DBCs now imported and verified (no synthetic row IDs). gtChanceToSpellCritBase row 7: 0.009074999950826168; gtChanceToSpellCrit row 709: 0.0011370000429451466; gtRegenMPPerSpt row 709: 0.025459999218583107. Class 8 level 10. Generated server pack SHA-256 9ea7a60c961ac434fc2b0364d471a51f81f94f277fab7b5f2cac166283e5b4b8. Old catalog hashes unchanged. Values are base coefficients, not full racial/talent/equipment-modified stats.

## Formula references and scope
All paths below refer to the pinned core.
- src/server/game/Entities/Object/Object.cpp:2452ff MagicSpellHitResult: level-dependent PvP hit chance, integer modifier order, clamped basis points; shared roll for miss/resist/deflect. Same-level base 96%. Full immunity/reflect/positivity/facing evaluation not implemented.
- src/server/game/Entities/Unit/Unit.cpp:1639ff CalcSpellResistedDamage; 1710ff CalculateAverageResistReduction: 11 buckets, binary vs level resistance, effective resistance, partial resistance. 2296ff CalculateSpellpowerCoefficientLevelPenalty; 6518ff SpellDamageBonusDone; 7230ff SpellCriticalDamageBonus. Direct unmodified magic crit adds integer half damage. DamageResolver.resolve_direct_magic composes restricted direct damage with supplied verified context and explicit rolls. Not full final modifier pipeline; scripted effects, absorbs, resilience, immunity, reflection, periodic critical/damage modifier ordering remain open.
- src/server/game/Entities/Player/Player.cpp:5383ff GetSpellCritFromIntellect, 5458ff OCTRegenMPPerSpirit; Unit/StatSystem.cpp:912ff UpdateManaRegen; Player.cpp:2060ff Regenerate; Unit.cpp:10765 recent mana use <5000ms. ManaRegeneration supports five-second suppression, fractional carry, max clamp, level/world rate. Caller supplies elapsed time and rates. No live scheduling yet; health/other resources not claimed. Base stats exclude racial passives, gear and talents.
- Unit.cpp:8769–8872 diminishing state and strict >15000ms reset after last aura removed; Spells/SpellInfo.cpp:2258ff,2385ff,2430ff group mapping and 10s PvP cap. DiminishingReturns tested full/half/quarter/immune and group separation. SourceRules verifies selected CC effect signatures; CrowdControlState exercises isolated root/confuse lifecycle. SpellAuraEffects.cpp:458ff,938ff,5627ff breakable CC budget 10% max HP for proc-enabled control, own initial damage excluded. SpellDefines.h:47ff and Unit.cpp:718ff damage interrupt flag; Polymorph damage break. Player.cpp:2175ff polymorph heal max HP/3 per unmodified health tick. Actual movement control, transform/disorient AI, AoE target enumeration, dispel integration, proc eligibility and exact aura interaction order remain open.
- Spells/Spell.cpp:7131ff Delayed: two pushbacks of 500ms before modifiers, capped at cast time. Interrupt flags and school-lock execution not integrated.

## UI / networking
Read-only source spellbook contains nine candidate spells (not proof of learning). Level >10 entries explicitly blocked; Counterspell requires 24, Remove Curse 18, Spellsteal 70. No out-of-level grants. Frost Nova and Polymorph metadata and isolated state tested, not playable. P / Escape, modal input guards; data from lobby snapshot. Normal export excludes server packs. Previous strict real-catalog E2E timed out because automation bridge was disabled by design; fix uses runner-only custom feature ci_source_probe plus loopback and explicit query, with preset restored. No production combat bypass.

## CI evidence
- [47554972215](https://github.com/M1rix/battlegrounds-online/actions/runs/47554972215), b9d1cbd: success, SOURCE_POLICY_WEB_E2E_PASS, Windows lobby success. This is real-catalog locked rejection and old regression, not M05 live combat.
- [47555633801](https://github.com/M1rix/battlegrounds-online/actions/runs/47555633801): Linux and Windows success; M05_SQL_UPDATE_BLOBS_PASS 62 reviewed_mentions 10 and identical GT SHA.
- [47556393775](https://github.com/M1rix/battlegrounds-online/actions/runs/47556393775), ced9bdc: Linux and Windows success; Linux M05_SOURCE_RUNTIME_CHECKS 48 failures=0; Windows M05_WINDOWS_GT_SHA_PASS.
- [47556393781](https://github.com/M1rix/battlegrounds-online/actions/runs/47556393781): foundation success.
- [47556393761](https://github.com/M1rix/battlegrounds-online/actions/runs/47556393761): Windows job success, M05_FORMULA_CHECKS 55 failures=0; Linux/browser job in progress at evidence capture. Final spellbook/network regression not accepted on this evidence alone.
No Actions Artifacts; only runner logs and exit codes. Windows manual owner acceptance remains open.

## Windows CMD
```cmd
git pull origin master
setup-data.bat
.tools\Godot_v4.3-stable_win64_console.exe --headless --path . --editor --import
.tools\Godot_v4.3-stable_win64_console.exe --headless --path . --script res://tests/m05_formulas.gd
.tools\Godot_v4.3-stable_win64_console.exe --headless --path . --script res://tests/m05_source.gd
```
Use existing pinned Godot path if different. Restart lobby, both clients updated, P in match. Expected 55 and 48 checks; SOURCE_LOCKED remains by design.

## Remaining release gates
Full source-derived execution context and authoritative hit/damage/regen scheduling, racial/other passive modifiers and complete approved spell acquisition subset; aura/DR/CC/interrupt/dispel integration and event ordering; verified targeting/LOS and RNG trace; actual source-derived live two-client combat, cheat/reconnect/CTF regression, HUD aura feedback and Windows owner acceptance. Do not remove lock or mark M05 accepted before these gates. M06 blocked.

## Direct resolution integration (2026-12-06)
Restricted SOURCE_PREVIEW integration now takes explicit trusted test modifier context and composes DBC direct-effect coefficient, naked source crit, hit and resistance formulas. Frostbolt and Fire Blast tested through normal CombatEngine action/cast/impact; misses spend mana but do not apply aura or damage. Fireball rejected by this integration until periodic modifier pipeline is implemented. Existing raw-effect golden harness remains separate. SpellMgr.cpp 2670ff/2760ff/2914ff classifies school damage as crit-capable, excludes periodic damage from binary and explicitly excludes Frostbolt. These selected base rows had no direct spell_bonus_data/spell_custom_attr/spell_script_names entries in pinned TDB; effective SQL reconstruction still open. Test context explicitly supplies modifiers, never defaults missing live modifiers to zero. This is NOT full source combat, no network activation. Previous final run 47556393761 completed SUCCESS with M05_FORMULA_CHECKS 55 failures=0, M02–M04 E2E, WOW_CHAT_FOCUS_PASS, WOW_HUD_SNAPSHOT_PASS, M05_SOURCE_SPELLBOOK_WEB_PASS, SOURCE_POLICY_WEB_E2E_PASS. New implementation CI pending at edit. SOURCE_LOCKED remains.

## Mana scheduling integration (2026-12-06)
SourceManaSchedule uses pinned GT/base spirit rates with explicitly supplied world/MP5/spirit/interrupt modifiers, no missing-field defaults. Source preview records actual cost-spend tick (Spell.cpp TakePower:4797ff) rather than cast start, uses monotonic 30Hz tick-to-ms conversion, five-second suppression, fractional mana carry and cap; no double credit on duplicate tick, no regen for offline/dead/finished entities. Test harness only, normal SOURCE_LOCKED cannot configure it. Source Player.cpp:1987ff calls mana Regenerate every RegenerateAll update (despite historical comment about 2s); health is separately 2s. Full racial and aura stat context, health regen and live scheduling remain open. First direct-integration commit 48b634f1 passed 65/65 source runtime, 22/22 source policy, SQL blob audit and Windows data/native jobs (47557494919/47557494922); full browser rerun pending at capture.
