class_name BattleManager
extends Node
## Менеджер боя (раздел 3): сетка 3×4, раунды, инициатива, атаки,
## Guard, стихии, cooldown, победа/поражение.
##
## CONFIRMED (3.3): порядок ходов раунда — от наибольшей инициативы
## к наименьшей; при равенстве первым ходит игрок (затем противники —
## TODO: порядок при равенстве инициативы не определён; прототип:
## все равные игрокам раньше всех равных противников, внутри группы —
## слоты по порядку).
## CONFIRMED (3.2): округление всех значений до ближайшего целого.

signal log_emitted(text: String)
signal units_changed()
signal battle_ended(result: String, data: Dictionary)

const SIDE_PLAYER := 0
const SIDE_ENEMY := 1

var units: Array[BattleUnit] = []
var round_number := 0
## Порядок ходов текущего раунда (массив BattleUnit).
var turn_order: Array[BattleUnit] = []
var turn_index := 0
var current_unit: BattleUnit = null
var finished := false
var result := ""
## Данные для результатов боя: XP, Scrap, поверженные противники.
var outcome := {"xp": 0, "scrap": 0, "enemies": []}

func _init() -> void:
	name = "BattleManager"

# ---------------------------------------------------------------------------
# Настройка боя
# ---------------------------------------------------------------------------

## CONFIRMED (3.1): сетка 3×4. Игрок — слоты К1..К6 (индексы отряда),
## противник — В1..В6. Порядок заполнения слотов противника —
## GameConfig.ENEMY_SLOT_ORDER (В1, В3, В5, В2, В4, В6 — прототип:
## TODO не определён спецификацией).
func setup_battle(player_party: Array, enemy_party: Array) -> void:
	units.clear()
	for i in range(player_party.size()):
		var inst = player_party[i]
		if inst != null:
			units.append(BattleUnit.new(inst, SIDE_PLAYER, i))
	for i in range(enemy_party.size()):
		var slot: int = GameConfig.ENEMY_SLOT_ORDER[i]
		units.append(BattleUnit.new(enemy_party[i], SIDE_ENEMY, slot))
	round_number = 0
	finished = false
	result = ""
	outcome = {"xp": 0, "scrap": 0, "enemies": []}
	log_event("Бой начался! Раунд 1.")
	begin_round()

func units_of_side(side: int) -> Array:
	return units.filter(func(u): return u.side == side)

func alive_units_of_side(side: int) -> Array:
	return units_of_side(side).filter(func(u): return u.alive)

func unit_by_instance(inst: CreatureInstance) -> BattleUnit:
	for u in units:
		if u.instance == inst:
			return u
	return null

func slot_label(unit: BattleUnit) -> String:
	return ("К" if unit.side == SIDE_PLAYER else "В") + str(unit.slot + 1)

## Добавить юнита в бой (Summon, 4.4). Призванный встаёт в конец порядка
## текущей очереди ходов (в следующем раунде будет пересортирован).
func add_unit(unit: BattleUnit) -> void:
	units.append(unit)
	if not finished and unit.alive:
		turn_order.append(unit)
	units_changed.emit()

# ---------------------------------------------------------------------------
# Раунды и инициатива
# ---------------------------------------------------------------------------

func begin_round() -> void:
	round_number += 1
	# Обработка начала раунда для всех живых участников.
	for u in units:
		if not u.alive:
			continue
		_process_round_start(u)
	if check_end():
		return
	# CONFIRMED (3.3): сортировка по инициативе ( убывание);
	# равенство — игрок раньше (PROPOSED: см. константы файла).
	turn_order = units.filter(func(u): return u.alive)
	turn_order.sort_custom(func(a: BattleUnit, b: BattleUnit):
		var ia := a.effective_initiative()
		var ib := b.effective_initiative()
		if ia == ib:
			# CONFIRMED (3.3): при равенстве первым ходит игрок.
			if a.side != b.side:
				return a.side == SIDE_PLAYER
			return a.slot < b.slot
		return ia > ib
	)
	turn_index = 0
	log_event("— Раунд %d —" % round_number)
	_next_turn()

func _process_round_start(u: BattleUnit) -> void:
	# DoT: урон в начале раунда (TODO: момент срабатывания не определён —
	# прототип: начало раунда).
	var remaining: Array = []
	for dot in u.dots:
		dot.rounds_left -= 1
		if u.alive:
			apply_direct_damage(null, u, int(dot.tick), true, "яд")
		if dot.rounds_left > 0 and u.alive:
			remaining.append(dot)
	u.dots = remaining
	# CONFIRMED (3.7): восстановление MP в начале раунда:
	# 15% MAX MP; если в прошлом раунде был Guard — 30%.
	if u.guarded_last_round:
		u.restore_mp(GameConfig.MP_REGEN_GUARD)
		u.guarded_last_round = false
		u.guarding = false
	else:
		u.restore_mp(GameConfig.MP_REGEN_NORMAL)
	# Сброс Guard на этот раунд (Guard действовал в прошлом раунде).
	u.guarding = false
	# Тик cooldown (4.5): уменьшение в начале раунда.
	for key in u.cooldowns.keys():
		u.cooldowns[key] = int(u.cooldowns[key]) - 1
		# Оставляем ключ с 0 — проверка "готово" по > 0.
	# Эффекты (Buff/Debuff): уменьшение длительности.
	var kept: Array = []
	for buff in u.buffs:
		buff.rounds_left -= 1
		if buff.rounds_left > 0:
			kept.append(buff)
	u.buffs = kept
	units_changed.emit()

