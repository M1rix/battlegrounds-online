extends RefCounted
## PvP non-taunt groups only. Unit.cpp:8769–8872; SpellInfo.cpp:2430–2521.
## Millisecond clock, reset strictly after 15 seconds with no active aura.
const RESET_MS: int = 15000
const MULTIPLIERS: Array[float] = [1.0,0.5,0.25,0.0]
var _groups: Dictionary = {}

func level(group: String,now_ms: int) -> int:
	var record: Dictionary = _groups.get(group,{})
	if record.is_empty() or (int(record["stack"])==0 and now_ms-int(record["removed_ms"])>RESET_MS):
		return 0
	return int(record["level"])

func apply(group: String,duration_ms: int,pvp_limit_ms: int,now_ms: int) -> int:
	assert(not group.is_empty() and duration_ms>0 and pvp_limit_ms>=0)
	var previous: int = level(group,now_ms)
	var record: Dictionary = _groups.get(group,{"level":0,"stack":0,"removed_ms":now_ms})
	var duration: int = mini(duration_ms,pvp_limit_ms) if pvp_limit_ms>0 else duration_ms
	var scaled: int = int(float(duration)*MULTIPLIERS[previous])
	record["level"]=mini(previous+1,3)
	if scaled>0:
		record["stack"]=int(record["stack"])+1
	_groups[group]=record
	return scaled

func remove(group: String,now_ms: int) -> void:
	if not _groups.has(group):
		return
	var record: Dictionary = _groups[group]
	if int(record["stack"])<=0:
		return
	record["stack"]=int(record["stack"])-1
	if int(record["stack"])==0:
		record["removed_ms"]=now_ms

func clear() -> void:
	_groups.clear()
