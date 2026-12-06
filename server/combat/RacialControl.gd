extends RefCounted
## Restricted source-only racial cooldown and immunity data.
## No client grant, item/trinket acquisition, or generic aura dispel.
const SHA: String = "740157fbec34a152a374db033ab62a702c2f59fb3c38ab502dc5d7f58d379047"
const Rules = preload("res://server/combat/SourceRules.gd")
# SharedDefines.h IMMUNE_TO_MOVEMENT_IMPAIRMENT_AND_LOSS_CONTROL_MASK.
const HUMAN_MECHANICS: Array[int] = [1,2,5,7,10,11,12,13,14,17,18,20,23,24,27,30]
var _spells: Dictionary = {}
var _category_ends: Dictionary = {}
var _spell_ends: Dictionary = {}
var _immune_until: int = -1
var _immune_mechanics: Array[int] = []

func load_pinned() -> Error:
	_spells.clear()
	var file: FileAccess = FileAccess.open("res://data/generated/server/spell_triggers.json",FileAccess.READ)
	if file==null or file.get_length()>128*1024:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("updates_applied")!=false:
		return ERR_INVALID_DATA
	var rows: Dictionary = {}
	for row: Dictionary in data["spells"]:
		rows[int(row["id"])]=row
	if not rows.has_all([59752,7744,72752,72757]):
		return ERR_INVALID_DATA
	var next: Dictionary = {}
	for id: int in [59752,7744]:
		var row: Dictionary = rows[id]
		var mechanics: Array[int] = []
		for effect: Dictionary in row["effects"]:
			if int(effect["id"])!=6 or int(effect["aura"])!=77 or int(effect["target"][0])!=1:
				return ERR_INVALID_DATA
			mechanics.append(int(effect["misc"]))
		if (id==59752 and mechanics!=[1]) or (id==7744 and mechanics!=[5,10,1]):
			return ERR_INVALID_DATA
		if (int(row["attributes"][1]) & 0x8000)==0 or int(row["cost"])!=0 or int(row["pct"])!=0 or int(row["gcd"])!=0:
			return ERR_INVALID_DATA
		# spell_generic.cpp registers these exact helper IDs.
		var helper: Dictionary = rows[72752 if id==59752 else 72757]
		if int(helper["category"])==int(row["category"]) or int(helper["category_cooldown"])<=0:
			return ERR_INVALID_DATA
		next[id]={"race":1 if id==59752 else 5,"category":int(row["category"]),
			"category_ticks":Rules.ticks(int(row["category_cooldown"])),"spell_ticks":Rules.ticks(int(row["cooldown"])),
			"helper_category":int(helper["category"]),"helper_ticks":Rules.ticks(int(helper["category_cooldown"])),
			"duration_ticks":Rules.ticks(int(row["duration"][0])),"mechanics":HUMAN_MECHANICS.duplicate() if id==59752 else mechanics}
	_spells=next
	return OK

func activate(id: int,race: int,tick: int) -> String:
	if tick<0 or not _spells.has(id):
		return "SOURCE_NOT_VERIFIED"
	var row: Dictionary = _spells[id]
	if int(row["race"])!=race:
		return "WRONG_RACE"
	if tick<cooldown_end(id):
		return "COOLDOWN"
	_spell_ends[id]=tick+int(row["spell_ticks"])
	_start_category(int(row["category"]),tick+int(row["category_ticks"]))
	_start_category(int(row["helper_category"]),tick+int(row["helper_ticks"]))
	_immune_until=tick+int(row["duration_ticks"])
	_immune_mechanics.assign(row["mechanics"])
	return "OK"

func _start_category(category: int,end: int) -> void:
	_category_ends[category]=maxi(int(_category_ends.get(category,0)),end)

func cooldown_end(id: int) -> int:
	if not _spells.has(id):
		return 0
	return maxi(int(_spell_ends.get(id,0)),category_end(int(_spells[id]["category"])))

func category_end(category: int) -> int:
	return int(_category_ends.get(category,0))

func immune_to(mechanic: int,tick: int) -> bool:
	return tick<_immune_until and mechanic in _immune_mechanics

func clear_immunity() -> void:
	_immune_until=-1
	_immune_mechanics.clear()

# Pinned DBC EffectMechanic fields 83..85 and spell Mechanic field 3.
# Whole-aura removal follows Unit::RemoveAurasWithMechanic; effect-only
# immunity on fresh Frostbolt is handled independently of its damage.
static func mechanics_for_spell(id: int) -> Array[int]:
	match id:
		116,205: return [11]
		6136: return [11,8]
		118: return [17]
		122: return [7]
	return []

# Unit::IsImmunedToSpell checks the spell's own mechanic before individual
# effects. For the audited subset, 118 and 6136 have a nonzero spell
# mechanic. Frostbolt/Nova only have an effect mechanic; damage survives.
func blocks_whole_spell(id: int,tick: int) -> bool:
	match id:
		118: return immune_to(17,tick)
		6136: return immune_to(11,tick)
	return false

# Preserve nonimmune effects on newly applied spells. Existing aura removal
# is intentionally whole-aura and is handled by immune_to_spell below.
func filter_fresh_spell(id: int,spell: Dictionary,tick: int) -> Dictionary:
	if blocks_whole_spell(id,tick):
		return {}
	var remaining: Dictionary=spell.duplicate(true)
	var effects: Array[Dictionary]=[]
	for effect: Dictionary in spell["effects"]:
		if id in [116,205] and int(effect["aura"])==33 and immune_to(11,tick):
			continue
		if id==122 and int(effect["aura"])==26 and immune_to(7,tick):
			continue
		effects.append(effect)
	remaining["effects"]=effects
	return remaining

func immune_to_spell(id: int,tick: int) -> bool:
	for mechanic: int in mechanics_for_spell(id):
		if immune_to(mechanic,tick):
			return true
	return false
