# M00 data audit — preliminary
Status: INCOMPLETE. Date 2026-12-05.
Verified GitHub repository access and source commit: M1rix/TrinityCore-3.3.5-data-multilang, b21c94991a28d3fde14f2e73b993fa74492063b7. Reported repo size ~1.1 GB. README.md not found; connector search for Spell.dbc, Item.dbc, Map.dbc, item_template and dbc returned no matches. Connector commit metadata contains no file listing; direct terminal DNS failed; public web tree could not be accessed. These limitations do NOT prove data absence.
 
Required primary tables: Item, ItemDisplayInfo, Spell, SpellIcon, SpellVisual, SpellItemEnchantment, Map, AreaTable — each UNKNOWN until tree inventory. SQL item_template and server spell rules UNKNOWN; maps/GLB, character/weapon/animation/icon assets not supplied. Build 12340, schema, locale, provenance and rights unverified.
 
Run python tools/audit_data.py from repository root. It requests pinned Git commit and tree metadata, refuses truncated trees, reports path/hash/size, exact basename candidates, SQL, asset and license candidates; no blob downloads. CI data-audit job produces artifacts/data-audit.json. Filename candidates are not schema verification. M01 must inspect representative files and pin reference TrinityCore SQL/core.
 
Rights checklist: source provenance/permission UNKNOWN, Blizzard client data/visual redistribution NOT cleared, third-party extraction/tool licenses NOT reviewed, TrinityCore implementation license obligations must be reviewed if copying code. Do not commit client assets/data. This commit uses only an original primitive mesh. No user uploads required until inventory identifies gaps.
