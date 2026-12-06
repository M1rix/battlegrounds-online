"""Pinned positional health regeneration coefficients, separate from mana pack."""
import argparse
import hashlib
from pathlib import Path
from .combat_coefficients import fetch_one, LEVEL
from .schema import CLASS_ID, DBC_COMMIT
from .pipeline import canonical
from .wdbc import DataError

TABLES = {
    "gtOCTRegenHP": (1100, (CLASS_ID-1)*100+LEVEL-1, "fce2acf77d853c8e95c30d1856aa0e754b298e9c"),
    "gtRegenHPPerSpt": (1100, (CLASS_ID-1)*100+LEVEL-1, "9a841782ee1c260fa9d8625182c6d2a6d3246aba"),
}
EXPECTED_SHA = "6a35c99dc71aec0cee00a6358555edbb96e0dc48b035d5bdcae16275f2af51c6"

def generate(root,out):
    root.mkdir(parents=True,exist_ok=True)
    values=dict(fetch_one(name,root,TABLES) for name in TABLES)
    data=canonical({"schema":1,"class_id":CLASS_ID,"level":LEVEL,"dbc_commit":DBC_COMMIT,
                    "coefficients":values,"source_blobs":{k:v[2] for k,v in TABLES.items()}})
    if hashlib.sha256(data).hexdigest()!=EXPECTED_SHA:
        raise DataError("Health GT catalog golden mismatch")
    out.parent.mkdir(parents=True,exist_ok=True)
    temp=out.with_suffix(".tmp")
    temp.write_bytes(data)
    temp.replace(out)
    print("M05_HEALTH_GT_SHA_PASS",EXPECTED_SHA,flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--out",required=True,type=Path)
    generate(Path("data/raw/dbc"),parser.parse_args().out)
