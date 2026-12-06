"""Restricted persisted starter ownership. No trainer/grant HTTP endpoint.

The selected rows are asserted by acquisition_audit against the pinned DBC
SkillLineAbility acquire_method=2 and starting skill compatibility.
"""
SOURCE = "b21c94991a28d3fde14f2e73b993fa74492063b7"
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
    return ids
