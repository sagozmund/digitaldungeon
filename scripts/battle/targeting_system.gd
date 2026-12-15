class_name TargetingSystem
extends RefCounted
## Система выбора целей (раздел 3.6, 4.4).

## CONFIRMED (3.6) — выбор целей физической атаки:
## 1. Определяется передний ряд стороны атаки (для атакующего игрока —
##    колонка В1/В3/В5; для противника — колонка К2/К4/К6).
## 2. Если в переднем ряду есть живые существа в радиусе досягаемости —
##    цель выбирается среди них.
## 3. Если в переднем ряду есть живые, но ни одно не в радиусе —
##    можно атаковать любое живое существо переднего ряда.
## 4. Если передний ряд пуст — "новым передним рядом" считается следующая
##    колонка (правила 1–3 повторяются).
## Радиус досягаемости ближних атак: ±1 строка (TODO: не подтверждён;
## выведено из примеров 3.6, часть 3.2).
static func melee_targets(attacker: BattleUnit, enemies: Array) -> Array:
	var living: Array = enemies.filter(func(u): return u.alive)
	if living.is_empty():
		return []
	# Plants / Whip: физическая атака по любой цели (CONFIRMED 3.5).
	if attacker.instance.data.species_type == "Plants":
		return living
	var attacker_row := attacker.row()
	# Колонки врага: передняя и задняя.
	var front_col := GameConfig.ENEMY_FRONT_COL if attacker.side == 0 else GameConfig.PLAYER_FRONT_COL
	var back_col := GameConfig.GRID_COLS - 1 - front_col
	var front_row_units := living.filter(func(u): return u.col() == front_col)
	var candidates := front_row_units
	if candidates.is_empty():
		# CONFIRMED (3.6, п.4): передний ряд пуст — следующая колонка.
		candidates = living.filter(func(u): return u.col() == back_col)
	if candidates.is_empty():
		return living
	# Радиус ±1 строка.
	var in_reach := candidates.filter(func(u):
		return absi(u.row() - attacker_row) <= GameConfig.MELEE_REACH_ROWS)
	if not in_reach.is_empty():
		return in_reach
	# CONFIRMED (3.6, п.3): в переднем ряду есть живые, но вне радиуса —
	# можно атаковать любое живое существо переднего ряда.
	return candidates

## CONFIRMED (4.4) — цели заклинаний по target_type.
## SIDE-трактовка (PROPOSED, требуется подтверждение — edge rule, раздел 11):
##   Damage / Debuff / DoT / Control => вражеская сторона;
##   Healing / Buff / Summon         => своя сторона.
## AllFrontline — передний ряд соответствующей стороны.
static func spell_targets(caster: BattleUnit, spell: SpellData, all_units: Array) -> Array:
	var friendly_side := caster.side
	var enemy_side := 1 - caster.side
	var use_enemy_side := spell.category in ["Damage", "Debuff", "DoT", "Control"]
	var target_side := enemy_side if use_enemy_side else friendly_side
	var side_units: Array = all_units.filter(func(u): return u.alive and u.side == target_side)
	if side_units.is_empty():
		return []
	match spell.target_type:
		"SingleTarget":
			# Цель выбирается вызывающей стороной (UI/AI); сюда приходит готовый список.
			return []
		"AllEnemies":
			return side_units
		"AllFrontline":
			var front := side_units.filter(func(u): return u.is_frontline())
			return front if not front.is_empty() else side_units
		"RandomTargets":
			var pool := side_units.duplicate()
			pool.shuffle()
			var count := mini(spell.target_count, pool.size())
			return pool.slice(0, count)
		"SelectedTargets":
			return []
	return side_units

## Цели для заклинаний, требующих явного выбора (SingleTarget / SelectedTargets).
## Возвращает список живых существ соответствующей стороны.
static func selectable_targets(caster: BattleUnit, spell: SpellData, all_units: Array) -> Array:
	var use_enemy_side := spell.category in ["Damage", "Debuff", "DoT", "Control"]
	var target_side := (1 - caster.side) if use_enemy_side else caster.side
	return all_units.filter(func(u): return u.alive and u.side == target_side)
