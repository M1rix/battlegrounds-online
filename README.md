# Battlegrounds Online

Godot 4.3-stable / GDScript / Compatibility. Browser-first session-based PvP inspired by WotLK 3.3.5a and classic Tanki Online.

**M00 ACCEPTED; M01 DONE (technical data scope)** — transport and rendering spike, not a game. See [SoT](docs/SOT.md), [M00 runbook](docs/M00.md), [data audit](docs/DATA_AUDIT.md).

Open project.godot with Godot 4.3-stable and install matching official export templates. F6/F5 displays a placeholder scene. Native server and automated tests: see runbook. Do not expose the unauthenticated spike to the public internet.

No original third-party data or assets included.

Data pipeline: [M01 runbook](docs/M01.md). Generate locally from pinned inputs; no GitHub Actions Artifacts. Next M02 lobby/profile.

Windows: run `setup-data.bat` from CMD (Python 3.12 and 7-Zip required). Linux: `python -m tools.import_data.setup`. No Bash needed for data preparation.
