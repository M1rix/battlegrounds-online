"""Source-only dependency audit for unimplemented Mage utility abilities.

Not a runtime catalog: no inventory grant or corpse/health action.
Spell.dbc EffectItemType 107..109 (DBCStructure.h), Spell::DoCreateItem,
spell_gen_cannibalize and its 20578 payload.
"""
import argparse
import hashlib
import json
from pathlib import Path
from .schema import DBC_COMMIT, CORE_COMMIT, TDB_SQL
from .fetch_world import SQL_SHA
from .combat_audit import inspect_dbc, inspect_sql
from .world_rows import CREATE, COLUMN, INSERT, rows
from .pipeline import canonical
from .wdbc import WDBC, DataError
from server.persistence import inventory_rules

CONJURE=(587,5504,5505)
CANNIBALIZE=(20577,20578)

# Closed item-use signatures, from the pinned item_template rows.
# SpellHistory::GetCooldownDurations (core SpellHistory.cpp:641) uses the
# item overrides unless BOTH cooldown fields are negative. In particular
# an explicit zero spell cooldown is not a missing value.
CONSUMPTION_ITEMS = {
    5349: (433, 11, 1),
    5350: (430, 59, 1),
    2288: (431, 59, 5),
}

def consumption_item_signature(item_id, item):
    """Validate the audited single-use item shape; not an execution grant."""
    if item_id not in CONSUMPTION_ITEMS:
        raise DataError("Unsupported consumption item")
    spell, category, level = CONSUMPTION_ITEMS[item_id]
    expected = {
        "class": 0, "subclass": 5, "Flags": 2097154, "FlagsExtra": 0,
        "duration": 0, "maxcount": 0, "stackable": 20,
        "RequiredLevel": level, "spellid_1": spell, "spelltrigger_1": 0,
        "spellcharges_1": -1, "spellcooldown_1": 0,
        "spellcategory_1": category, "spellcategorycooldown_1": 1000,
    }
    for slot in range(2, 6):
        for field in ("spellid", "spelltrigger", "spellcharges", "spellcategory"):
            expected[f"{field}_{slot}"] = 0
        for field in ("spellcooldown", "spellcategorycooldown"):
            expected[f"{field}_{slot}"] = 0 if item_id == 5349 else -1
    for key, value in expected.items():
        if item.get(key) != value:
            raise DataError(f"Unverified consumption item {item_id}: {key}")
    return {"item_id": item_id, "spell_id": spell,
            "category": category, "cooldown_ms": item["spellcooldown_1"],
            "category_cooldown_ms": item["spellcategorycooldown_1"],
            "charges": item["spellcharges_1"], "required_level": level}

def creation_bounds(effect,level,base_level,spell_level,max_level,stack):
    if stack<=0:
        raise DataError("Unverified item stack limit")
    adjusted=min(level,max_level) if max_level and level>max_level else max(level,base_level)
    base=effect["base"]+int((adjusted-max(base_level,spell_level))*effect["per_level"])
    dice=effect["dice"]
    low,high=(base,base) if dice==0 else (base+min(1,dice),base+max(1,dice))
    return [max(1,min(stack,low)),max(1,min(stack,high))]

def items(path,ids):
    columns=[]
    current=False
    selected={}
    sha=hashlib.sha256()
    with path.open("rb") as stream:
        for raw in stream:
            sha.update(raw)
            if raw.startswith(b"CREATE TABLE "):
                m=CREATE.match(raw.decode("utf-8"))
                current=bool(m and m.group(1)=="item_template")
                if current:
                    columns=[]
            elif current:
                line=raw.decode("utf-8")
                m=COLUMN.match(line)
                if m:
                    columns.append(m.group(1))
                elif line.startswith(")"):
                    current=False
            elif raw.startswith(b"INSERT INTO `item_template`"):
                line=raw.decode("utf-8")
                for values in rows(line[INSERT.match(line).end():]):
                    if len(values)!=len(columns):
                        raise DataError("Utility item SQL schema mismatch")
                    row=dict(zip(columns,values))
                    if row["entry"] in ids:
                        if row["entry"] in selected:
                            raise DataError("Duplicate utility item")
                        selected[row["entry"]]=row
    if sha.hexdigest()!=SQL_SHA or set(selected)!=set(ids):
        raise DataError("Unverified utility item rows")
    return selected

