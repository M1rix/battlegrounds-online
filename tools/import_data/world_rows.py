"""Read selected official mysqldump rows as inert data, never execute SQL."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from .schema import ITEM_IDS, SPELL_IDS, RACE_IDS, CLASS_ID, TDB_RELEASE, TDB_COMMIT
from .wdbc import DataError

TABLES={"version","item_template","battleground_template","trainer_spell","trainer","spell_ranks","playercreateinfo","playercreateinfo_skills"}
CREATE=re.compile(r"^CREATE TABLE `([A-Za-z0-9_]+)` \(")
INSERT=re.compile(r"^INSERT INTO `([A-Za-z0-9_]+)` VALUES\s*")
COLUMN=re.compile(r"^\s+`([A-Za-z0-9_]+)`\s")
TOKEN=re.compile(r"'(?:\\.|[^'\\])*'|NULL|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?")
ESCAPES={"0":"\0","n":"\n","r":"\r","t":"\t","b":"\b","Z":"\x1a"}

def decode(token):
    if token=="NULL":
        return None
    if token.startswith("'"):
        return re.sub(r"\\(.)",lambda m:ESCAPES.get(m.group(1),m.group(1)),token[1:-1])
    return float(token) if "." in token or "e" in token.lower() else int(token)

def rows(text):
    i=0
    n=len(text)
    while i<n:
        while i<n and text[i].isspace():
            i+=1
        if i>=n or text[i]!="(":
            raise DataError("Expected tuple")
        i+=1
        row=[]
        while True:
            while i<n and text[i].isspace():
                i+=1
            m=TOKEN.match(text,i)
            if not m:
                raise DataError("Unsupported SQL token")
            row.append(decode(m.group()))
            i=m.end()
            while i<n and text[i].isspace():
                i+=1
            if i>=n:
                raise DataError("Truncated tuple")
            char=text[i]
            i+=1
            if char==")":
                break
            if char!=",":
                raise DataError("Expected delimiter")
        yield row
        while i<n and text[i].isspace():
            i+=1
        if i<n and text[i]==",":
            i+=1
            continue
        if i<n and text[i]==";" and not text[i+1:].strip():
            return
        raise DataError("Missing INSERT terminator")
    raise DataError("Missing INSERT terminator")

def selected(table,row):
    if table=="item_template":
        return row["entry"] in ITEM_IDS
    if table=="battleground_template":
        return row["ID"]==2
    if table=="trainer":
        return row["Type"]==0 and row["Requirement"]==CLASS_ID
    if table=="trainer_spell":
        return row["SpellId"] in SPELL_IDS
    if table=="spell_ranks":
        return row["spell_id"] in SPELL_IDS
    if table=="playercreateinfo_skills":
        return (row["classMask"]==0 or row["classMask"] & (1<<(CLASS_ID-1))) and (row["raceMask"]==0 or any(row["raceMask"] & (1<<(race-1)) for race in RACE_IDS))
    if table=="playercreateinfo":
        return row["race"] in RACE_IDS and row["class"]==CLASS_ID
    return True

def extract(path):
    columns={}
    result={t:[] for t in TABLES}
    current=None
    sha=hashlib.sha256()
    with Path(path).open("rb") as stream:
        for raw in stream:
            sha.update(raw)
            if raw.startswith(b"CREATE TABLE "):
                m=CREATE.match(raw.decode("utf-8"))
                current=m.group(1) if m and m.group(1) in TABLES else None
                if current:
                    columns[current]=[]
            elif current:
                line=raw.decode("utf-8")
                col=COLUMN.match(line)
                if col:
                    columns[current].append(col.group(1))
                elif line.startswith(")"):
                    current=None
            elif raw.startswith(b"INSERT INTO "):
                match=INSERT.match(raw[:150].decode("utf-8",errors="replace"))
                if not match or match.group(1) not in TABLES:
                    continue
                table=match.group(1)
                text=raw.decode("utf-8")
                for values in rows(text[INSERT.match(text).end():]):
                    if len(values)!=len(columns.get(table,[])):
                        raise DataError(f"Column count mismatch {table}")
                    row=dict(zip(columns[table],values))
                    if selected(table,row):
                        result[table].append(row)
    if set(columns)!=TABLES:
        raise DataError("Missing expected world tables")
    if not any("335.21081" in str(row["db_version"]) for row in result["version"]):
        raise DataError("Unexpected TDB version")
    if {r["entry"] for r in result["item_template"]}!=set(ITEM_IDS) or len(result["item_template"])!=len(ITEM_IDS):
        raise DataError("Missing/duplicate selected item rows")
    if len(result["battleground_template"])!=1 or result["battleground_template"][0]["MaxPlayersPerTeam"]!=10:
        raise DataError("Unexpected Warsong template")
    if {r["race"] for r in result["playercreateinfo"]}!=set(RACE_IDS):
        raise DataError("Missing race/class pairs")
    ranks=result["spell_ranks"]
    if {r["spell_id"] for r in ranks}!=set(SPELL_IDS) or len(ranks)!=len(SPELL_IDS) or any(r["rank"]!=1 or r["first_spell_id"]!=r["spell_id"] for r in ranks):
        raise DataError("Unexpected initial spell ranks")
    mage_trainers={r["Id"] for r in result["trainer"]}
    eligible={r["SpellId"] for r in result["trainer_spell"] if r["TrainerId"] in mage_trainers and r["ReqLevel"]<=10}
    if not {116,2136}.issubset(eligible):
        raise DataError("Missing Mage trainer abilities")
    print("M01_MAGE_TRAINER_PASS",sorted(eligible))
    return {"release":TDB_RELEASE,"release_commit":TDB_COMMIT,"sql_sha256":sha.hexdigest(),
            "updates_applied":False,"tables":result}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--sql",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    report=extract(args.sql)
    args.out.parent.mkdir(parents=True,exist_ok=True)
    args.out.write_text(json.dumps(report,sort_keys=True,ensure_ascii=False),encoding="utf-8")
    print("M01_WORLD_ROWS_PASS",report["release"],report["sql_sha256"],
          {k:len(v) for k,v in sorted(report["tables"].items())})
    b=report["tables"]["battleground_template"][0]
    print("M01_WSG_SQL",b["ID"],b["MinPlayersPerTeam"],b["MaxPlayersPerTeam"],b["MinLvl"],b["MaxLvl"])

if __name__=="__main__":
    main()
