# Battlegrounds Online

Godot 4.3-stable / typed GDScript / Compatibility / Web-first session-based PvP inspired by WotLK 3.3.5a and classic Tanki Online.

M00 and M01 accepted. M02 ACCEPTED (CI + Windows owner 12/12 PASS); see [M02 evidence and status](docs/M02.md). M03 ACCEPTED (CI + Windows owner 13/13 PASS); see [M03 evidence](docs/M03.md). M04 READY. No CTF/combat yet.

## Local Windows development (CMD)

Install pinned [Godot 4.3-stable](https://github.com/godotengine/godot-builds/releases/tag/4.3-stable), Python 3.12, 7-Zip and Docker Desktop with Compose. Start Docker Desktop.

```cmd
setup-data.bat
start-lobby.bat
```

Skip setup-data if a valid real catalog already exists. Wait for M02_SERVER_READY, then open project.godot and press F5. Login/register; for two clients run `godot --path .` in separate CMD windows. If Godot is not in PATH use `start-lobby.bat --godot "D:\Godot\Godot_v4.3-stable_win64_console.exe"`. Ctrl+C stops the native server; `stop-lobby.bat` stops containers without deleting the PostgreSQL volume. Retain .env.m02 (ignored, generated locally); do not share it.

See [M02 runbook](docs/M02.md), [M01 data pipeline](docs/M01.md), [SoT](docs/SOT.md) and [roadmap](docs/ROADMAP.md). No Bash or WSL commands required for local Windows setup. No GitHub Actions Artifacts, no original third-party assets in Git, no public deployment. For the legacy M00 probe use --server and --probe explicitly.

M03: use two accounts (Human/Undead), create 1v1, join, Ready both, room owner clicks Старт арены. WASD, RMB, wheel, Tab/LMB, action bar 1–9, Esc; В лобби exits. Use the same pinned Godot 4.3-stable executable for server and both clients; no engine upgrade.
