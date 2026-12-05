import argparse
import json
from pathlib import Path
from .pipeline import digest
from .wdbc import DataError

# Golden contract for the selected pinned 3.3.5a rows, not combat formulas.
GOLDEN_SPELLS={116:(1500,1500,[6,2,6]),133:(1500,1500,[2,6]),
               168:(0,1500,[6,6]),2136:(0,1500,[2])}

def verify_golden(data,kind):
    if data["maps"][0]["directory"]!="PVPZone03" or len(data["maps"])!=1:
        raise DataError("Unexpected WSG golden")
    if {r["id"] for r in data["classes"]}!={8} or {r["id"] for r in data["races"]}!={1,5}:
        raise DataError("Unexpected mage scope")
    spells={r["id"]:r for r in data["spells"]}
    if set(spells)!=set(GOLDEN_SPELLS):
        raise DataError("Unexpected spell scope")
    for key,(cast,gcd,effects) in GOLDEN_SPELLS.items():
        s=spells[key]
        if (s["cast_ms_base"],s["gcd_ms_base"])!=(cast,gcd):
            raise DataError(f"Golden timing mismatch {key}")
        if kind=="server" and [x["effect_id"] for x in s["effects"]]!=effects:
            raise DataError(f"Unsupported/changed effect sequence {key}")
    if len(data["talent_tabs"])!=3 or len(data["talents"])!=86 or len(data["gems"])!=3 or len(data["enchants"])!=3:
        raise DataError("Unexpected catalog scope")
    if kind=="server":
        for key,pct in {116:6,133:8,168:24,2136:21}.items():
            if spells[key]["mana_cost_pct"]!=pct or spells[key]["cost_raw"]!=0 or spells[key]["cost_per_level_raw"]!=0:
                raise DataError(f"Golden mana cost mismatch {key}")
    item=data["items"][0]
    if len(data["items"])!=1 or item["id"]!=35 or item["name"]!="Bent Staff" or item["stats_status"]!="tdb_base_snapshot" or item["equippable"]:
        raise DataError("Unexpected SQL item golden")
    if kind=="client" and any(k in item for k in ("stats","damage_min","armor","delay_ms")):
        raise DataError("Server item fields leaked")

def verify(root):
    for kind in ("client","server"):
        pack=root/kind
        manifest=json.loads((pack/"manifest.json").read_text(encoding="utf-8"))
        payload=(pack/"catalog.json").read_bytes()
        if manifest["kind"]!=kind or manifest["schema_version"]!=1 or manifest["files"]!={"catalog.json":digest(payload)} or manifest["content_version"]!=digest(payload):
            raise DataError("Manifest mismatch")
        data=json.loads(payload)
        for name,rows in data.items():
            ids=[r["id"] for r in rows]
            if len(ids)!=len(set(ids)):
                raise DataError(f"Duplicate {name}")
        if kind=="client" and any(any(k in s for k in ("effects","cost_raw","mana_cost_pct","cost_per_level_raw")) for s in data["spells"]+data["enchants"]):
            raise DataError("Server effect leaked")
        if data["maps"][0]["id"]!=489 or any(s["executable"] for s in data["spells"]):
            raise DataError("Invalid scope")
        verify_golden(data,kind)
    print("M01_GOLDEN_PASS")
    print("M01_VERIFY_PASS")

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--root",type=Path,required=True)
    verify(p.parse_args().root)
