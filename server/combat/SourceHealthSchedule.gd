extends RefCounted
## Verified naked Mage level-10 health tick, with explicit food/seating.
## No equipment, talents, healing combat auras, or PvE.
const SHA: String = "6a35c99dc71aec0cee00a6358555edbb96e0dc48b035d5bdcae16275f2af51c6"
const Clock = preload("res://server/combat/SourceManaSchedule.gd")
const Refs = preload("res://server/combat/PvpCombatReferences.gd")
const Consumption = preload("res://server/combat/SourceConsumption.gd")
var _ratios: Dictionary = {}
var _last_tick: int = 0
var _start_tick: int = 0

func load_pinned(tick: int) -> Error:
	_ratios.clear()
	if tick<0:
		return ERR_INVALID_PARAMETER
	var file: FileAccess = FileAccess.open("res://data/generated/server/health_coefficients.json",FileAccess.READ)
	if file==null or file.get_length()>4096:
		return ERR_FILE_NOT_FOUND
	var raw: PackedByteArray=file.get_buffer(file.get_length())
	var hash: HashingContext=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if hash.finish().hex_encode()!=SHA:
		return ERR_FILE_CORRUPT
	var data: Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary or data.get("schema")!=1 or data.get("class_id")!=8 or data.get("level")!=10:
		return ERR_INVALID_DATA
	_ratios=data["coefficients"].duplicate(true)
	_start_tick=tick
	_last_tick=tick
	return OK

# Player.cpp:5435ff OCTRegenHPPerSpirit, 2177ff RegenerateHealth;
# worldserver.conf.dist Rate.Health=1 and level 10 below level 15.
func normal_amount(spirit: int,food: int=0,seated: bool=false) -> int:
	if _ratios.is_empty() or spirit<0:
		return 0
	var base: int=mini(spirit,50)
	var regen: float=float(base)*float(_ratios["gtOCTRegenHP"])+float(spirit-base)*float(_ratios["gtRegenHPPerSpt"])
	var amount: float=regen*(2.066-10.0*0.066)+float(food)*0.4
	return floori(amount*(1.5 if seated else 1.0))

# Match clock is 30 Hz. The authoritative match steps every tick.
# Skipped test ticks do not retroactively heal against current state.
func advance(players: Dictionary,refs: Refs,tick: int) -> void:
	if _ratios.is_empty() or tick<=_last_tick:
		return
	_last_tick=tick
	var now: int=Clock.tick_ms(tick)
	refs.advance(now)
	if (tick-_start_tick)%60!=0:
		return
	for key: Variant in players:
		var p: Dictionary=players[key]
		if int(p["hp"])<=0 or int(p["peer"])==0 or not p.has("source_stats"):
			continue
		var cc = p["source_control"]
		cc.advance(now)
		var amount: int=0
		if cc.disoriented():
			amount=floori(float(p["max_hp"])/3.0)
		elif not refs.in_combat(str(key),now):
			amount=normal_amount(int(p["source_stats"]["spirit"]),Consumption.amount(p,"food",tick),bool(p.get("source_seated",false)))
		p["hp"]=mini(int(p["max_hp"]),int(p["hp"])+amount)
