extends RefCounted
## Independent match-local orchestration. No flags, score, network or CTF types.
signal died(key: String)
const Book = preload("res://server/match/SpellBook.gd")
const Combatant = preload("res://server/combat/Combatant.gd")
const Cast = preload("res://server/combat/CastController.gd")
const Auras = preload("res://server/combat/AuraEngine.gd")
const Executor = preload("res://server/combat/SpellExecutor.gd")
const Target = preload("res://server/combat/TargetValidator.gd")
const Damage = preload("res://server/combat/DamageResolver.gd")
const SourceAura = preload("res://server/combat/SourceAuraState.gd")
const SourceMana = preload("res://server/combat/SourceManaSchedule.gd")
const SourceControl = preload("res://server/combat/CrowdControlState.gd")
const NakedContext = preload("res://server/combat/NakedMageContext.gd")
const Racial = preload("res://server/combat/RacialControl.gd")
var _mana_schedule: SourceMana
const HealthSchedule = preload("res://server/combat/SourceHealthSchedule.gd")
const ConsumptionState = preload("res://server/combat/ConsumptionState.gd")
const PvpRefs = preload("res://server/combat/PvpCombatReferences.gd")
var _health_schedule: HealthSchedule
var _combat_refs: PvpRefs
const Confused = preload("res://server/combat/ConfusedMotion.gd")
var _confused: Confused
const RESPAWN_TICKS: int = 300
var players: Dictionary
var units: Dictionary = {}
var executor: Executor
# Internal evidence of due trigger events in the last preview step; no RPC.
var channel_events: Array[Dictionary] = []
var enabled: bool = true
var source_preview: bool = false
var book: Book

func _init(state: Dictionary, spellbook: Book, obstacles: Array[Rect2]) -> void:
	players = state
	book = spellbook
	source_preview = book.source_preview
	executor = Executor.new(book,Target.new(obstacles),_damage)
	for key: Variant in players:
		var p: Dictionary = players[key]
		if source_preview:
			var stats: Dictionary = book.source_rules.profiles[1 if int(p["team"])==1 else 5]
			units[key] = Combatant.new(str(key),p,int(stats["max_hp"]),int(stats["max_mana"]))
			p["base_armor"] = int(stats["armor"])
			p["armor"] = int(stats["armor"])
			p["source_auras"] = SourceAura.new()
			p["source_control"] = SourceControl.new()
		elif book.ruleset=="FIXTURE":
			units[key] = Combatant.new(str(key),p,100,250)
		else:
			# No fabricated fallback for unconfigured data.
			enabled = false

# Test-only until full racial/stat/aura context and network acceptance exist.
func configure_preview_regeneration(inputs: Dictionary,tick: int) -> bool:
	if book.ruleset!="SOURCE_PREVIEW":
		return false
	var schedule: SourceMana = SourceMana.new()
	if not schedule.configure(players,book.source_rules.profiles,inputs,tick):
		return false
	_mana_schedule=schedule
	return true

# Separate isolated opt-in: no assumption that the two implemented passives
# constitute the entire racial context. Never selected by the lobby.
func configure_racial_preview_regeneration(inputs: Dictionary,tick: int) -> bool:
	if book.ruleset!="SOURCE_PREVIEW":
		return false
	var profiles: Dictionary = book.source_rules.racial_preview_profiles()
	if profiles.is_empty():
		return false
	var schedule: SourceMana = SourceMana.new()
	if not schedule.configure(players,profiles,inputs,tick):
		return false
	_mana_schedule=schedule
	return true

# Isolated explicit composition; normal SOURCE_LOCKED cannot select it.
# Failed configuration disables the preview rather than allowing raw damage.
func configure_naked_preview(snapshots: Dictionary,tick: int,rolls: Callable = Callable()) -> bool:
	if book.ruleset!="SOURCE_PREVIEW":
		return false
	var context: Dictionary = NakedContext.build(players,snapshots)
	var health: HealthSchedule=HealthSchedule.new()
	if context.is_empty() or health.load_pinned(tick)!=OK or not executor.configure_character_preview(players,context.get("damage",{}),snapshots,rolls) or not configure_racial_preview_regeneration(context.get("regen",{}),tick) or not executor.configure_utility_preview():
		enabled=false
		return false
	_health_schedule=health
	_combat_refs=PvpRefs.new()
	executor.combat_refs=_combat_refs
	_confused=Confused.new()
	return true

func synchronize() -> void:
	for key: Variant in units.keys():
		if not players.has(key):
			executor.discard_impacts_for(str(key))
			if _combat_refs!=null:
				_combat_refs.remove(str(key))
			units.erase(key)

