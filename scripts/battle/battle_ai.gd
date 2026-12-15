class_name BattleAI
extends RefCounted
## Автоматическое принятие решений (раздел 10: BattleAI; часть 3.1).
##
## CONFIRMED (3.1, часть 3.2): прототип содержит базовый AI:
##   - Plants / Whip: случайная валидная цель (TODO: описаны только
##     требования к этому типу AI).
##   - Остальные типы: краткая реализация — случайная валидная цель,
##     заклинание при наличии MP и готового cooldown, иначе атака,
##     иначе Guard.
## TODO: детальные требования к остальным типам AI не определены.

static func choose_action(manager: Node, unit: BattleUnit) -> Dictionary:
	var enemies: Array = manager.units_of_side(1 - unit.side)

	# 1) Заклинания: первое готовое (MP + cooldown).
	# TODO: приоритет заклинаний для AI не определён — первый доступный.
	for spell_id in unit.instance.spells:
		var spell := SpellDatabase.get_spell(spell_id)
		if spell == null:
			continue
		if unit.mp < spell.mp_cost:
			continue
		if int(unit.cooldowns.get(spell_id, 0)) > 0:
			continue
		var targets := _ai_targets(manager, unit, spell)
		if not targets.is_empty():
			return {"kind": "spell", "spell_id": spell_id, "targets": targets}

	# 2) Физическая атака.
	if unit.instance.data.species_type == "Plants":
		# CONFIRMED (3.1): Whip — случайная валидная цель.
		var living := enemies.filter(func(u): return u.alive)
		if not living.is_empty():
			return {"kind": "attack", "target": living[randi() % living.size()]}
	else:
		var melee := TargetingSystem.melee_targets(unit, enemies)
		if not melee.is_empty():
			return {"kind": "attack", "target": melee[randi() % melee.size()]}

	# 3) Нечего делать — Guard.
	return {"kind": "guard"}

static func _ai_targets(manager: Node, unit: BattleUnit, spell: SpellData) -> Array:
	if spell.target_type in ["SingleTarget", "SelectedTargets"]:
		var selectable := TargetingSystem.selectable_targets(unit, spell, manager.units)
		if selectable.is_empty():
			return []
		# Healing/Buff: приоритет наиболее повреждённому союзнику (TODO — не
		# определено; прототип: самый раненый).
		if spell.category in ["Healing", "Buff"]:
			var wounded := selectable.filter(func(u): return u.hp < u.max_hp())
			if not wounded.is_empty():
				wounded.sort_custom(func(a, b): return a.hp < b.hp)
				return [wounded[0]]
		return [selectable[randi() % selectable.size()]]
	# Все остальные типы целей разрешает TargetingSystem.
	var auto := TargetingSystem.spell_targets(unit, spell, manager.units)
	# Healing/Buff на своей стороне: если все целы — не тратить заклинание.
	if spell.category in ["Healing", "Buff"]:
		var any_wounded := false
		for u in auto:
			if u.hp < u.max_hp():
				any_wounded = true
				break
		if not any_wounded:
			return []
	return auto
