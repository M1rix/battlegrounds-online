"""Verify pinned world SQL blobs and replay selected DML in isolated SQLite.

The list is the world/3.3.5 delta in GitHub compare TDB_COMMIT..CORE_COMMIT
(127 commits, 292 changed paths); all 62 files fetched and reviewed.
This is not a general SQL updater or proof of full core database parity.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import urlopen
import re
import time
import sqlite3
import json
from .schema import TDB_SQL
from .combat_audit import inspect_sql
from .world_rows import CREATE, COLUMN, INSERT, rows
from .schema import CORE_COMMIT
from .combat_coefficients import blob_sha
from .wdbc import DataError

TOUCHED = {
    "2021_08_15_01_world.sql",
    "2021_08_19_01_world.sql",
    "2021_08_19_03_world.sql",
    "2021_08_22_00_world.sql",
    "2021_08_24_01_world.sql",
    "2021_08_29_03_world_335.sql",
    "2021_09_09_10_world.sql",
    "2021_09_11_00_world.sql",
    "2021_09_19_00_world.sql",
    "2021_09_26_03_world.sql",
}
PATTERN=re.compile(r"\b(?:spell_\w+|player_(?:class)?levelstats|trainer_spell|playercreateinfo\w*)\b",re.I)

def inspect(entry):
    name,expected=entry
    if not re.fullmatch(r"2021_\d\d_\d\d_\d\d_world(?:_335)?\.sql",name):
        raise DataError("Unexpected SQL path")
    url=f"https://raw.githubusercontent.com/TrinityCore/TrinityCore/{CORE_COMMIT}/sql/updates/world/3.3.5/{name}"
    for attempt in range(3):
        try:
            with urlopen(url,timeout=30) as response:
                data=response.read(16*1024*1024+1)
            break
        except (OSError,TimeoutError):
            if attempt==2:
                raise
            time.sleep(2**attempt)
    if len(data)>16*1024*1024 or blob_sha(data)!=expected:
        raise DataError("SQL update blob mismatch "+name)
    return name,data.decode("utf-8")

# All currently audited executable/candidate/trigger/racial IDs, including
# rank roots (negative spell_proc/script keys) and level-blocked candidates.
SCOPE = {116,118,122,133,143,168,205,475,587,1459,2136,2139,5143,
         5227,5504,5505,6136,7268,7300,7744,20577,20579,20597,20598,20599,
         20864,30449,42292,58985,59752,72752,72757}
MUTATION = re.compile(r"(?im)^\s*(?:DELETE\s+FROM|INSERT\s+INTO|UPDATE)\s+`(spell_\w+)`[^;]*;",re.I)
REPLAY_TABLES = {"spell_script_names", "spell_proc", "spell_linked_spell"}
PROC_FIELDS = ("SpellId","SchoolMask","SpellFamilyName","SpellFamilyMask0","SpellFamilyMask1",
               "SpellFamilyMask2","ProcFlags","SpellTypeMask","SpellPhaseMask","HitMask",
               "AttributesMask","DisableEffectsMask","ProcsPerMinute","Chance","Cooldown","Charges")

def scoped_linked_rows(path):
    cols, selected, current = [], [], False
    with path.open("rb") as stream:
        for raw in stream:
            if raw.startswith(b"CREATE TABLE "):
                m=CREATE.match(raw.decode("utf-8"))
                current=bool(m and m.group(1)=="spell_linked_spell")
            elif current:
                line=raw.decode("utf-8")
                m=COLUMN.match(line)
                if m:
                    cols.append(m.group(1))
                elif line.startswith(")"):
                    current=False
            elif raw.startswith(b"INSERT INTO `spell_linked_spell`"):
                line=raw.decode("utf-8")
                for values in rows(line[INSERT.match(line).end():]):
                    row=dict(zip(cols,values))
                    if abs(row["spell_trigger"]) in SCOPE or abs(row["spell_effect"]) in SCOPE:
                        selected.append(row)
    if not {"spell_trigger","spell_effect","type"}.issubset(cols):
        raise DataError("Missing linked-spell schema")
    return selected

def replay_scope(files, base_rows):
    """Execute only reviewed DML on an isolated SQLite projection, not MySQL.
    Unsupported relevant statements, tables, or changed projected rows fail closed.
    """
    db=sqlite3.connect(":memory:")
    try:
        db.execute("CREATE TABLE spell_script_names(spell_id INTEGER, ScriptName TEXT)")
        db.execute("CREATE TABLE spell_proc("+",".join(name+(" REAL" if name in ("Chance","ProcsPerMinute") else " INTEGER") for name in PROC_FIELDS)+")")
        db.execute("CREATE TABLE spell_linked_spell(spell_trigger INTEGER, spell_effect INTEGER, type INTEGER)")
        fields={"spell_script_names":("spell_id","ScriptName"),
                "spell_proc":PROC_FIELDS,
                "spell_linked_spell":("spell_trigger","spell_effect","type")}
        for table, names in fields.items():
            db.executemany("INSERT INTO "+table+" VALUES ("+",".join("?" for _ in names)+")",
                           [tuple(row[k] for k in names) for row in base_rows[table]])
        def projection():
            result={}
            for table in fields:
                result[table]=sorted(tuple(r) for r in db.execute("SELECT * FROM "+table)
                    if abs(r[0]) in SCOPE or (table=="spell_linked_spell" and abs(r[1]) in SCOPE))
            return result
        before=projection()
        counts={table:0 for table in fields}
        for name, sql in sorted(files.items()):
            if not PATTERN.search(sql):
                continue
            # Every relevant table mention must occur inside one of the
            # recognized DML statements (comments/unknown syntax fail closed).
            matches=list(MUTATION.finditer(sql))
            residual=MUTATION.sub("",sql)
            if PATTERN.search(residual):
                raise DataError("Unreviewed dependency statement in "+name)
            for match in matches:
                table=match.group(1).lower()
                if table not in REPLAY_TABLES:
                    raise DataError("Unreviewed replay table "+table)
                db.execute(match.group(0))
                counts[table]+=1
        if projection()!=before:
            raise DataError("Historical SQL changes selected combat/acquisition projection")
        return counts
    finally:
        db.close()

def main():
    manifest=Path(__file__).with_name("world_updates.sha1")
    entries=[line.split() for line in manifest.read_text(encoding="ascii").splitlines() if line]
    if len(entries)!=62 or len({x[0] for x in entries})!=62:
        raise DataError("SQL update manifest incomplete")
    with ThreadPoolExecutor(max_workers=6) as pool:
        files=dict(pool.map(inspect,entries))
        touched={name for name,sql in files.items() if PATTERN.search(sql)}
    if touched!=TOUCHED:
        raise DataError("SQL update classification changed: "+repr(touched^TOUCHED))
    print("M05_SQL_UPDATE_BLOBS_PASS",len(entries),"reviewed_mentions",len(touched))
    # Include discovered utility consumption and Cannibalize payload IDs.
    # This still replays only the selected spell tables, not item_template.
    utility=json.loads(Path("data/generated/server/utility_audit.json").read_text(encoding="utf-8"))
    if utility.get("audit_only") is not True or not {20577,20578,587,5504,5505}.issubset(utility["spell_ids"]):
        raise DataError("Missing utility dependency report")
    SCOPE.update(utility["spell_ids"])
    base_path=Path("data/raw/world")/TDB_SQL
    base=inspect_sql(base_path,tuple(sorted(SCOPE)))
    base["spell_linked_spell"]=scoped_linked_rows(base_path)
    counts=replay_scope(files,base)
    print("M05_SQL_SCOPE_REPLAY_PASS",counts,"scope_ids",len(SCOPE),flush=True)

if __name__=="__main__":
    main()
