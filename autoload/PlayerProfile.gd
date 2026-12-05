extends Node
## Read-only projection. Only the authenticated network adapter replaces it.
signal changed
var _profile: Dictionary = {}

func replace_from_server(profile: Dictionary) -> void:
	_profile = profile.duplicate(true)
	changed.emit()

func snapshot() -> Dictionary:
	return _profile.duplicate(true)

func clear() -> void:
	_profile.clear()
	changed.emit()
