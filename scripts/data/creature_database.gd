class_name CreatureDatabase
extends RefCounted
## Loads the author-maintained creature library from data/creatures.json.

const LIBRARY_PATH := "res://data/creatures.json"
static var _species: Dictionary = {}
static var _ids: Array[String] = []

static func _static_init() -> void:
	_load_library()

static func _load_library() -> void:
	_species.clear()
	_ids.clear()
	if not FileAccess.file_exists(LIBRARY_PATH):
		push_error("Creature library is missing: %s" % LIBRARY_PATH)
		return
	var file := FileAccess.open(LIBRARY_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not read creature library: %s" % LIBRARY_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or not parsed.get("species", []) is Array:
		push_error("Creature library has an invalid JSON structure.")
		return
	for record in parsed.species:
		if not record is Dictionary:
			continue
		var data := CreatureData.new(record)
		if data.id.is_empty() or _species.has(data.id):
			push_warning("Ignoring creature with missing or duplicate id: %s" % data.id)
			continue
		_species[data.id] = data
		_ids.append(data.id)

static func get_species(p_id: String) -> CreatureData:
	return _species.get(p_id)

static func all_ids() -> Array[String]:
	return _ids.duplicate()

static func random_species() -> CreatureData:
	if _ids.is_empty():
		return null
	return _species[_ids[randi() % _ids.size()]]

## Случайный вид заданной редкости (для объединения существ — правила TODO).
static func random_species_of_rarity(rarity: int) -> CreatureData:
	for species_id in _ids:
		if _species[species_id].rarity == rarity:
			return _species[species_id]
	return random_species()

static func starter_species() -> CreatureData:
	return _species[_ids[0]] if not _ids.is_empty() else null
