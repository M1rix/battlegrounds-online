extends RefCounted
## Transitional adapter around existing authoritative player dictionary.
## No second mutable HP/mana copy; migration to typed storage follows the audit.
var id: String
var state: Dictionary

func _init(key: String, player: Dictionary, max_hp: int, max_mana: int) -> void:
	id = key
	state = player
	state.merge({"hp":max_hp, "mana":max_mana, "max_hp":max_hp, "max_mana":max_mana,
		"gcd":0, "cooldowns":{}, "cast":{}, "respawn":0, "kills":0, "deaths":0,
		"slow":0, "burn":{}, "last_mana_use_tick":-1, "last_event":"", "spawn":player["position"]})

func alive() -> bool:
	return int(state["hp"]) > 0

func online() -> bool:
	return int(state["peer"]) != 0

func clear_effects() -> void:
	state["cast"] = {}
	state.erase("source_cannibalize")
	if state.get("source_inventory_pending",{}).get("kind")=="consume":
		state["source_inventory_pending"]["cancelled"]=true
	state.erase("source_consumption")
	state.erase("source_seated")
	state.erase("source_moving")
	state["burn"] = {}
	state["slow"] = 0
	if state.has("source_auras"):
		state["source_auras"].instances.clear()
		state["armor"] = state["base_armor"]
	if state.has("source_control"):
		state["source_control"].clear_on_death()
	if state.has("source_channel"):
		state["source_channel"].cancel()
	if state.has("source_racial"):
		state["source_racial"].clear_immunity()

func respawn() -> void:
	state["hp"] = state["max_hp"]
	state["mana"] = state["max_mana"]
	state["position"] = state["spawn"]
	state["respawn"] = 0
	state["last_mana_use_tick"] = -1
	state["gcd"] = 0
	# Player::ResurrectPlayer and BG spirit-healer restore health/power,
	# not spell history. Keep source cooldowns across match deaths.
	if not state.has("source_auras"):
		state["cooldowns"] = {}
	state["ack"] = state["received"]
	state["queue"] = []
	state["last_event"] = "RESPAWNED"
