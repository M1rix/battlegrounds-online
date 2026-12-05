extends SceneTree
const Source = preload("res://server/combat/SourceRules.gd")
const Auras = preload("res://server/combat/SourceAuraState.gd")
const Book = preload("res://server/match/SpellBook.gd")
const CombatCore = preload("res://server/combat/CombatEngine.gd")
var checks: int = 0
var failures: int = 0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("M05_SOURCE_FAIL "+label)

func _initialize() -> void:
	var data: Source = Source.new()
	if data.load_pinned()!=OK:
		printerr("M05_SOURCE_LOAD_FAIL")
		quit(1)
		return
	check(is_equal_approx(float(data.profiles[1]["base_spell_crit_pct"]),5.000700149685144),"Human source crit")
	check(is_equal_approx(float(data.profiles[5]["base_spell_crit_pct"]),4.773300141096115),"Undead source crit")
	check(is_equal_approx(float(data.profiles[1]["base_spirit_mana_per_second"])*1.406,7.3025388158708795),"Human source regen")
	check(is_equal_approx(float(data.profiles[5]["base_spirit_mana_per_second"])*1.406,8.1404379866557),"Undead source regen")
	check(data.profiles[1]["max_hp"]==187 and data.profiles[1]["max_mana"]==456,"Human")
	check(data.profiles[5]["max_hp"]==197 and data.profiles[5]["max_mana"]==426,"Undead")
	check(data.spells[116]["cost"]==11 and data.spells[133]["cost"]==15 and data.spells[168]["cost"]==47 and data.spells[2136]["cost"]==41,"mana")
	check(data.spells[2136]["cooldown"]==240,"category cooldown")
	check(not data.spells.has(122) and not data.spells.has(118) and not data.spells.has(2139),"unsupported fail closed")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed=12340
	var own: Auras = Auras.new()
	var enemy: Auras = Auras.new()
	check(own.apply("a",168,data.spells[168],0,rng),"Armor applied")
	check(own.modifiers(0)["armor"]==30,"Armor +30")
	check(own.proc_spell(8,4,1)==0,"no miss proc")
	check(own.proc_spell(128,1,1)==0,"no ranged proc")
	var proc_id: int = own.proc_spell(8,1,1)
	check(proc_id==6136,"melee proc")
	check(enemy.apply("a",proc_id,data.spells[proc_id],1,rng),"Chilled applied")
	var mods: Dictionary = enemy.modifiers(1)
	check(mods["movement_pct"]==-30 and mods["melee_haste_pct"]==-25 and mods["healing_pct"]==0,"Chilled effects")
	check(enemy.apply("a",116,data.spells[116],2,rng),"Frostbolt aura")
	check(enemy.modifiers(2)["movement_pct"]==-40,"strongest slow")
	check(not enemy.remove_by_dispel(2,false,3),"wrong category")
	check(enemy.remove_by_dispel(1,false,3),"internal magic removal")
	enemy.advance(152)
	check(enemy.modifiers(152)["movement_pct"]==0,"expiry")
	check(enemy.apply("a",133,data.spells[133],200,rng),"Fireball DOT")
	check(enemy.advance(259).is_empty(),"not early")
	var first: Array[Dictionary] = enemy.advance(260)
	check(first.size()==1 and first[0]["amount"]==1,"first periodic tick")
	var second: Array[Dictionary] = enemy.advance(320)
	check(second.size()==1 and second[0]["amount"]==1,"last periodic tick")
	check(enemy.instances.is_empty(),"DOT expired")
	own.advance(54000)
	check(own.modifiers(54000)["armor"]==0 and own.proc_spell(8,1,54000)==0,"Armor expiry")
	var invalid: Dictionary = data.spells[168].duplicate(true)
	invalid["effects"].append({"kind":6,"aura":999})
	check(not own.apply("a",168,invalid,54001,rng) and own.instances.is_empty(),"unknown aura rejects atomically")
	var book: Book = Book.new()
	check(book.load_verified_preview(Book.CLIENT_SHA)==OK,"verified preview book")
	var players: Dictionary = {"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var core: CombatCore = CombatCore.new(players,book,[])
	core.executor.rng.seed=12340
	check(players["a"]["hp"]==187 and players["b"]["mana"]==426,"engine uses real stats")
	check(core.action("a",3,1)=="OK" and players["a"]["armor"]==72 and players["a"]["mana"]==409,"Armor spell self")
	check(core.validated_melee_event("b","a",8,1,2),"validated proc boundary")
	check(is_equal_approx(core.movement(players["b"],Vector2(1,0),3).length(),0.7),"Chilled movement")
	check(core.action("a",1,46)=="OK","Frostbolt cast")
	core.step(91)
	check(players["b"]["hp"]==197 and players["a"]["mana"]==398,"projectile delay and mana")
	core.step(97)
	check(int(players["b"]["hp"])>=175 and int(players["b"]["hp"])<=177,"raw impact bounds")
	check(is_equal_approx(core.movement(players["b"],Vector2(1,0),97).length(),0.6),"Frostbolt slow")
	check(core.action("a",5,98)=="UNSUPPORTED_SPELL","no unsupported ability")
	core.finish()
	check(core.action("a",3,100)=="MATCH_FINISHED","finish")
	print("M05_SOURCE_RUNTIME_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_SOURCE_RUNTIME_PASS")
	quit(0 if failures==0 else 1)
