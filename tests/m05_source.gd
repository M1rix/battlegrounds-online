extends SceneTree
const Source = preload("res://server/combat/SourceRules.gd")
const Auras = preload("res://server/combat/SourceAuraState.gd")
const Book = preload("res://server/match/SpellBook.gd")
const CombatCore = preload("res://server/combat/CombatEngine.gd")
const ControlState = preload("res://server/combat/CrowdControlState.gd")
const SourceMana = preload("res://server/combat/SourceManaSchedule.gd")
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
	check(own.proc_spell(32,1,1,2)==0,"non-damaging melee spell does not proc")
	check(own.proc_spell(32,1,1,1,true)==6136,"triggered damaging melee spell allowed by SQL")
	check(own.proc_spell(8,1024,1,0)==6136,"absorbed auto attack proc allowed by SQL")
	check(own.proc_spell(8|128,1,1,0)==6136,"source event mask intersection")
	check(own.proc_spell(8,8,1)==0,"nonmatching hit mask rejects")
	var proc_id: int = own.proc_spell(8,1,1)
	check(proc_id==6136,"melee proc")
	check(enemy.apply("a",proc_id,data.spells[proc_id],1,rng),"Chilled applied")
	var mods: Dictionary = enemy.modifiers(1)
	check(mods["movement_pct"]==-30 and mods["melee_haste_pct"]==-25 and mods["healing_pct"]==0,"Chilled effects")
	check(enemy.apply("a",116,data.spells[116],2,rng),"Frostbolt aura")
	check(enemy.modifiers(2)["movement_pct"]==-40,"strongest slow")
	var stacking: Auras=Auras.new()
	check(stacking.apply("a",116,data.spells[116],1,rng) and stacking.apply("b",116,data.spells[116],2,rng) and stacking.instances.size()==1,"nonperiodic same rank from different casters replaces")
	check(stacking.apply("a",133,data.spells[133],3,rng) and stacking.apply("b",133,data.spells[133],4,rng) and stacking.instances.size()==3,"different caster periodic damage coexists")
	check(stacking.apply("a",133,data.spells[133],5,rng) and stacking.instances.size()==3,"same caster periodic refresh does not duplicate")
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
	var cc: ControlState = ControlState.new()
	check(cc.apply(data.cc_metadata[122],197,0)==8000 and cc.rooted(),"Nova real duration")
	cc.damage_event(50,122,0,true,true)
	check(cc.rooted(),"own Nova damage does not break root")
	cc.damage_event(18,133,1,true,true)
	check(cc.rooted(),"Nova root damage budget 19 HP")
	cc.damage_event(1,133,2,true,true)
	check(not cc.rooted(),"root threshold breaks")
	check(cc.apply(data.cc_metadata[122],197,3)==4000,"Nova second DR")
	cc.advance(4003)
	check(not cc.rooted(),"Nova expiry")
	check(cc.apply(data.cc_metadata[118],197,4004)==10000 and cc.disoriented(),"Poly real duration and PvP cap")
	cc.damage_event(0,133,4005,true,false)
	check(not cc.disoriented(),"Poly take damage flag")
	check(ControlState.unmodified_polymorph_heal(197)==65,"Poly heal per 2s tick")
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
	check(is_equal_approx(core.motion_scale(players["b"],3),0.7),"Chilled authoritative prediction scale")
	check(core.action("a",1,46)=="OK","Frostbolt cast")
	core.step(91)
	check(players["b"]["hp"]==197 and players["a"]["mana"]==398,"projectile delay and mana")
	core.step(97)
	check(int(players["b"]["hp"])>=175 and int(players["b"]["hp"])<=177,"raw impact bounds")
	check(is_equal_approx(core.movement(players["b"],Vector2(1,0),97).length(),0.6),"Frostbolt slow")
	check(core.action("a",5,98)=="UNSUPPORTED_SPELL","no unsupported ability")
	core.finish()
	check(core.action("a",3,100)=="MATCH_FINISHED","finish")
	# New resolved preview: actual DBC effect/crit values, explicit controlled
	# modifier inputs (test-only, no assertion that live racial/gear modifiers are zero).
	var resolved_book: Book = Book.new()
	check(resolved_book.load_verified_preview(Book.CLIENT_SHA)==OK,"resolved book")
	var resolved_players: Dictionary = {"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var resolved: CombatCore = CombatCore.new(resolved_players,resolved_book,[])
	var zero: Dictionary = {"spell_power":0,"integer_hit_mod":0,"hit_pct":0.0,"crit_mod_pct":0.0,
		"mechanic_resist_bp":0,"deflect_bp":0,"effective_resistance":0.0,"ignored_resistance_pct":0,"periodic_crit_pct":0.0,"pushback_reduce_pct":0,"resilience_pct":0.0}
	var modifiers: Dictionary = {"a":zero.duplicate(true),"b":zero.duplicate(true)}
	check(not resolved.executor.configure_resolved_preview(resolved_players,{}),"missing context rejected")
	check(resolved.executor.configure_resolved_preview(resolved_players,modifiers,func() -> Dictionary: return {"hit":399,"crit":0.0,"resist":0.5}),"resolved context")
	check(resolved_players["a"]["mana"]==456,"configure does not spend mana")
	check(resolved.action("a",1,1)=="OK","resolved Frostbolt launch")
	resolved.step(46)
	resolved.step(52)
	check(resolved.executor.last_resolution.get("status")=="MISS" and resolved_players["b"]["hp"]==197,"miss no damage")
	check(resolved_players["b"]["source_auras"].instances.is_empty() and resolved_players["a"]["mana"]==445,"miss no aura but mana spent")
	check(resolved.executor.configure_resolved_preview(resolved_players,modifiers,func() -> Dictionary: return {"hit":400,"crit":0.0,"resist":0.5}),"critical context")
	check(resolved.action("a",4,53)=="OK","resolved Fire Blast")
	var hit: Dictionary = resolved.executor.last_resolution
	check(hit["status"]=="HIT" and hit["critical"] and int(hit["damage"])==int(hit["raw"])+floori(float(hit["raw"])/2.0),"source crit applied")
	check(resolved_players["b"]["hp"]==197-int(hit["damage"]) and resolved_players["a"]["mana"]==404,"critical HP and mana authoritative")
	modifiers["b"]["effective_resistance"]=50.0
	check(resolved.executor.configure_resolved_preview(resolved_players,modifiers,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"resistance context")
	check(resolved.action("a",1,98)=="OK","resolved Frostbolt cast")
	resolved.step(143)
	resolved.step(149)
	hit=resolved.executor.last_resolution
	check(hit["status"]=="HIT" and not hit["critical"] and int(hit["resisted"])==floori(float(hit["raw"])/2.0),"partial resistance applied")
	check(is_equal_approx(resolved.movement(resolved_players["b"],Vector2(1,0),149).length(),0.6),"landed Frostbolt aura")
	var locked_book: Book = Book.new()
	check(locked_book.load_real(Book.CLIENT_SHA)==OK,"locked book")
	var locked: CombatCore = CombatCore.new(resolved_players.duplicate(),locked_book,[])
	check(not locked.executor.configure_resolved_preview(resolved_players,modifiers),"live lock cannot configure preview")
	# Explicit baseline regen inputs, not presumed live racial/aura values.
	var regen_players: Dictionary = {"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var regen_core: CombatCore = CombatCore.new(regen_players,resolved_book,[])
	var rate: Dictionary = {"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0}
	var rates: Dictionary = {"a":rate.duplicate(true),"b":rate.duplicate(true)}
	check(not regen_core.configure_preview_regeneration({},0),"regen missing inputs rejected")
	check(regen_core.configure_preview_regeneration(rates,0),"source regen configured")
	check(not locked.configure_preview_regeneration(rates,0),"source lock rejects regen harness")
	check(regen_core.action("a",1,1)=="OK","regen cast start")
	check(regen_players["a"]["last_mana_use_tick"]==-1 and regen_players["a"]["mana"]==456,"cast start not mana use")
	for tick: int in range(1,47):
		regen_core.step(tick)
	check(regen_players["a"]["last_mana_use_tick"]==46 and regen_players["a"]["mana"]==445,"mana spend timestamp")
	for tick: int in range(47,196):
		regen_core.step(tick)
	check(regen_players["a"]["mana"]==445,"five second mana suppression")
	for tick: int in range(196,226):
		regen_core.step(tick)
	check(regen_players["a"]["mana"]==452,"source regen after five seconds")
	regen_core.step(225)
	check(regen_players["a"]["mana"]==452,"duplicate tick no regen")
	for tick: int in range(226,256):
		regen_core.step(tick)
	check(regen_players["a"]["mana"]==456,"mana clamps at max")
	regen_core.finish()
	regen_players["a"]["mana"]=440
	regen_core.step(285)
	check(regen_players["a"]["mana"]==440,"finished match no regen")
	var dot_players: Dictionary = {"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var dot_core: CombatCore = CombatCore.new(dot_players,resolved_book,[])
	var dot_mods: Dictionary = {"a":zero.duplicate(true),"b":zero.duplicate(true)}
	check(dot_core.executor.configure_resolved_preview(dot_players,dot_mods,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"periodic context")
	check(dot_core.action("a",2,1)=="OK","resolved Fireball cast")
	dot_core.step(46)
	dot_core.step(53)
	var direct_hp: int = int(dot_players["b"]["hp"])
	check(direct_hp>=173 and direct_hp<=181 and dot_players["a"]["mana"]==441,"Fireball direct damage")
	check(not dot_players["b"]["source_auras"].instances.is_empty(),"periodic applied after hit")
	# A later hit roll would miss, but ordinary periodic ticks do not roll hit.
	check(dot_core.executor.configure_resolved_preview(dot_players,dot_mods,func() -> Dictionary: return {"hit":0,"crit":0.9,"resist":0.5}),"periodic tick context")
	dot_core.step(112)
	check(dot_players["b"]["hp"]==direct_hp,"periodic not early")
	dot_core.step(113)
	check(dot_players["b"]["hp"]==direct_hp-1 and dot_core.executor.last_resolution.get("periodic",false),"periodic first tick no new hit roll")
	dot_core.step(173)
	check(dot_players["b"]["hp"]==direct_hp-2 and dot_players["b"]["source_auras"].instances.is_empty(),"periodic second tick and expiry")
	# Root lifecycle integration after an explicitly validated hit; no Nova cast
	# has been granted to a client. Real resolved magic damage consumes its budget.
	var root_players: Dictionary = {"a":{"position":Vector2(-4,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(-4,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var root_core: CombatCore = CombatCore.new(root_players,resolved_book,[])
	check(root_core.apply_validated_root("a","b",1)==0,"root requires resolved context")
	check(root_core.executor.configure_resolved_preview(root_players,dot_mods,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"root context")
	check(root_core.apply_validated_root("a","b",1)==8000,"validated root full")
	check(root_core.movement(root_players["b"],Vector2(1,0),2)==Vector2.ZERO,"root blocks authoritative movement")
	check(root_core.motion_scale(root_players["b"],2)==0.0,"root prediction scale zero")
	var views: Array[Dictionary] = root_core.aura_view("b",2)
	check(views.size()==1 and views[0]["id"]==122 and not views[0]["positive"],"root DTO source metadata")
	check(root_core.action("a",4,2)=="OK","resolved hit against rooted target")
	check(not root_players["b"]["source_control"].rooted(),"resolved damage breaks root budget")
	check(root_core.apply_validated_root("a","b",3)==4000,"root DR half after break")
	root_core.step(123)
	check(not root_players["b"]["source_control"].rooted() and root_core.aura_view("b",123).is_empty(),"root expires and DTO clears")
	check(root_core.motion_scale(root_players["b"],123)==1.0,"root expiry restores prediction scale")
	check(locked.apply_validated_root("a","b",1)==0,"real lock rejects root seam")
	# Separate CC casting harness, never selected by LobbyHost.
	var cc_book: Book = Book.new()
	check(cc_book.load_cc_preview(Book.CLIENT_SHA)==OK,"CC spell definitions")
	var cc_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]},
		"c":{"position":Vector2(0,12),"peer":4,"team":2,"target":"a","received":0,"queue":[]},
		"d":{"position":Vector2(1,0),"peer":5,"team":1,"target":"b","received":0,"queue":[]}}
	var cc_core: CombatCore = CombatCore.new(cc_players,cc_book,[])
	var cc_inputs: Dictionary = {}
	for key: Variant in cc_players:
		cc_inputs[key]=zero.duplicate(true)
	check(cc_core.preview_cc_action("a",122,1)=="SOURCE_NOT_VERIFIED","CC needs context")
	check(cc_core.executor.configure_resolved_preview(cc_players,cc_inputs,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"CC context")
	check(cc_core.preview_cc_action("a",122,1)=="OK","Nova cast")
	check(cc_players["a"]["mana"]==443 and int(cc_players["a"]["cooldowns"][122])==751,"Nova source cost and cooldown")
	check(cc_players["b"]["hp"]>=176 and cc_players["b"]["hp"]<=178 and cc_players["b"]["source_control"].rooted(),"Nova nearby enemy")
	check(cc_players["c"]["hp"]==197 and not cc_players["c"]["source_control"].rooted() and cc_players["d"]["hp"]==187,"Nova excludes distant enemy and ally")
	check(cc_core.preview_cc_action("a",122,46)=="COOLDOWN","Nova cooldown gate")
	check(cc_core.preview_cc_action("a",118,46)=="OK","Poly begins cast")
	cc_core.step(91)
	check(cc_players["b"]["source_control"].disoriented() and cc_players["a"]["mana"]==430,"Poly applies after cast")
	check(cc_core.movement(cc_players["b"],Vector2(1,0),92)==Vector2.ZERO and cc_core.action("b",4,92)=="CONTROLLED","Poly prevents player input")
	check(cc_core.action("a",4,92)=="OK" and not cc_players["b"]["source_control"].disoriented(),"damage breaks Poly")
	check(locked.preview_cc_action("a",122,1)=="SOURCE_NOT_VERIFIED","locked CC rejected")
	# Direct damage pushes a preparing cast; periodic damage must not.
	var push_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var push_core: CombatCore = CombatCore.new(push_players,cc_book,[])
	check(push_core.executor.configure_resolved_preview(push_players,{"a":zero.duplicate(true),"b":zero.duplicate(true)},func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"pushback context")
	check(push_core.action("b",1,1)=="OK","victim begins Frostbolt")
	check(push_core.action("a",4,16)=="OK","hostile direct hit")
	check(int(push_players["b"]["cast"]["end"])==61 and int(push_players["b"]["cast"]["pushbacks"])==1,"first pushback 500ms")
	push_core._damage("b",1,"a",20,133,0x00080000)
	check(int(push_players["b"]["cast"]["end"])==61,"periodic damage no pushback")
	push_core._damage("b",1,"a",31,2136,0x00020000)
	check(int(push_players["b"]["cast"]["end"])==76,"second pushback")
	push_core._damage("b",1,"a",46,2136,0x00020000)
	check(int(push_players["b"]["cast"]["end"])==76,"third pushback blocked")
	var poly_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var poly_core: CombatCore = CombatCore.new(poly_players,cc_book,[])
	check(poly_core.executor.configure_resolved_preview(poly_players,{"a":zero.duplicate(true),"b":zero.duplicate(true)},func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"Poly heal context")
	poly_players["b"]["hp"]=50
	check(poly_core.preview_cc_action("a",118,1)=="OK","Poly heal cast")
	poly_core.step(46)
	poly_core.step(60)
	check(poly_players["b"]["hp"]==115,"Poly health tick")
	poly_core.step(60)
	check(poly_players["b"]["hp"]==115,"Poly duplicate tick no heal")
	poly_core.step(120)
	check(poly_players["b"]["hp"]==180,"Poly second heal")
	poly_core.step(180)
	check(poly_players["b"]["hp"]==197,"Poly heal cap")
	var acquisition = preload("res://server/combat/AcquisitionCatalog.gd").new()
	check(acquisition.load_pinned()==OK,"acquisition hash")
	check(acquisition.starting_candidate(1,133) and acquisition.starting_candidate(5,168),"starting spell candidates")
	check(not acquisition.starting_candidate(1,143),"higher rank not automatically known")
	check(acquisition.trainer_requirement_status(143,16,10,{}, {})=="REQUIRES_SPELL","Fireball rank requires previous")
	check(acquisition.trainer_requirement_status(143,16,5,{133:true},{})=="REQUIRES_LEVEL","rank level gate")
	check(acquisition.trainer_requirement_status(143,16,10,{133:true},{})=="BASE_REQUIREMENTS_MET","rank necessary conditions")
	check(acquisition.trainer_requirement_status(143,16,10,{143:true},{})=="KNOWN","known distinct")
	check(acquisition.trainer_requirement_status(2139,16,10,{},{})=="OUTSIDE_CATALOG","no higher level interrupt")
	check(acquisition.trainer_requirement_status(116,99,10,{},{})=="WRONG_TRAINER","wrong trainer")
	var trainer_plan=preload("res://server/combat/TrainerPlan.gd")
	var start_ids: Array=[133,168]
	var quote: Dictionary=trainer_plan.build(acquisition,16,10,start_ids,{},trainer_plan.TEST_ORDER,1710)
	check(quote.get("status")=="PLAN_READY" and quote.get("total_copper")==1710 and quote.get("remaining_copper")==0,"exact source training cost")
	check(quote.get("known_ids",[]).size()==11 and start_ids==[133,168],"training plan does not mutate ownership")
	check(trainer_plan.build(acquisition,16,10,start_ids,{},trainer_plan.TEST_ORDER,1709).get("status")=="NOT_ENOUGH_MONEY","insufficient budget rejects whole plan")
	check(trainer_plan.build(acquisition,16,10,start_ids,{},[205],200).get("status")=="REQUIRES_SPELL","rank dependency")
	check(trainer_plan.build(acquisition,16,10,start_ids,{},[116,116],200).get("status")=="KNOWN","duplicate purchase rejects")
	check(trainer_plan.build(acquisition,17,10,start_ids,{},[118],200).get("status")=="WRONG_TRAINER","trainer-specific availability")
	check(trainer_plan.build(acquisition,16,10,start_ids,{},[587],100).get("status")=="UNSUPPORTED_SPELL","unimplemented conjure not trainable")
	check(trainer_plan.build(acquisition,16,10,start_ids,{},[7268],100).get("status")=="UNSUPPORTED_SPELL","child cannot be trained")
	var racial_profiles: Dictionary = cc_book.source_rules.racial_preview_profiles()
	check(racial_profiles.size()==2,"racial source profiles")
	check(int(racial_profiles[1]["spirit"])==35 and int(racial_profiles[5]["spirit"])==39,"Human Spirit truncated, Undead unchanged")
	check(float(racial_profiles[1]["base_spirit_mana_per_second"])>float(cc_book.source_rules.profiles[1]["base_spirit_mana_per_second"]),"racial spirit regeneration")
	var racial = preload("res://server/combat/RacialModifiers.gd")
	check(racial.school_hit_modifier(racial_profiles[5],32)==-2 and racial.school_hit_modifier(racial_profiles[5],4)==0,"Shadow hit modifier only matching school")
	check(racial.school_hit_modifier(racial_profiles[1],32)==0,"no Human shadow modifier")
	var racial_resolver = preload("res://server/combat/SourceResolution.gd").new()
	check(racial_resolver.configure(poly_players,racial_profiles,{"a":zero.duplicate(true),"b":zero.duplicate(true)}),"racial resolver context")
	var shadow_probe: Dictionary = cc_book.definitions[2136].duplicate(true)
	# Synthetic test school only, never a real spell definition.
	shadow_probe["school"]=32
	check(racial_resolver.resolve("a","b",2136,shadow_probe,30,{"hit":500,"crit":0.9,"resist":0.5})["status"]=="MISS","shadow hit penalty")
	check(racial_resolver.resolve("a","b",2136,cc_book.definitions[2136],30,{"hit":500,"crit":0.9,"resist":0.5})["status"]=="HIT","fire not penalized")
	check(poly_core.configure_racial_preview_regeneration({"a":{"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0},"b":{"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0}},180),"racial scheduler")
	check(not locked.configure_racial_preview_regeneration({},0),"real lock rejects racial harness")
	var owned_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var owned_core: CombatCore = CombatCore.new(owned_players,cc_book,[])
	var ownership: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,116,205],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168],"base_skills":{}}}
	var inputs: Dictionary = {"a":zero.duplicate(true),"b":zero.duplicate(true)}
	var invalid_ownership: Dictionary = ownership.duplicate(true)
	invalid_ownership["a"]["known_ids"]=[205]
	check(not owned_core.executor.configure_character_preview(owned_players,inputs,invalid_ownership),"rank prerequisite ownership")
	invalid_ownership["a"]["known_ids"]=[133,7744]
	check(not owned_core.executor.configure_character_preview(owned_players,inputs,invalid_ownership),"cross race ownership")
	check(owned_core.executor.configure_character_preview(owned_players,inputs,ownership,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"explicit character preview")
	ownership["a"]["known_ids"].append(2136)
	check(owned_core.action("a",4,1)=="NOT_LEARNED","catalog and level do not grant")
	check(owned_core.preview_cc_action("a",122,1)=="NOT_LEARNED","unlearned CC blocked")
	owned_core.executor.execute(owned_players,"a","b",2136,1)
	check(owned_players["b"]["hp"]==197 and owned_players["a"]["mana"]==456 and owned_players["a"]["gcd"]==0,"unlearned direct execution rejected")
	check(owned_core.action("a",1,1)=="OK","learned rank cast")
	check(owned_core.action("b",1,1)=="NOT_LEARNED","ownership per character")
	check(not locked.executor.configure_character_preview(owned_players,inputs,ownership),"locked context rejected")
	var rank_book: Book = Book.new()
	check(rank_book.load_rank_preview(Book.CLIENT_SHA)==OK,"pinned rank extension")
	check(rank_book.definitions[143]["cast"]==60 and rank_book.definitions[143]["cost"]==21,"Fireball rank 2 source cast and cost")
	check(rank_book.definitions[205]["cast"]==54 and rank_book.definitions[205]["cost"]==13,"Frostbolt rank 2 source cast and cost")
	var rank_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var rank_core: CombatCore = CombatCore.new(rank_players,rank_book,[])
	var rank_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,143,168,7300,116,205],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168],"base_skills":{}}}
	check(rank_core.executor.preview_rank_action(rank_players,"a",143,1)=="SOURCE_NOT_VERIFIED","rank needs explicit ownership context")
	check(rank_core.executor.configure_character_preview(rank_players,inputs,rank_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"rank character context")
	check(rank_core.action("a",3,1)=="OK" and rank_players["a"]["armor"]==72,"rank 1 armor")
	check(rank_core.executor.preview_rank_action(rank_players,"a",7300,46)=="OK" and rank_players["a"]["armor"]==152,"rank 2 replaces rather than stacks armor")
	check(rank_players["a"]["source_auras"].instances.size()==1 and rank_core.validated_melee_event("b","a",8,1,47),"rank chain proc")
	check(rank_core.executor.preview_rank_action(rank_players,"b",143,47)=="NOT_LEARNED","rank not learned")
	check(rank_core.executor.preview_rank_action(rank_players,"a",143,91)=="OK","Fireball rank 2")
	rank_core.step(151)
	rank_core.step(158)
	var rank_hp: int = int(rank_players["b"]["hp"])
	check(rank_hp>=149 and rank_hp<=163,"rank 2 direct damage")
	rank_core.step(218)
	rank_core.step(278)
	rank_core.step(338)
	check(int(rank_players["b"]["hp"])==rank_hp-3,"rank 2 three periodic ticks")
	check(rank_core.executor.preview_rank_action(rank_players,"a",205,339)=="OK","Frostbolt rank 2")
	rank_core.step(393)
	rank_core.step(399)
	check(int(rank_players["b"]["hp"])>=rank_hp-39 and int(rank_players["b"]["hp"])<=rank_hp-35,"rank 2 frost damage")
	check(is_equal_approx(rank_core.movement(rank_players["b"],Vector2(1,0),399).length(),0.6),"rank 2 frost slow")
	check(locked.executor.preview_rank_action(owned_players,"a",143,1)=="SOURCE_NOT_VERIFIED","live rank blocked")
	# Arcane Intellect source stat lifecycle: friendly targeted, learned, no
	# free refill on increase, clamp on expiry, current crit and regen projection.
	var buff_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]},
		"c":{"position":Vector2(0,2),"peer":4,"team":1,"target":"b","received":0,"queue":[]}}
	var buff_core: CombatCore = CombatCore.new(buff_players,rank_book,[])
	var buff_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,1459],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168],"base_skills":{}},
		"c":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,1459],"base_skills":{}}}
	var buff_inputs: Dictionary = {"a":zero.duplicate(true),"b":zero.duplicate(true),"c":zero.duplicate(true)}
	check(buff_core.executor.configure_character_preview(buff_players,buff_inputs,buff_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"buff ownership and racial context")
	var unbuffed: Dictionary = buff_players["a"]["source_stats"].duplicate(true)
	check(buff_core.preview_buff_action("a","b",1)=="INVALID_TARGET" and buff_players["a"]["mana"]==456,"buff hostile rejected")
	check(buff_core.preview_buff_action("b","b",1)=="NOT_LEARNED","buff unlearned")
	check(buff_core.preview_buff_action("a","a",1)=="OK","self Arcane Intellect")
	check(buff_players["a"]["mana"]==396 and buff_players["a"]["max_mana"]==486,"cost from create mana, no refill")
	check(int(buff_players["a"]["source_stats"]["intellect"])==38,"source +2 intellect")
	check(float(buff_players["a"]["source_stats"]["base_spell_crit_pct"])>float(unbuffed["base_spell_crit_pct"]),"crit recomputed")
	check(float(buff_players["a"]["source_stats"]["base_spirit_mana_per_second"])>float(unbuffed["base_spirit_mana_per_second"]),"regen recomputed")
	check(buff_core.preview_buff_action("c","a",2)=="OK" and buff_players["a"]["max_mana"]==486,"friendly buff no stack")
	check(buff_players["a"]["source_auras"].instances.size()==1,"exclusive mage intellect aura")
	check(buff_core.aura_view("a",2)[0]["positive"],"positive friendly aura")
	buff_players["a"]["mana"]=486
	buff_core.step(54002)
	check(buff_players["a"]["max_mana"]==456 and buff_players["a"]["mana"]==456,"expiry caps current mana")
	check(buff_players["a"]["source_stats"]==unbuffed,"base stats restored")
	check(buff_core.preview_buff_action("a","c",54003)=="OK" and buff_players["c"]["max_mana"]==486,"ally receives buff")
	buff_core._damage("c",999,"b",54004)
	check(buff_players["c"]["max_mana"]==456 and buff_players["c"]["source_auras"].instances.is_empty(),"death removes stat buff")
	buff_core.step(54304)
	check(buff_players["c"]["mana"]==456 and buff_players["c"]["max_mana"]==456,"respawn base mana")
	check(locked.preview_buff_action("a","a",1)=="SOURCE_NOT_VERIFIED","lock rejects stat buff")
	# Check actual crit outcome between old/new thresholds, not only stat DTOs.
	var stat_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var stat_core: CombatCore = CombatCore.new(stat_players,rank_book,[])
	var stat_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,1459,2136],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168],"base_skills":{}}}
	var gt = rank_book.source_rules.coefficients
	var between: float = (gt.spell_crit_pct(36)+gt.spell_crit_pct(38))/200.0
	check(stat_core.executor.configure_character_preview(stat_players,inputs,stat_owned,func() -> Dictionary: return {"hit":400,"crit":between,"resist":0.5}),"stat test context")
	check(stat_core.action("a",4,1)=="OK" and not stat_core.executor.last_resolution["critical"],"unbuffed hit not critical")
	check(stat_core.preview_buff_action("a","a",46)=="OK","stat test buff")
	check(stat_core.action("a",4,241)=="OK" and stat_core.executor.last_resolution["critical"],"buff changes actual crit outcome")
	var stat_rates: Dictionary = {"a":{"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0},
		"b":{"world_rate":1.0,"spirit_multiplier":1.0,"mp5":0.0,"interrupt_pct":0.0}}
	check(stat_core.configure_racial_preview_regeneration(stat_rates,400),"dynamic regen schedule")
	stat_players["a"]["mana"]=100
	stat_players["a"]["last_mana_use_tick"]=-1
	stat_core.step(430)
	var expected: int = floori(gt.spirit_mana_per_second(38,35)*(2.066-10.0*0.066))
	check(stat_players["a"]["mana"]==100+expected,"actual scheduler uses buffed intellect")
	check(stat_players["a"]["source_auras"].remove_by_dispel(1,true,430),"internal validated removal primitive")
	stat_core.executor.refresh_stats(stat_players,"a",430)
	check(stat_players["a"]["max_mana"]==456 and stat_players["a"]["source_stats"]["intellect"]==36,"removal restores projection")
	# Integrated channel authorization and lifetime; supplied parent hit is
	# a trusted test seam, child events intentionally do not deal damage yet.
	var channel_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var channel_core: CombatCore = CombatCore.new(channel_players,rank_book,[])
	var channel_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,5143],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168],"base_skills":{}}}
	check(channel_core.preview_channel_action("a",1,true)=="SOURCE_NOT_VERIFIED","channel requires explicit learned context")
	check(channel_core.executor.configure_character_preview(channel_players,inputs,channel_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"channel character context")
	check(channel_core.preview_channel_action("b",1,true)=="NOT_LEARNED","channel per-character ownership")
	channel_players["b"]["position"]=Vector2(0,40)
	check(channel_core.preview_channel_action("a",1,true)=="OUT_OF_RANGE" and channel_players["a"]["mana"]==456,"channel invalid target no spend")
	channel_players["b"]["position"]=Vector2(0,3)
	check(channel_core.preview_channel_action("a",1,true)=="OK","validated parent starts channel")
	check(channel_players["a"]["mana"]==396 and channel_players["a"]["gcd"]==46 and channel_players["a"]["last_mana_use_tick"]==1,"parent source cost and GCD")
	check(channel_core.action("a",2,46)=="CASTING","channel blocks ordinary cast")
	channel_core.step(30)
	check(channel_core.channel_events.is_empty(),"integrated no early child")
	channel_core.step(31)
	check(channel_core.channel_events.size()==1 and channel_core.channel_events[0]["id"]==7268 and channel_core.channel_events[0]["source"]=="a" and channel_core.channel_events[0]["target"]=="b","internal child event")
	check(channel_players["b"]["hp"]==197,"no unverified child damage")
	channel_core.step(31)
	check(channel_core.channel_events.is_empty(),"integrated duplicate tick")
	channel_core.step(91)
	check(channel_core.channel_events.size()==2 and not channel_core.executor.channel_active(channel_players["a"]) and channel_players["a"]["mana"]==396,"three child events one parent cost")
	check(channel_core.preview_channel_action("a",92,false)=="OK" and channel_players["a"]["mana"]==336,"validated parent miss spends cost")
	channel_core.step(136)
	check(channel_core.channel_events.is_empty() and not channel_core.executor.channel_active(channel_players["a"]),"miss starts no channel")
	check(channel_core.preview_channel_action("a",137,true)=="OK","new channel")
	channel_core.movement(channel_players["a"],Vector2(1,0),138)
	channel_core.step(167)
	check(channel_core.channel_events.is_empty() and not channel_core.executor.channel_active(channel_players["a"]),"movement cancels channel")
	check(channel_core.preview_channel_action("a",182,true)=="OK","channel after GCD")
	channel_core.on_peer_disconnected("b")
	channel_core.step(212)
	check(channel_core.channel_events.is_empty() and not channel_core.executor.channel_active(channel_players["a"]),"target disconnect cancels channel")
	check(channel_core.preview_channel_action("a",227,true)=="OK","channel before death")
	channel_core._damage("a",999,"b",228)
	channel_core.step(257)
	check(channel_core.channel_events.is_empty() and not channel_core.executor.channel_active(channel_players["a"]),"death cancels channel")
	check(locked.preview_channel_action("a",1,true)=="SOURCE_NOT_VERIFIED","real source lock rejects channel")
	# Separate resolved preview: actual child hit and delayed damage.
	var missile_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var missile_core: CombatCore = CombatCore.new(missile_players,rank_book,[])
	check(missile_core.executor.configure_character_preview(missile_players,inputs,channel_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"missiles learned context")
	check(missile_core.preview_missiles_action("a",1)=="OK","automatic NONE parent")
	check(missile_core.executor.channel_view(missile_players["a"],1)["end_tick"]==91,"channel DTO")
	missile_core.step(31)
	check(missile_players["b"]["hp"]==197 and missile_core.executor.impacts.size()==1,"child queued before impact")
	missile_core.step(38)
	check(missile_players["b"]["hp"]==197,"not before travel")
	missile_core.step(39)
	check(missile_players["b"]["hp"]==173 and missile_core.executor.last_resolution["spell"]==7268,"24 source damage after travel")
	missile_core.step(61)
	missile_core.step(69)
	missile_core.step(91)
	missile_core.step(99)
	check(missile_players["b"]["hp"]==125 and missile_players["a"]["mana"]==396,"three resolved children one cost")
	check(missile_core.executor.channel_view(missile_players["a"],99).is_empty(),"expired channel DTO")
	check(missile_core.preview_missiles_action("a",100)=="OK","pushback channel")
	missile_core._damage("a",1,"b",105,2136,0x00020000)
	check(missile_core.executor.channel_view(missile_players["a"],105)["end_tick"]==168,"channel first shortening")
	missile_core._damage("a",1,"b",110,133,0x00080000)
	check(missile_core.executor.channel_view(missile_players["a"],110)["end_tick"]==168,"periodic no channel shortening")
	missile_core._damage("a",1,"b",115,2136,0x00020000)
	check(missile_core.executor.channel_view(missile_players["a"],115)["end_tick"]==145,"second shortening")
	missile_core._damage("a",1,"b",120,2136,0x00020000)
	check(missile_core.executor.channel_view(missile_players["a"],120)["end_tick"]==145,"third shortening rejected")
	missile_core.step(130)
	missile_core.step(138)
	missile_core.step(190)
	check(missile_players["b"]["hp"]==101,"shortened channel one child")
	var miss_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var miss_core: CombatCore = CombatCore.new(miss_players,rank_book,[])
	check(miss_core.executor.configure_character_preview(miss_players,inputs,channel_owned,func() -> Dictionary: return {"hit":0,"crit":0.0,"resist":0.5}),"child miss context")
	check(miss_core.preview_missiles_action("a",1)=="OK","parent does not roll magic miss")
	miss_core.step(31)
	miss_core.step(39)
	check(miss_players["b"]["hp"]==197 and miss_core.executor.last_resolution["status"]=="MISS","independent child magic miss")
	check(locked.preview_missiles_action("a",1)=="SOURCE_NOT_VERIFIED","locked automatic channel rejected")
	# Racial immunity and category cooldown: only audited supported CC
	# mechanic 17 is dispatched; no PvP trinket grant.
	var racial_state = preload("res://server/combat/RacialControl.gd").new()
	check(racial_state.load_pinned()==OK,"racial trigger hash")
	check(racial_state.activate(59752,5,1)=="WRONG_RACE","racial wrong race")
	check(racial_state.activate(59752,1,1)=="OK","Human source racial")
	check(racial_state.cooldown_end(59752)==3601 and racial_state.category_end(1166)==1351,"Human 120s own / 45s shared category")
	check(racial_state.immune_to(17,1) and not racial_state.immune_to(17,4),"Human 100ms immunity")
	check(racial_state.blocks_whole_spell(118,1) and racial_state.blocks_whole_spell(6136,1),"spell-level mechanic immunity")
	check(not racial_state.blocks_whole_spell(116,1) and not racial_state.blocks_whole_spell(122,1),"partial immunity preserves damage")
	check(racial_state.filter_fresh_spell(6136,data.spells[6136],1).is_empty(),"Chilled whole spell blocked")
	var filtered_frost: Dictionary=racial_state.filter_fresh_spell(116,data.spells[116],1)
	check(filtered_frost["effects"].size()==2 and int(filtered_frost["effects"][0]["kind"])==2 and int(filtered_frost["effects"][1]["aura"])==118,"Frostbolt preserves damage and nonimmune effect")
	check(racial_state.filter_fresh_spell(116,data.spells[116],4)["effects"].size()==3,"fresh effects restored at exact expiry")
	check(racial_state.activate(59752,1,1351)=="COOLDOWN","shared expiry does not reset own cooldown")
	var undead_state = preload("res://server/combat/RacialControl.gd").new()
	check(undead_state.load_pinned()==OK and undead_state.activate(7744,5,1)=="OK","Undead source racial")
	check(undead_state.cooldown_end(7744)==3601 and undead_state.category_end(1182)==1351 and undead_state.category_end(1166)==1351,"Undead own and category cooldown")
	check(undead_state.immune_to(1,1) and undead_state.immune_to(5,1) and undead_state.immune_to(10,1) and not undead_state.immune_to(17,1),"WotF charm fear sleep not polymorph")
	var racial_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var racial_core: CombatCore = CombatCore.new(racial_players,rank_book,[])
	var racial_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,59752,118],"base_skills":{}},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168,7744,118],"base_skills":{}}}
	check(racial_core.executor.configure_character_preview(racial_players,inputs,racial_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"racial explicit ownership")
	check(racial_core.preview_racial_action("a",7744,1)=="NOT_LEARNED","no other racial grant")
	check(racial_core.preview_cc_action("b",118,1)=="OK","Poly Human")
	racial_core.step(46)
	check(racial_players["a"]["source_control"].disoriented(),"Human controlled")
	check(racial_core.preview_racial_action("a",59752,46)=="OK" and not racial_players["a"]["source_control"].disoriented(),"Human removes Poly")
	check(racial_core.preview_cc_action("a",118,47)=="OK","Poly Undead")
	racial_core.step(92)
	check(racial_players["b"]["source_control"].disoriented(),"Undead controlled")
	check(racial_core.preview_racial_action("b",7744,92)=="CONTROLLED" and racial_players["b"]["source_control"].disoriented() and not racial_players["b"].has("source_racial"),"WotF rejects Poly without cooldown")
	racial_players["b"]["source_control"].remove(118,preload("res://server/combat/SourceManaSchedule.gd").tick_ms(93))
	check(racial_core.preview_racial_action("b",7744,93)=="OK","WotF available after Poly")
	# Existing root and snare removed, DR retained, subsequent damage not
	# immunized. Fresh Nova root is suppressed during immunity.
	var racial_root_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var racial_root_core: CombatCore = CombatCore.new(racial_root_players,rank_book,[])
	var root_owned: Dictionary = racial_owned.duplicate(true)
	root_owned["b"]["known_ids"].append(122)
	root_owned["b"]["known_ids"].append(116)
	check(racial_root_core.executor.configure_character_preview(racial_root_players,inputs,root_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"root racial context")
	check(racial_root_core.preview_cc_action("b",122,1)=="OK" and racial_root_players["a"]["source_control"].rooted(),"root applied")
	check(racial_root_core.action("b",1,46)=="OK","snare cast")
	racial_root_core.step(91)
	racial_root_core.step(97)
	check(float(racial_root_players["a"]["source_auras"].modifiers(97)["movement_pct"])<0.0,"snare applied")
	check(racial_root_core.apply_validated_root("b","a",97)>0 and racial_root_players["a"]["source_control"].rooted(),"root present before racial removal")
	check(racial_root_core.preview_racial_action("a",59752,98)=="OK" and not racial_root_players["a"]["source_control"].rooted() and racial_root_players["a"]["source_auras"].modifiers(98)["movement_pct"]==0,"Human removes root and snare")
	check(racial_root_core.apply_validated_root("b","a",99)==0,"active immunity rejects root")
	var immune_hp: int=int(racial_root_players["a"]["hp"])
	racial_root_core.executor._apply_cc(racial_root_players,"b","a",118,99)
	check(racial_root_core.executor.last_resolution["status"]=="IMMUNE" and int(racial_root_players["a"]["hp"])==immune_hp and not racial_root_players["a"]["source_control"].disoriented(),"Polymorph reports immune before hit")
	check(racial_root_core.apply_validated_root("b","a",101)>0 and racial_root_players["a"]["source_control"].rooted(),"root after immunity expiry")
	# Child crit snapshot and resistance in restricted resolver.
	var crit_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var crit_core: CombatCore = CombatCore.new(crit_players,rank_book,[])
	check(crit_core.executor.configure_character_preview(crit_players,inputs,channel_owned,func() -> Dictionary: return {"hit":400,"crit":0.0,"resist":0.5}),"child crit context")
	check(crit_core.preview_missiles_action("a",1)=="OK","crit channel")
	crit_core.step(31)
	crit_core.step(39)
	check(crit_players["b"]["hp"]==161 and crit_core.executor.last_resolution["critical"],"child current caster critical damage")
	check(float(crit_core.executor._resolution.channel_crit_snapshot("a"))==0.0,"NONE parent zero crit override")
	crit_players["b"]["position"]=Vector2(0,31)
	crit_core.step(61)
	check(not crit_core.executor.channel_active(crit_players["a"]),"target beyond tolerated range cancels")
	# Spellpower and resistance are test modifier inputs, not gameplay defaults.
	var resist_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var resist_core: CombatCore = CombatCore.new(resist_players,rank_book,[])
	var resist_inputs: Dictionary = inputs.duplicate(true)
	resist_inputs["a"]["spell_power"]=100
	resist_inputs["b"]["effective_resistance"]=50.0
	var launch_roll: Dictionary = {"hit":400,"crit":0.9,"resist":0.5}
	check(resist_core.executor.configure_character_preview(resist_players,resist_inputs,channel_owned,func() -> Dictionary: return launch_roll.duplicate()),"child resistance context")
	check(resist_core.preview_missiles_action("a",1)=="OK","resisted child channel")
	resist_core.step(31)
	launch_roll["hit"]=0
	launch_roll["crit"]=0.0
	resist_core.movement(resist_players["a"],Vector2(1,0),32)
	resist_core.step(39)
	check(resist_players["b"]["hp"]==177 and resist_core.executor.last_resolution["resisted"]==19,"launch snapshot 39 raw+power minus 19 resisted")
	resist_core.step(61)
	check(resist_players["b"]["hp"]==177 and resist_core.channel_events.is_empty(),"cancel retains launched missile only")
	# Ordinary projectile keeps hit and crit at launch.
	var launch_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var launch_core: CombatCore = CombatCore.new(launch_players,rank_book,[])
	var direct_owned: Dictionary = channel_owned.duplicate(true)
	direct_owned["a"]["known_ids"].append(116)
	var direct_roll: Dictionary = {"hit":400,"crit":0.9,"resist":0.5}
	check(launch_core.executor.configure_character_preview(launch_players,inputs,direct_owned,func() -> Dictionary: return direct_roll.duplicate()),"ordinary projectile context")
	check(launch_core.action("a",1,1)=="OK","Frostbolt cast")
	launch_core.step(46)
	check(launch_core.executor.impacts.size()==1 and launch_players["b"]["hp"]==197,"Frostbolt launch not impact")
	direct_roll["hit"]=0
	direct_roll["crit"]=0.0
	launch_core.step(52)
	check(launch_core.executor.last_resolution.get("status")=="HIT" and not launch_core.executor.last_resolution.get("critical",true) and launch_players["b"]["hp"]<197,"ordinary projectile launch hit and crit preserved")
	check(locked.preview_racial_action("a",59752,1)=="SOURCE_NOT_VERIFIED","locked racial rejected")
	# A closed scope can derive modifiers from source absence instead of
	# trusting external zero-filled inputs. All starter passives mandatory.
	var naked_players: Dictionary = {"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var naked_core: CombatCore = CombatCore.new(naked_players,rank_book,[])
	var naked_owned: Dictionary = {"a":{"race":1,"class_id":8,"level":10,"known_ids":[133,168,20597,20598,20599,20864,58985,59752],"base_skills":{},"equipment":[],"talents":[],"external_auras":[]},
		"b":{"race":5,"class_id":8,"level":10,"known_ids":[133,168,5227,7744,20577,20579],"base_skills":{},"equipment":[],"talents":[],"external_auras":[]}}
	check(naked_core.configure_naked_preview(naked_owned,0,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"closed source modifier context")
	if naked_core._combat_refs==null:
		quit(1)
		return
	check(naked_core.action("a",1,1)=="NOT_LEARNED","closed scope does not grant trainer candidate")
	check(naked_core.action("a",2,1)=="OK","persisted starter cast")
	naked_core.step(91)
	naked_core.step(98)
	check(naked_players["b"]["hp"]<197,"closed scope actual hit")
	var context_model = preload("res://server/combat/NakedMageContext.gd")
	var invalid_scope: Dictionary = naked_owned.duplicate(true)
	invalid_scope["a"]["equipment"]=[35]
	check(context_model.build(naked_players,invalid_scope).is_empty(),"unverified equipment rejected")
	invalid_scope=naked_owned.duplicate(true)
	invalid_scope["a"]["known_ids"].erase(20598)
	check(context_model.build(naked_players,invalid_scope).is_empty(),"missing racial passive rejected")
	invalid_scope=naked_owned.duplicate(true)
	invalid_scope["b"].erase("external_auras")
	check(context_model.build(naked_players,invalid_scope).is_empty(),"missing explicit scope rejected")
	check(not locked.configure_naked_preview(naked_owned,0),"locked context rejected")
	# Health GT and symmetric PvP reference boundaries, closed scope only.
	var health_model=preload("res://server/combat/SourceHealthSchedule.gd").new()
	check(health_model.load_pinned(0)==OK,"pinned health GT pack")
	check(health_model.normal_amount(50)==10 and health_model.normal_amount(60)==11,"source spirit split at 50 and low-level rate")
	var ref_model=preload("res://server/combat/PvpCombatReferences.gd").new()
	ref_model.engage("a","b",100,false)
	check(not ref_model.in_combat("a",100),"no initial aggro without combat")
	ref_model.engage("a","b",100,true)
	check(ref_model.in_combat("a",5099) and ref_model.in_combat("b",5099),"mutual five-second PvP reference")
	check(not ref_model.in_combat("a",5100),"exact timeout boundary")
	ref_model.engage("a","b",200,true)
	ref_model.engage("b","a",300,false)
	check(ref_model.in_combat("a",5299) and not ref_model.in_combat("b",5300),"refresh existing engagement")
	ref_model.remove("a")
	check(not ref_model.in_combat("b",400),"death/disconnect removes both references")
	check(naked_core._combat_refs.in_combat("a",SourceMana.tick_ms(98)) and naked_core._combat_refs.in_combat("b",SourceMana.tick_ms(98)),"actual Fireball establishes PvP reference")
	naked_players["b"]["hp"]=100
	naked_players["b"]["source_auras"].instances.clear()
	naked_core.step(120)
	check(naked_players["b"]["hp"]==100,"no ordinary HP regeneration during combat")
	naked_core._combat_refs.clear()
	naked_core.step(180)
	var recovered: int=100+health_model.normal_amount(int(naked_players["b"]["source_stats"]["spirit"]))
	check(naked_players["b"]["hp"]==recovered,"out-of-combat source HP tick")
	naked_core.step(180)
	check(naked_players["b"]["hp"]==recovered,"no duplicate health tick")
	# Reconnect cannot reactivate pending projectiles or casts from before disconnect.
	var resume_players: Dictionary={"a":{"position":Vector2(0,0),"peer":2,"team":1,"target":"b","received":0,"queue":[]},
		"b":{"position":Vector2(0,3),"peer":3,"team":2,"target":"a","received":0,"queue":[]}}
	var resume_core: CombatCore=CombatCore.new(resume_players,rank_book,[])
	check(resume_core.executor.configure_character_preview(resume_players,inputs,direct_owned,func() -> Dictionary: return {"hit":400,"crit":0.9,"resist":0.5}),"resume context")
	check(resume_core.action("a",1,1)=="OK","cast before target disconnect")
	resume_core.on_peer_disconnected("b")
	check(resume_players["a"]["cast"].is_empty(),"pending cast targeting disconnected player cancelled")
	resume_core.step(46)
	check(resume_players["b"]["hp"]==197,"cancelled cast cannot hit")
	check(resume_core.action("a",1,47)=="OK","new cast after reconnect")
	resume_core.step(92)
	check(resume_core.executor.impacts.size()==1,"projectile before disconnect")
	resume_players["a"]["name"]="mage_a"
	resume_players["b"]["name"]="mage_b"
	var projectile_dto: Array[Dictionary]=resume_core.executor.projectile_view(resume_players,92)
	check(projectile_dto.size()==1 and projectile_dto[0]["spell"]==116 and projectile_dto[0]["source"]=="mage_a" and projectile_dto[0]["target"]=="mage_b","server projectile visual DTO")
	check(projectile_dto[0]["launch_tick"]==92 and projectile_dto[0]["due_tick"]>92 and not projectile_dto[0].has("prepared") and not projectile_dto[0].has("raw"),"projectile timing without combat internals")
	var spent: int=int(resume_players["a"]["mana"])
	resume_core.on_peer_disconnected("b")
	resume_players["b"]["peer"]=0
	resume_players["b"]["peer"]=9
	resume_core.step(100)
	check(resume_core.executor.impacts.is_empty() and resume_players["b"]["hp"]==197,"old projectile discarded across reconnect")
	check(resume_core.executor.projectile_view(resume_players,100).is_empty(),"cancelled projectile absent from snapshot")
	check(int(resume_players["a"]["mana"])==spent,"disconnect does not refund launched cast")
	var utility_model=preload("res://server/combat/CannibalizeController.gd").new()
	check(utility_model.load_pinned()==OK and utility_model.definition["heal_pct"]==7,"pinned Cannibalize source")
	var utility_player: Dictionary={"hp":100,"max_hp":197,"peer":3,"source_control":ControlState.new(),"source_auras":Auras.new()}
	check(utility_model.start(utility_player,1),"utility clock starts")
	check(utility_model.advance(utility_player,60)==0,"no early heal")
	check(utility_model.advance(utility_player,61)==13,"first exact seven percent heal")
	check(utility_model.advance(utility_player,61)==0,"no duplicate heal")
	check(utility_model.advance(utility_player,301)==52 and utility_player["hp"]==165 and not utility_model.active(utility_player),"five total ticks and expiry")
	check(utility_model.start(utility_player,302),"restart utility clock")
	utility_model.interrupt(utility_player,0x2)
	check(not utility_model.active(utility_player) and utility_model.advance(utility_player,602)==0,"damage cancels utility without residual ticks")
	utility_player["hp"]=196
	check(utility_model.start(utility_player,603),"utility cap case")
	check(utility_model.advance(utility_player,663)==1 and utility_player["hp"]==197,"heal capped at max HP")
	utility_model.interrupt(utility_player,0x8)
	check(not utility_model.active(utility_player),"movement interrupts utility")
	var bag_model=preload("res://server/combat/ConjuredBackpack.gd").new()
	check(bag_model.load_pinned(196)==OK,"conjured source inventory pack")
	var bag: Array=bag_model.new_bag()
	check(bag_model.store_conjured(bag,587)==10 and bag_model.count(bag,5349)==10,"source ten muffins")
	check(bag_model.store_conjured(bag,5504)==14 and bag_model.count(bag,5350)==14,"source fourteen waters")
	check(bag_model.store_conjured(bag,5505)==2 and bag_model.count(bag,2288)==2,"source two fresh waters")
	check(bag_model.take_one(bag,5350) and bag_model.count(bag,5350)==13,"consume one stack item")
	check(bag_model.store_conjured(bag,587)==10 and bag_model.count(bag,5349)==20,"merge existing stack")
	check(bag_model.store_conjured(bag,7268)==0 and not bag_model.take_one(bag,35),"unsupported item and payload rejected")
	var full: Array=bag_model.new_bag()
	for i: int in range(16):
		full[i]={"id":5349,"count":20}
	full[0]["count"]=19
	check(bag_model.store_conjured(full,587)==1 and bag_model.count(full,5349)==320,"source partial capacity")
	check(bag_model.store_conjured(full,587)==0,"full inventory bounded")
	full[0]["count"]=21
	check(not bag_model.valid(full) and bag_model.store_conjured(full,587)==0,"invalid bag rejected")
	var consumption=preload("res://server/combat/SourceConsumption.gd").new()
	var consumption_state=preload("res://server/combat/ConsumptionState.gd")
	check(consumption._numeric_signature([1.0,0.0],[1,0]),"JSON numeric signature normalization")
	check(not consumption._numeric_signature([1.5,0.0],[1,0]),"fractional source signature rejected")
	var configured_consumption: bool=consumption.configure(bag_model)
	check(configured_consumption,"closed consumption spell and item signatures")
	if not configured_consumption:
		quit(1)
		return
	var eater: Dictionary={"hp":100,"peer":1,"source_backpack":bag}
	check(consumption.consume(eater,5349,1,10,true,false,false)=="IN_COMBAT","food rejects combat")
	check(consumption.consume(eater,5349,1,10,false,true,false)=="MOVING","food rejects movement")
	check(consumption.consume(eater,5349,1,10,false,false,true)=="CONTROLLED","food rejects CC")
	check(bag_model.count(bag,5349)==20 and not eater.has("source_seated"),"rejected use has no effects")
	check(consumption.consume(eater,5349,1,10,false,false,false)=="OK","food consumes one")
	check(bag_model.count(bag,5349)==19 and consumption_state.amount(eater,"food",1)==17,"food aura and charge")
	check(consumption.consume(eater,5350,1,10,false,false,false)=="OK","drink coexists with food")
	check(consumption_state.amount(eater,"drink",1)==42 and consumption_state.amount(eater,"food",1)==17,"source non-arena regen values")
	check(consumption.consume(eater,2288,30,10,false,false,false)=="COOLDOWN","shared drink category")
	check(bag_model.count(bag,2288)==2,"cooldown rejection preserves charge")
	check(consumption.consume(eater,2288,31,10,false,false,false)=="OK","category expires at source duration")
	check(consumption_state.amount(eater,"drink",31)==104 and bag_model.count(bag,2288)==1,"higher drink replaces same-kind aura")
	check(consumption_state.view(eater,31).size()==2,"food and drink aura DTO")
	check(health_model.normal_amount(50,17,true)==floori((50.0*float(health_model._ratios["gtOCTRegenHP"])*1.406+17.0*0.4)*1.5),"food plus seated source formula")
	consumption_state.advance(eater,541)
	check(consumption_state.amount(eater,"food",541)==0 and consumption_state.amount(eater,"drink",541)==104,"independent expiry")
	consumption_state.stand(eater)
	check(not eater.has("source_seated") and consumption_state.view(eater,542).is_empty(),"stand cancels both auras")
	check(int(eater["source_item_cooldowns"][59])==61,"standing preserves item cooldown")
	check(consumption.consume(eater,35,542,10,false,false,false)=="INVALID_ACTION","unsupported items rejected")
	print("M05_SOURCE_RUNTIME_CHECKS ",checks," failures=",failures)
	if failures==0:
		print("M05_SOURCE_RUNTIME_PASS")
	quit(0 if failures==0 else 1)
