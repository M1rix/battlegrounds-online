"""Inventory a pinned public Git tree without fetching asset blobs."""
import argparse
import collections
import json
from pathlib import Path, PurePosixPath
from urllib.request import Request, urlopen

REPO = "M1rix/TrinityCore-3.3.5-data-multilang"
COMMIT = "b21c94991a28d3fde14f2e73b993fa74492063b7"
PRIMARY = ("Item", "ItemDisplayInfo", "Spell", "SpellIcon", "SpellVisual",
           "SpellItemEnchantment", "Map", "AreaTable")
DEPENDENCIES = ("SpellCastTimes", "SpellRange", "SpellRadius", "SpellDuration",
                "SpellVisualKit", "Talent", "TalentTab", "SkillLine", "SkillLineAbility",
                "GemProperties", "ItemSet", "ChrClasses", "ChrRaces", "CharStartOutfit")

def request(path):
    req = Request("https://api.github.com/repos/" + REPO + path,
                  headers={"Accept": "application/vnd.github+json",
                           "User-Agent": "battlegrounds-data-audit"})
    with urlopen(req, timeout=60) as response:
        return json.load(response)

def inventory(entries):
    blobs = sorted((entry for entry in entries if entry["type"] == "blob"),
                   key=lambda entry: entry["path"])
    names = collections.defaultdict(list)
    suffixes = collections.Counter()
    for entry in blobs:
        path = PurePosixPath(entry["path"])
        names[path.stem.casefold()].append(entry["path"])
        suffixes[path.suffix.casefold() or "(none)"] += 1
    tables = {}
    for table in PRIMARY + DEPENDENCIES:
        candidates = [name for name in names[table.casefold()]
                      if PurePosixPath(name).suffix.casefold() in (".dbc", ".json", ".csv", ".sql")]
        tables[table] = {"status": "CANDIDATE" if candidates else "NO_EXACT_BASENAME",
                         "paths": candidates}
    return {"commit": COMMIT, "repository": REPO, "blob_count": len(blobs),
            "suffix_counts": dict(sorted(suffixes.items())),
            "tables": tables,
            "sql_paths": [e["path"] for e in blobs if e["path"].lower().endswith(".sql")],
            "asset_candidates": [e["path"] for e in blobs if PurePosixPath(e["path"]).suffix.lower() in
                                 (".glb", ".gltf", ".adt", ".wmo", ".m2", ".blp")],
            "license_candidates": [e["path"] for e in blobs if PurePosixPath(e["path"]).name.lower().startswith(("license", "copying"))],
            "files": [{"path": e["path"], "sha": e["sha"], "size": e.get("size")} for e in blobs],
            "limitations": "Filename candidates only; no format/build/locale/license or SQL contents verified. Missing exact basename does not prove absence."}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="artifacts/data-audit.json")
    args = parser.parse_args()
    commit = request("/git/commits/" + COMMIT)
    if commit["sha"] != COMMIT:
        raise RuntimeError("Unexpected commit")
    tree = request("/git/trees/" + commit["tree"]["sha"] + "?recursive=1")
    if tree.get("truncated", True):
        raise RuntimeError("Incomplete tree; cannot claim inventory")
    report = inventory(tree["tree"])
    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("M00_DATA_INVENTORY_PASS", report["blob_count"], "blobs")
    for table, result in report["tables"].items():
        print(table, result["status"], len(result["paths"]))

if __name__ == "__main__":
    main()
