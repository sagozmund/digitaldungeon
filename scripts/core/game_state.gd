extends Node
## GameState — постоянное состояние игры (autoload).
## Отряд, Van, Scrap, инвентарь, постройки лагеря.
## Разделы 3.2 (Van), 6 (лагерь), 7 (экономика/инвентарь), 9 (поражение).

signal state_changed

## CONFIRMED (3.2): отряд игрока. Индекс = слот (К1..К6 = 0..5).
## Пустой слот = null. Максимум 6 существ; доступных слотов
## столько, сколько уровней Van.
var party: Array = [null, null, null, null, null, null]

## CONFIRMED (3.2): уровень Van. Van 1 — 1 слот; до Van 6 — 6 слотов.
var van_level := 1

## CONFIRMED (7.1): Scrap — основной внутриигровой ресурс.
var scrap := 0

## Прогресс прохождения и покупка автобоя сохраняются между забегами.
var floor_3_cleared := false
var auto_battle_unlocked := false

## CONFIRMED (7.2): инвентарь: id предмета -> количество.
var inventory := {}

## CONFIRMED (6.1): постройки лагеря.
var shop_built := false
var fusion_built := false

## CONFIRMED (3.2/2.5): предмет приручения выдаётся один раз —
## при покупке второго слота Van.
var taming_item_granted := false

func _ready() -> void:
	# CONFIRMED (2.5/3.2): стартовое существо — первое существо базы
	# (TODO: стартовое существо не определено спецификацией)
	# в слот К2 (индекс 1, CONFIRMED часть 3.2).
	if party.count(null) == party.size():
		var starter := CreatureInstance.from_data(CreatureDatabase.starter_species())
		party[GameConfig.PARTIES_START_SLOT] = starter

# ---------------------------------------------------------------------------
# Слоты и отряд
# ---------------------------------------------------------------------------

func slot_count() -> int:
	return clampi(van_level, 1, GameConfig.MAX_VAN_LEVEL)

func free_slots() -> int:
	var used := 0
	for i in range(party.size()):
		if party[i] != null:
			used += 1
	return maxi(slot_count() - used, 0)

func add_creature(inst: CreatureInstance) -> bool:
	for i in range(party.size()):
		if party[i] == null:
			party[i] = inst
			state_changed.emit()
			return true
	return false

## Разместить новое существо в выбранной ячейке 6-pack.
func place_creature(slot: int, inst: CreatureInstance) -> bool:
	if slot < 0 or slot >= party.size() or party[slot] != null or free_slots() <= 0:
		return false
	party[slot] = inst
	state_changed.emit()
	return true

func release(slot: int) -> bool:
	if slot < 0 or slot >= party.size():
		return false
	if party[slot] == null:
		return false
	party[slot] = null
	state_changed.emit()
	return true

## Поменять местами два слота (перестановка порядка в отряде, раздел 3.4).
func swap_slots(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a >= party.size() or b >= party.size():
		return false
	var tmp = party[a]
	party[a] = party[b]
	party[b] = tmp
	state_changed.emit()
	return true

func alive_count() -> int:
	var n := 0
	for inst in party:
		if inst != null and inst.is_alive():
			n += 1
	return n

## CONFIRMED (9.2): погибшие существа возрождаются в лагере.
func revive_all() -> void:
	for inst in party:
		if inst != null:
			inst.revive()
	state_changed.emit()

## CONFIRMED (3.9): MP полностью восстанавливается после каждого боя.
func restore_party_mp() -> void:
	for inst in party:
		if inst != null:
			inst.mp = inst.max_mp()
	state_changed.emit()

# ---------------------------------------------------------------------------
# Экономика (раздел 7)
# ---------------------------------------------------------------------------

func add_scrap(amount: int) -> void:
	scrap += amount
	state_changed.emit()

func spend_scrap(amount: int) -> bool:
	if scrap < amount:
		return false
	scrap -= amount
	state_changed.emit()
	return true

func record_dungeon_victory(floor_number: int) -> void:
	if floor_number >= GameConfig.AUTO_BATTLE_UNLOCK_FLOOR and not floor_3_cleared:
		floor_3_cleared = true
		state_changed.emit()

func unlock_auto_battle() -> Dictionary:
	if not floor_3_cleared:
		return {"ok": false, "message": "Автобой пока недоступен."}
	if auto_battle_unlocked:
		return {"ok": false, "message": "Автобой уже открыт."}
	if not spend_scrap(GameConfig.AUTO_BATTLE_UNLOCK_COST):
		return {"ok": false, "message": "Не хватает Scrap: нужно %d." % GameConfig.AUTO_BATTLE_UNLOCK_COST}
	auto_battle_unlocked = true
	state_changed.emit()
	return {"ok": true, "message": "Автобой открыт."}

## CONFIRMED (9.1): при полной гибели команды — потеря 75% заработанных
## ресурсов (Scrap). Добровольный выход — без штрафа (9.3).
func apply_defeat_penalty() -> int:
	var lost := int(floor(scrap * GameConfig.DEFEAT_SCRAP_LOSS))
	scrap -= lost
	state_changed.emit()
	return lost

# ---------------------------------------------------------------------------
# Инвентарь и предметы (раздел 7.2)
# ---------------------------------------------------------------------------

func add_item(item_id: String, count := 1) -> void:
	inventory[item_id] = int(inventory.get(item_id, 0)) + count
	state_changed.emit()

func item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))

func remove_item(item_id: String, count := 1) -> bool:
	if item_count(item_id) < count:
		return false
	inventory[item_id] = item_count(item_id) - count
	if inventory[item_id] <= 0:
		inventory.erase(item_id)
	state_changed.emit()
	return true

# ---------------------------------------------------------------------------
# Van (раздел 3.2)
# ---------------------------------------------------------------------------

