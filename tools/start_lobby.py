"""Windows/native development composition root. No secrets printed or committed."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = ROOT / ".env.m02"
COMPOSE = ["docker", "compose", "--env-file", str(ENV_FILE), "-f", str(ROOT/"deploy/compose.m02.yml")]

def configuration():
    if not ENV_FILE.exists():
        values = {"M02_DB_PASSWORD":secrets.token_hex(24),"LOBBY_ADAPTER_TOKEN":secrets.token_hex(32)}
        fd = os.open(ENV_FILE, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd,"w",encoding="ascii") as file:
            for key,value in values.items():
                file.write(f"{key}={value}\n")
    values = dict(line.strip().split("=",1) for line in ENV_FILE.read_text(encoding="ascii").splitlines() if line.strip())
    if not all(len(values.get(k,""))>=32 and values[k].isalnum() for k in ("M02_DB_PASSWORD","LOBBY_ADAPTER_TOKEN")):
        raise ValueError("Invalid .env.m02; retain existing DB password for existing volume")
    return values

GT_SHA = '9ea7a60c961ac434fc2b0364d471a51f81f94f277fab7b5f2cac166283e5b4b8'
COMBAT_SHA = 'f367640cad549ba81348e1776589b74c7af8d55fad894dabcd1e7f19366a32e4'

def require_catalog(root):
    try:
        server = json.loads((root/"data/generated/server/manifest.json").read_text(encoding="utf-8"))
        client = json.loads((root/"data/generated/client/manifest.json").read_text(encoding="utf-8"))
        if server["source"]["importer_version"] != "1.2.0" or client["source"]["importer_version"] != "1.2.0":
            raise ValueError("stale data")
        if not (root/"data/generated/server/catalog.json").is_file() or not (root/"data/generated/client/catalog.json").is_file():
            raise ValueError("missing data")
        rules=(root/"data/generated/server/combat.json").read_bytes()
        if hashlib.sha256(rules).hexdigest()!=COMBAT_SHA:
            raise ValueError("unverified combat rules")
        gt=(root/"data/generated/server/combat_coefficients.json").read_bytes()
        if hashlib.sha256(gt).hexdigest()!=GT_SHA:
            raise ValueError("unverified GT coefficients")
    except (OSError,ValueError,KeyError,TypeError):
        raise ValueError("Source-only mode requires pinned combat.json, combat_coefficients.json and regenerated client/server catalogs. Run setup-data.bat first.") from None

def resolve_godot(requested=None, root=None):
    """Explicit CLI/env path wins; otherwise prefer the project-pinned engine."""
    root = ROOT if root is None else Path(root)
    if requested:
        candidate = Path(requested)
        if not candidate.is_absolute():
            candidate = root / candidate
        if candidate.is_file():
            return str(candidate.resolve())
        found = shutil.which(requested)
        if found:
            return found
        raise ValueError(f"Godot executable not found: {requested}. Use --godot with the pinned 4.3-stable executable.")
    local = root / ".tools" / "Godot_v4.3-stable_win64_console.exe"
    if local.is_file():
        return str(local.resolve())
    found = shutil.which("godot")
    if found:
        return found
    raise ValueError("Godot 4.3-stable not found in .tools or PATH. Use --godot with its executable path.")

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--godot",default=os.environ.get("GODOT"))
    p.add_argument("--stop",action="store_true")
    args=p.parse_args()
    try:
        if not shutil.which("docker"):
            raise ValueError("Docker Desktop with Compose is required for PostgreSQL; install and start it.")
        if args.stop:
            if ENV_FILE.exists():
                subprocess.run(COMPOSE+["stop"],cwd=ROOT,check=True)
            return 0
        godot=resolve_godot(args.godot)
        print(f"Godot executable: {godot}",flush=True)
        version=subprocess.check_output([godot,"--version"],text=True,timeout=15).strip()
        if not version.startswith("4.3.stable"):
            raise ValueError("Use pinned Godot 4.3-stable, not a different multiplayer engine version.")
        require_catalog(ROOT)
        env={**os.environ,**configuration()}
        subprocess.run(COMPOSE+["up","-d","--build","--wait"],cwd=ROOT,env=env,check=True)
        print("Starting local lobby server at 127.0.0.1:9081. Open project in Godot and press F5.",flush=True)
        return subprocess.call([godot,"--headless","--path",str(ROOT),"--","--lobby-server"],cwd=ROOT,env=env)
    except KeyboardInterrupt:
        return 0
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        print("M02_START_FAILED:",exc,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())
