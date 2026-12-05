# WoW WotLK 3.3.5a — UI/UX contract
Status: REQUIRED (owner 2026-12-05). Supersedes Tanki Online visual design. M04 functional acceptance retained; visual retrofit separate.

| Surface | Required reference | Current retrofit target |
|---|---|---|
| Login / account | centered fantasy panel, clear focus and realm/session state | original dark/gold frame, account/race/registration/reconnect |
| PvP lobby | PvP window, list/detail, selected rows, character and chat windows | create/join/ready preserved, compact controls, bottom navigation |
| Character | character paper doll, equipment slots, stats and inventory | preview and read-only stats; empty disabled equipment slots until M06 |
| Match | player/target unit frames, HP/Mana, name/level, cast bar, bottom action bar | actual snapshot-driven frames, original icons, GCD, cooldown where data available |
| Map | upper-right minimap with player/flag position | tactical diagram of placeholder arena, not original WSG map art |
| Objective | upper-center score/time/flag status | snapshot-derived |
| Chat | lower-left chat tabs, input focus blocks hotkeys | General/LFG, combat feedback when implemented |
| Result | centered PvP result window, score, player statistics, return | terminal server score, result countdown |
| Future | shop, bags, talents, professions, settings, tooltips | M05–M09 as specified; unavailable features labelled |

Original visuals only: dark stone/metal framing, bronze/gold edging, crimson buttons, green HP, blue mana, gold cast feedback; own vector spell symbols. No Blizzard textures, logos, fonts or UI files imported. Actual portrait rigs, original art, complete bags/talents, optional UX polish and localization remain gaps. All current/future screens must follow this reference; do not claim 1:1 pixel fidelity. Native Windows and Web share the same Godot layout.

Acceptance: login controls clickable; PvP actions and chat usable; unit frames and resource bars reflect server state, target clears on invalidation; minimap follows authoritative player/flags; GCD/cast/cooldown shown only from known data; action hotkeys and mouse targeting unaffected; results visible for both teams; disabled unimplemented content; no parse/runtime errors; regression M00–M04. CI functional evidence and owner visual review recorded separately. No CI Artifacts.

## Implementation retrofit
Shared WowTheme.gd, UnitFrame.gd, ArenaMinimap.gd and original SVG spell icons; login centered panel; PvP windows, selected tabs, state-aware actions, read-only paper doll with locked slots; in-match player/target frames and resource bars, north-oriented minimap, objective score/flag timer, bottom action bar and server-derived cast/GCD/cooldown indicators; general/LFG/combat feedback tabs, focus-safe keyboard input, result dialog with score and own stats. No protected UI resources. CTF snapshot gains optional own cast_start and cooldown_end fields only; no combat rule changes. Combat feedback is a bounded local view of latest server event, not a complete event stream. Faction monograms are temporary portraits; spell icons original approximations; paper doll has no working inventory until M06. Owner visual acceptance pending. Automated checks assert UI values, non-overlapping visible HUD regions and chat keyboard focus in real browser play. CI evidence tracked below.
