"""Native acceptance of the real source packs and synthetic regression boundary.
Runs on Windows/Linux, no live database, no modification of game profiles.
Not a substitute for multiplayer or owner acceptance.
"""
import argparse
import os
import re
import subprocess
import sys
from start_lobby import ROOT, require_catalog, resolve_godot

SUITES=(
    ("m02_state","M02_STATE_PASS"),
    ("m03_motor","M03_MOTOR_PASS"),
    ("m04_ctf","M04_CTF_PASS"),
    ("m04_real","SOURCE_POLICY_PASS"),
    ("m05_combat","M05_COMBAT_PASS"),
    ("m05_formulas","M05_FORMULA_PASS"),
    ("m05_source","M05_SOURCE_RUNTIME_PASS"),
    ("m05_channel","M05_CHANNEL_PASS"),
    ("m05_active_registry","M05_ACTIVE_REGISTRY_PASS"),
    ("m05_ui","M05_UI_PASS"),
)

def run(godot,args,marker=None):
    try:
        result=subprocess.run([godot,"--headless","--path",str(ROOT),*args],cwd=ROOT,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                              text=True,encoding="utf-8",errors="replace",timeout=180)
    except subprocess.TimeoutExpired as exc:
        # TimeoutExpired.output can be bytes even with text=True.
        output=exc.output or b""
        print(output.decode("utf-8",errors="replace") if isinstance(output,bytes) else output,flush=True)
        raise
    print(result.stdout,flush=True,end="" if result.stdout.endswith("\n") else "\n")
    if result.returncode!=0 or re.search(r"SCRIPT ERROR|Parse Error|ERROR:",result.stdout):
        raise ValueError("Native check failed: "+" ".join(args))
    if marker and marker not in result.stdout.splitlines():
        raise ValueError("Missing acceptance marker: "+marker)
    return result.stdout

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--godot",default=os.environ.get("GODOT"))
    args=p.parse_args()
    try:
        godot=resolve_godot(args.godot)
        version=subprocess.check_output([godot,"--version"],text=True,timeout=15).strip()
        if not version.startswith("4.3.stable"):
            raise ValueError("Pinned Godot 4.3-stable required")
        require_catalog(ROOT)
        run(godot,["--editor","--import"])
        total=0
        for suite,marker in SUITES:
            output=run(godot,["--script","res://tests/"+suite+".gd"],marker)
            for count,failed in re.findall(r"\b(?:M05_\w+|SOURCE_POLICY)_CHECKS (\d+) failures=(\d+)",output):
                if int(failed):
                    raise ValueError("Failed assertions in "+suite)
                total+=int(count)
        print("M05_NATIVE_ACCEPTANCE_PASS suites="+str(len(SUITES))+" source_and_combat_assertions="+str(total),flush=True)
        return 0
    except (OSError,ValueError,subprocess.SubprocessError) as exc:
        print("M05_NATIVE_ACCEPTANCE_FAILED:",exc,file=sys.stderr)
        return 1

if __name__=="__main__":
    raise SystemExit(main())
