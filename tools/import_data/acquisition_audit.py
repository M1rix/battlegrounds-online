"""Audit starting/racial skill and trainer candidates, never grant spells.

Pinned TrinityCore Player.cpp::LearnDefaultSkills/LearnSkillRewardedSpells,
ObjectMgr.cpp::LoadPlayerInfo. This reports acquisition evidence, not a
complete replay of SkillRaceClassInfo ranks, trainer learning, or SQL updates.
"""
import argparse
import hashlib
import json
from pathlib import Path
from urllib.request import urlopen
from .schema import DBC_REPO, DBC_COMMIT, TDB_SQL, CLASS_ID, RACE_IDS
from .fetch_world import SQL_SHA
from .combat_coefficients import blob_sha
from .pipeline import canonical
from .wdbc import WDBC, DataError
from .world_rows import CREATE, COLUMN, INSERT, rows

RC_BLOB = "6f933ee69861f91e224bf68dd28f451b09246945"
RACIAL_SKILLS = {1: 754, 5: 220}  # pinned SharedDefines.h SkillType
LEVEL = 10
COMBAT_TRAINER_IDS = {116,118,122,143,205,1459,2136,5143,7300}

def matches(mask, identifier):
    return mask == 0 or bool(mask & (1 << (identifier - 1)))

def fetch_rc(root):
    path = root / "SkillRaceClassInfo.dbc"
    if path.exists() and blob_sha(path.read_bytes()) == RC_BLOB:
        return WDBC.load(path, 8)
    url = f"https://raw.githubusercontent.com/{DBC_REPO}/{DBC_COMMIT}/dbc/SkillRaceClassInfo.dbc"
    with urlopen(url, timeout=45) as response:
        raw = response.read(128 * 1024 + 1)
    if len(raw) > 128 * 1024 or blob_sha(raw) != RC_BLOB:
        raise DataError("SkillRaceClassInfo blob mismatch")
    table = WDBC(raw, 8, "SkillRaceClassInfo")
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(".tmp")
    temp.write_bytes(raw)
    temp.replace(path)
    return table

def trainer_rows(sql, trainer_ids):
    columns, current, selected = [], False, []
    sha = hashlib.sha256()
    with sql.open("rb") as stream:
        for raw in stream:
            sha.update(raw)
            if raw.startswith(b"CREATE TABLE "):
                m = CREATE.match(raw.decode("utf-8"))
                current = bool(m and m.group(1) == "trainer_spell")
                if current:
                    columns = []
            elif current:
                line = raw.decode("utf-8")
                m = COLUMN.match(line)
                if m:
                    columns.append(m.group(1))
                elif line.startswith(")"):
                    current = False
            elif raw.startswith(b"INSERT INTO `trainer_spell`"):
                line = raw.decode("utf-8")
                m = INSERT.match(line)
                if not m:
                    raise DataError("Unexpected trainer SQL")
                for values in rows(line[m.end():]):
                    if len(values) != len(columns):
                        raise DataError("Trainer row schema mismatch")
                    row = dict(zip(columns, values))
                    if row["TrainerId"] in trainer_ids and row["ReqLevel"] <= LEVEL:
                        selected.append(row)
    if sha.hexdigest() != SQL_SHA or not columns:
        raise DataError("Unverified trainer SQL")
    return selected

