import argparse
import json
from pathlib import Path
from .pipeline import digest
from .wdbc import DataError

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
        if kind=="client" and any("effects" in s for s in data["spells"]+data["enchants"]):
            raise DataError("Server effect leaked")
        if data["maps"][0]["id"]!=489 or any(s["executable"] for s in data["spells"]):
            raise DataError("Invalid scope")
    print("M01_VERIFY_PASS")

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--root",type=Path,required=True)
    verify(p.parse_args().root)
