class_name SaveManager
extends RefCounted
## Сохранения и загрузки (раздел 8, SAVE/LOAD, часть 3.1).
##
## TODO: формат сохранений и состав сохраняемого состояния не определены.
## Прототип: JSON в user://digidungeon_save.json; сохраняется состояние
## между забегами (отряд, Van, Scrap, инвентарь, постройки).
## Состояние текущего подземелья НЕ сохраняется (TODO: определить).

static func save(state: Node) -> bool:
	var data := {
		"version": 2,
		"saved_at": Time.get_datetime_string_from_system(),
		"scrap": state.scrap,
		"floor_3_cleared": state.floor_3_cleared,
		"auto_battle_unlocked": state.auto_battle_unlocked,
		"van_level": state.van_level,
		"shop_built": state.shop_built,
		"fusion_built": state.fusion_built,
		"taming_item_granted": state.taming_item_granted,
		"inventory": state.inventory.duplicate(true),
		"party": [],
	}
	for inst in state.party:
		data.party.append(inst.to_dict() if inst != null else null)
	var file := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: не удалось открыть %s" % GameConfig.SAVE_PATH)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

static func has_save() -> bool:
	return FileAccess.file_exists(GameConfig.SAVE_PATH)

static func load_state(state: Node) -> bool:
	if not has_save():
		return false
	var file := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("SaveManager: повреждённый файл сохранения")
		return false
	var data: Dictionary = parsed
	state.scrap = int(data.get("scrap", 0))
	state.floor_3_cleared = bool(data.get("floor_3_cleared", false))
	state.auto_battle_unlocked = bool(data.get("auto_battle_unlocked", false)) and state.floor_3_cleared
	state.van_level = clampi(int(data.get("van_level", 1)), 1, GameConfig.MAX_VAN_LEVEL)
	state.shop_built = bool(data.get("shop_built", false))
	state.fusion_built = bool(data.get("fusion_built", false))
	state.taming_item_granted = bool(data.get("taming_item_granted", false))
	state.inventory = (data.get("inventory", {}) as Dictionary).duplicate(true)
	var new_party: Array = [null, null, null, null, null, null]
	var saved_party: Array = data.get("party", [])
	for i in range(mini(saved_party.size(), new_party.size())):
		var entry = saved_party[i]
		if entry != null and typeof(entry) == TYPE_DICTIONARY:
			new_party[i] = CreatureInstance.from_dict(entry)
	state.party = new_party
	state.state_changed.emit()
	return true