def audit(root, world_path, sql, out=None):
    world = json.loads(world_path.read_text(encoding="utf-8"))
    if world.get("sql_sha256") != SQL_SHA or world.get("updates_applied") is not False:
        raise DataError("Unexpected selected world source")
    tables = world["tables"]
    skills = WDBC.load(root / "SkillLine.dbc", 56)
    abilities = WDBC.load(root / "SkillLineAbility.dbc", 14)
    spells = WDBC.load(root / "Spell.dbc", 234)
    rc = fetch_rc(root)
    race_rows = {}
    for race in RACE_IDS:
        initial = {}
        for row in tables["playercreateinfo_skills"]:
            if not matches(row["raceMask"], race) or not matches(row["classMask"], CLASS_ID):
                continue
            skill = row["skill"]
            compatible = [r.u(0) for r in rc.rows.values()
                          if r.u(1) == skill and matches(r.u(2), race) and matches(r.u(3), CLASS_ID)]
            if compatible:
                initial[skill] = {"rank": row["rank"], "compatibility_rows": compatible}
        candidates = []
        for row in abilities.rows.values():
            if row.u(1) not in initial or row.u(9) not in (1, 2):
                continue
            if not matches(row.u(3), race) or not matches(row.u(4), CLASS_ID):
                continue
            spell = spells.require(row.u(2))
            entry = {"id": row.u(2), "name": spell.s(136), "skill": row.u(1),
                     "skill_name": skills.require(row.u(1)).s(3), "ability_row": row.u(0),
                     "acquire_method": row.u(9), "min_skill_rank": row.u(7),
                     "superseded_by": row.u(8), "required_level": spell.u(39),
                     "passive": bool(spell.u(4) & 0x40),
                     "effects": [{"effect":spell.u(71+i), "aura":spell.u(95+i),
                                  "base":spell.i(80+i), "dice":spell.i(74+i), "misc":spell.i(110+i)}
                                 for i in range(3) if spell.u(71+i)]}
            candidates.append(entry)
        racial = sorted((x for x in candidates if x["skill"] == RACIAL_SKILLS[race]), key=lambda x:x["id"])
        if not racial or not {133,168}.issubset({x["id"] for x in candidates if x["acquire_method"] == 2}):
            raise DataError("Missing source starting/racial evidence")
        from server.persistence.learned import STARTER_IDS
        # A narrow persisted subset, not all default skills: only verified
        # skill-learn entries without supersession; no trainer candidates.
        for spell_id in STARTER_IDS[race]:
            if not any(x["id"]==spell_id and x["acquire_method"]==2 and x["superseded_by"]==0
                       and x["required_level"]<=LEVEL for x in candidates):
                raise DataError("Unverified persisted starter spell "+str(spell_id))
        print("M05_PERSISTED_STARTER_IDS",race,sorted(STARTER_IDS[race]),flush=True)
        race_rows[str(race)] = {"starting_candidates": sorted(candidates, key=lambda x:(x["id"],x["ability_row"])), "racial_candidates": racial}
        print("M05_RACIAL_CANDIDATES",race,json.dumps(racial,sort_keys=True),flush=True)
        print("M05_STARTING_CANDIDATE_IDS",race,sorted({x["id"] for x in candidates}),flush=True)
    trainer_ids = {row["Id"] for row in tables["trainer"]}
    eligible = trainer_rows(sql, trainer_ids)
    by_id = {row["SpellId"] for row in eligible}
    if not {116,2136,118,122}.issubset(by_id) or {475,2139,30449} & by_id:
        raise DataError("Unexpected level-10 trainer candidate set")
    print("M05_TRAINER_CANDIDATE_IDS",sorted(by_id),flush=True)
    # Player::IsSpellFitByClassAndRace; direct learning, not spell wrapper.
    for spell_id in sorted(COMBAT_TRAINER_IDS|{587,5504,5505}):
        spell = spells.require(spell_id)
        if any(spell.u(71+i)==36 for i in range(3)):
            raise DataError("Unexpected trainer wrapper "+str(spell_id))
        entries = [a for a in abilities.rows.values() if a.u(2)==spell_id]
        for race in RACE_IDS:
            if entries and not any(matches(a.u(3),race) and matches(a.u(4),CLASS_ID)
                    and any(r.u(1)==a.u(1) and matches(r.u(2),race) and matches(r.u(3),CLASS_ID)
                            for r in rc.rows.values()) for a in entries):
                raise DataError("Trainer class/race mismatch "+str(spell_id))
        if not any(row["SpellId"]==spell_id and row["TrainerId"]==16 for row in eligible):
            raise DataError("Missing audited trainer entry "+str(spell_id))
    from server.persistence.trainer_rules import validate_projection, validate_city_projection, DBC_COMMIT as PERSIST_DBC, SQL_SHA as PERSIST_SQL
    if PERSIST_DBC != DBC_COMMIT or PERSIST_SQL != SQL_SHA:
        raise DataError("Trainer persistence source mismatch")
    try:
        validate_projection(eligible)
        validate_city_projection(eligible)
    except ValueError as exc:
        raise DataError(str(exc)) from exc
    print("M05_TRAINER_PERSISTENCE_PROJECTION_PASS",flush=True)
    print("M05_COMBAT_TRAINER_COMPATIBILITY_PASS",sorted(COMBAT_TRAINER_IDS),flush=True)
    trainer_catalog = []
    for spell_id in sorted(by_id):
        spell = spells.require(spell_id)
        requirements = [row for row in eligible if row["SpellId"] == spell_id]
        trainer_catalog.append({"id":spell_id,"name":spell.s(136),"required_level":spell.u(39),"requirements":requirements})
        print("M05_TRAINER_CANDIDATE",spell_id,spell.s(136),spell.u(39),json.dumps(requirements,sort_keys=True),flush=True)
    print("M05_ACQUISITION_AUDIT_PASS",len(by_id),flush=True)
    if out is not None:
        data=canonical({"schema":1,"dbc_commit":DBC_COMMIT,"sql_sha256":SQL_SHA,"class_id":CLASS_ID,"level":LEVEL,
                        "updates_applied":False,"race_rows":race_rows,"trainer_candidates":trainer_catalog})
        out.parent.mkdir(parents=True,exist_ok=True)
        temp=out.with_suffix(".tmp")
        temp.write_bytes(data)
        temp.replace(out)
        print("M05_ACQUISITION_SHA",hashlib.sha256(data).hexdigest(),flush=True)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--dbc", type=Path, default=Path("data/raw/dbc"))
    p.add_argument("--world", type=Path, default=Path("data/raw/world/selected.json"))
    p.add_argument("--sql", type=Path, default=Path("data/raw/world") / TDB_SQL)
    p.add_argument('--out',type=Path)
    args = p.parse_args()
    audit(args.dbc,args.world,args.sql,args.out)

if __name__ == "__main__":
    main()
