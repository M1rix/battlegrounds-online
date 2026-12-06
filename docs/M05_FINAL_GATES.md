# M05 completion gate — SoT 0.1.56

Status IN_PROGRESS; normal CTF SOURCE_LOCKED. No public release.
## Confirmed evidence
- v0.1.54 commit 371f577: Foundation, data, native Windows and full WASM multiplayer PASS. Run 47637149478: M05_ACTIVE_RECONNECT_WEB_PASS, M05_PAID_RANK_WEB_PASS, M05_PERSISTED_ONLY_WEB_PASS, M05_ACTIVE_WEB_E2E_PASS. 514 native checks.
- v0.1.55 c6061c0: full isolated MySQL 8 replay run 47638254821 SUCCESS. All 62 verified SQL files executed; 128 spell IDs via rank/learn/required/linked closure, 25 tables compared, unchanged. No spell_dbc overrides or spell_required/spell_learn_spell/area/target/pet/loot rows in projection. Nine group stack rules and thirteen linked rows in expanded projection still require applicability audit. No full TrinityCore process boot.
- v0.1.55 data run 47638254935 PASS, 334 source, 43 registry. UI test 17/17 logic passed but dummy renderer emitted null mesh error; workflow correctly failed. v0.1.56 fixes headless adapter without filtering errors. Real browser rendering still needs proof.
- v0.1.56 integrates explicit effective spell resilience bonus percentage, crit chance subtraction at launch and sequential critical/all damage reduction at impact/periodic tick (Unit.h 1002-1012; Unit.cpp 11983,12181; SpellAuraEffects.cpp 5156-5176). No raw item rating conversion, equipment or talent support; validated naked profile supplies zero. Golden cases and explicit input rejection. CI pending.

## Remaining acceptance gates (do not silently waive)
1. Audit actual applicable SQL linked/group/script rules against the supported executable spell set; reject unsupported dependencies.
2. Source modifiers: reflect/absorb not available within current naked Mage 10 spells; demonstrate closed-scope absence, not a fake general resolver. Full gear/talent modifiers and ratings require M06 inputs.
3. Final active WASM suite, source-derived visual projection, native owner acceptance; exact out-of-scope abilities/level restrictions documented. No fabricated skills or stats.
4. Normal runtime composition must only use verified ownership, never transient training; release policy requires explicit safe configuration and all required acceptance gates. No bypass.
5. Food/water creation/consumption depends on transactional inventory; real trainer price requires NPC/reputation/currency policy. No invented rewards or free grant. Pending scope/economy decision not resolved by this commit.
6. M07 geometry, legal assets, animation and full WSG behavior remain their own gates.
