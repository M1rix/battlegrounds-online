"""Import positional game-table floats; unlike ordinary DBC, rows have no ID field."""
import argparse
import hashlib
import math
import struct
from pathlib import Path
from urllib.request import urlopen
from concurrent.futures import ThreadPoolExecutor
from .schema import DBC_COMMIT, DBC_REPO, CLASS_ID
from .pipeline import canonical
from .wdbc import DataError

LEVEL = 10
TABLES = {
    "gtChanceToSpellCritBase": (11, CLASS_ID-1, "45c99808444a59c817fb11c2750fbbae2d4b7395"),
    "gtChanceToSpellCrit": (1100, (CLASS_ID-1)*100+LEVEL-1, "e2279c2b404e1d687c18a99f2f2051ff9e0ab4bb"),
    "gtRegenMPPerSpt": (1100, (CLASS_ID-1)*100+LEVEL-1, "16e8de0cd9a014093e1f881b763c4e56a55458e5"),
}
EXPECTED_SHA = "9ea7a60c961ac434fc2b0364d471a51f81f94f277fab7b5f2cac166283e5b4b8"

def blob_sha(raw):
    return hashlib.sha1(b"blob "+str(len(raw)).encode("ascii")+b"\0"+raw).hexdigest()

def read_ratio(raw, count, index, expected):
    if blob_sha(raw)!=expected:
        raise DataError("GT blob hash mismatch")
    if len(raw)<20:
        raise DataError("GT truncated header")
    if struct.unpack_from("<4s4I",raw)!=(b"WDBC",count,1,4,1) or len(raw)!=21+count*4 or raw[-1]!=0:
        raise DataError("GT invalid positional schema")
    if not 0<=index<count:
        raise DataError("GT index out of range")
    value=struct.unpack_from("<f",raw,20+index*4)[0]
    if not math.isfinite(value):
        raise DataError("GT nonfinite")
    return value

def fetch_one(name,root,tables=TABLES):
    count,index,expected=tables[name]
    path=root/(name+".dbc")
    if path.exists() and blob_sha(path.read_bytes())==expected:
        raw=path.read_bytes()
    else:
        url=f"https://raw.githubusercontent.com/{DBC_REPO}/{DBC_COMMIT}/dbc/{name}.dbc"
        with urlopen(url,timeout=45) as response:
            raw=response.read(65537)
        if len(raw)>65536:
            raise DataError("GT file too large")
        read_ratio(raw,count,index,expected)
        temp=path.with_suffix(".tmp")
        temp.write_bytes(raw)
        temp.replace(path)
    return name,read_ratio(raw,count,index,expected)

def generate(root,out):
    root.mkdir(parents=True,exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        values=dict(pool.map(lambda name:fetch_one(name,root),TABLES))
    data=canonical({"schema":1,"class_id":CLASS_ID,"level":LEVEL,"dbc_commit":DBC_COMMIT,
                    "coefficients":values,"source_blobs":{k:v[2] for k,v in TABLES.items()}})
    actual=hashlib.sha256(data).hexdigest()
    if actual!=EXPECTED_SHA:
        raise DataError("GT catalog golden mismatch")
    out.parent.mkdir(parents=True,exist_ok=True)
    temp=out.with_suffix(".tmp")
    temp.write_bytes(data)
    temp.replace(out)
    print("M05_GT_SHA_PASS",actual,flush=True)

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("--out",required=True,type=Path)
    args=parser.parse_args()
    generate(Path("data/raw/dbc"),args.out)

if __name__=="__main__":
    main()
