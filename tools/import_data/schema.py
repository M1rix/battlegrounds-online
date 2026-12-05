"""Pinned source contracts: TrinityCore DBCStructure.h / DBCfmt.h.
Visual tables without an audited field map are indexed only.
"""
DBC_REPO = "M1rix/TrinityCore-3.3.5-data-multilang"
DBC_COMMIT = "b21c94991a28d3fde14f2e73b993fa74492063b7"
CORE_COMMIT = "0a2fca1aed4f2926c73f906769ff92918f7e2dbd"
BUILD = 12340
SCHEMA_VERSION = 1
FIELDS = {
    "Item": 8, "ItemDisplayInfo": None, "Spell": 234, "SpellIcon": 2,
    "SpellVisual": None, "SpellItemEnchantment": 38, "Map": 66, "AreaTable": 36,
    "SpellCastTimes": 4, "SpellRange": 40, "SpellRadius": 4, "SpellDuration": 4,
    "SpellVisualKit": None, "Talent": 23, "TalentTab": 24, "SkillLine": 56,
    "SkillLineAbility": 14, "GemProperties": 5, "ItemSet": 53,
    "ChrClasses": 60, "ChrRaces": 69,
}
CLASS_ID = 8
RACE_IDS = (1, 5)
SPELL_IDS = (116, 133, 168, 2136)
ITEM_IDS = (35,)
LOCALE = "enUS"
