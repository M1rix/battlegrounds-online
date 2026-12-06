"""Reviewed source projection, checked on every acquisition import.

Prices are undiscounted TDB copper amounts, not invented game economy.
Only direct learning at trainer 16 for Human/Undead Mage level ten.
"""
DBC_COMMIT = "b21c94991a28d3fde14f2e73b993fa74492063b7"
SQL_SHA = "a87542ab88196c778e0e9ebf88909be2d6d252c4c4466dc9be68db5e683858ef"
ACQUISITION_SHA = "cd96d2b94784cc07aff322cbc89c163d906d3f752fe0843f235641693b583270"
TRAINER_ID = 16
# (required level, base copper, previous rank); importer validates exact source rows.
RULES = {116:(4,100,0),118:(8,200,0),122:(10,400,0),
         143:(6,100,133),205:(8,200,116),1459:(1,10,0),
         2136:(6,100,0),5143:(8,200,0),7300:(10,400,168)}

def validate_projection(rows):
    actual = {}
    for row in rows:
        if row["TrainerId"] != TRAINER_ID or row["SpellId"] not in RULES:
            continue
        key = row["SpellId"]
        if key in actual or any(row[k] != 0 for k in
            ("ReqAbility2","ReqAbility3","ReqSkillLine","ReqSkillRank")):
            raise ValueError("Unsupported trainer requirements")
        actual[key] = (row["ReqLevel"],row["MoneyCost"],row["ReqAbility1"])
    if actual != RULES:
        raise ValueError("Trainer projection differs from pinned TDB")
