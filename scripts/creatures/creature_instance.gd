class_name CreatureInstance
extends RefCounted
## Экземпляр конкретного существа (раздел 10: CreatureInstance).
## Отделяет состояние (уровень, опыт, редкость, HP/MP, заклинания)
## от базовых данных вида (CreatureData).

var data: CreatureData
var level := 1
## CONFIRMED (2.3): опыт накапливается в экземпляре; порог перехода —
## GameConfig.xp_to_next_level(level) (TODO: таблица не определена).
var total_xp := 0
## Индекс редкости экземпляра (может быть повышен предметом или объединением).
## TODO: правила повышения редкости предметами не определены (раздел 2.2).
var rarity := 0
## CONFIRMED (2.1): текущие HP и MP.
var hp := 1
var mp := 1
## CONFIRMED (2.3): стартовое заклинание + дополнительные на 25/50/75 уровнях.
var spells: Array[String] = []
## CONFIRMED (2.3/4.1): если TRUE — у существа есть неуданный выбор
## дополнительного заклинания (уровни 25/50/75). Выбирается в лагере.
var pending_spell_choice := false
var pending_choice_level := 0

func _init(p_data: CreatureData, p_level := 1, p_rarity := -1) -> void:
	data = p_data
	level = clampi(p_level, 1, GameConfig.MAX_LEVEL)
	rarity = p_rarity if p_rarity >= 0 else data.rarity
	spells.clear()
	if data.starting_spell != "":
		spells.append(data.starting_spell)
	full_restore()

static func from_data(p_data: CreatureData, p_level := 1) -> CreatureInstance:
	return CreatureInstance.new(p_data, p_level)

func max_hp() -> int:
	return StatCalculator.max_hp(self)

func max_mp() -> int:
	return StatCalculator.max_mp(self)

func base_damage() -> int:
	return StatCalculator.damage(self)

func base_initiative() -> int:
	return StatCalculator.initiative(self)

func is_alive() -> bool:
	return hp > 0

## CONFIRMED (3.9): полное восстановление HP и MP (после боя / в лагере).
func full_restore() -> void:
	hp = max_hp()
	mp = max_mp()

##CONFIRMED (9.2): возрождение погибшего существа в лагере.
func revive() -> void:
	full_restore()

## Добавить опыт; вернуть количество полученных уровней (обработано вызывающей
## стороной: при каждом уровне — полное восстановление HP/MP; на уровнях
## 25/50/75 — отметка o выборe заклинания).
func add_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	total_xp += amount
	var levels_gained := 0
	while level < GameConfig.MAX_LEVEL and total_xp >= GameConfig.xp_to_next_level(level):
		total_xp -= GameConfig.xp_to_next_level(level)
		level += 1
		levels_gained += 1
		_on_level_up()
	return levels_gained

func _on_level_up() -> void:
	# CONFIRMED (3.9/2.3): при повышении уровня HP и MP полностью восстанавливаются.
	full_restore()
	# CONFIRMED (2.3): на уровнях 25, 50 и 75 — выбор дополнительного заклинания.
	if GameConfig.SPELL_CHOICE_LEVELS.has(level):
		pending_spell_choice = true
		pending_choice_level = level

func xp_progress() -> Dictionary:
	## Прогресс к следующему уровню: {have, need}. На 75 уровне need = 0.
	if level >= GameConfig.MAX_LEVEL:
		return {"have": total_xp, "need": 0}
	return {"have": total_xp, "need": GameConfig.xp_to_next_level(level)}

func display_name() -> String:
	var stage: String = GameConfig.STAGE_NAMES[GameConfig.stage_for_level(level)]
	return "%s  Lv.%d  [%s]" % [data.display_name, level, stage]

func to_dict() -> Dictionary:
	return {
		"species": data.id,
		"level": level,
		"total_xp": total_xp,
		"rarity": rarity,
		"hp": hp,
		"mp": mp,
		"spells": spells.duplicate(),
		"pending_spell_choice": pending_spell_choice,
		"pending_choice_level": pending_choice_level,
	}

static func from_dict(d: Dictionary) -> CreatureInstance:
	var data := CreatureDatabase.get_species(d.get("species", ""))
	if data == null:
		push_warning("CreatureInstance.from_dict: неизвестный вид %s" % d.get("species", "?"))
		data = CreatureDatabase.starter_species()
	var inst := CreatureInstance.new(data, int(d.get("level", 1)), int(d.get("rarity", -1)))
	inst.total_xp = int(d.get("total_xp", 0))
	inst.hp = int(d.get("hp", inst.max_hp()))
	inst.mp = int(d.get("mp", inst.max_mp()))
	inst.spells.clear()
	for s in d.get("spells", []):
		inst.spells.append(str(s))
	inst.pending_spell_choice = bool(d.get("pending_spell_choice", false))
	inst.pending_choice_level = int(d.get("pending_choice_level", 0))
	return inst
