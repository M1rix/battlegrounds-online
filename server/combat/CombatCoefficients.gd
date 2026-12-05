extends RefCounted
const SHA: String = "9ea7a60c961ac434fc2b0364d471a51f81f94f277fab7b5f2cac166283e5b4b8"
var values: Dictionary = {}

func load_pinned() -> Error:
	values.clear()
	var file: FileAccess = FileAccess.open("res://data/generated/server/combat_coefficients.json",FileAccess.READ)
	if file==null or file.get_length()>4096:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("class_id")!=8 or data.get("level")!=10:
		return ERR_INVALID_DATA
	values = data["coefficients"].duplicate(true)
	return OK

func spell_crit_pct(intellect: int) -> float:
	# Player::GetSpellCritFromIntellect, no rating/aura/talent modifiers.
	assert(not values.is_empty())
	return (float(values["gtChanceToSpellCritBase"])+float(intellect)*float(values["gtChanceToSpellCrit"]))*100.0

func spirit_mana_per_second(intellect: int, spirit: int) -> float:
	# Player::OCTRegenMPPerSpirit and StatSystem.cpp::UpdateManaRegen.
	assert(not values.is_empty())
	return sqrt(float(intellect))*float(spirit)*float(values["gtRegenMPPerSpt"])
