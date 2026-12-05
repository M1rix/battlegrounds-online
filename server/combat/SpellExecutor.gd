extends RefCounted
const Book = preload("res://server/match/SpellBook.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
const Cast = preload("res://server/combat/CastController.gd")
const Cooldowns = preload("res://server/combat/CooldownManager.gd")
const Auras = preload("res://server/combat/AuraEngine.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const SourceRules = preload("res://server/combat/SourceRules.gd")
const SourceAura = preload("res://server/combat/SourceAuraState.gd")
var book: Book
var validator: Target
var damage: Callable
var impacts: Array[Dictionary] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _init(spellbook: Book, target_validator: Target, damage_callback: Callable) -> void:
	book = spellbook
	validator = target_validator
	damage = damage_callback
	rng.randomize()

func action(players: Dictionary, key: String, slot: int, tick: int) -> String:
	if not Book.SLOT_IDS.has(slot):
		return "UNSUPPORTED_SPELL" if slot >= 1 and slot <= 9 else "INVALID_ACTION"
	if not players.has(key) or int(players[key]["hp"]) <= 0 or int(players[key]["peer"]) == 0:
		return "NOT_ALIVE"
	var p: Dictionary = players[key]
	var spell_id: int = int(Book.SLOT_IDS[slot])
	if not book.can_execute(spell_id):
		if book.ruleset=="SOURCE_LOCKED" and book.definitions.has(spell_id):
			return "SOURCE_NOT_VERIFIED"
		return "UNSUPPORTED_SPELL"
	var spell: Dictionary = book.definitions[spell_id]
	if not p["cast"].is_empty():
		return "CASTING"
	var status: String = Cooldowns.validate(p, spell_id, tick)
	if status != "OK":
		return status
	if int(p["mana"]) < int(spell["cost"]):
		return "NO_MANA"
	var target: String = key if bool(spell.get("self",false)) else str(p["target"])
	var valid: String = validator.validate(players, key, target, spell)
	if valid != "OK":
		return valid
	Cooldowns.start(p, spell, tick)
	if int(spell["cast"]) > 0:
		Cast.start(p, spell_id, target, int(spell["cast"]), tick)
	else:
		execute(players, key, target, spell_id, tick)
	return "OK"

func execute(players: Dictionary, key: String, target: String, spell_id: int, tick: int) -> void:
	if not book.can_execute(spell_id):
		return
	var p: Dictionary = players[key]
	var spell: Dictionary = book.definitions[spell_id]
	if validator.validate(players, key, target, spell) != "OK" or int(p["mana"]) < int(spell["cost"]):
		p["last_event"] = "CAST_FAILED"
		return
	p["mana"] = int(p["mana"]) - int(spell["cost"])
	Cooldowns.commit(p, spell_id, spell, tick)
	if book.source_preview:
		var speed: float = float(spell["speed"])
		if speed>0 and key!=target:
			var from_pos: Vector2 = p["position"]
			var to_pos: Vector2 = players[target]["position"]
			var delay: int = SourceRules.ticks(floori(maxf(5.0,from_pos.distance_to(to_pos)/0.9144)/speed*1000.0))
			impacts.append({"source":key,"target":target,"id":spell_id,"due":tick+delay})
			p["last_event"]="SPELL_LAUNCHED"
		else:
			_apply_source(players,key,target,spell_id,tick)
	elif book.ruleset=="FIXTURE":
		p["last_event"]="HIT_%d" % spell_id
		damage.call(target,int(spell["damage"]),key,tick)
		Auras.apply_legacy(players[target],key,spell_id,tick)

func advance_impacts(players: Dictionary,tick: int) -> void:
	if book.ruleset!="SOURCE_PREVIEW":
		impacts.clear()
		return
	var pending: Array[Dictionary] = []
	for impact: Dictionary in impacts:
		if int(impact["due"])>tick:
			pending.append(impact)
			continue
		var source: String = str(impact["source"])
		var target: String = str(impact["target"])
		if Target.enemy(players,source,target):
			_apply_source(players,source,target,int(impact["id"]),tick)
	impacts=pending

func _apply_source(players: Dictionary,source: String,target: String,spell_id: int,tick: int) -> void:
	if book.ruleset!="SOURCE_PREVIEW" or not book.can_execute(spell_id):
		return
	var spell: Dictionary = book.definitions[spell_id]
	players[source]["last_event"]="HIT_%d" % spell_id
	for effect: Variant in spell["effects"]:
		if int(effect["kind"])==2:
			damage.call(target,Damage.roll_effect(Vector2i(int(effect["min"]),int(effect["max"])),rng),source,tick)
	if int(players[target]["hp"])>0:
		var aura: SourceAura = players[target]["source_auras"]
		aura.apply(source,spell_id,spell,tick,rng)
		players[target]["armor"]=int(players[target]["base_armor"])+int(aura.modifiers(tick)["armor"])
