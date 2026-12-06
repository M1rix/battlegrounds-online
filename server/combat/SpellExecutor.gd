extends RefCounted
const Book = preload("res://server/match/SpellBook.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
const Cast = preload("res://server/combat/CastController.gd")
const Cooldowns = preload("res://server/combat/CooldownManager.gd")
const Auras = preload("res://server/combat/AuraEngine.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const SourceRules = preload("res://server/combat/SourceRules.gd")
const SourceAura = preload("res://server/combat/SourceAuraState.gd")
const SourceControl = preload("res://server/combat/CrowdControlState.gd")
const SourceMana = preload("res://server/combat/SourceManaSchedule.gd")
const Channel = preload("res://server/combat/ChannelController.gd")
const Racial = preload("res://server/combat/RacialControl.gd")
const Cannibalize=preload("res://server/combat/CannibalizeController.gd")
var _cannibalize: Cannibalize
const Backpack=preload("res://server/combat/ConjuredBackpack.gd")
var _backpack: Backpack
const Consumption = preload("res://server/combat/SourceConsumption.gd")
const ConsumptionState = preload("res://server/combat/ConsumptionState.gd")
var _consumption: Consumption
var book: Book
var validator: Target
var damage: Callable
var impacts: Array[Dictionary] = []
var _projectile_sequence: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
const SourceResolution = preload("res://server/combat/SourceResolution.gd")
var _resolution: SourceResolution
var _test_rolls: Callable
var last_resolution: Dictionary = {}
const PvpRefs = preload("res://server/combat/PvpCombatReferences.gd")
var combat_refs: PvpRefs
var _verified_child_spell: Dictionary = {}
const Acquisition = preload("res://server/combat/AcquisitionCatalog.gd")
const Learned = preload("res://server/combat/LearnedSpellState.gd")
var _learned: Learned
const Stats = preload("res://server/combat/StatCalculator.gd")
var _stat_bases: Dictionary = {}

func _init(spellbook: Book, target_validator: Target, damage_callback: Callable) -> void:
	book = spellbook
	validator = target_validator
	damage = damage_callback
	rng.randomize()

# Test-only setup; no LobbyHost call or RPC. Never enable for SOURCE_LOCKED.
func configure_resolved_preview(players: Dictionary,inputs: Dictionary,rolls: Callable = Callable()) -> bool:
	if book.ruleset!="SOURCE_PREVIEW":
		return false
	var context: SourceResolution = SourceResolution.new()
	if not context.configure(players,book.source_rules.profiles,inputs):
		return false
	_resolution=context
	_test_rolls=rolls
	return true

# Explicit ownership and racial-context harness; no lobby/RPC entry point.
# Existing raw golden fixtures remain separate. Neither catalog nor level
# alone may make a spell usable in this profile.
func configure_character_preview(players: Dictionary,inputs: Dictionary,snapshots: Dictionary,rolls: Callable = Callable()) -> bool:
	if book.ruleset!="SOURCE_PREVIEW":
		return false
	var catalog: Acquisition = Acquisition.new()
	if catalog.load_pinned()!=OK:
		return false
	var state: Learned = Learned.new()
	if not state.configure(catalog,players,snapshots):
		return false
	var profiles: Dictionary = book.source_rules.racial_preview_profiles()
	if profiles.is_empty():
		return false
	var context: SourceResolution = SourceResolution.new()
	if not context.configure(players,profiles,inputs):
		return false
	_learned=state
	_resolution=context
	_test_rolls=rolls
	_stat_bases.clear()
	for key: Variant in players:
		_stat_bases[key]=profiles[1 if int(players[key]["team"])==1 else 5].duplicate(true)
		refresh_stats(players,str(key),0,true)
	return true

func configure_utility_preview() -> bool:
	if book.ruleset!="SOURCE_PREVIEW" or _learned==null or _resolution==null:
		return false
	var model: Cannibalize=Cannibalize.new()
	if model.load_pinned()!=OK:
		return false
	var backpack: Backpack=Backpack.new()
	if backpack.load_pinned(int(book.source_rules.profiles[1]["base_mana"]))!=OK:
		return false
	var consumption: Consumption=Consumption.new()
	if not consumption.configure(backpack):
		return false
	_consumption=consumption
	_backpack=backpack
	_cannibalize=model
	return true

# Durable inventory uses a projected operation, not a provisional grant.
# Only a matching committed adapter response may install the new bag.
func initialize_persisted_backpack(p: Dictionary,bag: Array,revision: int) -> bool:
	if _backpack==null or not _backpack.valid(bag) or revision<0:
		return false
	p["source_backpack"]=bag.duplicate(true)
	p["source_inventory_revision"]=revision
	return true

func complete_inventory(p: Dictionary,bag: Array,revision: int,quantity: int,tick: int) -> bool:
	var pending: Dictionary=p.get("source_inventory_pending",{})
	if pending.is_empty() or _backpack==null or not _backpack.valid(bag) or bag!=pending["bag"] or revision!=int(pending["revision"])+1 or quantity!=int(pending["quantity"]):
		return false
	p["source_backpack"]=bag.duplicate(true)
	p["source_inventory_revision"]=revision
	p.erase("source_inventory_pending")
	if pending["kind"]=="consume":
		p["source_item_cooldowns"]=pending["cooldowns"]
		if not bool(pending.get("cancelled",false)) and int(p["hp"])>0 and int(p["peer"])!=0:
			p["source_consumption"]=pending["auras"]
			p["source_seated"]=true
			ConsumptionState.advance(p,tick)
		p["last_event"]="CONSUMED_%d" % int(pending["source_id"])
	else:
		p["last_event"]="CONJURED_%d" % int(pending["item_id"])
	return true

func initialize_backpack(p: Dictionary) -> void:
	if _backpack!=null and not p.has("source_backpack"):
		p["source_backpack"]=_backpack.new_bag()

func backpack_view(p: Dictionary) -> Array[Dictionary]:
	return _backpack.view(p.get("source_backpack",[])) if _backpack!=null else []

func preview_consume_action(players: Dictionary,key: String,id: int,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _consumption==null or _learned==null or combat_refs==null:
		return "SOURCE_NOT_VERIFIED"
	if not players.has(key):
		return "NOT_IN_MATCH"
	var p: Dictionary=players[key]
	if int(p["hp"])<=0 or int(p["peer"])==0:
		return "NOT_ALIVE"
	if not p["cast"].is_empty() or channel_active(p):
		return "CASTING"
	var cc: SourceControl=p["source_control"]
	cc.advance(SourceMana.tick_ms(tick))
	if p.has("source_inventory_pending"):
		return "INVENTORY_PENDING"
	var durable: bool=p.has("source_inventory_revision")
	var draft: Dictionary=p
	if durable:
		draft={"hp":p["hp"],"peer":p["peer"],"source_backpack":p["source_backpack"].duplicate(true),
			"source_consumption":p.get("source_consumption",{}).duplicate(true),"source_item_cooldowns":p.get("source_item_cooldowns",{}).duplicate(true)}
	var result: String=_consumption.consume(draft,id,tick,10,combat_refs.in_combat(key,SourceMana.tick_ms(tick)),bool(p.get("source_moving",false)),cc.disoriented())
	if result=="OK":
		if durable:
			p["source_inventory_pending"]={"kind":"consume","source_id":id,"revision":p["source_inventory_revision"],
				"bag":draft["source_backpack"],"quantity":1,"auras":draft["source_consumption"],"cooldowns":draft["source_item_cooldowns"]}
		else:
			p["last_event"]="CONSUMED_%d" % id
	return result

func conjure_view(key: String) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if _backpack==null or _learned==null:
		return result
	for id: Variant in _backpack.spells:
		if _learned.knows(key,int(id)):
			var d: Dictionary=_backpack.spells[id]
			result.append({"id":int(id),"name":d["name"],"cost":d["cost"],"cast_ticks":d["cast"]})
	return result

func preview_conjure_action(players: Dictionary,key: String,id: int,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _backpack==null or _learned==null:
		return "SOURCE_NOT_VERIFIED"
	if not _backpack.spells.has(id):
		return "INVALID_ACTION"
	if not _learned.knows(key,id):
		return "NOT_LEARNED"
	if not players.has(key) or int(players[key]["hp"])<=0 or int(players[key]["peer"])==0:
		return "NOT_ALIVE"
	var p: Dictionary=players[key]
	if p["source_control"].disoriented():
		return "CONTROLLED"
	if not p["cast"].is_empty() or _missiles_active(p):
		return "CASTING"
	var status: String=Cooldowns.validate(p,id,tick)
	if status!="OK":
		return status
	var d: Dictionary=_backpack.spells[id]
	if int(p["mana"])<int(d["cost"]):
		return "NO_MANA"
	if p.has("source_inventory_pending"):
		return "INVENTORY_PENDING"
	if not _backpack.valid(p.get("source_backpack",[])):
		return "UNVERIFIED_CONTEXT"
	interrupt_utility(p,0x4)
	Cooldowns.start(p,d,tick)
	Cast.start(p,id,key,int(d["cast"]),tick)
	return "OK"

func _finish_conjure(players: Dictionary,key: String,target: String,id: int,tick: int) -> void:
	if book.ruleset!="SOURCE_PREVIEW" or _learned==null or not _learned.knows(key,id) or key!=target or not players.has(key):
		return
	var p: Dictionary=players[key]
	var d: Dictionary=_backpack.spells[id]
	if int(p["hp"])<=0 or int(p["peer"])==0 or p["source_control"].disoriented() or int(p["mana"])<int(d["cost"]) or not _backpack.valid(p.get("source_backpack",[])):
		p["last_event"]="CAST_FAILED"
		return
	p["mana"]=int(p["mana"])-int(d["cost"])
	if int(d["cost"])>0:
		p["last_mana_use_tick"]=tick
	Cooldowns.commit(p,id,d,tick)
	var durable: bool=p.has("source_inventory_revision")
	var bag: Array=p["source_backpack"].duplicate(true) if durable else p["source_backpack"]
	var created: int=_backpack.store_conjured(bag,id)
	if durable and created>0:
		p["source_inventory_pending"]={"kind":"conjure","source_id":id,"item_id":int(d["item"]),"revision":p["source_inventory_revision"],"bag":bag,"quantity":created}
		p["last_event"]="INVENTORY_PENDING"
	else:
		p["last_event"]="CONJURED_%d" % int(d["item"]) if created>0 else "INVENTORY_FULL"

func utility_definition() -> Dictionary:
	return _cannibalize.definition.duplicate(true) if _cannibalize!=null else {}

func preview_cannibalize_action(players: Dictionary,key: String,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _cannibalize==null or _learned==null:
		return "SOURCE_NOT_VERIFIED"
	if not players.has(key) or int(players[key]["hp"])<=0 or int(players[key]["peer"])==0:
		return "NOT_ALIVE"
	var p: Dictionary=players[key]
	if int(p["team"])!=2 or not _learned.knows(key,20577):
		return "NOT_LEARNED"
	if p["source_control"].disoriented():
		return "CONTROLLED"
	if not p["cast"].is_empty() or channel_active(p):
		return "CASTING"
	var status: String=Cooldowns.validate(p,20577,tick)
	if status!="OK":
		return status
	if int(p["source_auras"].modifiers(tick)["healing_pct"])!=0:
		return "UNVERIFIED_CONTEXT"
	if not _cannibalize.corpse_near(players,key):
		return "NO_EDIBLE_CORPSES"
	if not _cannibalize.start(p,tick):
		return "INVALID_ACTION"
	Cooldowns.start(p,_cannibalize.definition,tick)
	Cooldowns.commit(p,20577,_cannibalize.definition,tick)
	p["last_event"]="CHANNEL_STARTED"
	return "OK"

func interrupt_utility(p: Dictionary,flags: int) -> void:
	if _cannibalize!=null:
		_cannibalize.interrupt(p,flags)

func has_resolved_context() -> bool:
	return book.ruleset=="SOURCE_PREVIEW" and _resolution!=null

# Spell.cpp:7637 launch (even miss, except evade), 2587 impact
# (actual hit only), SpellInfo::HasInitialAggro. DOT ticks use a separate path.
func _engage(players: Dictionary,source: String,target: String,spell: Dictionary,tick: int) -> void:
	if combat_refs!=null and Target.enemy(players,source,target) and spell.has("initial_aggro"):
		combat_refs.engage(source,target,SourceMana.tick_ms(tick),bool(spell["initial_aggro"]))

func _rolls() -> Dictionary:
	if _test_rolls.is_valid():
		return _test_rolls.call()
	# Integer hit roll, independent unit interval crit/resistance samples.
	return {"hit":rng.randi_range(0,9999),"crit":minf(rng.randf(),0.999999999),"resist":minf(rng.randf(),0.999999999)}

func action(players: Dictionary, key: String, slot: int, tick: int) -> String:
	if not Book.SLOT_IDS.has(slot):
		return "UNSUPPORTED_SPELL" if slot >= 1 and slot <= 9 else "INVALID_ACTION"
	return _action_spell(players,key,int(Book.SLOT_IDS[slot]),tick)

func preview_cc_action(players: Dictionary,key: String,spell_id: int,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _resolution==null or spell_id not in [118,122]:
		return "SOURCE_NOT_VERIFIED"
	return _action_spell(players,key,spell_id,tick)

func preview_rank_action(players: Dictionary,key: String,spell_id: int,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _resolution==null or _learned==null or spell_id not in [143,205,7300]:
		return "SOURCE_NOT_VERIFIED"
	return _action_spell(players,key,spell_id,tick)

func preview_buff_action(players: Dictionary,key: String,target: String,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _learned==null or _resolution==null or not book.definitions.has(1459):
		return "SOURCE_NOT_VERIFIED"
	return _action_spell(players,key,1459,tick,target)

# Isolated integration seam: parent outcome is supplied by an already
# validated test hit, never by a network action. Child events are evidence
# only until triggered hit/projectile/proc semantics are implemented.
func preview_channel_action(players: Dictionary,key: String,tick: int,parent_hit: bool) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _resolution==null or _learned==null:
		return "SOURCE_NOT_VERIFIED"
	if not players.has(key) or int(players[key]["hp"])<=0 or int(players[key]["peer"])==0:
		return "NOT_ALIVE"
	if not _learned.knows(key,5143):
		return "NOT_LEARNED"
	var p: Dictionary = players[key]
	if p["source_control"].disoriented():
		return "CONTROLLED"
	if not p["cast"].is_empty() or _missiles_active(p):
		return "CASTING"
	if tick<0:
		return "INVALID_ACTION"
	var channel: Channel = p.get("source_channel") as Channel
	if channel==null:
		channel=Channel.new()
		if channel.load_pinned()!=OK:
			return "SOURCE_NOT_VERIFIED"
	var spell: Dictionary = channel.parent_spell(int(book.source_rules.profiles[1 if int(p["team"])==1 else 5]["base_mana"]))
	if spell.is_empty():
		return "SOURCE_NOT_VERIFIED"
	var status: String = Cooldowns.validate(p,5143,tick)
	if status!="OK":
		return status
	if int(p["mana"])<int(spell["cost"]):
		return "NO_MANA"
	var target: String = str(p["target"])
	status=validator.validate(players,key,target,spell)
	if status!="OK":
		return status
	var crit: float = _resolution.channel_crit_snapshot(key)
	if crit<0.0 or _resolution.channel_crit_snapshot(target)<0.0:
		return "UNVERIFIED_CONTEXT"
	if parent_hit and not channel.start_after_validated_hit(target,tick,crit):
		return "INVALID_ACTION"
	interrupt_utility(p,0x4)
	p["source_channel"]=channel
	p["resolved_channel"]=false
	p["mana"]=int(p["mana"])-int(spell["cost"])
	if int(spell["cost"])>0:
		p["last_mana_use_tick"]=tick
	Cooldowns.start(p,spell,tick)
	Cooldowns.commit(p,5143,spell,tick)
	if parent_hit:
		_engage(players,key,target,channel.definition(),tick)
	p["last_event"]="CHANNEL_STARTED" if parent_hit else "MISS"
	return "OK"

# Restricted automatic parent: DefenseType NONE, hostile target still
# validated. Immunity/reflect and full modifiers are outside this test profile.
func preview_missiles_action(players: Dictionary,key: String,tick: int) -> String:
	var result: String = preview_channel_action(players,key,tick,true)
	if result=="OK":
		players[key]["resolved_channel"]=true
	return result

# Explicit learned racial preview. No normal action slot or item grant.
func preview_racial_action(players: Dictionary,key: String,id: int,tick: int) -> String:
	if book.ruleset!="SOURCE_PREVIEW" or _learned==null or _resolution==null or id not in [59752,7744]:
		return "SOURCE_NOT_VERIFIED"
	if not players.has(key) or int(players[key]["hp"])<=0 or int(players[key]["peer"])==0:
		return "NOT_ALIVE"
	if not _learned.knows(key,id):
		return "NOT_LEARNED"
	var p: Dictionary = players[key]
	# Spell::CheckCasterAuras: WotF cannot cancel Polymorph, so it
	# must reject before starting spell/category cooldown.
	if id==7744 and p["source_control"].disoriented():
		return "CONTROLLED"
	var racial: Racial = p.get("source_racial") as Racial
	if racial==null:
		racial=Racial.new()
		if racial.load_pinned()!=OK:
			return "SOURCE_NOT_VERIFIED"
	var result: String = racial.activate(id,1 if int(p["team"])==1 else 5,tick)
	if result!="OK":
		return result
	interrupt_utility(p,0x4)
	p["source_racial"]=racial
	# Unit::RemoveAurasWithMechanic removes the matching aura, not
	# unrelated positive buffs or DoTs. DR removal keeps its reset timer.
	var cc: SourceControl = p["source_control"]
	for control_id: int in [118,122]:
		if racial.immune_to_spell(control_id,tick):
			cc.remove(control_id,SourceMana.tick_ms(tick))
	var auras: SourceAura = p["source_auras"]
	auras.remove_immune_mechanics(racial,tick)
	p["last_event"]="RACIAL_%d" % id
	return "OK"

func channel_view(p: Dictionary,tick: int) -> Dictionary:
	if book.ruleset=="SOURCE_PREVIEW" and _cannibalize!=null and _cannibalize.active(p):
		return _cannibalize.view(p,tick)
	var channel: Channel = p.get("source_channel") as Channel
	if book.ruleset!="SOURCE_PREVIEW" or channel==null:
		return {}
	return channel.view(tick)

func _missiles_active(p: Dictionary) -> bool:
	var channel: Channel = p.get("source_channel") as Channel
	return channel!=null and channel.active()

func channel_active(p: Dictionary) -> bool:
	return _missiles_active(p) or (_cannibalize!=null and _cannibalize.active(p))

func cancel_channel(p: Dictionary) -> void:
	if _cannibalize!=null:
		_cannibalize.cancel(p)
	var channel: Channel = p.get("source_channel") as Channel
	if channel!=null:
		channel.cancel()

func channel_movement(p: Dictionary) -> void:
	interrupt_utility(p,0x8)
	var channel: Channel = p.get("source_channel") as Channel
	if channel!=null:
		channel.cancel_on_movement()

func cancel_channels_targeting(players: Dictionary,target: String) -> void:
	for p: Dictionary in players.values():
		var channel: Channel = p.get("source_channel") as Channel
		if channel!=null and channel.target()==target:
			channel.cancel()

func advance_channels(players: Dictionary,tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if book.ruleset!="SOURCE_PREVIEW":
		return events
	var keys: Array = players.keys()
	keys.sort()
	for key: Variant in keys:
		var p: Dictionary = players[key]
		if _cannibalize!=null:
			_cannibalize.advance(p,tick)
		var channel: Channel = p.get("source_channel") as Channel
		if channel==null or not channel.active():
			continue
		if not Target.enemy(players,str(key),channel.target()) or p["source_control"].disoriented():
			channel.cancel()
			continue
		events.append_array(_advance_channel(players,str(key),tick))
	return events

func _advance_channel(players: Dictionary,key: String,tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var p: Dictionary = players[key]
	var channel: Channel = p.get("source_channel") as Channel
	if channel==null or not channel.active():
		return events
	if not Target.enemy(players,key,channel.target()) or p["source_control"].disoriented():
		channel.cancel()
		return events
	var position: Vector2 = p["position"]
	if position.distance_to(players[channel.target()]["position"])>channel.retention_range_m():
		channel.cancel()
		return events
	for event: Dictionary in channel.advance(tick):
		event["source"]=key
		events.append(event)
		if bool(p.get("resolved_channel",false)):
			_launch_missile(players,key,channel,event,tick)
	return events

func _launch_missile(players: Dictionary,source: String,channel: Channel,event: Dictionary,tick: int) -> void:
	var target: String = str(event["target"])
	if not Target.enemy(players,source,target) or _resolution==null:
		return
	var child: Dictionary = channel.child()
	var spell: Dictionary = channel.child_spell()
	var raw: int = Damage.roll_effect(Damage.effect_bounds(child["effects"][0],10,int(child["base_level"]),int(child["level"]),int(child["max_level"])),rng)
	# Spell::AddUnitTarget rolls hit at launch, not impact; launch also
	# determines crit. The snapshot is never a client-supplied value.
	_verified_child_spell=spell.duplicate(true)
	var result: Dictionary = _resolution.prepare_direct(source,target,7268,spell,raw,_rolls(),float(event["crit_pct"]))
	if result.get("status") not in ["HIT","MISS","RESIST","DEFLECT"]:
		return
	var from_pos: Vector2 = players[source]["position"]
	var to_pos: Vector2 = players[target]["position"]
	var delay: int = SourceRules.ticks(floori(maxf(5.0,from_pos.distance_to(to_pos)/0.9144)/float(child["speed"])*1000.0))
	# A late simulation step does not backdate a projectile using current positions.
	_queue_projectile({"source":source,"target":target,"id":7268,"due":tick+delay,"resolved":result,"raw":raw,
		"source_deaths":int(players[source]["deaths"]),"target_deaths":int(players[target]["deaths"])},tick,from_pos)
	_engage(players,source,target,spell,tick)
	players[source]["last_event"]="SPELL_LAUNCHED"

func _apply_missile(players: Dictionary,impact: Dictionary,tick: int) -> void:
	var source: String = str(impact["source"])
	var target: String = str(impact["target"])
	if not Target.enemy(players,source,target) or int(players[source]["deaths"])!=int(impact["source_deaths"]) or int(players[target]["deaths"])!=int(impact["target_deaths"]):
		return
	var result: Dictionary = _resolution.finish_direct(source,target,impact["resolved"],_rolls())
	if result.get("status") not in ["HIT","MISS","RESIST","DEFLECT"]:
		return
	last_resolution=result.duplicate(true)
	last_resolution.merge({"spell":7268,"source":source,"target":target,"raw":int(impact["raw"]),"tick":tick})
	players[source]["last_event"]="HIT_7268" if result.get("status")=="HIT" else str(result["status"])
	if result.get("status")=="HIT":
		_engage(players,source,target,_verified_child_spell,tick)
		damage.call(target,int(result["damage"]),source,tick,7268,0x00020000)

func channel_damage(players: Dictionary,key: String,source_spell: int,tick: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not has_resolved_context() or not players.has(key):
		return events
	var channel: Channel = players[key].get("source_channel") as Channel
	if channel==null or not channel.active():
		return events
	if not _allows_damage_pushback(source_spell):
		return events
	events=_advance_channel(players,key,tick)
	var reduction: int = _resolution.pushback_reduction(key)
	if reduction>=0:
		channel.direct_damage_pushback(tick,reduction)
	return events

func _action_spell(players: Dictionary,key: String,spell_id: int,tick: int,explicit_target: String = "") -> String:
	if not players.has(key) or int(players[key]["hp"]) <= 0 or int(players[key]["peer"]) == 0:
		return "NOT_ALIVE"
	var p: Dictionary = players[key]
	if not book.can_execute(spell_id):
		if book.ruleset=="SOURCE_LOCKED" and book.definitions.has(spell_id):
			return "SOURCE_NOT_VERIFIED"
		return "UNSUPPORTED_SPELL"
	if _learned!=null and not _learned.knows(key,spell_id):
		return "NOT_LEARNED"
	var spell: Dictionary = book.definitions[spell_id]
	if spell_id in [143,205,7300,1459] and (_resolution==null or _learned==null):
		return "UNVERIFIED_CONTEXT"
	if spell_id in [118,122] and _resolution==null:
		return "UNVERIFIED_CONTEXT"
	if book.ruleset=="SOURCE_PREVIEW" and p["source_control"].disoriented():
		return "CONTROLLED"
	if not p["cast"].is_empty() or _missiles_active(p):
		return "CASTING"
	var status: String = Cooldowns.validate(p, spell_id, tick)
	if status != "OK":
		return status
	if int(p["mana"]) < int(spell["cost"]):
		return "NO_MANA"
	var target: String = key if bool(spell.get("self",false)) else str(p["target"])
	if bool(spell.get("friendly",false)):
		target=explicit_target
	if _resolution!=null and key!=target and not bool(spell.get("friendly",false)) and not _resolution.ready_for(key,target,spell_id,spell):
		return "UNVERIFIED_CONTEXT"
	var valid: String = validator.validate(players, key, target, spell)
	if valid != "OK":
		return valid
	interrupt_utility(p,0x4)
	Cooldowns.start(p, spell, tick)
	if int(spell["cast"]) > 0:
		Cast.start(p, spell_id, target, int(spell["cast"]), tick)
	else:
		execute(players, key, target, spell_id, tick)
	return "OK"

func execute(players: Dictionary, key: String, target: String, spell_id: int, tick: int) -> void:
	if _backpack!=null and _backpack.spells.has(spell_id):
		_finish_conjure(players,key,target,spell_id,tick)
		return
	if not book.can_execute(spell_id):
		return
	if _learned!=null and not _learned.knows(key,spell_id):
		return
	if spell_id in [143,205,7300,1459] and (_resolution==null or _learned==null):
		return
	if not players.has(key) or (spell_id in [118,122] and _resolution==null):
		return
	var p: Dictionary = players[key]
	var spell: Dictionary = book.definitions[spell_id]
	if book.ruleset=="SOURCE_PREVIEW" and p["source_control"].disoriented():
		return
	if _resolution!=null and key!=target and not bool(spell.get("friendly",false)) and not _resolution.ready_for(key,target,spell_id,spell):
		p["last_event"]="CAST_FAILED"
		return
	if validator.validate(players, key, target, spell) != "OK" or int(p["mana"]) < int(spell["cost"]):
		p["last_event"] = "CAST_FAILED"
		return
	p["mana"] = int(p["mana"]) - int(spell["cost"])
	if book.ruleset=="SOURCE_PREVIEW" and int(spell["cost"])>0:
		p["last_mana_use_tick"]=tick
	Cooldowns.commit(p, spell_id, spell, tick)
	if book.ruleset=="SOURCE_PREVIEW" and spell_id==122:
		for enemy_key: String in validator.area_enemies(players,key,float(spell["radius"])):
			_apply_cc(players,key,enemy_key,spell_id,tick)
		return
	if book.ruleset=="SOURCE_PREVIEW" and spell_id==118:
		_apply_cc(players,key,target,spell_id,tick)
		return
	if book.source_preview:
		var speed: float = float(spell["speed"])
		if speed>0 and key!=target:
			var from_pos: Vector2 = p["position"]
			var to_pos: Vector2 = players[target]["position"]
			var delay: int = SourceRules.ticks(floori(maxf(5.0,from_pos.distance_to(to_pos)/0.9144)/speed*1000.0))
			var impact: Dictionary = {"source":key,"target":target,"id":spell_id,"due":tick+delay}
			if _resolution!=null:
				var raw: int = _direct_raw(spell)
				var prepared: Dictionary = _resolution.prepare_direct(key,target,spell_id,spell,raw,_rolls())
				if prepared.get("status") not in ["HIT","MISS","RESIST","DEFLECT"]:
					p["last_event"]="CAST_FAILED"
					return
				impact["prepared"]=prepared
				impact["raw"]=raw
				impact["source_deaths"]=int(p["deaths"])
				impact["target_deaths"]=int(players[target]["deaths"])
			_queue_projectile(impact,tick,from_pos)
			_engage(players,key,target,spell,tick)
			p["last_event"]="SPELL_LAUNCHED"
		else:
			_apply_source(players,key,target,spell_id,tick)
	elif book.ruleset=="FIXTURE":
		p["last_event"]="HIT_%d" % spell_id
		damage.call(target,int(spell["damage"]),key,tick)
		Auras.apply_legacy(players[target],key,spell_id,tick)

## Match/session boundary: no pre-disconnect pending projectile can hit
## a newly resumed connection. Already applied auras remain match state.
func _queue_projectile(impact: Dictionary,tick: int,origin: Vector2) -> void:
	_projectile_sequence+=1
	impact["visual_id"]=_projectile_sequence
	impact["launch_tick"]=tick
	impact["origin"]=origin
	impacts.append(impact)

# Presentation DTO only. No RNG, internal account keys, damage or authority
# is exposed. Repeated snapshots are idempotent and reconnect needs no history.
func projectile_view(players: Dictionary,tick: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if book.ruleset!="SOURCE_PREVIEW":
		return result
	for impact: Dictionary in impacts:
		var source: String=str(impact["source"])
		var target: String=str(impact["target"])
		if not impact.has_all(["visual_id","launch_tick","origin"]) or not Target.enemy(players,source,target) or int(impact["due"])<=tick:
			continue
		var origin: Vector2=impact["origin"]
		result.append({"id":int(impact["visual_id"]),"spell":int(impact["id"]),"source":str(players[source]["name"]),
			"target":str(players[target]["name"]),"launch_tick":int(impact["launch_tick"]),"due_tick":int(impact["due"]),
			"x":origin.x,"z":origin.y})
	return result

func discard_impacts_for(key: String) -> void:
	var retained: Array[Dictionary]=[]
	for impact: Dictionary in impacts:
		if str(impact["source"])!=key and str(impact["target"])!=key:
			retained.append(impact)
	impacts=retained

func advance_impacts(players: Dictionary,tick: int) -> void:
	if book.ruleset!="SOURCE_PREVIEW":
		impacts.clear()
		return
	# Detach queue before dispatch: damage callbacks can enqueue due
	# channel children; they must survive the current impact iteration.
	var current: Array[Dictionary] = impacts
	impacts=[]
	for impact: Dictionary in current:
		if int(impact["due"])>tick:
			impacts.append(impact)
			continue
		var source: String = str(impact["source"])
		var target: String = str(impact["target"])
		if int(impact["id"])==7268:
			_apply_missile(players,impact,tick)
		elif Target.enemy(players,source,target):
			if impact.has("prepared"):
				if int(players[source]["deaths"])!=int(impact["source_deaths"]) or int(players[target]["deaths"])!=int(impact["target_deaths"]):
					continue
				_apply_source(players,source,target,int(impact["id"]),tick,impact)
			else:
				_apply_source(players,source,target,int(impact["id"]),tick)

func _direct_raw(spell: Dictionary) -> int:
	for effect: Dictionary in spell["effects"]:
		if int(effect["kind"])==2:
			return Damage.roll_effect(Vector2i(int(effect["min"]),int(effect["max"])),rng)
	return 0

func _apply_source(players: Dictionary,source: String,target: String,spell_id: int,tick: int,impact: Dictionary = {}) -> void:
	if book.ruleset!="SOURCE_PREVIEW" or not book.can_execute(spell_id):
		return
	var spell: Dictionary = book.definitions[spell_id]
	players[source]["last_event"]="HIT_%d" % spell_id
	for effect: Variant in spell["effects"]:
		if int(effect["kind"])==2:
			var raw: int = int(impact["raw"]) if impact.has("prepared") else Damage.roll_effect(Vector2i(int(effect["min"]),int(effect["max"])),rng)
			if _resolution!=null:
				var result: Dictionary
				if impact.has("prepared"):
					result=_resolution.finish_direct(source,target,impact["prepared"],_rolls())
				else:
					result=_resolution.resolve(source,target,spell_id,spell,raw,_rolls())
				last_resolution=result.duplicate(true)
				last_resolution.merge({"spell":spell_id,"source":source,"target":target,"raw":raw,"tick":tick})
				if result.get("status")!="HIT":
					players[source]["last_event"]=str(result["status"])
					return
				_engage(players,source,target,spell,tick)
				damage.call(target,int(result["damage"]),source,tick,spell_id,0x00020000)
			else:
				damage.call(target,raw,source,tick)
	if int(players[target]["hp"])>0:
		var aura: SourceAura = players[target]["source_auras"]
		if _resolution!=null and spell_id in [133,143]:
			aura.apply(source,spell_id,spell,tick,rng,func(raw: int) -> Dictionary: return _resolution.periodic_snapshot(source,target,spell_id,spell,raw))
		else:
			var racial: Racial = players[target].get("source_racial") as Racial
			var remaining: Dictionary=spell if racial==null else racial.filter_fresh_spell(spell_id,spell,tick)
			if not remaining.is_empty():
				aura.apply(source,spell_id,remaining,tick,rng)
		players[target]["armor"]=int(players[target]["base_armor"])+int(aura.modifiers(tick)["armor"])
		refresh_stats(players,target,tick)

func apply_periodic_event(players: Dictionary,target: String,event: Dictionary,tick: int) -> void:
	if book.ruleset!="SOURCE_PREVIEW" or not players.has(target) or int(players[target]["hp"])<=0:
		return
	var source: String = str(event["source"])
	if _resolution==null:
		damage.call(target,int(event["amount"]),source,tick)
		return
	# Never fall back to raw damage once explicit resolved context is selected.
	var result: Dictionary = _resolution.resolve_periodic(target,event.get("periodic_snapshot",{}),_rolls())
	last_resolution=result.duplicate(true)
	last_resolution.merge({"spell":int(event["spell"]),"source":source,"target":target,"tick":tick,"periodic":true})
	if result.get("status")=="HIT":
		damage.call(target,int(result["damage"]),source,tick,int(event["spell"]),0x00080000)

# Test-only, resolved spell path. Damage occurs before adding Nova's root;
# a missed spell neither damages nor creates a control aura.
func _apply_cc(players: Dictionary,source: String,target: String,spell_id: int,tick: int) -> void:
	if not has_resolved_context() or not book.can_execute(spell_id) or not Target.enemy(players,source,target):
		return
	var spell: Dictionary = book.definitions[spell_id]
	var racial: Racial=players[target].get("source_racial") as Racial
	# Full spell mechanic immunity precedes hit/crit RNG (Unit.cpp:7664;
	# WorldObject::SpellHitResult). Do not report HIT for an immune Poly.
	if racial!=null and racial.blocks_whole_spell(spell_id,tick):
		last_resolution={"status":"IMMUNE","damage":0,"critical":false,"resisted":0,"spell":spell_id,"source":source,"target":target,"raw":0,"tick":tick}
		players[source]["last_event"]="IMMUNE"
		_engage(players,source,target,spell,tick)
		return
	var raw: int = 0
	for effect: Variant in spell["effects"]:
		if int(effect["kind"])==2:
			raw=Damage.roll_effect(Vector2i(int(effect["min"]),int(effect["max"])),rng)
	var result: Dictionary = _resolution.resolve(source,target,spell_id,spell,raw,_rolls())
	last_resolution=result.duplicate(true)
	last_resolution.merge({"spell":spell_id,"source":source,"target":target,"raw":raw,"tick":tick})
	players[source]["last_event"]=str(result["status"])
	_engage(players,source,target,spell,tick)
	if result["status"]!="HIT":
		return
	ConsumptionState.stand(players[target])
	if spell_id==122:
		damage.call(target,int(result["damage"]),source,tick,spell_id,0x00020000)
	if int(players[target]["hp"])<=0:
		return
	var cc: SourceControl = players[target]["source_control"]
	if racial!=null and racial.immune_to_spell(spell_id,tick):
		return
	var duration: int = cc.apply(book.source_rules.cc_metadata[spell_id],int(players[target]["max_hp"]),SourceMana.tick_ms(tick))
	if duration>0 and spell_id==118:
		Cast.cancel(players[target])
		cancel_channel(players[target])

func _allows_damage_pushback(spell_id: int) -> bool:
	if spell_id==7268:
		return bool(_verified_child_spell.get("damage_pushback",false))
	return bool(book.definitions.get(spell_id,{}).get("damage_pushback",false))

func apply_cast_damage(p: Dictionary,key: String,source_spell: int,tick: int) -> void:
	if not has_resolved_context() or p["cast"].is_empty():
		return
	if not _allows_damage_pushback(source_spell):
		return
	var cast_id: int = int(p["cast"]["id"])
	var definition: Dictionary=book.definitions.get(cast_id,{})
	if definition.is_empty() and _backpack!=null:
		definition=_backpack.spells.get(cast_id,{})
	if definition.is_empty():
		return
	var reduce: int = _resolution.pushback_reduction(key)
	if reduce<0:
		return
	Cast.on_direct_damage(p,tick,int(definition["interrupt_flags"]),reduce)

func refresh_stats(players: Dictionary,key: String,tick: int,force: bool = false) -> void:
	if book.ruleset!="SOURCE_PREVIEW" or not _stat_bases.has(key) or not players.has(key):
		return
	var p: Dictionary = players[key]
	var aura: SourceAura = p["source_auras"]
	var intellect_delta: int = int(aura.modifiers(tick)["intellect"])
	if not force and p.has("source_stats") and int(p["source_stats"]["intellect"])==int(_stat_bases[key]["intellect"])+intellect_delta and int(p["source_stats"]["spirit"])==int(_stat_bases[key]["spirit"]):
		return
	var projected: Dictionary = Stats.project_intellect(_stat_bases[key],intellect_delta,book.source_rules.coefficients)
	Stats.apply_projection(p,projected)
	_resolution.update_profile(key,projected)
