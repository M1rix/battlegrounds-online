extends Node
## Lazy, client-side read model. Never authoritative gameplay state.
const DEFAULT_ROOT: String = "res://data/generated/client"
const MAX_FILE_BYTES: int = 4 * 1024 * 1024
const SCHEMA_VERSION: int = 1
var _indexes: Dictionary = {}
var _version: String = ""

func load_catalog(root: String = DEFAULT_ROOT) -> Error:
	var manifest: Dictionary = _read_json(root.path_join("manifest.json"))
	if manifest.is_empty():
		return ERR_FILE_NOT_FOUND
	if manifest.get("schema_version") != SCHEMA_VERSION or manifest.get("kind") != "client":
		return ERR_INVALID_DATA
	var files: Variant = manifest.get("files")
	if not files is Dictionary:
		return ERR_INVALID_DATA
	var payload: PackedByteArray = _read_bytes(root.path_join("catalog.json"))
	if payload.is_empty():
		return ERR_FILE_CORRUPT
	var hash_context: HashingContext = HashingContext.new()
	if hash_context.start(HashingContext.HASH_SHA256) != OK:
		return FAILED
	if hash_context.update(payload) != OK:
		return FAILED
	var digest: String = hash_context.finish().hex_encode()
	if files.get("catalog.json") != digest or manifest.get("content_version") != digest:
		return ERR_FILE_CORRUPT
	var parsed: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not parsed is Dictionary:
		return ERR_INVALID_DATA
	var next_indexes: Dictionary = {}
	for table: Variant in parsed:
		if not table is String or not parsed[table] is Array:
			return ERR_INVALID_DATA
		var index: Dictionary = {}
		for row: Variant in parsed[table]:
			if not row is Dictionary:
				return ERR_INVALID_DATA
			var id_value: Variant = row.get("id")
			if not (id_value is int or id_value is float):
				return ERR_INVALID_DATA
			if not is_finite(float(id_value)) or float(id_value) != floor(float(id_value)) or float(id_value) <= 0 or float(id_value) > 4294967295.0:
				return ERR_INVALID_DATA
			var id: int = int(id_value)
			if index.has(id):
				return ERR_INVALID_DATA
			index[id] = row
		next_indexes[table] = index
	if not next_indexes.has("maps") or not next_indexes.has("spells") or not next_indexes.has("items"):
		return ERR_INVALID_DATA
	_indexes = next_indexes
	_version = digest
	return OK

func get_definition(table: String, id: int) -> Dictionary:
	var index: Dictionary = _indexes.get(table, {})
	var row: Dictionary = index.get(id, {})
	return row.duplicate(true)

func content_version() -> String:
	return _version

func clear() -> void:
	_indexes.clear()
	_version = ""

func _read_json(path: String) -> Dictionary:
	var bytes: PackedByteArray = _read_bytes(path)
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8()) if not bytes.is_empty() else null
	return value if value is Dictionary else {}

func _read_bytes(path: String) -> PackedByteArray:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return PackedByteArray()
	return file.get_buffer(file.get_length())
