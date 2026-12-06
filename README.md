# Battlegrounds Online

Godot 4.3-stable / typed GDScript / Compatibility / Web-first session-based PvP with WoW WotLK 3.3.5a UI/UX.

M00 and M01 accepted. M02 ACCEPTED (CI + Windows owner 12/12 PASS); see [M02 evidence and status](docs/M02.md). M03 ACCEPTED (CI + Windows owner 13/13 PASS); see [M03 evidence](docs/M03.md). M04 ACCEPTED (CI + Windows owner 18/18 PASS); [evidence](docs/M04.md). M05 IN_PROGRESS. Full combat/production release not complete. Owner requires all screens to follow [WoW UI/UX](docs/UI_UX.md).

## Local Windows development (CMD)

Install pinned [Godot 4.3-stable](https://github.com/godotengine/godot-builds/releases/tag/4.3-stable), Python 3.12, 7-Zip and Docker Desktop with Compose. Start Docker Desktop.

```cmd
setup-data.bat
start-lobby.bat
```

M04 requires importer 1.2.0: rerun setup-data.bat once after updating from M03. Later skip only if the new valid catalogs exist. Wait for M02_SERVER_READY, then open project.godot and press F5. Login/register; for two clients run `godot --path .` in separate CMD windows. The launcher automatically prefers the pinned console executable in `.tools` when no explicit override is set. If Godot is installed elsewhere use `start-lobby.bat --godot "D:\Godot\Godot_v4.3-stable_win64_console.exe"`. Ctrl+C stops the native server; `stop-lobby.bat` stops containers without deleting the PostgreSQL volume. Retain .env.m02 (ignored, generated locally); do not share it.

See [M02 runbook](docs/M02.md), [M01 data pipeline](docs/M01.md), [SoT](docs/SOT.md) and [roadmap](docs/ROADMAP.md). No Bash or WSL commands required for local Windows setup. No GitHub Actions Artifacts, no original third-party assets in Git, no public deployment. For the legacy M00 probe use --server and --probe explicitly.

M04: use two accounts (Human/Undead), choose CTF or Practice, create 1v1, join, Ready both, owner clicks Старт арены. WASD, RMB, wheel, Tab/LMB, F flag interaction, P source spellbook, Esc (combat locked in normal runtime; prototype spells only in synthetic CI fixture); В лобби exits. CTF ends at 3 captures or timeout, results then automatic return. Use the same pinned Godot 4.3-stable executable for server and both clients; no engine upgrade.

M05 IN_PROGRESS: see [combat audit and preview](docs/M05.md). Normal lobby now uses SOURCE_LOCKED (source-only stats/metadata; unverified combat disabled), not prototype M04 damage. For the new source preview tests rerun setup-data.bat and use the pinned Godot console commands in M05.md; no Bash required.

REQUIRED source-only policy: [SOURCE_DATA_POLICY.md](docs/SOURCE_DATA_POLICY.md). Rerun setup-data.bat once after updating; old client protocol v4 rejected, update both clients. Real CTF objective-only until verified combat enabled; synthetic M04 regression fixtures not real gameplay.

M05 continuation: rerun `setup-data.bat` to generate pinned GT coefficients; read-only P spellbook shows source metadata. Source-only combat remains locked. See [current evidence and open gates](docs/M05_CONTINUATION.md).
