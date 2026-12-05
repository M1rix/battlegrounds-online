"""Pinned source contracts: TrinityCore DBCStructure.h / DBCfmt.h.
Visual tables without an audited field map are indexed only.
"""
DBC_REPO = "M1rix/TrinityCore-3.3.5-data-multilang"
DBC_COMMIT = "b21c94991a28d3fde14f2e73b993fa74492063b7"
CORE_COMMIT = "0a2fca1aed4f2926c73f906769ff92918f7e2dbd"
BUILD = 12340
SCHEMA_VERSION = 1
FIELDS = {
    "Item": 8, "ItemDisplayInfo": 25, "Spell": 234, "SpellIcon": 2,
    "SpellVisual": 32, "SpellItemEnchantment": 38, "Map": 66, "AreaTable": 36,
    "SpellCastTimes": 4, "SpellRange": 40, "SpellRadius": 4, "SpellDuration": 4,
    "SpellVisualKit": 38, "Talent": 23, "TalentTab": 24, "SkillLine": 56,
    "SkillLineAbility": 14, "GemProperties": 5, "ItemSet": 53,
    "ChrClasses": 60, "ChrRaces": 69, "CharTitles": 37, "ItemExtendedCost": 16,
}
CLASS_ID = 8
RACE_IDS = (1, 5)
SPELL_IDS = (116, 133, 168, 2136)
ITEM_IDS = (35,)
LOCALE = "enUS"

BUILD_SENTINELS = {"AreaTable":4987,"CharTitles":177,"GemProperties":1629,
                   "Item":56806,"ItemExtendedCost":2997,"Map":724,"Spell":80864}
TDB_RELEASE = "TDB335.21081"
TDB_COMMIT = "08d5290080aaef2b8f0c06122c158c2d238f4885"
TDB_SQL = "TDB_full_world_335.21081_2021_08_15.sql"
