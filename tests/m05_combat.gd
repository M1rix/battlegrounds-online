extends SceneTree
const Stats = preload("res://server/combat/StatCalculator.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const CombatCore = preload("res://server/combat/CombatEngine.gd")
const Book = preload("res://server/match/SpellBook.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
var checks: int = 0
var failures: int = 0
var deaths: int = 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("M05_FAIL: " + message)

func _initialize() -> void:
	check(Stats.stamina_bonus(0) == 0, "stamina zero")
	check(Stats.stamina_bonus(20) == 20, "stamina threshold")
	check(Stats.stamina_bonus(21) == 30, "stamina above threshold")
	check(Stats.intellect_bonus(19) == 19, "intellect below threshold")
	check(Stats.intellect_bonus(21) == 35, "intellect above threshold")
	var human: Dictionary = Stats.base_stats(137,196,23,36,21)
	var undead: Dictionary = Stats.base_stats(137,196,24,34,19)
	check(human == {"max_hp":187,"max_mana":456,"base_mana":196,"armor":42}, "Human Mage level 10")
	check(undead == {"max_hp":197,"max_mana":426,"base_mana":196,"armor":38}, "Undead Mage level 10")
	check(Stats.base_stats(-1,196,23,36,21).is_empty(), "invalid stats")
	for i: int in range(4):
		check(Stats.mana_cost(196,0,[6,8,24,21][i]) == [11,15,47,41][i], "truncated base mana cost")
	check(Stats.mana_cost(250,0,21)==52, "no ceiling")
	check(Damage.effect_bounds({"base":17,"dice":3,"per_level":0.5},10,4,4,8)==Vector2i(20,22), "Frostbolt raw effect")
	check(Damage.effect_bounds({"base":13,"dice":9,"per_level":0.6000000238418579},10,1,1,5)==Vector2i(16,24), "Fireball raw effect")
	check(Damage.effect_bounds({"base":23,"dice":9,"per_level":0.6000000238418579},10,6,6,11)==Vector2i(26,34), "Fire Blast raw effect")
	check(Damage.effect_bounds({"base":-41,"dice":1,"per_level":0.0},10,4,4,8)==Vector2i(-40,-40), "Frostbolt slow")
	check(Damage.effect_bounds({"base":29,"dice":1,"per_level":0.0},10,1,1,0)==Vector2i(30,30), "Frost Armor amount")
	check(Damage.effect_bounds({"base":0,"dice":1,"per_level":0.0},10,1,1,5)==Vector2i(1,1), "Fireball periodic")
	check(Damage.effect_bounds({"base":10,"dice":-3,"per_level":0.0},10,1,1,0)==Vector2i(7,11), "negative die")
	check(Damage.effect_bounds({"base":10,"dice":0,"per_level":0.0},10,1,1,0)==Vector2i(10,10), "zero die")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 12340
	for i: int in range(20):
		var value: int = Damage.roll_effect(Vector2i(20,22),rng)
		check(value >=20 and value <=22,"seeded roll bounds")
	var book: Book = Book.new()
	book.load_fixture()
	var players: Dictionary = {
		"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,2),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var engine: CombatCore = CombatCore.new(players,book,[])
	engine.died.connect(func(_key: String) -> void: deaths += 1)
	check(engine.action("a",4,1)=="OK" and players["b"]["hp"]==45,"independent combat action")
	check(engine.action("a",2,2)=="GCD","independent GCD")
	check(engine.action("a",2,46)=="OK","independent cast")
	engine.step(91)
	check(deaths==1 and players["b"]["hp"]==0,"death signal once")
	engine._damage("b",100,"a",92)
	check(deaths==1,"duplicate death blocked")
	engine.step(391)
	check(players["b"]["hp"]==100,"respawn")
	engine.finish()
	check(engine.action("a",4,400)=="MATCH_FINISHED","finished gate")
	print("M05_COMBAT_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_COMBAT_PASS")
	quit(0 if failures==0 else 1)
