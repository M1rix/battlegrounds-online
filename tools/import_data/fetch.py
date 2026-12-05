"""Fetch only selected DBC files to local ignored storage."""
import argparse
from pathlib import Path
from urllib.request import urlopen
from urllib.error import URLError
import time
from .schema import DBC_REPO, DBC_COMMIT, FIELDS

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for table in sorted(FIELDS):
        url = f"https://raw.githubusercontent.com/{DBC_REPO}/{DBC_COMMIT}/dbc/{table}.dbc"
        for attempt in range(3):
            try:
                with urlopen(url, timeout=60) as response:
                    data = response.read(128 * 1024 * 1024 + 1)
                break
            except (URLError, TimeoutError):
                if attempt == 2:
                    raise
                time.sleep(2 ** attempt)
        if len(data) > 128 * 1024 * 1024 or not data.startswith(b"WDBC"):
            raise ValueError(f"Unexpected input: {table}")
        (args.out / f"{table}.dbc").write_bytes(data)
        print("M01_FETCH", table, len(data), flush=True)

if __name__ == "__main__":
    main()
