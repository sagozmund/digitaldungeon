class_name SpellDatabase
extends RefCounted
## База данных заклинаний (раздел 4, SpellData).
##
## TODO (разделы 4.3, 4.5, 11): полный список заклинаний, стоимости MP,
## числовые эффекты и Cooldown не определены. Значения ниже — заглушки
## прототипа. CONFIRMED только структура (категории, типы целей,
## Cooldown = 1 для большинства заклинаний первого уровня).

static var _spells: Dictionary = {}

## Пулы заклинаний для выбора на уровнях 25 / 50 / 75.
## TODO: пулы и правила предложения трёх заклинаний не определены;
## прототип предлагает 3 случайных заклинания из пула уровня
## (исключая уже известнные существующему).
static var _pools := {
	25: ["ember_bolt", "frost_lash", "shadow_bite", "rock_wall", "tide_heal",
		"poison_sting", "spark_burst", "vine_grasp"],
	50: ["stone_spikes", "quake", "aqua_veil", "nature_bloom", "dread_aura",
		"burn_wind", "mud_snare", "shadow_step"],
	75: ["spirit_summon", "ember_screen", "aqua_veil", "dread_aura", "quake",
		"nature_bloom", "burn_wind", "rock_wall"],
}

static func _static_init() -> void:
	_reg(_make("ember_bolt", "Ember Bolt", "Damage", 5, "Fire",
		"SingleTarget", 1, {"power": 6}, 1))
	_reg(_make("stone_spikes", "Stone Spikes", "Damage", 7, "Earth",
		"AllFrontline", 1, {"power": 4}, 2))
	_reg(_make("shadow_bite", "Shadow Bite", "Damage", 5, "Darkness",
		"SingleTarget", 1, {"power": 6}, 1))
	_reg(_make("poison_sting", "Poison Sting", "DoT", 5, "Nature",
		"SingleTarget", 1, {"power": 3, "duration": 3}, 2))
	_reg(_make("frost_lash", "Frost Lash", "Damage", 4, "Water",
		"SingleTarget", 1, {"power": 5}, 1))
	_reg(_make("spark_burst", "Spark Burst", "Damage", 6, "Light",
		"RandomTargets", 2, {"power": 4}, 1))
	_reg(_make("solar_mend", "Solar Mend", "Healing", 6, "Light",
		"SingleTarget", 1, {"power": 8}, 2))
	_reg(_make("tide_heal", "Tide Heal", "Healing", 6, "Water",
		"SingleTarget", 1, {"power": 8}, 2))
	_reg(_make("nature_bloom", "Nature Bloom", "Healing", 7, "Nature",
		"AllFrontline", 1, {"power": 4}, 2))
	_reg(_make("rock_wall", "Rock Wall", "Buff", 5, "Earth",
		"SingleTarget", 1, {"mode": "damage_reduction", "power": 0.25, "duration": 2}, 3))
	_reg(_make("aqua_veil", "Aqua Veil", "Buff", 5, "Water",
		"SingleTarget", 1, {"mode": "damage_reduction", "power": 0.3, "duration": 2}, 3))
	_reg(_make("ember_screen", "Ember Screen", "Buff", 4, "Fire",
		"SingleTarget", 1, {"mode": "damage_reduction", "power": 0.25, "duration": 2}, 3))
	_reg(_make("dread_aura", "Dread Aura", "Debuff", 6, "Darkness",
		"AllEnemies", 1, {"mode": "initiative_down", "power": 2, "duration": 2}, 3))
	_reg(_make("mud_snare", "Mud Snare", "Debuff", 5, "Earth",
		"SingleTarget", 1, {"mode": "initiative_down", "power": 3, "duration": 2}, 2))
	_reg(_make("vine_grasp", "Vine Grasp", "Control", 6, "Nature",
		"SingleTarget", 1, {"duration": 1}, 3))
	_reg(_make("shadow_step", "Shadow Step", "Control", 6, "Darkness",
		"SingleTarget", 1, {"duration": 1}, 3))
	_reg(_make("quake", "Quake", "Damage", 8, "Earth",
		"AllEnemies", 1, {"power": 4}, 2))
	_reg(_make("burn_wind", "Burn Wind", "DoT", 8, "Fire",
		"AllEnemies", 1, {"power": 2, "duration": 3}, 3))
	_reg(_make("spirit_summon", "Spirit Summon", "Summon", 10, "Light",
		"SingleTarget", 1, {"power": 12, "duration": 0}, 3))

static func _make(p_id: String, p_name: String, p_category: String, p_mp: int,
		p_element: String, p_target: String, p_count: int, p_effect: Dictionary,
		p_cooldown: int) -> SpellData:
	return SpellData.new({
		"id": p_id, "name": p_name, "category": p_category, "mp_cost": p_mp,
		"element": p_element, "target_type": p_target, "target_count": p_count,
		"effect": p_effect, "cooldown": p_cooldown,
	})

static func _reg(spell: SpellData) -> void:
	_spells[spell.id] = spell

static func get_spell(spell_id: String) -> SpellData:
	return _spells.get(spell_id)

## Три заклинания на выбор для существа на уровне `level` (25/50/75).
## Исключает уже известные существующему заклинания.
## TODO: правила предложения не определены — случайный выбор из пула.
static func offer_choices(level: int, known: Array, species: CreatureData = null) -> Array[String]:
	var pool: Array = _pools.get(level, [])
	if species != null:
		var configured: Array = species.choice_spells.get(level, species.choice_spells.get(str(level), []))
		if not configured.is_empty():
			pool = configured
	var available: Array[String] = []
	for id in pool:
		if not known.has(id):
			available.append(id)
	# Если заклинаний в пуле не хватает — разрешаем повтор (TODO).
	if available.size() < 3:
		available = pool.duplicate()
	available.shuffle()
	var result: Array[String] = []
	for i in range(mini(3, available.size())):
		result.append(available[i])
	return result

## Все заклинания без стихии/категории — для отладки и UI.
static func all_spells() -> Array:
	return _spells.values()
