"""Replay all pinned historical world updates in a disposable CI MySQL database.
No live game database, no --force, no artifacts, no SQL supplied by clients.
Compare relevant effective-world projections before/after all updates.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import subprocess
from .audit_world_updates import inspect, SCOPE
from .fetch_world import ensure_sql
from .wdbc import DataError
from .closed_combat_scope import SIGNATURES, validate_sql
from .utility_audit import CONSUMPTION_ITEMS, consumption_item_signature
import json
import re

DB="m05_world_replay"
def mysql(container, *, sql=None, stream=None):
    # The service is created by the isolated workflow. No host port or
    # production connection-string support. The password is CI-only.
    args=["docker","exec","-i","-e","MYSQL_PWD="+os.environ["M05_MYSQL_PASSWORD"],container,
          "mysql","--user=root","--batch","--skip-column-names","--default-character-set=utf8mb4",
          "--max-allowed-packet=256M",DB]
    if sql is not None:
        args+=["--execute",sql]
    result=subprocess.run(args,stdin=stream,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=600)
    if result.returncode:
        raise DataError("MySQL replay failed: "+result.stderr.decode("utf-8",errors="replace")[-2000:])
    return result.stdout

def projection(query,scope,item_ids):
    # Follow rank/required/learn/linked spell edges to a fixed point. Scope
    # is symmetric so an incoming rule referencing an executable spell is seen.
    ids=set(scope)
    edges=[]
    for table,cols in {"spell_ranks":("first_spell_id","spell_id"),"spell_required":("spell_id","req_spell"),
                       "spell_learn_spell":("entry","SpellID"),"spell_linked_spell":("spell_trigger","spell_effect")}.items():
        raw=query("SELECT "+",".join("`"+c+"`" for c in cols)+" FROM `"+table+"`")
        edges.extend(tuple(abs(int(v)) for v in line.split(b"\t")) for line in raw.splitlines())
    while True:
        expanded=ids|{v for a,b in edges if a in ids or b in ids for v in (a,b) if v>0}
        if expanded==ids: break
        ids=expanded
    clauses=",".join(map(str,sorted(ids)))
    def in_ids(*cols):
        return " OR ".join("ABS(`"+c+"`) IN ("+clauses+")" for c in cols)
    # Negative spell_group members denote subgroups, not spell IDs.
    memberships=[tuple(map(int,line.split(b"\t"))) for line in query("SELECT id,spell_id FROM spell_group").splitlines()]
    groups={g for g,s in memberships if s>0 and s in ids}
    while True:
        expanded=groups|{g for g,s in memberships if s<0 and -s in groups}|{-s for g,s in memberships if g in groups and s<0}
        if expanded==groups: break
        groups=expanded
    group_ids=",".join(map(str,sorted(groups))) or "0"
    race_class="(raceMask=0 OR raceMask & 17) AND (classMask=0 OR classMask & 128)"
    tables={
        "spell_ranks":in_ids("first_spell_id","spell_id"),
        "spell_required":in_ids("spell_id","req_spell"),
        "spell_learn_spell":in_ids("entry","SpellID"),
        "spell_linked_spell":in_ids("spell_trigger","spell_effect"),
        "spell_group":"id IN ("+group_ids+")",
        "spell_group_stack_rules":"group_id IN ("+group_ids+")",
        "spell_proc":in_ids("SpellId"),"spell_script_names":in_ids("spell_id"),
        "spell_bonus_data":in_ids("entry"),"spell_custom_attr":in_ids("entry"),
        "spell_dbc":in_ids("Id"),"spell_threat":in_ids("entry"),
        "spell_area":in_ids("spell","aura_spell"),"spell_target_position":in_ids("ID"),
        "spell_pet_auras":in_ids("spell","aura"),"spell_loot_template":in_ids("Entry"),
        "player_classlevelstats":"class=8 AND level=10",
        "player_levelstats":"class=8 AND level=10 AND race IN (1,5)",
        "playercreateinfo":"class=8 AND race IN (1,5)",
        "playercreateinfo_skills":race_class,
        "playercreateinfo_cast_spell":race_class,
        "playercreateinfo_spell_custom":race_class,
        "trainer":"Type=0 AND Requirement=8",
        "trainer_spell":"(TrainerId IN (SELECT Id FROM trainer WHERE Type=0 AND Requirement=8) AND ReqLevel<=10) OR "+in_ids("SpellId"),
        "item_template":"entry IN ("+",".join(map(str,sorted(item_ids)))+")",
    }
    result={}
    for table,where in tables.items():
        # Batch escaping preserves embedded tabs/newlines. Sort client-side
        # to compare multiset, including duplicates and NULL values.
        raw=query("SELECT * FROM `"+table+"` WHERE "+where)
        lines=sorted(raw.splitlines())
        result[table]={"count":len(lines),"sha256":hashlib.sha256(b"\n".join(lines)).hexdigest()}
    return {"spell_ids":sorted(ids),"group_ids":sorted(groups),"tables":result}

def effective_consumption(query):
    # Read the actual MySQL item rows, including empty spell slots, before
    # and after replay. The same fail-closed signature validates base SQL.
    fields=["class","subclass","Flags","FlagsExtra","duration","maxcount",
            "stackable","RequiredLevel"]
    fields += [f"{name}_{slot}" for slot in range(1,6) for name in
               ("spellid","spelltrigger","spellcharges","spellcooldown",
                "spellcategory","spellcategorycooldown")]
    raw=query("SELECT entry,"+",".join("`"+field+"`" for field in fields)+
              " FROM item_template WHERE entry IN ("+
              ",".join(map(str,sorted(CONSUMPTION_ITEMS)))+") ORDER BY entry")
    result={}
    for line in raw.splitlines():
        values=[int(v) for v in line.split(b"\t")]
        if len(values)!=len(fields)+1 or values[0] in result:
            raise DataError("Invalid effective consumable row")
        result[values[0]]=consumption_item_signature(values[0],dict(zip(fields,values[1:])))
    if set(result)!=set(CONSUMPTION_ITEMS):
        raise DataError("Missing effective consumable row")
    return result

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--container",required=True)
    args=p.parse_args()
    if not os.environ.get("GITHUB_ACTIONS")=="true" or not re.fullmatch(r"[a-f0-9]{64}",args.container):
        raise DataError("Disposable CI MySQL service required")
    query=lambda sql:mysql(args.container,sql=sql)
    if query("SELECT DATABASE()").strip()!=DB.encode() or query("SHOW TABLES").strip():
        raise DataError("Expected empty isolated world replay database")
    sql=ensure_sql(Path("data/raw/world"))
    with sql.open("rb") as stream:
        mysql(args.container,stream=stream)
    print("M05_MYSQL_BASE_IMPORTED",flush=True)
    utility=json.loads(Path("data/generated/server/utility_audit.json").read_text(encoding="utf-8"))
    scope=SCOPE|set(utility["spell_ids"])
    item_ids={35}|{row["item_id"] for row in utility["conjure"]}
    from .trainer_npc_audit import audit as audit_trainers
    trainer_before=audit_trainers(query)
    before=projection(query,scope,item_ids)
    consumables_before=effective_consumption(query)
    entries=[line.split() for line in Path(__file__).with_name("world_updates.sha1").read_text().splitlines() if line]
    if len(entries)!=62 or len({e[0] for e in entries})!=62:
        raise DataError("Incomplete update manifest")
    with ThreadPoolExecutor(max_workers=6) as pool:
        updates=dict(pool.map(inspect,entries))
    for name,sql in sorted(updates.items()):
        # stdin avoids OS argument limits; retain original SQL bytes after
        # verified UTF-8 decoding, never filter DML or ignore errors.
        import tempfile
        with tempfile.TemporaryFile() as stream:
            stream.write(sql.encode("utf-8"))
            stream.seek(0)
            mysql(args.container,stream=stream)
        print("M05_MYSQL_APPLIED",name,flush=True)
    after=projection(query,scope,item_ids)
    if consumables_before!=effective_consumption(query):
        raise DataError('Effective consumption item signatures changed')
    print('M05_EFFECTIVE_CONSUMPTION_PASS',flush=True)
    if trainer_before!=audit_trainers(query):
        raise DataError('Effective city trainer mappings changed')
    print('M05_EFFECTIVE_CITY_TRAINERS_PASS',flush=True)
    for table,info in after["tables"].items():
        print("M05_MYSQL_PROJECTION",table,info["count"],info["sha256"],"unchanged" if before["tables"][table]==info else "CHANGED",flush=True)
    if before!=after:
        raise DataError("Effective world changed: audit and repin dependent runtime packs")
    # Print only scoped source rule identifiers, not a database dump.
    # Group rows need semantic applicability review, not just equal hashes.
    ids=",".join(map(str,sorted(scope)))
    def evidence(label,sql):
        rows=query(sql).decode("utf-8").splitlines()
        print(label,json.dumps(rows),flush=True)
    evidence("M05_EFFECTIVE_DIRECT_LINKS","SELECT spell_trigger,spell_effect,type FROM spell_linked_spell WHERE ABS(spell_trigger) IN ("+ids+") OR ABS(spell_effect) IN ("+ids+") ORDER BY 1,2,3")
    evidence("M05_EFFECTIVE_DIRECT_GROUPS","SELECT id,spell_id FROM spell_group WHERE spell_id IN ("+ids+") ORDER BY 1,2")
    group_ids=",".join(map(str,after["group_ids"])) or "0"
    evidence("M05_EFFECTIVE_GROUP_RULES","SELECT group_id,stack_rule FROM spell_group_stack_rules WHERE group_id IN ("+group_ids+") ORDER BY 1")
    evidence("M05_EFFECTIVE_GROUP_MEMBERS","SELECT id,spell_id FROM spell_group WHERE id IN ("+group_ids+") ORDER BY 1,2")
    evidence("M05_EFFECTIVE_SCRIPT_KEYS","SELECT spell_id,ScriptName FROM spell_script_names WHERE ABS(spell_id) IN ("+ids+") ORDER BY 1,2")
    closed=",".join(map(str,sorted(SIGNATURES)))
    def tuples(sql, text_last=False):
        raw=query(sql).decode("utf-8").splitlines()
        return [tuple(int(v) if not text_last or i==0 else v for i,v in enumerate(line.split("\t"))) for line in raw]
    validate_sql(
        tuples("SELECT spell_trigger,spell_effect,type FROM spell_linked_spell WHERE ABS(spell_trigger) IN ("+closed+") OR ABS(spell_effect) IN ("+closed+")"),
        tuples("SELECT id,spell_id FROM spell_group WHERE spell_id IN ("+closed+")"),
        tuples("SELECT group_id,stack_rule FROM spell_group_stack_rules WHERE group_id IN ("+group_ids+")"),
        tuples("SELECT id,spell_id FROM spell_group WHERE id IN ("+group_ids+")"),
        tuples("SELECT spell_id,ScriptName FROM spell_script_names WHERE ABS(spell_id) IN ("+closed+")",text_last=True))
    print("M05_CLOSED_SQL_SCOPE_PASS",flush=True)
    print("M05_MYSQL_EFFECTIVE_SCOPE_PASS",len(updates),len(after["spell_ids"]),len(after["tables"]),flush=True)

if __name__=="__main__":
    main()