func van_upgrade_cost() -> int:
	## Стоимость перехода на следующий уровень Van (0 — максимум).
	if van_level >= GameConfig.MAX_VAN_LEVEL:
		return 0
	return GameConfig.VAN_COST_TO_REACH[van_level + 1]

## CONFIRMED (3.2): Van 2 = 2 слота за 100 Scrap; при покупке второго слота
## выдаётся ровно один предмет приручения (только один раз).
func upgrade_van() -> Dictionary:
	if van_level >= GameConfig.MAX_VAN_LEVEL:
		return {"ok": false, "message": "Van максимального уровня."}
	var cost := van_upgrade_cost()
	if not spend_scrap(cost):
		return {"ok": false, "message": "Не хватает Scrap: нужно %d." % cost}
	van_level += 1
	var message := "Van уровня %d: слотов %d." % [van_level, slot_count()]
	if van_level == 2 and GameConfig.VAN2_GRANTS_TAMING_ITEM and not taming_item_granted:
		taming_item_granted = true
		add_item(GameConfig.TAMING_ITEM_ID, 1)
		message += " Получен предмет приручения."
	state_changed.emit()
	return {"ok": true, "message": message}

# ---------------------------------------------------------------------------
# Лагерь: постройки (раздел 6.1)
# ---------------------------------------------------------------------------

func build_shop() -> Dictionary:
	if shop_built:
		return {"ok": false, "message": "Магазин уже построен."}
	if not spend_scrap(GameConfig.SHOP_BUILD_COST):
		return {"ok": false, "message": "Нужно %d Scrap." % GameConfig.SHOP_BUILD_COST}
	shop_built = true
	state_changed.emit()
	return {"ok": true, "message": "Магазин построен."}

func build_fusion() -> Dictionary:
	if fusion_built:
		return {"ok": false, "message": "Постройка объединения уже построена."}
	if not spend_scrap(GameConfig.FUSION_BUILD_COST):
		return {"ok": false, "message": "Нужно %d Scrap." % GameConfig.FUSION_BUILD_COST}
	fusion_built = true
	state_changed.emit()
	return {"ok": true, "message": "Постройка объединения построена."}

## CONFIRMED (2.2): объединение двух одинаковых существ даёт одно случайное
## существо повышенной редкости (доступно при наличии постройки в лагере).
## TODO: количество существ для объединения, правила определения результата
## и значения — не определены. Прототип: 2 существа одного вида и редкости
## => 1 случайный вид редкости +1, уровень 1.
func fuse_creatures(slot_a: int, slot_b: int) -> Dictionary:
	if not fusion_built:
		return {"ok": false, "message": "Нет постройки объединения."}
	var a = party[slot_a]
	var b = party[slot_b]
	if a == null or b == null or a == b:
		return {"ok": false, "message": "Выберите двух существ."}
	if a.data.id != b.data.id or a.rarity != b.rarity:
		return {"ok": false, "message": "Существа должны быть одинаковыми (вид и редкость)."}
	if a.rarity >= GameConfig.MAX_RARITY:
		return {"ok": false, "message": "Максимальная редкость — выше повышать некуда."}
	var result_data := CreatureDatabase.random_species_of_rarity(a.rarity + 1)
	var result := CreatureInstance.from_data(result_data, 1)
	party[slot_a] = result
	party[slot_b] = null
	# Если получилось меньше существ в отряде — не трогаем порядок.
	state_changed.emit()
	return {"ok": true, "message": "Объединение: %s [%s]!" % [
		result.data.display_name, GameConfig.RARITY_NAMES[result.rarity]]}

# ---------------------------------------------------------------------------
# Приручение (раздел 2.5)
# ---------------------------------------------------------------------------

## CONFIRMED (2.5): захват и приручение поверженных противников после боя
## с использованием предмета приручения.
## TODO: условия успешного приручения не определены. Прототип:
## предмет расходуется, существо захватывается с вероятностью
## GameConfig.TAMING_SUCCESS_CHANCE (заглушка — 100%), уровень 1.
func try_tame(enemy: CreatureInstance) -> Dictionary:
	if item_count(GameConfig.TAMING_ITEM_ID) <= 0:
		return {"ok": false, "message": "Нет предмета приручения."}
	if free_slots() <= 0:
		return {"ok": false, "message": "Нет свободных слотов в отряде."}
	if randf() > GameConfig.TAMING_SUCCESS_CHANCE:
		remove_item(GameConfig.TAMING_ITEM_ID, 1)
		return {"ok": false, "message": "Приручение не удалось (TODO: условия не определены)."}
	remove_item(GameConfig.TAMING_ITEM_ID, 1)
	var captured := CreatureInstance.from_data(enemy.data, 1)
	if not add_creature(captured):
		return {"ok": false, "message": "Нет свободных слотов."}
	state_changed.emit()
	return {"ok": true, "message": "Приручено: %s!" % captured.data.display_name}

# ---------------------------------------------------------------------------
# Опыт и прогрессия (раздел 2.3)
# ---------------------------------------------------------------------------

## Начислить XP выжившим существам (CONFIRMED 2.3: XP получают только
## выжившие; распределение между ними — TODO, прототип: поровну).
func award_battle_xp(total_xp: int, survivors: Array) -> Dictionary:
	var result := {"levels": 0, "details": []}
	if survivors.is_empty() or total_xp <= 0:
		return result
	var share := int(floor(float(total_xp) / float(survivors.size())))
	for inst in survivors:
		var gained: int = inst.add_xp(share)
		result.levels += gained
		result.details.append("%s: +%d XP%s" % [
			inst.data.display_name, share,
			" (уровни!)" if gained > 0 else ""])
	state_changed.emit()
	return result
