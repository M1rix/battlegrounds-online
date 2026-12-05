"""Verify pinned world SQL schema, not populated world data."""
from urllib.request import urlopen
import hashlib
import re
from .schema import CORE_COMMIT

def main():
    url=f"https://raw.githubusercontent.com/TrinityCore/TrinityCore/{CORE_COMMIT}/sql/base/dev/world_database.sql"
    with urlopen(url,timeout=60) as response:
        data=response.read(32*1024*1024)
    ddl=data.decode("utf-8")
    tables=("item_template","item_template_locale","spell_ranks","spell_proc","spell_script_names","playercreateinfo","battleground_template")
    for table in tables:
        if not re.search(r"CREATE TABLE `"+table+r"`",ddl):
            raise ValueError(f"Missing historical table {table}")
    match=re.search(r"CREATE TABLE `item_template` \((.*?)\n\)",ddl,re.S)
    if not match:
        raise ValueError("Missing item schema")
    for col in ("entry","displayid","InventoryType","StatsCount","stat_type1","stat_value1","socketColor_1","socketBonus","GemProperties","VerifiedBuild"):
        if f"`{col}`" not in match.group(1):
            raise ValueError(f"Missing column {col}")
    print("M01_SQL_SCHEMA_PASS",CORE_COMMIT,hashlib.sha256(data).hexdigest(),",".join(tables))
    print("M01_SQL_SCHEMA_NOTE: base snapshot rows checked separately; subsequent updates not applied")

if __name__=="__main__":
    main()
