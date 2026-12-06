"""Explicit local M05 test server, never a production combat switch."""
import argparse
import hashlib
import os
import shutil
import subprocess
import sys
from start_lobby import ROOT, COMPOSE, configuration, require_catalog, resolve_godot

def main():
    parser=argparse.ArgumentParser(description="Isolated 1v1 M05 test with m05test_ accounts; no persistent training.")
    parser.add_argument("--godot",default=os.environ.get("GODOT"))
    parser.add_argument("--persisted-only",action="store_true",help="Use only persisted learned spells in the isolated test match.")
    parser.add_argument("--cannibalize",action="store_true",help="Use Cannibalize in Undead racial slot for isolated testing.")
    args=parser.parse_args()
    try:
        if not shutil.which("docker"):
            raise ValueError("Start Docker Desktop with Compose.")
        godot=resolve_godot(args.godot)
        version=subprocess.check_output([godot,"--version"],text=True,timeout=15).strip()
        if not version.startswith("4.3.stable"):
            raise ValueError("Use pinned Godot 4.3-stable.")
        require_catalog(ROOT)
        health=ROOT/"data/generated/server/health_coefficients.json"
        if not health.is_file() or hashlib.sha256(health.read_bytes()).hexdigest()!="6a35c99dc71aec0cee00a6358555edbb96e0dc48b035d5bdcae16275f2af51c6":
            raise ValueError("M05 health coefficients missing or invalid. Run setup-data.bat.")
        utility=ROOT/"data/generated/server/utility_audit.json"
        if not utility.is_file() or hashlib.sha256(utility.read_bytes()).hexdigest()!="6e4b58e1c9fdfb4dfd9521bed05c4f475fae4f95d08906386df53b53dcfd3a7d":
            raise ValueError("M05 utility source missing or invalid. Run setup-data.bat.")
        env={**os.environ,**configuration(),"M05_ACTIVE_TEST":"1","M05_PERSISTED_TEST":"1" if args.persisted_only else "0","M05_CANNIBALIZE_TEST":"1" if args.cannibalize else "0"}
        subprocess.run(COMPOSE+["up","-d","--build","--wait"],cwd=ROOT,env=env,check=True)
        print("M05 TEST ONLY: stop any existing lobby; use two m05test_ accounts, 1v1 CTF.",flush=True)
        return subprocess.call([godot,"--headless","--path",str(ROOT),"--script","res://tests/m05_active_server.gd"],cwd=ROOT,env=env)
    except KeyboardInterrupt:
        return 0
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        print("M05_TEST_START_FAILED:",exc,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())