func on_peer_disconnected(key: String) -> void:
	executor.discard_impacts_for(key)
	# Cancel pending casts bound to the departed target. Match ownership,
	# already applied auras, mana and cooldowns are retained across resume.
	for other: Variant in players:
		var p: Dictionary=players[other]
		if str(p["cast"].get("target",""))==key:
			Cast.cancel(p)
	if _confused!=null:
		_confused.remove(key)
	if _combat_refs!=null:
		_combat_refs.remove(key)
	if players.has(key):
		if players[key].get("source_inventory_pending",{}).get("kind")=="consume":
			players[key]["source_inventory_pending"]["cancelled"]=true
		Cast.cancel(players[key])
		executor.cancel_channel(players[key])
	executor.cancel_channels_targeting(players,key)

# Shared authoritative projection for motor and own-client prediction.
# Read-only: control expiry is advanced by the combat/movement tick.
func forced_motion(p: Dictionary) -> bool:
	return _confused!=null and enabled and int(p["hp"])>0 and p["source_control"].disoriented()

func transform_entry(p: Dictionary) -> int:
	return int(p["source_control"].transform_entry()) if forced_motion(p) else 0

func advance_forced_motion(tick: int) -> void:
	if enabled and _confused!=null:
		_confused.advance(players,tick)

func motion_scale(p: Dictionary,tick: int) -> float:
	if not enabled or int(p["hp"])<=0:
		return 0.0
	if source_preview:
		var cc: SourceControl = p["source_control"]
		if cc.rooted() or cc.disoriented():
			return 0.0
		var aura: SourceAura = p["source_auras"]
		return clampf(1.0+float(aura.modifiers(tick)["movement_pct"])/100.0,0.0,1.0)
	return Auras.movement_scale(p,tick)

func movement(p: Dictionary, axis: Vector2, tick: int) -> Vector2:
	if source_preview:
		var cc: SourceControl = p["source_control"]
		cc.advance(SourceMana.tick_ms(tick))
	var scale: float = motion_scale(p,tick)
	if scale<=0.0:
		return Vector2.ZERO
	if not axis.is_zero_approx():
		ConsumptionState.stand(p)
		executor.channel_movement(p)
		if source_preview and not p["cast"].is_empty():
			p["gcd"] = tick
		Cast.cancel(p)
	return axis.limit_length(1.0)*scale

