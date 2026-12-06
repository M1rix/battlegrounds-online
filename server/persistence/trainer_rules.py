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

def price_for_reputation(base_copper,standing):
    """Trainer::TeachSpell and Player::GetReputationPriceDiscount.
    Match source float32 multiply/truncation rather than decimal rounding.
    Standing is absolute faction reputation from trusted server state.
    """
    import struct
    if type(base_copper) is not int or base_copper<0 or type(standing) is not int or not -42000<=standing<=42999:
        raise ValueError("Invalid source price context")
    def f32(v):
        return struct.unpack("<f",struct.pack("<f",v))[0]
    # Friendly 3000, Honored 9000, Revered 21000, Exalted 42000.
    steps=sum(standing>=bound for bound in (3000,9000,21000,42000))
    discount=f32(1.0-f32(f32(0.05)*steps))
    return int(f32(f32(base_copper)*discount))

# Audited city trainer mapping, verified again after the full MySQL replay.
CITY_NPCS={
    1:{"npc_id":328,"name":"Zaldimar Wefhellt","faction_template":12,"faction_id":72,"trainer_id":16,"base_reputation":4000,"price_100_copper":95},
    5:{"npc_id":2128,"name":"Cain Firesong","faction_template":68,"faction_id":68,"trainer_id":16,"base_reputation":4000,"price_100_copper":95},
}
CITY_RULES={**RULES,587:(6,100,0),5504:(4,100,0),5505:(10,400,5504)}

def validate_city_projection(rows):
    actual={}
    for row in rows:
        if row["TrainerId"]!=TRAINER_ID or row["SpellId"] not in CITY_RULES:
            continue
        sid=row["SpellId"]
        if sid in actual or any(row[k]!=0 for k in ("ReqAbility2","ReqAbility3","ReqSkillLine","ReqSkillRank")):
            raise ValueError("Unsupported city trainer requirements")
        actual[sid]=(row["ReqLevel"],row["MoneyCost"],row["ReqAbility1"])
    if actual!=CITY_RULES:
        raise ValueError("City trainer projection differs from pinned TDB")
