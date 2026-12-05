# REQUIRED — Source-only WoW gameplay data
Owner decision 2026-12-05. Applies to all current and future milestones, supersedes M04 prototype balance allowance for real runtime.

## Source registry and scope
| Data | Authoritative source |
|---|---|
| Spells/ranks, effects, auras, cooldown/range/duration, icons, class/race, talents, skill lines | pinned build 12340 DBC and referenced rows; server overrides verified against pinned TrinityCore/TDB |
| Items and display identity | Item/ItemDisplayInfo DBC joined to item_template; gameplay armor/stats/damage/sockets/requirements/prices from verified SQL |
| Gems, enchants, sets, recipes and professions | relevant DBC joins, world SQL, verified effect and acquisition handlers |
| Level/class/race base stats, trainer/starting skill acquisition | player_classlevelstats, player_levelstats, trainer_spell, playercreateinfo_skills, SkillLineAbility and pinned core |
| Combat, crit/hit/coefficients/resistance/DR/regen/procs/interrupt/dispel | pinned server code, DBC and SQL overrides/updates, source golden tests; do not assume missing data = 0 |
| WSG rules, rewards, prices | reference core + world tables and applicable config; no authored substitute |
| Technical scaffolding | app-specific UI/network/test geometry only, expressly labelled and never presented as verified WoW mechanics |

Pins: DBC b21c94991a28d3fde14f2e73b993fa74492063b7; TrinityCore 0a2fca1aed4f2926c73f906769ff92918f7e2dbd; official TDB335.21081 base SQL SHA a87542ab88196c778e0e9ebf88909be2d6d252c4c4466dc9be68db5e683858ef. Client provenance and post-TDB update chain remain open; do not claim complete fidelity.

## Audit findings and remediation
- M04 real SpellBook previously pinned DBC metadata but used DAMAGE 45/60/55, mana base 250, ceil percentage, health 100, mana 250, +5/s regen, 3s slow/three one-second burn ticks. These were prototype-only and must not reach real runtime. Removed real loader fallback. Real book now validates original client/server and combat.json SHA; SOURCE_LOCKED uses actual stats and mana cost, rejects all spell actions until full handler/formula acceptance. No damage even if an internal execution seam is called; no fake mana regen. Client slots disabled by authoritative snapshot, visible locked-mode notice and source spell names/costs. RPC protocol v5.
- Human Mage 10 naked 187 HP / 456 mana, Undead 197 / 426, base mana 196; formula and real SQL rows in M05.md. Scope level 10 is technical supported subset, not a fabricated stat formula. Character auth rejects unsupported race/class/level. Profile rank label Recruit removed (no verified rank mapping). Starting persisted zero currencies are technical unearned balances, not reward/price rules.
- Existing fixture numbers remain ONLY explicit synthetic fixture with exact client hash and --dev-fixture (server listens loopback). No real catalog accepts fixture fallback. Internal SOURCE_PREVIEW tests exercise raw sourced effects but never selected by LobbyHost. Full hit/crit/mitigation/regen/DR/SQL updates still open; do not activate preview as real combat.
- Item 35 is verified DBC/SQL join, stats_status=tdb_base_snapshot, equippable=false; no equipment/shop/talent/profession mutation APIs exist yet. 86 Mage talents and 3 selected gem/enchant samples remain catalog metadata, not executable effects. Every new item/skill/rank/recipe must pass the same source checks before activation.
- Placeholder ArenaRules motor and test map geometry, capture radius, dev 10s respawn, 1v1, instant start and result UI are not exact original WSG. Base run/back speed corrected to pinned TrinityCore Unit.cpp playerBaseMoveSpeed 7/4.5 yards/s (6.4008/4.1148 m/s, step 0.21336/0.13716). Full movement modes/modifiers, respawn/interact/actual geometry and preparation still open fidelity gates. Old M04 manual acceptance historical; not evidence of new source-only combat.
- Names, icons and models: client DBC ID/reference metadata; original visual placeholders until asset rights cleared; no fabricated item properties or skill tooltips.

## Enforced gates
Real server load fails on missing/tampered catalog, combat rules or wrong content hash; no fallback. Windows start-lobby preflight requires pinned combat.json; rerun setup-data.bat. Real CTF can still move, target, capture flags, reconnect and finish objective-only, but all spell actions return SOURCE_NOT_VERIFIED (unmapped slots UNSUPPORTED_SPELL). No workaround flag to unlock incomplete production rules.
CI must prove source-generated data repeatability, cross-platform hashes, fail-closed native test, real two-client network policy and historical synthetic regression separately. Fixtures and internal preview not public builds or proof of full gameplay. No Actions Artifacts. Native/real-browser source policy gate distinct from M05 combat fidelity acceptance.
