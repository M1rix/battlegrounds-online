extends RefCounted
const Book = preload("res://server/match/SpellBook.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
const Cast = preload("res://server/combat/CastController.gd")
const Cooldowns = preload("res://server/combat/CooldownManager.gd")
const Auras = preload("res://server/combat/AuraEngine.gd")
var book: Book
var validator: Target
var damage: Callable

func _init(spellbook: Book, target_validator: Target, damage_callback: Callable) -> void:
	book = spellbook
	validator = target_validator
	damage = damage_callback

func action(players: Dictionary, key: String, slot: int, tick: int) -> String:
	if not Book.SLOT_IDS.has(slot):
		return "UNSUPPORTED_SPELL" if slot >= 1 and slot <= 9 else "INVALID_ACTION"
	if not players.has(key) or int(players[key]["hp"]) <= 0 or int(players[key]["peer"]) == 0:
		return "NOT_ALIVE"
	var p: Dictionary = players[key]
	var spell_id: int = int(Book.SLOT_IDS[slot])
	if not book.definitions.has(spell_id):
		return "UNSUPPORTED_SPELL"
	var spell: Dictionary = book.definitions[spell_id]
	if not p["cast"].is_empty():
		return "CASTING"
	var status: String = Cooldowns.validate(p, spell_id, tick)
	if status != "OK":
		return status
	if int(p["mana"]) < int(spell["cost"]):
		return "NO_MANA"
	var target: String = str(p["target"])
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
	var p: Dictionary = players[key]
	var spell: Dictionary = book.definitions[spell_id]
	if validator.validate(players, key, target, spell) != "OK" or int(p["mana"]) < int(spell["cost"]):
		p["last_event"] = "CAST_FAILED"
		return
	p["mana"] = int(p["mana"]) - int(spell["cost"])
	Cooldowns.commit(p, spell_id, spell, tick)
	p["last_event"] = "HIT_%d" % spell_id
	damage.call(target, int(spell["damage"]), key, tick)
	Auras.apply_legacy(players[target], key, spell_id, tick)
