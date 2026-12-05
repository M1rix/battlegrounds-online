"""Verify the inspected 62 added world SQL blobs, never execute the SQL.

The list is the world/3.3.5 delta in GitHub compare TDB_COMMIT..CORE_COMMIT
(127 commits, 292 changed paths); all 62 files fetched and reviewed.
This is not a general SQL updater or proof of full core database parity.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import urlopen
import re
import time
from .schema import CORE_COMMIT
from .combat_coefficients import blob_sha
from .wdbc import DataError

TOUCHED = {
    "2021_08_15_01_world.sql",
    "2021_08_19_01_world.sql",
    "2021_08_19_03_world.sql",
    "2021_08_22_00_world.sql",
    "2021_08_24_01_world.sql",
    "2021_08_29_03_world_335.sql",
    "2021_09_09_10_world.sql",
    "2021_09_11_00_world.sql",
    "2021_09_19_00_world.sql",
    "2021_09_26_03_world.sql",
}
PATTERN=re.compile(r"\b(?:spell_\w+|player_(?:class)?levelstats|trainer_spell|playercreateinfo\w*)\b",re.I)

def inspect(entry):
    name,expected=entry
    if not re.fullmatch(r"2021_\d\d_\d\d_\d\d_world(?:_335)?\.sql",name):
        raise DataError("Unexpected SQL path")
    url=f"https://raw.githubusercontent.com/TrinityCore/TrinityCore/{CORE_COMMIT}/sql/updates/world/3.3.5/{name}"
    for attempt in range(3):
        try:
            with urlopen(url,timeout=30) as response:
                data=response.read(16*1024*1024+1)
            break
        except (OSError,TimeoutError):
            if attempt==2:
                raise
            time.sleep(2**attempt)
    if len(data)>16*1024*1024 or blob_sha(data)!=expected:
        raise DataError("SQL update blob mismatch "+name)
    return name,bool(PATTERN.search(data.decode("utf-8")))

def main():
    manifest=Path(__file__).with_name("world_updates.sha1")
    entries=[line.split() for line in manifest.read_text(encoding="ascii").splitlines() if line]
    if len(entries)!=62 or len({x[0] for x in entries})!=62:
        raise DataError("SQL update manifest incomplete")
    with ThreadPoolExecutor(max_workers=6) as pool:
        touched={name for name,relevant in pool.map(inspect,entries) if relevant}
    if touched!=TOUCHED:
        raise DataError("SQL update classification changed: "+repr(touched^TOUCHED))
    print("M05_SQL_UPDATE_BLOBS_PASS",len(entries),"reviewed_mentions",len(touched))

if __name__=="__main__":
    main()