def generate(root,sql_path,out):
    spells=WDBC.load(root/"Spell.dbc",234)
    item_dbc=WDBC.load(root/"Item.dbc",8)
    core_rows={r["id"]:r for r in inspect_dbc(root,CONJURE+CANNIBALIZE)}
    item_by_spell={}
    for sid in CONJURE:
        record=spells.require(sid)
        effects=core_rows[sid]["effects"]
        if len(effects)!=1 or effects[0]["id"]!=24 or record.u(107)<=0:
            raise DataError("Unexpected Conjure effect")
        item_by_spell[sid]=record.u(107)
    templates=items(sql_path,set(item_by_spell.values()))
    # Enforce the closed consumption signatures without modifying the
    # runtime pack or authorizing item execution.
    signatures = [consumption_item_signature(iid, item)
                  for iid, item in sorted(templates.items())]
    print("M05_CONSUMPTION_ITEM_SIGNATURE_PASS",
          json.dumps(signatures, sort_keys=True), flush=True)
    # Keep the existing pinned utility report byte-identical. Emit exact
    # item-side cooldown/expiry fields for the consumption release gate.
    for iid,item in sorted(templates.items()):
        use_fields={k:v for k,v in item.items() if k.lower().startswith(("spellid_","spelltrigger_","spellcharges_","spellcooldown_","spellcategory_","spellcategorycooldown_")) or k.lower() in ("flags","flagsextra","duration","maxcount","stackable","requiredlevel","class","subclass")}
        print("M05_CONSUMABLE_ITEM_SOURCE",iid,json.dumps(use_fields,sort_keys=True),flush=True)
    creation=[]
    consumption=set()
    for sid,iid in item_by_spell.items():
        item=templates[iid]
        raw=item_dbc.require(iid)
        for field,col in (("class",1),("subclass",2),("displayid",5),("InventoryType",6)):
            if item[field]!=raw.u(col):
                raise DataError("Utility item SQL/DBC mismatch "+field)
        uses=[]
        for i in range(1,6):
            use=item[f"spellid_{i}"]
            if use>0:
                spells.require(use)
                consumption.add(use)
                uses.append({"id":use,"trigger":item[f"spelltrigger_{i}"],
                             "charges":item[f"spellcharges_{i}"],"cooldown":item[f"spellcooldown_{i}"]})
        if not uses:
            raise DataError("Missing item consumption spell")
        row=core_rows[sid]
        creation.append({"spell_id":sid,"item_id":iid,"item_name":item["name"],"stack_limit":item["stackable"],
                         "required_level":item["RequiredLevel"],"item_uses":uses,
                         "quantity_level_10_before_specialization":creation_bounds(row["effects"][0],10,row["base_level"],row["level"],row["max_level"],item["stackable"])})
    # Both persistence and runtime must agree with the original quantities
    # and exact stack limits; never accept a duplicate invented projection.
    if ({row["spell_id"]:(row["item_id"],row["quantity_level_10_before_specialization"][0]) for row in creation}
            !=inventory_rules.CONJURE_RULES or
            {row["item_id"]:row["stack_limit"] for row in creation}!=inventory_rules.STACK_LIMITS or
            any(row["quantity_level_10_before_specialization"][0]!=row["quantity_level_10_before_specialization"][1] for row in creation)):
        raise DataError("Inventory persistence source projection mismatch")
    dependencies=sorted(set(CONJURE+CANNIBALIZE)|consumption)
    sql=inspect_sql(sql_path,tuple(dependencies))
    if (20577,"spell_gen_cannibalize") not in {(x["spell_id"],x["ScriptName"]) for x in sql["spell_script_names"]}:
        raise DataError("Missing Cannibalize script")
    if [(e["id"],e["aura"]) for e in core_rows[20577]["effects"]]!=[(3,0)]:
        raise DataError("Unexpected Cannibalize parent")
    report={"schema":1,"dbc_commit":DBC_COMMIT,"core_commit":CORE_COMMIT,"sql_sha256":SQL_SHA,
            "updates_applied":False,"audit_only":True,"conjure":creation,
            "cannibalize_parent":20577,"cannibalize_payload":20578,
            "spell_ids":dependencies,"spells":inspect_dbc(root,tuple(dependencies)),"sql":sql}
    data=canonical(report)
    if inventory_rules.SOURCE_COMMIT!=DBC_COMMIT or hashlib.sha256(data).hexdigest()!=inventory_rules.UTILITY_SHA:
        raise DataError("Inventory provenance mismatch")
    out.parent.mkdir(parents=True,exist_ok=True)
    tmp=out.with_suffix(".tmp")
    tmp.write_bytes(data)
    tmp.replace(out)
    print("M05_UTILITY_DEPENDENCIES",json.dumps({"conjure":creation,"cannibalize":core_rows[20578],"spell_ids":dependencies},sort_keys=True),flush=True)
    for row in report["spells"]:
        print("M05_UTILITY_DBC",json.dumps(row,sort_keys=True),flush=True)
    print("M05_UTILITY_AUDIT_PASS",hashlib.sha256(data).hexdigest(),flush=True)

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--out",required=True,type=Path)
    generate(Path("data/raw/dbc"),Path("data/raw/world")/TDB_SQL,p.parse_args().out)

if __name__=="__main__":
    main()
