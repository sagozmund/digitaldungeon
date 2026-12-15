class_name BattleUnit
extends RefCounted
## Участник боя: обёртка над CreatureInstance с боевым состоянием
## (текущие HP/MP, Guard, cooldown, эффекты). Сетка 3×4 (раздел 3.1).

var instance: CreatureInstance
## 0 = игрок (К1..К6), 1 = противник (В1..В6).
var side: int
var slot: int

var hp := 1
var mp := 1
var alive := true

## CONFIRMED (3.7): Guard — выбран действие защиты; снижает получаемый урон
## на 50% до начала следующего раунда и даёт 30% восстановление MP.
var guarding := false

## Флаг "защита была выбрана в прошлом раунде" — для расчёта восстановления.
var guarded_last_round := false

## CONFIRMED (4.5): Cooldown заклинаний в раундах. spell_id -> остаток.
var cooldowns := {}

## CONFIRMED (4.4): Control — пропуск хода. Остаток раундов пропуска.
var controlled_rounds := 0

## Активные эффекты: {mode, power, rounds_left}.
## mode: "damage_reduction" (Buff), "initiative_down" (Debuff).
var buffs: Array = []

## Активные DoT: {tick, rounds_left, source_name}.
var dots: Array = []

func _init(p_instance: CreatureInstance, p_side: int, p_slot: int) -> void:
	instance = p_instance
	side = p_side
	slot = p_slot
	hp = p_instance.hp
	mp = p_instance.mp
	alive = p_instance.is_alive()

func row_col() -> Vector2i:
	return GameConfig.slot_row_col(slot, side)

func row() -> int:
	return row_col().y

func col() -> int:
	return row_col().x

## CONFIRMED (3.6): передний ряд — колонка, ближайшая к противнику.
## Игрок: колонка 1 (К2, К4, К6); противник: колонка 2 (В1, В3, В5).
func is_frontline() -> bool:
	var front_col := GameConfig.ENEMY_FRONT_COL if side == 1 else GameConfig.PLAYER_FRONT_COL
	return col() == front_col

## CONFIRMED (3.9): HP/MP не восстанавливаются в бою — текущие значения.
func max_hp() -> int:
	return instance.max_hp()

func max_mp() -> int:
	return instance.max_mp()

## CONFIRMED (3.3): инициатива с учётом дебафов (TODO: эффекты не описаны —
## прототип: initiative_down вычитает power за раунд).
func effective_initiative() -> int:
	var ini := instance.base_initiative()
	for buff in buffs:
		if buff.mode == "initiative_down":
			ini -= int(buff.power)
	return ini

## CONFIRMED (3.7): Guard — получаемый урон снижен на 50%.
## Buff/Debuff урона — TODO (эффекты не описаны в спецификации;
## прототип: damage_reduction суммируется и ограничивается 80%).
func damage_taken_multiplier() -> float:
	var mult := 1.0
	if guarding:
		mult *= (1.0 - GameConfig.GUARD_DAMAGE_REDUCTION)
	for buff in buffs:
		if buff.mode == "damage_reduction":
			mult *= (1.0 - float(buff.power))
	return maxf(mult, 0.2)

func take_damage(amount: int) -> void:
	hp = maxi(hp - amount, 0)
	if hp <= 0:
		alive = false

func spend_mp(amount: int) -> void:
	mp = maxi(mp - amount, 0)

## CONFIRMED (3.7): восстановление MP в начале раунда: 15% MAX MP,
## после Guard — 30% (округление до ближайшего целого, часть 3.2).
func restore_mp(percent: float) -> void:
	var amount := GameConfig.round_value(float(max_mp()) * percent)
	mp = mini(mp + amount, max_mp())

func write_back() -> void:
	## Синхронизировать состояние экземпляра существа (после боя).
	instance.hp = hp
	instance.mp = mp
	if not alive:
		instance.hp = 0

func status_text() -> String:
	var parts: Array[String] = []
	if guarding:
		parts.append("Guard")
	if controlled_rounds > 0:
		parts.append("Control")
	for buff in buffs:
		match buff.mode:
			"damage_reduction":
				parts.append("Shield %d%%" % int(float(buff.power) * 100.0))
			"initiative_down":
				parts.append("Init-%d" % int(buff.power))
	for dot in dots:
		parts.append("DoT x%d" % dot.rounds_left)
	return " ".join(parts)
