extends RefCounted
## Real servers may only use pinned source data. Unverified effects fail closed.
const CLIENT_SHA: String = "d423f72a258aefc650211a75e6b18352c80065e2a1a15008bf2e19f31c8cc6dc"
const SERVER_SHA: String = "1ed4b103d3ef000102a19f1c5c2bc248cada4528b1027ca250ccc089105f9582"
const FIXTURE_SHA: String = "99bdacecccf6f2387998d8166324ad4b0ba9c1172180d8c9bbf9df558db4c734"
const SLOT_IDS: Dictionary = {1:116,2:133,3:168,4:2136}
const SourceRules = preload("res://server/combat/SourceRules.gd")
var definitions: Dictionary = {}
var ruleset: String = "UNCONFIGURED"
var source_rules: SourceRules
var source_preview: bool:
	get:
		return ruleset in ["SOURCE_LOCKED","SOURCE_PREVIEW"]

func clear() -> void:
	definitions.clear()
	source_rules = null
	ruleset = "UNCONFIGURED"

func load_real(client_hash: String) -> Error:
	clear()
	if client_hash != CLIENT_SHA:
		return ERR_INVALID_DATA
	var file: FileAccess = FileAccess.open("res://data/generated/server/catalog.json",FileAccess.READ)
	if file == null or file.get_length()>4*1024*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(raw)
	if context.finish().hex_encode()!=SERVER_SHA:
		return ERR_FILE_CORRUPT
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/generated/server/manifest.json"))
	if not manifest is Dictionary or manifest.get("kind")!="server" or manifest.get("content_version")!=SERVER_SHA:
		return ERR_FILE_CORRUPT
	var verified: SourceRules = SourceRules.new()
	var result: Error = verified.load_pinned()
	if result!=OK:
		return result
	source_rules = verified
	definitions = verified.spells.duplicate(true)
	ruleset = "SOURCE_LOCKED"
	print("M05_SOURCE_ONLY_PASS")
	return OK

# Internal isolated golden-test harness. Never selected by LobbyHost.
func load_verified_preview(client_hash: String) -> Error:
	var result: Error = load_real(client_hash)
	if result==OK:
		ruleset = "SOURCE_PREVIEW"
	return result

# Explicit test-only profile extension; no normal lobby or slot mapping grants CC.
func load_cc_preview(client_hash: String) -> Error:
	var result: Error = load_verified_preview(client_hash)
	if result!=OK:
		return result
	definitions.merge(source_rules.cc_spells.duplicate(true))
	return OK

# Internal extended-rank test profile, not a normal mode or slot grant.
func load_rank_preview(client_hash: String) -> Error:
	var result: Error = load_cc_preview(client_hash)
	if result!=OK:
		return result
	var extension = load("res://server/combat/SpellExtension.gd").new()
	result=extension.load_pinned(int(source_rules.profiles[1]["base_mana"]))
	if result!=OK:
		clear()
		return result
	definitions.merge(extension.definitions.duplicate(true))
	return OK

func load_fixture() -> void:
	clear()
	# Synthetic test values: explicit fixture catalog and --dev-fixture only.
	ruleset = "FIXTURE"
	definitions = {
		116: {"name":"Frostbolt","cast":45,"gcd":45,"cooldown":0,"range":25.0,"min_range":0.0,"cost":15,"damage":45},
		133: {"name":"Fireball","cast":45,"gcd":45,"cooldown":0,"range":30.0,"min_range":0.0,"cost":20,"damage":60},
		2136: {"name":"Fire Blast","cast":0,"gcd":45,"cooldown":240,"range":18.0,"min_range":0.0,"cost":25,"damage":55}
	}

func can_execute(spell_id: int) -> bool:
	# No source spell has passed complete combat fidelity and network acceptance yet.
	return ruleset in ["FIXTURE","SOURCE_PREVIEW"] and definitions.has(spell_id) and (spell_id in SLOT_IDS.values() or (ruleset=="SOURCE_PREVIEW" and spell_id in [118,122,143,205,7300,1459]))

func slot_view() -> Dictionary:
	var result: Dictionary = {}
	for slot: Variant in SLOT_IDS:
		var id: int = int(SLOT_IDS[slot])
		if not definitions.has(id):
			continue
		var row: Dictionary = definitions[id]
		result[str(slot)] = {"id":id,"name":str(row["name"]),"enabled":can_execute(id),
			"cost":int(row["cost"]),"cast_ticks":int(row["cast"]),"cooldown_ticks":int(row["cooldown"])}
	return result

func catalog_view() -> Array[Dictionary]:
	# Catalog entries are not proof that the character has trained/learned them.
	var result: Array[Dictionary] = []
	if not source_preview or source_rules==null:
		return result
	for definition: Dictionary in source_rules.audited_catalog:
		var row: Dictionary = definition.duplicate(true)
		row["available"]=false
		row["reason"]="REQUIRES_LEVEL" if int(row["required_level"])>10 else "SOURCE_NOT_VERIFIED"
		result.append(row)
	result.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return int(a["required_level"])<int(b["required_level"]) or (a["required_level"]==b["required_level"] and int(a["id"])<int(b["id"])))
	return result
