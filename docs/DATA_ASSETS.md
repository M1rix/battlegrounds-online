# Data & asset pipeline
## Source registry
| Source | Purpose | Status |
|---|---|---|
| WoW client 3.3.5a build 12340 | DBC, ADT/WMO/M2, textures/animations | user-described; not supplied/inspected yet |
| https://github.com/M1rix/TrinityCore-3.3.5-data-multilang | candidate DBC/localization datasets | repo accessible; HEAD observed b21c94991a28d3fde14f2e73b993fa74492063b7 on 2026-12-05; inventory verified; see [DATA_AUDIT.md](DATA_AUDIT.md); source readme.MD found; binary DBC, no SQL/GLB; 23 selected enUS tables verified; other locales and remaining fields deferred |
| https://github.com/TrinityCore/TrinityCore/tree/3.3.5 | reference server rules and SQL | core pinned to 0a2fca1aed4f2926c73f906769ff92918f7e2dbd; TDB 335.21081 official base populated rows verified; post-release updates not applied; not a runtime dependency |
| WDBX Editor / WoW Blender Studio / WoW Model Viewer | extraction/conversion | versions, settings, rights and reproducibility TBD |

Do not copy entire source data repository to browser or git; its reported size is about 1.1 GB, not a client budget. Original data read-only; local import inputs excluded from git until reviewed. Data may have third-party rights even when repository is public. No original Blizzard assets, icons, sounds or exported client data committed by this documentation task. Before public release obtain appropriate rights or use independently created alternatives. Review TrinityCore license obligations before copying any implementation; references and independent rules implementation preferred.

## Inputs required for M01
- Item.dbc/Item.json, ItemDisplayInfo, Spell, SpellIcon, SpellVisual, SpellItemEnchantment, Map, AreaTable (user-defined primary list).
- Dependency tables: SpellCastTimes, SpellRange, SpellRadius, SpellDuration, SpellVisualKit / related visual tables as required, Talent, TalentTab, SkillLine, SkillLineAbility, GemProperties, ItemSet, ChrClasses, ChrRaces, CharStartOutfit, CreatureDisplayInfo/CreatureModelData as applicable; inspect actual 12340 schema and names first.
- TrinityCore world data: item_template, spell ranks/chains and linked/script/bonus/proc tables where present, player class/race stats and trainer/skill/talent rules, battleground templates/starts/area triggers; names and columns vary by pinned revision, audit rather than assume. DBC Item is NOT complete item stats; Spell references cast/range/duration tables and server-side handlers.
- Sample DBC JSON exports with field mapping, source build/locale, representative rows and file hashes; full files only after inventory proves necessary. No supplied JSON format assumed. Source contains binary DBC; importer must handle binary or reproducible conversion. Source ID integrity checked against join targets.

## Build pipeline
raw (local) → extract schema/locale → validate build, keys and types → normalize units and enums → join cross-table references → allowlist supported content and effect handlers → emit typed runtime definitions + minimal client catalog → manifest with schema_version, content_version, source build/commit, per-file SHA-256, locale and importer version. Deterministic stable ordering, same inputs yield same hashes. Fail on duplicate IDs, invalid refs, unsupported required effects, out-of-range numeric values; report skipped optional visual refs. Separate server-only coefficients/drop/reward tables from client. DBCManager lazy loads only needed packs, no synchronous massive parse on initial lobby. Explicit Godot export inclusion for JSON/non-resource files tested. Locale fallback proposed ruRU → enUS if available; no fake translation.

## Asset handoff checklist
1. WarsongGulch.glb (or chunks), collision mesh, marker transforms, texture dependencies, map conversion notes (axis, scale, origin), visual and collision split.
2. One hero GLB initially, Skeleton3D rig, animations Stand/Run/Attack1H/SpellCast/Death, bone naming, model race/sex metadata, equipment attachment map; later additional variants.
3. Weapon/shoulder GLBs, armor geoset/texture mappings, spell/item icon files, VFX/sounds with provenance. Model/texture path remap normalized case and separators, no absolute paths.
4. Asset manifest: source_id, source_path, generated_path, type, bounds/scale, hash, license/provenance, LOD/material info. Import errors actionable.

Use placeholder assets before rights/data availability. Compatibility renderer; baked/simple lighting, compressed textures with supported browser formats, shared materials, limited particles/transparent overdraw, no expensive per-hero SubViewport in match. Lobby preview only renders when visible. Measure GLB download size and draw calls; split map/resources only after verifying loading behavior. Data audit output must list present, missing, unsupported and exact user requests.

See [M01.md](M01.md) for binary importer, pack separation and acceptance.

M01 verified source and output hashes, actual SQL joins, selected golden spell fields and read-only Godot loader. See [M01.md](M01.md). Source-generated packs are local only until distribution rights cleared.

## REQUIRED source activation gate
See [SOURCE_DATA_POLICY.md](SOURCE_DATA_POLICY.md). DBC is primary but incomplete for server-side rules. Join pinned TDB/TrinityCore and audit relevant SQL updates; no invented field/default/formula; missing/unverified data means disabled. Server-only combat.json hash pinned alongside client/server packs. Every future importer output must record per-definition provenance and explicit supported/blocked status; new rules require golden and multiplayer evidence. No runtime fixture fallback.
