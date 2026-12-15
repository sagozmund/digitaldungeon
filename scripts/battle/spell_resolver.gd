class_name SpellResolver
extends RefCounted
## Применение заклинаний (раздел 4.3).
##
## TODO: формула магического урона не определена (раздел 11). Прототип:
##   магический урон = power заклинания * множитель стихии (ElementChart),
##   затем множитель получателя (Guard / Shield), округление до ближайшего
##   целого (часть 3.2).
## CONFIRMED (3.8): множители стихий применяются только к магическому урону.

## Применить заклинание. targets — уже выбранные цели (для SingleTarget —
## одна цель; для summon targets не используются).
static func apply(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array) -> void:
	match spell.category:
		"Damage":
			_apply_damage(manager, caster, spell, targets)
		"Healing":
			_apply_healing(manager, caster, spell, targets)
		"DoT":
			_apply_dot(manager, caster, spell, targets)
		"Buff":
			_apply_buff(manager, caster, spell, targets, true)
		"Debuff":
			_apply_buff(manager, caster, spell, targets, false)
		"Control":
			_apply_control(manager, caster, spell, targets)
		"Summon":
			_apply_summon(manager, caster, spell)
		_:
			manager.log_event("Заклинание %s: неизвестная категория." % spell.display_name)

## TODO: урон пока не зависит от кастера (формула — power заклинания);
## аргумент оставлен на будущее (бафы/штрафы от характеристик кастера).
static func _magic_damage(_caster: BattleUnit, spell: SpellData, target: BattleUnit) -> int:
	var power := float(spell.effect.get("power", 0))
	var mult := ElementChart.multiplier(spell.element, target.instance.data.element)
	var taken := target.damage_taken_multiplier()
	return GameConfig.round_value(power * mult * taken)

static func _apply_damage(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array) -> void:
	if targets.is_empty():
		manager.log_event("%s: %s — нет целей." % [caster.instance.display_name(), spell.display_name])
		return
	for target in targets:
		var dmg := _magic_damage(caster, spell, target)
		manager.log_event("%s использует %s: %s получает %d маг. урона (x%.1f стихия)." % [
			caster.instance.display_name(), spell.display_name,
			target.instance.display_name(), dmg,
			ElementChart.multiplier(spell.element, target.instance.data.element)])
		manager.apply_direct_damage(caster, target, dmg, true)

static func _apply_healing(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array) -> void:
	var power := int(spell.effect.get("power", 0))
	if targets.is_empty():
		manager.log_event("%s: %s — нет целей." % [caster.instance.display_name(), spell.display_name])
		return
	for target in targets:
		var healed := mini(power, target.max_hp() - target.hp)
		target.hp += healed
		manager.log_event("%s использует %s: %s восстановлено %d HP." % [
			caster.instance.display_name(), spell.display_name,
			target.instance.display_name(), healed])

static func _apply_dot(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array) -> void:
	var duration := int(spell.effect.get("duration", 2))
	var power := int(spell.effect.get("power", 2))
	for target in targets:
		# Тик DoT фиксируется при наложении (учитывая стихию и защиту цели).
		var tick := _magic_damage(caster, spell, target)
		target.dots.append({"tick": tick, "rounds_left": duration, "source": spell.display_name})
		manager.log_event("%s использует %s: %s — яд/горение (%d/раунд, %d раунда)." % [
			caster.instance.display_name(), spell.display_name,
			target.instance.display_name(), tick, duration])

static func _apply_buff(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array, is_buff: bool) -> void:
	var mode := str(spell.effect.get("mode", "damage_reduction"))
	var power := float(spell.effect.get("power", 0.0))
	var duration := int(spell.effect.get("duration", 2))
	for target in targets:
		target.buffs.append({"mode": mode, "power": power, "rounds_left": duration})
		var kind := "бафф" if is_buff else "дебафф"
		manager.log_event("%s использует %s: %s — %s (%s) на %d раунда." % [
			caster.instance.display_name(), spell.display_name,
			target.instance.display_name(), kind, mode, duration])

static func _apply_control(manager: Node, caster: BattleUnit, spell: SpellData, targets: Array) -> void:
	var duration := int(spell.effect.get("duration", 1))
	if targets.is_empty():
		manager.log_event("%s: %s — нет целей." % [caster.instance.display_name(), spell.display_name])
		return
	for target in targets:
		target.controlled_rounds = maxi(target.controlled_rounds, duration)
		manager.log_event("%s использует %s: %s пропускает %d ход(а)." % [
			caster.instance.display_name(), spell.display_name,
			target.instance.display_name(), duration])

## CONFIRMED (4.4): Summon — призыв существа (детали не описаны;
## прототип: если на стороне заклинателя есть пустой слот —
## появляется временное существо-призывник с заглушечными характеристиками).
static func _apply_summon(manager: Node, caster: BattleUnit, spell: SpellData) -> void:
	var occupied: Array = manager.units.filter(func(u): return u.alive and u.side == caster.side)
	var free_slot := -1
	for s in range(6):
		var taken := false
		for u in occupied:
			if u.side == caster.side and u.slot == s:
				taken = true
				break
		if not taken:
			free_slot = s
			break
	if free_slot < 0:
		manager.log_event("%s: %s — нет свободных слотов для призыва." % [
			caster.instance.display_name(), spell.display_name])
		return
	var summon_data := CreatureData.new({
		"id": "summon_spirit",
		"name": "Дух",
		"type": "Construct",
		"element": spell.element,
		"rarity": 0,
		"base_stats": {"hp": int(spell.effect.get("power", 12)), "mp": 0,
			"damage": 3, "initiative": 4},
		"growth": {"hp": 0.0, "mp": 0.0, "damage": 0.0, "initiative": 0.0},
		"starting_spell": "",
	})
	var summon := BattleUnit.new(CreatureInstance.new(summon_data, 1), caster.side, free_slot)
	manager.add_unit(summon)
	var slot_label := ("К%d" % (free_slot + 1)) if caster.side == 0 else ("В%d" % (free_slot + 1))
	manager.log_event("%s призывает духа в слот %s." % [
		caster.instance.display_name(), slot_label])
