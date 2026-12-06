"""Inspect pinned real data without executing SQL or distributing source files."""
import json
import argparse
from pathlib import Path
import hashlib
from .wdbc import WDBC, DataError
from .schema import TDB_SQL, CORE_COMMIT, SPELL_IDS
from .fetch_world import SQL_SHA
from .world_rows import CREATE, COLUMN, INSERT, rows

# Candidate abilities are inspected, not automatically enabled or granted.
CANDIDATES = (116,133,168,2136,122,118,2139,475,30449,6136)
TABLES = {"player_classlevelstats","player_levelstats","spell_bonus_data","spell_proc","spell_script_names","spell_custom_attr","trainer_spell"}

def inspect_sql(path,candidates=CANDIDATES):
    cols, result, current = {}, {k:[] for k in TABLES}, None
    sha = hashlib.sha256()
    with path.open("rb") as stream:
        for raw in stream:
            sha.update(raw)
            if raw.startswith(b"CREATE TABLE "):
                m=CREATE.match(raw.decode("utf-8"))
                current=m.group(1) if m and m.group(1) in TABLES else None
                if current:
                    cols[current]=[]
            elif current:
                line=raw.decode("utf-8")
                m=COLUMN.match(line)
                if m:
                    cols[current].append(m.group(1))
                elif line.startswith(")"):
                    current=None
            elif raw.startswith(b"INSERT INTO "):
                m=INSERT.match(raw[:150].decode("utf-8",errors="replace"))
                if not m or m.group(1) not in TABLES:
                    continue
                table=m.group(1)
                line=raw.decode("utf-8")
                for values in rows(line[INSERT.match(line).end():]):
                    if len(values)!=len(cols[table]):
                        raise DataError("SQL column mismatch "+table)
                    row=dict(zip(cols[table],values))
                    if table in ("player_classlevelstats","player_levelstats"):
                        keep=row["class"]==8 and row["level"]==10 and row.get("race",1) in (1,5)
                    else:
                        key={"spell_bonus_data":"entry","spell_proc":"SpellId","spell_script_names":"spell_id","spell_custom_attr":"entry","trainer_spell":"SpellId"}[table]
                        keep=abs(row[key]) in candidates
                    if keep:
                        result[table].append(row)
    if sha.hexdigest()!=SQL_SHA or set(cols)!=TABLES:
        raise DataError("Unverified SQL or missing tables")
    if len(result["player_classlevelstats"])!=1 or len(result["player_levelstats"])!=2:
        raise DataError("Missing level 10 base stats")
    return result

def inspect_dbc(root,candidates=CANDIDATES):
    spells=WDBC.load(root/"Spell.dbc",234)
    duration=WDBC.load(root/"SpellDuration.dbc",4)
    cast=WDBC.load(root/"SpellCastTimes.dbc",4)
    ran=WDBC.load(root/"SpellRange.dbc",40)
    radius=WDBC.load(root/"SpellRadius.dbc",4)
    out=[]
    for key in candidates:
        r=spells.require(key)
        d=duration.optional(r.u(40))
        ct=cast.optional(r.u(28))
        rr=ran.optional(r.u(46))
        entry={"id":key,"name":r.s(136),"level":r.u(39),"base_level":r.u(38),"max_level":r.u(37),
            "dispel":r.u(2),"mechanic":r.u(3),"attributes":[r.u(i) for i in range(4,12)],
            "interrupt":r.u(31),"aura_interrupt":r.u(32),"channel_interrupt":r.u(33),"proc":[r.u(i) for i in range(34,37)],
            "cost":r.u(42),"pct":r.u(204),"cast":ct.i(1) if ct else 0,"duration":[d.i(i) for i in range(1,4)] if d else [0,0,0],
            "range":[rr.f(i) for i in range(1,5)] if rr else [0,0,0,0],
            "cooldown":r.u(29),"category_cooldown":r.u(30),"gcd_category":r.u(205),"gcd":r.u(206),"school":r.u(225),"speed":r.f(47),
            "effects":[{"id":r.u(71+i),"base":r.i(80+i),"dice":r.i(74+i),"per_level":r.f(77+i),"aura":r.u(95+i),
                        "misc":r.i(110+i),"misc_b":r.i(113+i),"trigger":r.u(116+i),"period":r.u(98+i),
                        "radius":radius.require(r.u(92+i)).f(1) if r.u(92+i) else 0.0,"target":[r.u(86+i),r.u(89+i)],"coefficient":r.f(229+i)} for i in range(3) if r.u(71+i)]}
        out.append(entry)
    return out

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path)
    args=parser.parse_args()
    dbc=inspect_dbc(Path("data/raw/dbc"))
    sql=inspect_sql(Path("data/raw/world")/TDB_SQL)
    for row in dbc:
        print("M05_DBC_AUDIT",json.dumps(row,sort_keys=True))
    by_id={row["id"]:row for row in dbc}
    if [by_id[k]["level"] for k in (116,133,168,2136,122,118,2139,475,30449)] != [4,1,1,6,10,8,24,18,70]:
        raise DataError("Unexpected required levels")
    if [by_id[k]["pct"] for k in (116,133,168,2136,122,118)] != [6,8,24,21,7,7]:
        raise DataError("Unexpected mana costs")
    if [(e["id"],e["aura"]) for e in by_id[168]["effects"]] != [(6,22),(6,42)] or by_id[168]["effects"][1]["trigger"]!=6136:
        raise DataError("Unexpected Frost Armor effect signature")
    if sql["player_classlevelstats"][0]["basehp"]!=137 or sql["player_classlevelstats"][0]["basemana"]!=196:
        raise DataError("Unexpected class base stats")
    by_race={r["race"]:r for r in sql["player_levelstats"]}
    if [tuple(by_race[r][k] for k in ("sta","inte","agi")) for r in (1,5)] != [(23,36,21),(24,34,19)]:
        raise DataError("Unexpected player base stats")
    print("M05_SOURCE_GOLDEN_PASS")
    for table,selected in sql.items():
        print("M05_SQL_AUDIT",table,json.dumps(selected,sort_keys=True))
    print("M05_SOURCE_AUDIT_PASS",CORE_COMMIT,SQL_SHA)
    # Generated only in ignored server storage; never part of the client pack.
    if args.out:
        from .pipeline import canonical, digest
        data=canonical({"schema":1,"core_commit":CORE_COMMIT,"sql_sha256":SQL_SHA,"spells":dbc,"sql":sql})
        args.out.parent.mkdir(parents=True,exist_ok=True)
        temp=args.out.with_suffix(".tmp")
        temp.write_bytes(data)
        temp.replace(args.out)
        print("M05_RULES_SHA",digest(data))

if __name__=="__main__":
    main()
