"""Normalize allowlisted records, never execute a spell or fabricate item stats."""
import argparse
import hashlib
import json
from pathlib import Path
from .schema import (FIELDS, CLASS_ID, RACE_IDS, SPELL_IDS, ITEM_IDS, SCHEMA_VERSION,
                     DBC_COMMIT, CORE_COMMIT, BUILD, LOCALE, BUILD_SENTINELS)
from .wdbc import WDBC, DataError

def canonical(value):
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode("utf-8")

def digest(data):
    return hashlib.sha256(data).hexdigest()

def write_pack(root, catalog, source, kind):
    root.mkdir(parents=True, exist_ok=True)
    content = canonical(catalog)
    manifest = {"schema_version": SCHEMA_VERSION, "content_version": digest(content),
                "kind": kind, "source": source, "files": {"catalog.json": digest(content)}}
    (root / "catalog.json").write_bytes(content)
    (root / "manifest.json").write_bytes(canonical(manifest))
    return manifest

def normalize(t, world=None):
    def ref(table, key):
        return t[table].optional(key)
    def spell(key):
        r = t["Spell"].require(key)
        cast = ref("SpellCastTimes", r.u(28))
        ran = ref("SpellRange", r.u(46))
        dur = ref("SpellDuration", r.u(40))
        ref("SpellIcon", r.u(133))
        for col in (131, 132):
            ref("SpellVisual", r.u(col))
        effects = []
        for i in range(3):
            if not r.u(71+i):
                continue
            radius = ref("SpellRadius", r.u(92+i))
            ref("Spell", r.u(116+i))
            effects.append({"index":i,"effect_id":r.u(71+i),"base_points_raw":r.i(80+i),
                            "die_sides":r.i(74+i),"target_a":r.u(86+i),"target_b":r.u(89+i),
                            "aura_id":r.u(95+i),"period_ms":r.u(98+i),
                            "radius_yards":radius.f(1) if radius else 0,
                            "trigger_spell_id":r.u(116+i)})
        return {"id":key,"name":r.s(136),"rank":r.s(153),"spell_level":r.u(39),
                "power_type":r.i(41),"cost_raw":r.u(42),"mana_cost_pct":r.u(204),"cost_per_level_raw":r.u(43),"cast_ms_base":cast.i(1) if cast else 0,
                "cooldown_ms":r.u(29),"category_cooldown_ms":r.u(30),
                "gcd_ms_base":r.u(206),"gcd_category":r.u(205),
                "range_min_hostile_yards":ran.f(1) if ran else 0,
                "range_max_hostile_yards":ran.f(3) if ran else 0,
                "range_min_friendly_yards":ran.f(2) if ran else 0,
                "range_max_friendly_yards":ran.f(4) if ran else 0,
                "duration_ms_base":dur.i(1) if dur else 0,"school_mask":r.u(225),
                "icon_id":r.u(133),"visual_ids":[r.u(131),r.u(132)],"effects":effects,
                "executable":False}
    def item(key):
        r = t["Item"].require(key)
        ref("ItemDisplayInfo",r.u(5))
        result={"id":key,"class_id":r.u(1),"subclass_id":r.u(2),"display_id":r.u(5),
                "inventory_type":r.u(6),"stats_status":"requires_world_sql","equippable":False}
        if world:
            matches=[x for x in world["tables"]["item_template"] if x["entry"]==key]
            if len(matches)!=1:
                raise DataError("Missing/duplicate SQL item")
            sql=matches[0]
            for field,col in (("class",1),("subclass",2),("displayid",5),("InventoryType",6)):
                if sql[field]!=r.u(col):
                    raise DataError(f"Item {key} SQL/DBC mismatch: {field}")
            count=sql["StatsCount"]
            if not isinstance(count,int) or not 0<=count<=10:
                raise DataError("Bad item stat count")
            for i in range(1,6):
                if sql[f"spellid_{i}"]>0:
                    t["Spell"].require(sql[f"spellid_{i}"])
            ref("SpellItemEnchantment",sql["socketBonus"])
            ref("GemProperties",sql["GemProperties"])
            result.update(name=sql["name"],required_level=sql["RequiredLevel"],
                          stats_status="tdb_base_snapshot",
                          stats=[{"type":sql[f"stat_type{i}"],"value":sql[f"stat_value{i}"]} for i in range(1,count+1)],
                          armor=sql["armor"],damage_min=sql["dmg_min1"],damage_max=sql["dmg_max1"],
                          delay_ms=sql["delay"],socket_colors=[sql[f"socketColor_{i}"] for i in range(1,4)],
                          socket_bonus_id=sql["socketBonus"],gem_properties_id=sql["GemProperties"],
                          allowable_class_mask=sql["AllowableClass"],allowable_race_mask=sql["AllowableRace"],
                          verified_build_raw=sql["VerifiedBuild"])
        return result
    m = t["Map"].require(489)
    if m.s(1)!="PVPZone03" or m.u(2)!=3:
        raise DataError("Unexpected map 489")
    cl = t["ChrClasses"].require(CLASS_ID)
    races = [{"id":k,"name":t["ChrRaces"].require(k).s(14)} for k in RACE_IDS]
    tabs = [{"id":k,"name":r.s(1),"class_mask":r.u(20)} for k,r in sorted(t["TalentTab"].rows.items()) if r.u(20)&(1<<(CLASS_ID-1))]
    tab_ids = {r["id"] for r in tabs}
    talents=[]
    for k,r in sorted(t["Talent"].rows.items()):
        if r.u(1) not in tab_ids:
            continue
        ranks=[r.u(i) for i in range(4,9) if r.u(i)]
        for rank in ranks:
            t["Spell"].require(rank)
        ref("Talent",r.u(13))
        talents.append({"id":k,"tab_id":r.u(1),"tier":r.u(2),"column":r.u(3),
                        "rank_spell_ids":ranks,"prerequisite_talent_id":r.u(13),"prerequisite_rank_raw":r.u(16)})
    areas=[{"id":k,"name":r.s(11)} for k,r in sorted(t["AreaTable"].rows.items()) if r.u(1)==489]
    gems=[]
    for k,r in sorted(t["GemProperties"].rows.items()):
        if r.u(1):
            t["SpellItemEnchantment"].require(r.u(1))
            gems.append({"id":k,"enchant_id":r.u(1),"color_mask":r.u(4)})
            if len(gems)==3:
                break
    enchants=[]
    for k in sorted({g["enchant_id"] for g in gems}):
        r=t["SpellItemEnchantment"].require(k)
        enchants.append({"id":k,"name":r.s(14),"effects":[{"type":r.u(2+i),"points_raw":r.u(5+i),"arg":r.u(11+i)} for i in range(3) if r.u(2+i)],
                         "required_skill_id":r.u(35),"required_skill_rank":r.u(36)})
    if not areas or not talents or not gems:
        raise DataError("Empty required subset")
    return {"maps":[{"id":489,"directory":m.s(1),"name":m.s(5),"areas":areas}],
            "classes":[{"id":CLASS_ID,"name":cl.s(4),"spell_class_set":cl.u(56)}],
            "races":races,"spells":[spell(k) for k in sorted(SPELL_IDS)],
            "items":[item(k) for k in sorted(ITEM_IDS)],"talent_tabs":tabs,
            "talents":talents,"gems":gems,"enchants":enchants}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--dbc",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    p.add_argument("--world",type=Path)
    args=p.parse_args()
    tables,hashes={},{}
    for name,fields in sorted(FIELDS.items()):
        path=args.dbc/(name+".dbc")
        tables[name]=WDBC.load(path,fields)
        hashes[name]=digest(path.read_bytes())
        print("M01_SCHEMA",name,tables[name].fields,len(tables[name].rows),hashes[name],flush=True)
    for table,key in BUILD_SENTINELS.items():
        tables[table].require(key)
    print("M01_BUILD_SENTINELS_PASS",len(BUILD_SENTINELS))
    world=json.loads(args.world.read_text(encoding="utf-8")) if args.world else None
    if world:
        # Fireball/Frost Armor are granted on learning initial class skills, not trainer purchases.
        for spell_id in (133,168):
            for race_id in RACE_IDS:
                abilities=[r for r in tables["SkillLineAbility"].rows.values()
                           if r.u(2)==spell_id and r.u(9)==2 and r.u(8)==0
                           and (r.u(3)==0 or r.u(3)&(1<<(race_id-1)))
                           and (r.u(4)==0 or r.u(4)&(1<<(CLASS_ID-1)))]
                skills={r["skill"] for r in world["tables"]["playercreateinfo_skills"]
                        if (r["raceMask"]==0 or r["raceMask"]&(1<<(race_id-1)))
                        and (r["classMask"]==0 or r["classMask"]&(1<<(CLASS_ID-1)))}
                if not any(a.u(1) in skills and tables["SkillLine"].require(a.u(1)) for a in abilities):
                    raise DataError(f"Missing starting skill for {spell_id}/{race_id}")
        if any(tables["Spell"].require(key).u(39)>10 for key in SPELL_IDS):
            raise DataError("Spell level exceeds candidate scope")
        print("M01_MAGE_SCOPE_PASS: two starting-skill spells, two trainer spells, two races")
    catalog=normalize(tables,world)
    source={"dbc_commit":DBC_COMMIT,"core_commit":CORE_COMMIT,"target_build":BUILD,
            "build_sentinels_pass":True,"exact_client_provenance_verified":False,"locale":LOCALE,"inputs_sha256":hashes,
            "importer_version":"1.2.0","rights_cleared":False,
            "world":{k:v for k,v in world.items() if k!="tables"} if world else None}
    server=write_pack(args.out/"server",catalog,source,"server")
    client=dict(catalog)
    client["spells"]=[{k:v for k,v in s.items() if k not in ("effects","cost_raw","power_type","mana_cost_pct","cost_per_level_raw")} for s in catalog["spells"]]
    client["items"]=[{k:v for k,v in item.items() if k in ("id","name","class_id","subclass_id","display_id","inventory_type","required_level","stats_status","equippable")} for item in catalog["items"]]
    client["enchants"]=[{k:v for k,v in e.items() if k!="effects"} for e in catalog["enchants"]]
    public=write_pack(args.out/"client",client,source,"client")
    for s in catalog["spells"]:
        print("M01_SPELL",s["id"],s["name"],"cast",s["cast_ms_base"],"gcd",s["gcd_ms_base"],"effects",[x["effect_id"] for x in s["effects"]],"mana_pct",s["mana_cost_pct"],"mana_per_level",s["cost_per_level_raw"])
    for item in catalog["items"]:
        print("M01_ITEM",item["id"],item.get("name"),item["stats_status"])
    print("M01_COUNTS",{k:len(v) for k,v in catalog.items()})
    print("M01_MANIFEST",server["content_version"],public["content_version"])

if __name__=="__main__":
    main()
