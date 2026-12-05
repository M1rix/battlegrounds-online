extends RefCounted
## Server-only catalog boundary. DBC metadata is pinned; damage balance is explicitly a prototype.
const CLIENT_SHA: String = "d423f72a258aefc650211a75e6b18352c80065e2a1a15008bf2e19f31c8cc6dc"
const SERVER_SHA: String = "1ed4b103d3ef000102a19f1c5c2bc248cada4528b1027ca250ccc089105f9582"
const BASE_MANA: int = 250
const SLOT_IDS: Dictionary = {1:116,2:133,3:168,4:2136}
const SourceRules = preload("res://server/combat/SourceRules.gd")
const EFFECTS: Dictionary = {116: [6, 2, 6], 133: [2, 6], 2136: [2]}
const DAMAGE: Dictionary = {116: 45, 133: 60, 2136: 55}
var definitions: Dictionary = {}
var source_preview: bool = false
var source_rules: SourceRules

func load_real(client_hash: String) -> Error:
	source_preview = false
	if client_hash != CLIENT_SHA:
		return ERR_INVALID_DATA
	var path: String = "res://data/generated/server/catalog.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(raw)
	var digest: String = context.finish().hex_encode()
	if digest != SERVER_SHA:
		return ERR_FILE_CORRUPT
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/server/manifest.json"))
	if not manifest is Dictionary or manifest.get("kind") != "server" or manifest.get("content_version") != digest:
		return ERR_FILE_CORRUPT
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not parsed is Dictionary or not parsed.get("spells") is Array:
		return ERR_INVALID_DATA
	var next: Dictionary = {}
	for row: Variant in parsed["spells"]:
		var id: int = int(row["id"])
		if not DAMAGE.has(id):
			continue
		var effects: Array = []
		for effect: Variant in row["effects"]:
			effects.append(int(effect["effect_id"]))
		if effects != EFFECTS[id] or int(row["power_type"]) != 0 or int(row["cost_raw"]) < 0:
			return ERR_INVALID_DATA
		if not row.has_all(["mana_cost_pct", "cost_per_level_raw"]) or int(row["cost_per_level_raw"]) != 0:
			return ERR_INVALID_DATA
		var pct: int = int(row["mana_cost_pct"])
		if pct < 0 or pct > 100:
			return ERR_INVALID_DATA
		var cost: int = int(row["cost_raw"]) + ceili(float(BASE_MANA * pct) / 100.0)
		if cost <= 0 or cost > BASE_MANA:
			return ERR_INVALID_DATA
		var range_m: float = float(row["range_max_hostile_yards"]) * 0.9144
		if range_m <= 0 or int(row["gcd_ms_base"]) != 1500:
			return ERR_INVALID_DATA
		next[id] = {"cast": _ticks(int(row["cast_ms_base"])), "gcd": _ticks(int(row["gcd_ms_base"])),
			"cooldown": _ticks(maxi(int(row["cooldown_ms"]), int(row["category_cooldown_ms"]))),
			"range": range_m, "min_range": float(row["range_min_hostile_yards"]) * 0.9144,
			"cost": cost, "mana_pct": pct, "damage": int(DAMAGE[id])}
	if next.size() != 3:
		return ERR_INVALID_DATA
	definitions = next
	print("M04_REAL_SPELLBOOK_PASS")
	return OK

# Explicit preview/test entrypoint; existing CTF stays on M04 until fidelity gates pass.
func load_verified_preview(client_hash: String) -> Error:
	var result: Error = load_real(client_hash)
	if result != OK:
		return result
	var verified: SourceRules = SourceRules.new()
	result = verified.load_pinned()
	if result != OK:
		return result
	source_rules = verified
	definitions = verified.spells.duplicate(true)
	source_preview = true
	return OK

func load_fixture() -> void:
	source_preview = false
	# Authored test balance, never distributed source records. Only explicit fixture server.
	definitions = {
		116: {"cast":45,"gcd":45,"cooldown":0,"range":25.0,"min_range":0.0,"cost":15,"damage":45},
		133: {"cast":45,"gcd":45,"cooldown":0,"range":30.0,"min_range":0.0,"cost":20,"damage":60},
		2136: {"cast":0,"gcd":45,"cooldown":240,"range":18.0,"min_range":0.0,"cost":25,"damage":55}
	}

func _ticks(ms: int) -> int:
	return maxi(0, ceili(float(ms) * 30.0 / 1000.0))
