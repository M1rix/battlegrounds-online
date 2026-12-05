# M00 data audit — inventory verified
Date: 2026-12-05. Source: [pinned tree](https://github.com/M1rix/TrinityCore-3.3.5-data-multilang/tree/b21c94991a28d3fde14f2e73b993fa74492063b7), commit b21c94991a28d3fde14f2e73b993fa74492063b7. CI [run 1](https://github.com/M1rix/battlegrounds-online/actions/runs/47482777516), [inventory ZIP](https://github.com/M1rix/battlegrounds-online/actions/runs/47482777516/artifacts/15917390348). SHA-256 artifact 8b135930283d4338aca2f190101b48019024ec87aeb26b440f8af67ed1a7c795. Downloaded and inspected report.

## Findings
- 22,993 blobs; 1,230 .dbc files (246 per locale). All 22 requested table names matched in each locale. Binary DBC, NOT JSON.
- Paths dbc/ (enUS per source readme), dbc/deDE/, dbc/esES/, dbc/frFR/, dbc/ruRU/. Full locale/schema validation M01.
- Exact examples dbc/Item.dbc, dbc/ItemDisplayInfo.dbc, dbc/Spell.dbc, dbc/SpellItemEnchantment.dbc, dbc/Map.dbc and corresponding locale paths.
- Map.dbc checked directly: WDBC, 135 records, 66 fields, 264 bytes/record, 7,566-byte string block, total 43,226 bytes. ID 489 (record index 38) has field 1 string PVPZone03. Full schema validation remains M01.
- 5,744 .map; 98 .mmap + 3,406 .mmtile; 101 .vmtree + 2,693 .vmtile + 7,086 .vmo; 2,627 .m2; one .dtree. Map 489 filenames: 16 maps/489*.map, 9 vmaps/489* entries, 13 mmaps/489* entries. These extracted server geometry/navigation formats are not render-ready GLB.
- No .sql, .json, .glb, .gltf, .adt, .wmo, .blp or license/copying filenames in inventory. M2 under Cameras/ and vmaps/ do not establish availability of rigged player models, textures or gear. SQL item_template and server spell rules must come from a separately pinned TrinityCore 3.3.5 world DB/core.
- Source [readme.MD](https://github.com/M1rix/TrinityCore-3.3.5-data-multilang/blob/b21c94991a28d3fde14f2e73b993fa74492063b7/readme.MD) identifies TrinityCore 3.3.5 revision 0a2fca1aed4f (2021-09-27), extracted on Debian 10. Candidate historical reference; exact full core SHA/SQL revision and original client build still need validation.

## Next inputs
M01: use binary DBC from source, extract minimal normalized data; verify build and join keys; acquire compatible world SQL separately. No DBC upload required at present. M07: original map GLB with collision/markers, hero rigs, animations, equipment, icons and textures still missing. Use original placeholders until rights resolved.

## Rights checklist
Source provenance and redistribution permission UNKNOWN. No license file found; public repo is not a license. Blizzard client data/visual redistribution NOT cleared. Tool licenses and TrinityCore implementation license obligations require review. No raw DBC or third-party art committed in this project. M00 inventory uses metadata only plus Map.dbc inspection without redistribution.

## M01 update (2026-12-05)
23 enUS WDBC tables parsed, seven pinned historical core version sentinels passed. Full other-locale validation remains deferred. TDB 335.21081 official base SQL acquired and checked against DBC; see [M01.md](M01.md) for exact revision, hashes and CI logs. No raw/derived source data committed. Original map/hero/rig/equipment/icon assets still missing; rights not cleared.
