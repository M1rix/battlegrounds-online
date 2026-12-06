"""Internal transactional repository, intentionally not an HTTP/RPC handler.

Caller must establish trusted character, NPC interaction, currency contract,
and reputation context before enabling this seam in a real game service.
Only the audited undiscounted base-price scenario is implemented.
"""
try:
    from . import learned, trainer_rules as rules
except ImportError:
    import learned
    import trainer_rules as rules

def purchase(db, account_id, trainer_id, spell_id, expected_revision, *, wallet_is_copper=False):
    # Default closed: the existing public Gold field's denomination has not
    # been approved for live spending. CI uses an isolated schema with copper.
    if wallet_is_copper is not True:
        return {"code":"ECONOMY_NOT_VERIFIED"}
    if (type(trainer_id) is not int or trainer_id != rules.TRAINER_ID
            or type(spell_id) is not int or spell_id not in rules.RULES
            or type(expected_revision) is not int or expected_revision<1):
        return {"code":"INVALID_TRAINING"}
    with db.transaction():
        profile=db.execute("SELECT race_id,class_id,level,gold,revision FROM profiles "
                           "WHERE account_id=%s FOR UPDATE",(account_id,)).fetchone()
        if profile is None:
            return {"code":"PROFILE_NOT_FOUND"}
        if profile["race_id"] not in learned.STARTER_IDS or profile["class_id"]!=8 or profile["level"]!=10:
            return {"code":"UNSUPPORTED_PROFILE"}
        owned=learned.load(db,account_id,profile["race_id"])
        if spell_id in owned:
            return {"code":"KNOWN","revision":profile["revision"]}
        if expected_revision!=profile["revision"]:
            return {"code":"STALE_REVISION"}
        level,price,previous=rules.RULES[spell_id]
        if profile["level"]<level or (previous and previous not in owned):
            return {"code":"REQUIRES_SPELL"}
        if profile["gold"]<price:
            return {"code":"NOT_ENOUGH_MONEY"}
        result=db.execute("UPDATE profiles SET gold=gold-%s,revision=revision+1 "
                          "WHERE account_id=%s AND revision=%s AND gold>=%s RETURNING gold,revision",
                          (price,account_id,expected_revision,price)).fetchone()
        if result is None:
            raise RuntimeError("Locked training wallet invariant")
        db.execute("INSERT INTO profile_trained_spells(account_id,spell_id,trainer_id,source_commit,source_sql_sha,acquisition_sha,paid_copper) "
                   "VALUES (%s,%s,%s,%s,%s,%s,%s)",
                   (account_id,spell_id,trainer_id,rules.DBC_COMMIT,rules.SQL_SHA,rules.ACQUISITION_SHA,price))
        return {"code":"OK","gold":result["gold"],"revision":result["revision"],
                "known_ids":sorted([*owned,spell_id]),"paid_copper":price}
