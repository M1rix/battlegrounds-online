"""Cross-platform pinned TDB download and binary-safe extraction."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import time
from urllib.request import Request, urlopen
from urllib.error import URLError
from .schema import TDB_RELEASE, TDB_SQL
from . import world_rows
from .wdbc import DataError

ARCHIVE = TDB_SQL.removesuffix(".sql") + ".7z"
ARCHIVE_SHA = "8301352dcf57d1ac37a2c55fb5e0084874657163674ac5c2bb4d3fc1c72f867b"
SQL_SHA = "a87542ab88196c778e0e9ebf88909be2d6d252c4c4466dc9be68db5e683858ef"
URL = f"https://github.com/TrinityCore/TrinityCore/releases/download/{TDB_RELEASE}/{ARCHIVE}"
MAX_ARCHIVE_BYTES = 128 * 1024 * 1024

def sha256(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest() if hasattr(hashlib, "file_digest") else _stream_digest(stream)

def _stream_digest(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        h.update(chunk)
    return h.hexdigest()

def valid(path, expected):
    return path.is_file() and sha256(path) == expected

def find_7zip(explicit=None):
    if explicit:
        found = shutil.which(explicit)
        if found:
            return found
        if Path(explicit).is_file():
            return str(Path(explicit).resolve())
        raise DataError(f"7-Zip executable not found: {explicit}")
    for name in ("7z", "7zz", "7za"):
        found = shutil.which(name)
        if found:
            return found
    for env in ("ProgramW6432", "ProgramFiles", "ProgramFiles(x86)"):
        base = os.environ.get(env)
        if base:
            candidate = Path(base) / "7-Zip" / "7z.exe"
            if candidate.is_file():
                return str(candidate.resolve())
    raise DataError("7-Zip not found. Windows: winget install -e --id 7zip.7zip. "
                    "Linux: install 7zip/p7zip-full. Or pass --7z PATH.")

def download_archive(path):
    tmp = path.with_suffix(path.suffix + ".part")
    for attempt in range(3):
        try:
            request = Request(URL, headers={"User-Agent": "BattlegroundsOnline-DataSetup"})
            with urlopen(request, timeout=90) as response, tmp.open("wb") as stream:
                total = 0
                while chunk := response.read(1024 * 1024):
                    total += len(chunk)
                    if total > MAX_ARCHIVE_BYTES:
                        raise DataError("TDB archive exceeds size limit")
                    stream.write(chunk)
            if not valid(tmp, ARCHIVE_SHA):
                raise DataError("Downloaded TDB archive SHA-256 mismatch")
            tmp.replace(path)
            print("M01_TDB_DOWNLOAD_PASS", total, flush=True)
            return
        except (URLError, TimeoutError, OSError):
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)
        finally:
            tmp.unlink(missing_ok=True)

def ensure_sql(out, executable=None):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    sql = out / TDB_SQL
    if valid(sql, SQL_SHA):
        print("M01_TDB_SQL_CACHE_PASS", SQL_SHA, flush=True)
        return sql
    seven = find_7zip(executable)
    archive = out / ARCHIVE
    if not valid(archive, ARCHIVE_SHA):
        download_archive(archive)
    print("M01_TDB_ARCHIVE_SHA_PASS", ARCHIVE_SHA, flush=True)
    tmp = sql.with_suffix(".sql.part")
    try:
        # Binary file redirection is crucial on Windows; no PowerShell text conversion.
        with tmp.open("wb") as stream:
            subprocess.run([seven, "x", "-so", str(archive.resolve()), TDB_SQL],
                           stdout=stream, check=True, timeout=300)
        if not valid(tmp, SQL_SHA):
            raise DataError("Extracted SQL SHA-256 mismatch")
        tmp.replace(sql)
    finally:
        tmp.unlink(missing_ok=True)
    print("M01_TDB_SQL_SHA_PASS", SQL_SHA, flush=True)
    return sql

def prepare(out, executable=None):
    sql = ensure_sql(out, executable)
    report = world_rows.extract(sql)
    if report["sql_sha256"] != SQL_SHA:
        raise DataError("SQL changed during parsing")
    import json
    output = Path(out) / "selected.json"
    tmp = output.with_suffix(".json.part")
    try:
        tmp.write_bytes(json.dumps(report, sort_keys=True, ensure_ascii=False).encode("utf-8"))
        tmp.replace(output)
    finally:
        tmp.unlink(missing_ok=True)
    print("M01_WORLD_ROWS_PASS", report["release"], report["sql_sha256"],
          {k: len(v) for k, v in sorted(report["tables"].items())}, flush=True)
    bg = report["tables"]["battleground_template"][0]
    print("M01_WSG_SQL", bg["ID"], bg["MinPlayersPerTeam"], bg["MaxPlayersPerTeam"],
          bg["MinLvl"], bg["MaxLvl"], flush=True)
    return output

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=Path("data/raw/world"))
    parser.add_argument("--7z", dest="seven_zip")
    args = parser.parse_args()
    prepare(args.out, args.seven_zip)

if __name__ == "__main__":
    main()