func action(key: String, slot: int, tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.action(players, key, slot, tick)

func preview_channel_action(key: String,tick: int,parent_hit: bool) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_channel_action(players,key,tick,parent_hit)

func preview_missiles_action(key: String,tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_missiles_action(players,key,tick)

func preview_racial_action(key: String,id: int,tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_racial_action(players,key,id,tick)

func preview_cannibalize_action(key: String,tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_cannibalize_action(players,key,tick)

func preview_buff_action(key: String,target: String,tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_buff_action(players,key,target,tick)

func preview_cc_action(key: String,spell_id: int,tick: int) -> String:
	if not enabled:
		return "MATCH_FINISHED"
	return executor.preview_cc_action(players,key,spell_id,tick)

func _damage(key: String, amount: int, source: String, tick: int,spell_id: int = 0,proc_mask: int = 0) -> void:
	if not enabled or book.ruleset=="SOURCE_LOCKED" or not units.has(key):
		return
	var unit: Combatant = units[key]
	if not unit.alive():
		return
	var p: Dictionary = unit.state
	if book.ruleset=="SOURCE_PREVIEW" and amount>0:
		ConsumptionState.stand(p)
	if book.ruleset=="SOURCE_PREVIEW" and proc_mask!=0:
		executor.interrupt_utility(p,0x2)
		var cc: SourceControl = p["source_control"]
		cc.damage_event(amount,spell_id,SourceMana.tick_ms(tick),true,true,proc_mask)
	p["hp"] = Damage.remaining_health(int(p["hp"]), amount)
	if unit.alive():
		if amount>0 and key!=source and proc_mask==0x00020000:
			executor.apply_cast_damage(p,key,spell_id,tick)
			channel_events.append_array(executor.channel_damage(players,key,spell_id,tick))
		return
	if _combat_refs!=null:
		_combat_refs.remove(key)
	if _confused!=null:
		_confused.remove(key)
	p["deaths"] = int(p["deaths"]) + 1
	p["respawn"] = tick + RESPAWN_TICKS
	unit.clear_effects()
	executor.cancel_channels_targeting(players,key)
	executor.refresh_stats(players,key,tick)
	if _mana_schedule!=null:
		_mana_schedule.clear_fraction(key)
	p["target"] = ""
	p["ack"] = p["received"]
	p["queue"] = []
	p["last_event"] = "DEAD"
	if players.has(source):
		players[source]["kills"] = int(players[source]["kills"]) + 1
	died.emit(key)

func step(tick: int) -> void:
	channel_events.clear()
	if not enabled:
		return
	if book.ruleset=="SOURCE_PREVIEW":
		for p: Dictionary in players.values():
			ConsumptionState.advance(p,tick)
	if book.ruleset=="SOURCE_PREVIEW" and _mana_schedule!=null:
		_mana_schedule.advance(players,tick)
	if _health_schedule!=null:
		_health_schedule.advance(players,_combat_refs,tick)
	var keys: Array = units.keys()
	keys.sort()
	for key: Variant in keys:
		var unit: Combatant = units[key]
		var p: Dictionary = unit.state
		if not unit.alive():
			if tick >= int(p["respawn"]) and unit.online():
				unit.respawn()
			continue
		if source_preview:
			# The separate explicit source-preview scheduler advances mana above.
			var cc: SourceControl = p["source_control"]
			# Player::RegenerateAll / RegenerateHealth: 2s health tick, max HP / 3 while polymorphed.
			# Restricted test clock anchored to match start; no ordinary HP regen assumed.
			if _health_schedule==null and book.ruleset=="SOURCE_PREVIEW" and executor.has_resolved_context() and tick>0 and tick % 60==0 and int(p.get("last_poly_heal_tick",-1))!=tick:
				p["last_poly_heal_tick"]=tick
				cc.advance(SourceMana.tick_ms(tick))
				if cc.disoriented() and unit.online():
					p["hp"]=mini(int(p["max_hp"]),int(p["hp"])+SourceControl.unmodified_polymorph_heal(int(p["max_hp"])))
			cc.advance(SourceMana.tick_ms(tick))
			var aura: SourceAura = p["source_auras"]
			for event: Dictionary in aura.advance(tick):
				executor.apply_periodic_event(players,str(key),event,tick)
			p["armor"] = int(p["base_armor"])+int(aura.modifiers(tick)["armor"])
			executor.refresh_stats(players,str(key),tick)
		elif book.ruleset=="FIXTURE":
			if tick % 30 == 0:
				p["mana"] = mini(int(p["max_mana"]),int(p["mana"])+5)
			var event: Dictionary = Auras.advance(p,tick)
			if not event.is_empty():
				_damage(str(key),int(event["amount"]),str(event["source"]),tick)
	for key: Variant in keys:
		var unit: Combatant = units[key]
		if not unit.alive() or not unit.online():
			continue
		var cast: Dictionary = Cast.take_due(unit.state, tick)
		if not cast.is_empty():
			executor.execute(players, str(key), str(cast["target"]), int(cast["id"]), tick)
	executor.advance_impacts(players,tick)
	channel_events.append_array(executor.advance_channels(players,tick))
	for key: Variant in keys:
		var p: Dictionary = players[key]
		if not str(p["target"]).is_empty() and not Target.enemy(players, str(key), str(p["target"])):
			p["target"] = ""

func finish() -> void:
	enabled = false
	if _confused!=null:
		_confused.clear()
	if _combat_refs!=null:
		_combat_refs.clear()
	executor.impacts.clear()
	channel_events.clear()
	for unit: Variant in units.values():
		unit.clear_effects()
		executor.refresh_stats(players,unit.id,0)
		unit.state["target"] = ""

func validated_melee_event(attacker: String,victim: String,event_mask: int,hit_mask: int,tick: int,spell_type_mask: int = 1,triggered: bool = false) -> bool:
	# Internal event boundary only; current client has no melee RPC.
	if not enabled or book.ruleset!="SOURCE_PREVIEW" or not Target.enemy(players,attacker,victim):
		return false
	var victim_aura: SourceAura = players[victim]["source_auras"]
	var proc_id: int = victim_aura.proc_spell(event_mask,hit_mask,tick,spell_type_mask,triggered)
	if proc_id==0 or not book.definitions.has(proc_id):
		return false
	var racial: Racial = players[attacker].get("source_racial") as Racial
	if racial!=null and racial.blocks_whole_spell(proc_id,tick):
		return false
	var attacker_aura: SourceAura = players[attacker]["source_auras"]
	return attacker_aura.apply(victim,proc_id,book.definitions[proc_id],tick,executor.rng)

# Internal seam for a fully validated hostile root hit; no client action/RPC.
# Frost Nova AoE selection and full hit validation remain separate acceptance gates.
func apply_validated_root(source: String,target: String,tick: int) -> int:
	if not enabled or book.ruleset!="SOURCE_PREVIEW" or not executor.has_resolved_context() or not Target.enemy(players,source,target):
		return 0
	var racial: Racial = players[target].get("source_racial") as Racial
	if racial!=null and racial.immune_to_spell(122,tick):
		return 0
	var cc: SourceControl = players[target]["source_control"]
	return cc.apply(book.source_rules.cc_metadata[122],int(players[target]["max_hp"]),SourceMana.tick_ms(tick))

func aura_view(key: String,tick: int) -> Array[Dictionary]:
	if not source_preview or not players.has(key):
		return []
	var p: Dictionary = players[key]
	var aura: SourceAura = p["source_auras"]
	var cc: SourceControl = p["source_control"]
	var names: Dictionary = {}
	for row: Dictionary in book.source_rules.audited_catalog:
		names[int(row["id"])]=str(row["name"])
	for id: Variant in book.definitions:
		names[int(id)]=str(book.definitions[id]["name"])
	var rows: Array[Dictionary] = aura.view(tick,names)
	rows.append_array(cc.view(tick,names))
	rows.append_array(ConsumptionState.view(p,tick))
	return rows
