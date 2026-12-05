"""Inventory a pinned public Git tree without fetching asset blobs."""
import argparse
import collections
import json
import os
import subprocess
import tempfile
from pathlib import Path, PurePosixPath
from urllib.error import URLError
from urllib.request import Request, urlopen

REPO = "M1rix/TrinityCore-3.3.5-data-multilang"
COMMIT = "b21c94991a28d3fde14f2e73b993fa74492063b7"
PRIMARY = ("Item", "ItemDisplayInfo", "Spell", "SpellIcon", "SpellVisual",
           "SpellItemEnchantment", "Map", "AreaTable")
DEPENDENCIES = ("SpellCastTimes", "SpellRange", "SpellRadius", "SpellDuration",
                "SpellVisualKit", "Talent", "TalentTab", "SkillLine", "SkillLineAbility",
                "GemProperties", "ItemSet", "ChrClasses", "ChrRaces", "CharStartOutfit")

def request(path):
    headers = {"Accept": "application/vnd.github+json",
               "User-Agent": "battlegrounds-data-audit"}
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = "Bearer " + token
    req = Request("https://api.github.com/repos/" + REPO + path, headers=headers)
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

def git_inventory():
    # Filtered fetch retrieves commits/trees, not original DBC or geometry blobs.
    with tempfile.TemporaryDirectory(prefix="bg-data-audit-") as folder:
        def git(*args):
            return subprocess.check_output(["git", "-C", folder, *args], timeout=120)
        git("init", "--quiet")
        git("-c", "protocol.version=2", "fetch", "--quiet", "--no-tags",
            "--depth=1", "--filter=blob:none", "https://github.com/" + REPO + ".git", COMMIT)
        if git("rev-parse", "FETCH_HEAD").decode().strip() != COMMIT:
            raise RuntimeError("Unexpected fetched commit")
        entries = []
        for line in git("ls-tree", "-r", "-z", "FETCH_HEAD").split(b"\x00"):
            if not line:
                continue
            meta, path = line.split(b"\t", 1)
            _, kind, sha = meta.decode().split()
            entries.append({"type": kind, "sha": sha, "path": path.decode("utf-8")})
        return entries

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="artifacts/data-audit.json")
    args = parser.parse_args()
    try:
        commit = request("/git/commits/" + COMMIT)
        if commit["sha"] != COMMIT:
            raise RuntimeError("Unexpected commit")
        tree = request("/git/trees/" + commit["tree"]["sha"] + "?recursive=1")
        if tree.get("truncated", True):
            raise RuntimeError("Incomplete API tree")
        entries = tree["tree"]
        method = "github_tree_api"
    except (URLError, TimeoutError, RuntimeError) as exc:
        print("API inventory unavailable; trying filtered Git:", type(exc).__name__)
        entries = git_inventory()
        method = "filtered_git_tree"
    report = inventory(entries)
    report["method"] = method
    output = Path(args.output)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("M00_DATA_INVENTORY_PASS", report["blob_count"], "blobs")
    for table, result in report["tables"].items():
        print(table, result["status"], len(result["paths"]))

if __name__ == "__main__":
    main()