func _next_turn() -> void:
	if finished:
		return
	if turn_index >= turn_order.size():
		begin_round()
		return
	var u := turn_order[turn_index]
	if not u.alive:
		turn_index += 1
		_next_turn()
		return
	current_unit = u
	# CONFIRMED (4.4): Control — пропуск хода.
	if u.controlled_rounds > 0:
		u.controlled_rounds -= 1
		log_event("%s пропускает ход (Control)." % slot_label(u))
		turn_index += 1
		_next_turn()
		return
	units_changed.emit()

func skip_current_turn() -> void:
	## Завершить ход текущего участника (вызывается после действия).
	turn_index += 1
	current_unit = null
	_next_turn()

# ---------------------------------------------------------------------------
# Действия
# ---------------------------------------------------------------------------

## CONFIRMED (3.5): физическая атака. Урон = Damage + 2 (бонус ближнего боя);
## Plants/Whip: Damage * 0.8 (TODO: точная формула — часть 3.2).
func perform_attack(attacker: BattleUnit, target: BattleUnit) -> void:
	if not attacker.alive or target == null or not target.alive:
		return
	var base := attacker.instance.base_damage()
	var dmg := 0
	if attacker.instance.data.species_type == "Plants":
		# CONFIRMED (3.5): растения/хлыст — Damage * 0.8 (без плоского бонуса).
		dmg = GameConfig.round_value(float(base) * GameConfig.PLANTS_DAMAGE_MULT)
	else:
		# CONFIRMED (3.5): ближний бой — +2 к Damage.
		dmg = base + GameConfig.MELEE_FLAT_BONUS
	dmg = GameConfig.round_value(float(dmg) * target.damage_taken_multiplier())
	log_event("%s атакует %s: %d урона." % [
		slot_label(attacker), slot_label(target), dmg])
	apply_direct_damage(attacker, target, dmg, false)
	skip_current_turn()

## CONFIRMED (3.7): Guard — защита; урон снижен на 50%, в следующем
## раунде восстановление MP 30%.
func perform_guard(unit: BattleUnit) -> void:
	unit.guarding = true
	unit.guarded_last_round = true
	log_event("%s принимает защитную стойку (Guard)." % slot_label(unit))
	units_changed.emit()
	skip_current_turn()

## Потратить MP и cooldown, применить заклинание.
func perform_spell(caster: BattleUnit, spell_id: String, targets: Array) -> void:
	var spell := SpellDatabase.get_spell(spell_id)
	if spell == null or not caster.alive:
		skip_current_turn()
		return
	caster.spend_mp(spell.mp_cost)
	# CONFIRMED (4.5): Cooldown в раундах.
	caster.cooldowns[spell_id] = spell.cooldown
	log_event("%s использует %s." % [slot_label(caster), spell.display_name])
	SpellResolver.apply(self, caster, spell, targets)
	skip_current_turn()

## CONFIRMED (3.7/3.2): применить урон. _source/_is_magic — намеренно
## не используются (стихийный множитель уже учтён вызывающей стороной —
## SpellResolver; CONFIRMED 3.8: стихии применяются только к магическому
## урону); аргументы сохранены для расширения API.
func apply_direct_damage(
		_source: BattleUnit, target: BattleUnit, amount: int,
		_is_magic: bool, kind: String = "урон") -> void:
	if target == null or not target.alive or amount <= 0:
		return
	target.take_damage(amount)
	if not target.alive:
		log_event("%s повержен(%s)." % [target.instance.display_name(), kind])
		if target.side == SIDE_ENEMY:
			outcome.enemies.append(target.instance)
	units_changed.emit()
	check_end()

# ---------------------------------------------------------------------------
# Завершение боя
# ---------------------------------------------------------------------------

## CONFIRMED (3.4): бой завершается, когда все существа одной стороны
## повержены. Возвращает true, если бой окончен.
func check_end() -> bool:
	if finished:
		return true
	var players := alive_units_of_side(SIDE_PLAYER)
	var enemies := alive_units_of_side(SIDE_ENEMY)
	if enemies.is_empty():
		_finish_battle("victory")
		return true
	if players.is_empty():
		_finish_battle("defeat")
		return true
	return false

func _finish_battle(new_result: String) -> void:
	finished = true
	result = new_result
	# Записать боевое состояние обратно в экземпляры.
	for u in units:
		u.write_back()
	if new_result == "victory":
		# CONFIRMED (7.1): награда Scrap (TODO: формула — часть 3.2).
		outcome.scrap = GameConfig.battle_scrap_reward(outcome.enemies.size())
		# CONFIRMED (2.3): XP получают только выжившие (TODO: распределение).
		var survivors: Array = []
		for u in alive_units_of_side(SIDE_PLAYER):
			survivors.append(u.instance)
		outcome.xp = GameConfig.battle_xp_reward(outcome.enemies.size())
		log_event("Победа! Получено %d Scrap и %d XP (выжившим)." % [
			outcome.scrap, outcome.xp])
		# CONFIRMED (3.9): MP полностью восстанавливается после каждого боя.
		# (Применяется GameState.restore_party_mp после боя.)
	else:
		log_event("Поражение. Отряд повержен.")
	battle_ended.emit(result, outcome)

func log_event(text: String) -> void:
	log_emitted.emit(text)
