"""Verify initial reputation pricing and actual city Mage trainer bindings."""
from pathlib import Path
from urllib.request import urlopen
from .schema import DBC_COMMIT,DBC_REPO
from .combat_coefficients import blob_sha
from .wdbc import WDBC,DataError
from server.persistence.trainer_rules import price_for_reputation,CITY_NPCS
import json

BLOBS={"Faction":(57,"f117c0fc623f8715ce1bf8f2c70c7df16d61d8c3"),
       "FactionTemplate":(14,"db76b44d96e5453e9ce90abe625dd972f76da1a2")}

def table(name):
    fields,expected=BLOBS[name]
    path=Path("data/raw/dbc")/(name+".dbc")
    if path.is_file() and blob_sha(path.read_bytes())==expected:
        raw=path.read_bytes()
    else:
        with urlopen(f"https://raw.githubusercontent.com/{DBC_REPO}/{DBC_COMMIT}/dbc/{name}.dbc",timeout=45) as response:
            raw=response.read(1024*1024+1)
        if len(raw)>1024*1024 or blob_sha(raw)!=expected:
            raise DataError("Trainer faction DBC hash mismatch")
        temp=path.with_suffix(".tmp")
        temp.write_bytes(raw)
        temp.replace(path)
    return WDBC(raw,fields,name)

def base_reputation(row,race,cls=8):
    # ReputationMgr::GetBaseReputation: first matching slot.
    for i in range(4):
        rm,cm=row.u(2+i),row.u(6+i)
        if ((rm & (1<<(race-1))) or (rm==0 and cm!=0)) and ((cm & (1<<(cls-1))) or cm==0):
            return row.i(10+i)
    return 0

def audit(query):
    factions,templates=table("Faction"),table("FactionTemplate")
    sql="""SELECT DISTINCT c.entry,c.name,c.faction,t.TrainerId
        FROM creature_template c JOIN creature_default_trainer t ON c.entry=t.CreatureId
        WHERE t.TrainerId=16 AND c.npcflag & 16
        AND EXISTS(SELECT 1 FROM creature s WHERE s.id=c.entry) ORDER BY c.entry"""
    rows=[line.split("\t") for line in query(sql).decode("utf-8").splitlines()]
    result={}
    for race,fid in ((1,72),(5,68)):
        rep=base_reputation(factions.require(fid),race)
        if rep!=4000:
            raise DataError("Unexpected city starting reputation")
        candidates=[]
        for entry,name,template,trainer in rows:
            ft=templates.require(int(template))
            if ft.u(1)!=fid or ft.u(5)&(2 if race==1 else 4):
                continue
            candidates.append({"npc_id":int(entry),"name":name,"faction_template":int(template),"faction_id":fid,
                "trainer_id":int(trainer),"base_reputation":rep,"price_100_copper":price_for_reputation(100,rep)})
        if not candidates:
            raise DataError("No spawned verified city Mage trainer for race "+str(race))
        if CITY_NPCS[race] not in candidates:
            raise DataError("Pinned city trainer mapping missing")
        result[str(race)]=candidates
    print("M05_CITY_TRAINER_NPCS",json.dumps(result,sort_keys=True),flush=True)
    return result
