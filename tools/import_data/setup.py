"""One-command data setup on Windows/Linux; no Godot, Bash, or WSL required."""
import argparse
from pathlib import Path
import subprocess
import sys
from .fetch_world import prepare
from .wdbc import DataError

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--7z", dest="seven_zip", help="Optional path to 7z executable")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    def run(module, *parameters):
        subprocess.run([sys.executable, "-u", "-m", module, *map(str, parameters)],
                       cwd=root, check=True)
    try:
        print("[1/4] Prepare pinned TrinityCore SQL", flush=True)
        world = prepare(root / "data/raw/world", args.seven_zip)
        print("[2/4] Fetch pinned DBC", flush=True)
        run("tools.import_data.fetch", "--out", "data/raw/dbc")
        print("[3/4] Normalize client/server catalogs", flush=True)
        run("tools.import_data.pipeline", "--dbc", "data/raw/dbc", "--world", world,
            "--out", "data/generated")
        print("[4/4] Verify catalog", flush=True)
        run("tools.import_data.verify", "--root", "data/generated")
        run("tools.import_data.combat_audit", "--out", "data/generated/server/combat.json")
        run("tools.import_data.combat_coefficients", "--out", "data/generated/server/combat_coefficients.json")
        run("tools.import_data.health_coefficients", "--out", "data/generated/server/health_coefficients.json")
        run("tools.import_data.acquisition_audit", "--out", "data/generated/server/acquisition.json")
        run("tools.import_data.extension_audit", "--out", "data/generated/server/spell_extension.json")
        run("tools.import_data.trigger_audit", "--out", "data/generated/server/spell_triggers.json")
        run("tools.import_data.utility_audit", "--out", "data/generated/server/utility_audit.json")
        run("tools.import_data.closed_combat_scope")
    except (DataError, OSError, subprocess.SubprocessError) as exc:
        print(f"DATA_SETUP_FAILED: {exc}", file=sys.stderr)
        return 1
    print("M01_SETUP_PASS", flush=True)
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
