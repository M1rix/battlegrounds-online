extends RefCounted
## Planar adaptation of pinned ConfusedMovementGenerator.cpp, not a navmesh.
## Distances are signed +/-2 yards, walk speed 2.5 yd/s, pauses 800..1500 ms.
const Rules = preload("res://domain/movement/ArenaRules.gd")
const Clock = preload("res://server/combat/SourceManaSchedule.gd")
const WALK_STEP: float = 2.5*Rules.YARD_METERS/30.0
const RADIUS: float = 2.0*Rules.YARD_METERS
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _state: Dictionary = {}
var _last_tick: int = -1

func _init() -> void:
	rng.randomize()

func remove(key: String) -> void:
	_state.erase(key)

func clear() -> void:
	_state.clear()

func _clear_segment(a: Vector2,b: Vector2) -> bool:
	# Sample the inflated planar geometry at the walk step size. No wall
	# crossing, path detours or client-driven displacement.
	var count: int=maxi(1,ceili(a.distance_to(b)/WALK_STEP))
	for i: int in range(1,count+1):
		if not Rules.free_at(a.lerp(b,float(i)/float(count))):
			return false
	return true

func advance(players: Dictionary,tick: int) -> void:
	if tick<=_last_tick:
		return
	_last_tick=tick
	var now: int=Clock.tick_ms(tick)
	for key: Variant in _state.keys():
		if not players.has(key):
			_state.erase(key)
	for key: Variant in players:
		var p: Dictionary=players[key]
		var cc = p["source_control"]
		cc.advance(now)
		if int(p["hp"])<=0 or int(p["peer"])==0 or not cc.disoriented():
			remove(str(key))
			continue
		var pos: Vector2=p["position"]
		var applied: int=int(cc.active[118]["applied"])
		if not _state.has(key) or int(_state[key]["applied"])!=applied:
			_state[key]={"applied":applied,"origin":pos,"destination":pos,"due":now}
		var state: Dictionary=_state[key]
		if cc.rooted():
			state["destination"]=pos
			continue
		var destination: Vector2=state["destination"]
		if pos.is_equal_approx(destination):
			if now<int(state["due"]):
				continue
			var offset: float=rng.randf_range(-RADIUS,RADIUS)
			var angle: float=rng.randf_range(0.0,TAU)
			destination=Vector2(state["origin"])+Vector2.from_angle(angle)*offset
			if not _clear_segment(pos,destination):
				state["due"]=now+200
				continue
			state["destination"]=destination
			state["due"]=now+ceili(pos.distance_to(destination)/(WALK_STEP*30.0)*1000.0)+rng.randi_range(800,1500)
		var delta: Vector2=destination-pos
		if delta.length_squared()<=0.00000001:
			continue
		var next: Vector2=pos.move_toward(destination,WALK_STEP)
		if not Rules.free_at(next):
			state["destination"]=pos
			state["due"]=now+100
			continue
		p["position"]=next
		p["yaw"]=wrapf(atan2(-delta.x,-delta.y),-PI,PI)
