"""Restricted persisted starter ownership. No trainer/grant HTTP endpoint.

The selected rows are asserted by acquisition_audit against the pinned DBC
SkillLineAbility acquire_method=2 and starting skill compatibility.
"""
try:
    from . import trainer_rules
except ImportError:
    import trainer_rules

SOURCE = trainer_rules.DBC_COMMIT
STARTER_IDS = {1:(133,168,20597,20598,20599,20864,58985,59752),
               5:(133,168,5227,7744,20577,20579)}

def seed(db, account_id, race):
    if race not in STARTER_IDS:
        raise RuntimeError("Unsupported starter race")
    for spell_id in STARTER_IDS[race]:
        db.execute("INSERT INTO profile_spells(account_id,spell_id,provenance,source_commit) "
                   "VALUES (%s,%s,'STARTING_SKILL',%s) ON CONFLICT(account_id,spell_id) DO NOTHING",
                   (account_id,spell_id,SOURCE))

def load(db, account_id, race):
    rows = db.execute("SELECT spell_id,provenance,source_commit FROM profile_spells WHERE account_id=%s ORDER BY spell_id",
                      (account_id,)).fetchall()
    ids = []
    for row in rows:
        if row["provenance"]!="STARTING_SKILL" or row["source_commit"]!=SOURCE or row["spell_id"] not in STARTER_IDS[race]:
            raise RuntimeError("Unverified learned spell record")
        ids.append(row["spell_id"])
    if ids!=sorted(STARTER_IDS[race]):
        raise RuntimeError("Missing source starter ownership")
    trained = db.execute("SELECT spell_id,trainer_id,source_commit,source_sql_sha,acquisition_sha,paid_copper "
                         "FROM profile_trained_spells WHERE account_id=%s ORDER BY spell_id", (account_id,)).fetchall()
    for row in trained:
        rule=trainer_rules.RULES.get(row["spell_id"])
        if (rule is None or row["trainer_id"]!=trainer_rules.TRAINER_ID or row["source_commit"]!=SOURCE
                or row["source_sql_sha"]!=trainer_rules.SQL_SHA or row["acquisition_sha"]!=trainer_rules.ACQUISITION_SHA
                or row["paid_copper"]!=rule[1] or row["spell_id"] in ids):
            raise RuntimeError("Unverified trained spell record")
        ids.append(row["spell_id"])
    city=db.execute("SELECT spell_id,npc_id,base_reputation,paid_copper,source_commit,source_sql_sha,acquisition_sha FROM profile_city_spells WHERE account_id=%s ORDER BY spell_id",(account_id,)).fetchall()
    npc=trainer_rules.CITY_NPCS[race]
    for row in city:
        rule=trainer_rules.CITY_RULES.get(row["spell_id"])
        if (rule is None or row["npc_id"]!=npc["npc_id"] or row["base_reputation"]!=npc["base_reputation"]
                or row["source_commit"]!=SOURCE or row["source_sql_sha"]!=trainer_rules.SQL_SHA
                or row["acquisition_sha"]!=trainer_rules.ACQUISITION_SHA or row["spell_id"] in ids
                or row["paid_copper"]!=trainer_rules.price_for_reputation(rule[1],npc["base_reputation"])):
            raise RuntimeError("Unverified city training receipt")
        ids.append(row["spell_id"])
    for row in [*trained,*city]:
        previous=trainer_rules.CITY_RULES[row["spell_id"]][2]
        if previous and previous not in ids:
            raise RuntimeError("Missing trained rank dependency")
    return sorted(ids)
