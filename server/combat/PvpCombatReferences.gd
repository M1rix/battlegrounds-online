extends RefCounted
## Match-local symmetric PvP references, no PvE/pets/vanish in this scope.
## TrinityCore CombatManager.h:75; CombatManager.cpp:88-118,175ff.
const TIMEOUT_MS: int = 5000
var _refs: Dictionary = {}

func in_combat(key: String,now_ms: int) -> bool:
	for end: Variant in _refs.get(key,{}).values():
		if int(end)>now_ms:
			return true
	return false

func engage(a: String,b: String,now_ms: int,initial_aggro: bool) -> void:
	if a==b or a.is_empty() or b.is_empty() or now_ms<0:
		return
	if not initial_aggro and not in_combat(b,now_ms):
		return
	if not _refs.has(a):
		_refs[a]={}
	if not _refs.has(b):
		_refs[b]={}
	var end: int = now_ms+TIMEOUT_MS
	_refs[a][b]=end
	_refs[b][a]=end

func advance(now_ms: int) -> void:
	for key: Variant in _refs.keys():
		for other: Variant in _refs[key].keys():
			if int(_refs[key][other])<=now_ms:
				_refs[key].erase(other)
		if _refs[key].is_empty():
			_refs.erase(key)

func remove(key: String) -> void:
	_refs.erase(key)
	for other: Variant in _refs.keys():
		_refs[other].erase(key)
		if _refs[other].is_empty():
			_refs.erase(other)

func clear() -> void:
	_refs.clear()
