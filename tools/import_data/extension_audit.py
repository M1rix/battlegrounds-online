"""Audit additional level-ten candidate abilities and racial active spells.

Separate server-only catalog so the previously pinned core combat pack stays
unchanged. This is evidence, not automatic execution or learning.
"""
import argparse
import hashlib
import json
from pathlib import Path
from .schema import TDB_SQL, DBC_COMMIT, CORE_COMMIT
from .fetch_world import SQL_SHA
from .world_rows import CREATE, COLUMN, INSERT, rows
from .combat_audit import inspect_dbc, inspect_sql
from .pipeline import canonical
from .wdbc import DataError

IDS = (133,143,116,205,168,7300,1459,5143,587,5504,5505,59752,7744,20577)
RANK_EXPECTED = {143:(133,2),205:(116,2),7300:(168,2),5505:(5504,2)}

def ranks(path):
    cols=[]
    current=False
    selected=[]
    sha=hashlib.sha256()
    with path.open("rb") as stream:
        for raw in stream:
            sha.update(raw)
            if raw.startswith(b"CREATE TABLE "):
                m=CREATE.match(raw.decode("utf-8"))
                current=bool(m and m.group(1)=="spell_ranks")
                if current:
                    cols=[]
            elif current:
                line=raw.decode("utf-8")
                m=COLUMN.match(line)
                if m:
                    cols.append(m.group(1))
                elif line.startswith(")"):
                    current=False
            elif raw.startswith(b"INSERT INTO `spell_ranks`"):
                line=raw.decode("utf-8")
                m=INSERT.match(line)
                for values in rows(line[m.end():]):
                    if len(values)!=len(cols):
                        raise DataError("Rank schema mismatch")
                    row=dict(zip(cols,values))
                    if row["spell_id"] in IDS:
                        selected.append(row)
    if sha.hexdigest()!=SQL_SHA:
        raise DataError("Rank SQL hash mismatch")
    return selected

def generate(root,sql_path,out):
    dbc=inspect_dbc(root,IDS)
    sql=inspect_sql(sql_path,IDS)
    rank_rows=ranks(sql_path)
    rank_by_id={r["spell_id"]:(r["first_spell_id"],r["rank"]) for r in rank_rows}
    if any(rank_by_id.get(k)!=v for k,v in RANK_EXPECTED.items()):
        raise DataError("Unexpected rank chain")
    by_id={r["id"]:r for r in dbc}
    if [by_id[k]["level"] for k in (143,205,7300,1459,5143,587,5504,5505)] != [6,8,10,1,8,6,4,10]:
        raise DataError("Unexpected extension required levels")
    for row in dbc:
        print("M05_EXTENSION_DBC",json.dumps(row,sort_keys=True),flush=True)
    for table,selected in sql.items():
        print("M05_EXTENSION_SQL",table,json.dumps(selected,sort_keys=True),flush=True)
    print("M05_EXTENSION_RANKS",json.dumps(rank_rows,sort_keys=True),flush=True)
    data=canonical({"schema":1,"dbc_commit":DBC_COMMIT,"core_commit":CORE_COMMIT,"sql_sha256":SQL_SHA,
                    "updates_applied":False,"spells":dbc,"sql":sql,"ranks":rank_rows})
    out.parent.mkdir(parents=True,exist_ok=True)
    temp=out.with_suffix(".tmp")
    temp.write_bytes(data)
    temp.replace(out)
    print("M05_EXTENSION_SHA",hashlib.sha256(data).hexdigest(),flush=True)
    print("M05_EXTENSION_AUDIT_PASS",len(dbc),flush=True)

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    generate(Path("data/raw/dbc"),Path("data/raw/world")/TDB_SQL,args.out)

if __name__=="__main__":
    main()
