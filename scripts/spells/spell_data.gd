class_name SpellData
extends RefCounted
## Данные заклинания (раздел 10: SpellData, раздел 4.3).
## CONFIRMED: каждое заклинание имеет название, категорию, стоимость MP,
## стихию (если применима), тип цели, эффект и Cooldown.

var id := ""
var display_name := ""

## CONFIRMED (4.2): Damage, Healing, Buff, Debuff, DoT, Control, Summon.
var category := "Damage"

## TODO: точные стоимости MP не определены. Значения ниже — заглушки прототипа.
var mp_cost := 5

## Стилия заклинания; может отличаться от стихии существа (редко, CONFIRMED 4.3).
## Пустая строка — заклинание без стихии (множитель 1x).
var element := ""

## CONFIRMED (4.4): AllEnemies, AllFrontline, RandomTargets, SelectedTargets,
## SingleTarget. Для Healing/Buff/Debuff цели трактуются на своей стороне
## (см. SpellResolver._friendly_targets).
var target_type := "SingleTarget"

## Количество целей для RandomTargets / SelectedTargets (TODO: значения не
## определены; заглушки прототипа).
var target_count := 1

## Эффект. Ключи:
##   "power"       — базовая величина эффекта (урон/лечение/сила бафа).
##                   TODO: числовые эффекты не определены.
##   "duration"    — длительность в раундах (DoT, Control, Buff/Debuff).
##   "tick"        — урон тика DoT (если отличается от power).
var effect := {"power": 5}

## TODO: Cooldown стартовых заклинаний, а также заклинаний 50 и 75 уровня
## не определены. CONFIRMED только для заклинаний первого уровня (25 ур.):
## у большинства Cooldown = 1 раунд. Значения ниже — заглушки.
var cooldown := 1

func _init(p: Dictionary = {}) -> void:
	if p.is_empty():
		return
	id = p.get("id", id)
	display_name = p.get("name", display_name)
	category = p.get("category", category)
	mp_cost = p.get("mp_cost", mp_cost)
	element = p.get("element", element)
	target_type = p.get("target_type", target_type)
	target_count = p.get("target_count", target_count)
	effect = p.get("effect", effect)
	cooldown = p.get("cooldown", cooldown)
