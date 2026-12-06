"""Source-backed lobby trainer service. No client price, balance or reputation input.

The lobby is a technical interaction surface for the two audited city NPCs,
not a simulation of city geography. No reputation mutation or currency grant.
"""
try:
    from . import learned, trainer_rules as rules
except ImportError:
    import learned
    import trainer_rules as rules

def view(profile,known):
    npc=rules.CITY_NPCS[profile["race_id"]]
    rows=[]
    for sid,(level,base,previous) in sorted(rules.CITY_RULES.items(),key=lambda x:(x[1][0],x[0])):
        price=rules.price_for_reputation(base,npc["base_reputation"])
        status=("KNOWN" if sid in known else "REQUIRES_LEVEL" if level>profile["level"]
                else "REQUIRES_SPELL" if previous and previous not in known
                else "NOT_ENOUGH_MONEY" if profile["copper"]<price else "AVAILABLE")
        rows.append({"id":sid,"level":level,"cost":price,"status":status})
    return {"npc":npc["npc_id"],"name":npc["name"],"reputation":npc["base_reputation"],"rows":rows}

def purchase(db,account_id,npc_id,spell_id,revision):
    if (type(npc_id) is not int or type(spell_id) is not int or spell_id not in rules.CITY_RULES
            or type(revision) is not int or revision<1):
        return {"code":"INVALID_TRAINING"}
    with db.transaction():
        p=db.execute("SELECT race_id,class_id,level,copper,revision FROM profiles WHERE account_id=%s FOR UPDATE",(account_id,)).fetchone()
        if p is None:
            return {"code":"PROFILE_NOT_FOUND"}
        npc=rules.CITY_NPCS.get(p["race_id"])
        if npc is None or p["class_id"]!=8 or p["level"]!=10:
            return {"code":"UNSUPPORTED_PROFILE"}
        if npc_id!=npc["npc_id"]:
            return {"code":"WRONG_TRAINER"}
        owned=learned.load(db,account_id,p["race_id"])
        if spell_id in owned:
            return {"code":"KNOWN"}
        if revision!=p["revision"]:
            return {"code":"STALE_REVISION"}
        level,base,previous=rules.CITY_RULES[spell_id]
        if p["level"]<level:
            return {"code":"REQUIRES_LEVEL"}
        if previous and previous not in owned:
            return {"code":"REQUIRES_SPELL"}
        price=rules.price_for_reputation(base,npc["base_reputation"])
        if p["copper"]<price:
            return {"code":"NOT_ENOUGH_MONEY"}
        updated=db.execute("UPDATE profiles SET copper=copper-%s,revision=revision+1 WHERE account_id=%s AND revision=%s AND copper>=%s RETURNING copper,revision",
                           (price,account_id,revision,price)).fetchone()
        if updated is None:
            raise RuntimeError("Locked city wallet invariant")
        db.execute("INSERT INTO profile_city_spells(account_id,spell_id,npc_id,base_reputation,paid_copper,source_commit,source_sql_sha,acquisition_sha) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)",
                   (account_id,spell_id,npc_id,npc["base_reputation"],price,rules.DBC_COMMIT,rules.SQL_SHA,rules.ACQUISITION_SHA))
        owned=sorted([*owned,spell_id])
        p.update(updated)
        return {"code":"OK","copper":p["copper"],"revision":p["revision"],"known_ids":owned,"trainer":view(p,owned)}
