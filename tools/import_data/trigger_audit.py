"""Pinned source audit for channel payloads and racial shared cooldowns.

The channel parent, triggered child, and PvP cooldown helpers are distinct
spell IDs. This pack is server-only evidence, never a learned spell grant.
"""
import argparse
import hashlib
import json
from pathlib import Path
from .schema import TDB_SQL, DBC_COMMIT, CORE_COMMIT
from .fetch_world import SQL_SHA
from .combat_audit import inspect_dbc, inspect_sql
from .pipeline import canonical
from .wdbc import WDBC, DataError

IDS = (5143, 7268, 59752, 7744, 42292, 72752, 72757)

def generate(root, sql_path, out):
    rows = inspect_dbc(root, IDS)
    sql = inspect_sql(sql_path, IDS)
    table = WDBC.load(root / "Spell.dbc", 234)
    by_id = {row["id"]: row for row in rows}
    for row in rows:
        row["category"] = table.require(row["id"]).u(1)
    # DBCStructure.h:1480: DefenseType (213), PreventionType (214).
    # SpellInfo.cpp:839 maps DefenseType to DmgClass. Audit separately so
    # the previously pinned trigger payload/hash does not silently change.
    for spell_id in (5143, 7268):
        record = table.require(spell_id)
        defense = record.u(213)
        prevention = record.u(214)
        if defense != {5143: 0, 7268: 1}[spell_id] or prevention != 1:
            raise DataError("Unexpected channel defense type")
        print("M05_CHANNEL_HIT_SOURCE",json.dumps({"id":spell_id,"defense_type":defense,
              "prevention_type":prevention,"mechanic":record.u(3),"attributes3":record.u(7),
              "attributes7":record.u(11),"school":record.u(225)},sort_keys=True),flush=True)
    # DBCStructure.h EffectMechanic fields 83..85; preserve the original
    # trigger hash and collect independent exact evidence for slow/root.
    for spell_id in (116, 205, 6136, 118, 122, 59752, 7744):
        record = table.require(spell_id)
        expected = {116:(0,[11,0,0]),205:(0,[11,0,0]),6136:(11,[0,8,0]),
                    118:(17,[0,0,0]),122:(0,[0,7,0]),59752:(0,[0,0,0]),7744:(0,[0,0,0])}
        if (record.u(3),[record.u(i) for i in range(83,86)]) != expected[spell_id]:
            raise DataError("Unexpected racial mechanic source")
        print("M05_RACIAL_MECHANIC_SOURCE",json.dumps({"id":spell_id,"mechanic":record.u(3),
              "effect_mechanics":[record.u(i) for i in range(83,86)]},sort_keys=True),flush=True)
    parent = by_id[5143]
    child = by_id[7268]
    if [(e["id"],e["aura"],e["trigger"]) for e in parent["effects"]] != [(6,4,0),(6,23,7268)]:
        raise DataError("Arcane Missiles parent signature mismatch")
    if parent["duration"][0] != 3000 or parent["effects"][1]["period"] != 1000:
        raise DataError("Arcane Missiles timing mismatch")
    if [(e["id"],e["aura"]) for e in child["effects"]] != [(2,0)]:
        raise DataError("Arcane Missiles child signature mismatch")
    scripts = {(row["spell_id"],row["ScriptName"]) for row in sql["spell_script_names"]}
    required = {(-5143,"spell_mage_arcane_missiles"),(59752,"spell_pvp_trinket_shared_cd"),(7744,"spell_wotf_shared_cd")}
    if not required.issubset(scripts):
        raise DataError("Missing source script dependency")
    for row in rows:
        print("M05_TRIGGER_DBC",json.dumps(row,sort_keys=True),flush=True)
    for table_name, selected in sql.items():
        print("M05_TRIGGER_SQL",table_name,json.dumps(selected,sort_keys=True),flush=True)
    data = canonical({"schema":1,"dbc_commit":DBC_COMMIT,"core_commit":CORE_COMMIT,"sql_sha256":SQL_SHA,
                      "updates_applied":False,"spells":rows,"sql":sql})
    out.parent.mkdir(parents=True,exist_ok=True)
    temp = out.with_suffix(".tmp")
    temp.write_bytes(data)
    temp.replace(out)
    print("M05_TRIGGER_SHA",hashlib.sha256(data).hexdigest(),flush=True)
    print("M05_TRIGGER_AUDIT_PASS",len(rows),flush=True)

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    generate(Path("data/raw/dbc"),Path("data/raw/world")/TDB_SQL,args.out)

if __name__=="__main__":
    main()
