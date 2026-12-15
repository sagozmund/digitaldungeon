class_name CreatureData
extends RefCounted
## Базовые данные вида существа (раздел 10: CreatureData).
## Отделены от состояния конкретного экземпляра (CreatureInstance).

var id := "" ## технический идентификатор вида.
var display_name := "" ## отображаемое имя.
## TODO: названия существ условные (часть 3.2).

var species_type := "" ## CONFIRMED (2.1): Type — тип существа, определяет
## физическую атаку. Не зависит от Element.
## Dragons, Insect, Beasts, Fish, Birds, Demons, Plants, Undead, Construct.

var element := "" ## CONFIRMED (2.1): Element — стихия, определяет
## взаимодействие магического урона. Light, Darkness, Water, Fire, Nature, Earth.

var rarity := 0 ## индекс редкости (0 = Common .. 4 = Legendary).

## TODO: значения BaseStat и Growth не определены (раздел 2.4).
## Временные заглушки прототипа (часть 3.2).
## Ключи: "hp", "mp", "damage", "initiative".
var base_stats := {"hp": 30, "mp": 10, "damage": 5, "initiative": 5}
var growth := {"hp": 3.0, "mp": 1.0, "damage": 0.5, "initiative": 0.2}

## CONFIRMED (2.3/4.1): одно уникальное стартовое заклинание.
var starting_spell := ""

## CONFIRMED (2.3/4.1): на уровнях 25, 50 и 75 — выбор одного заклинания
## из трёх предложенных.
## TODO: пулы заклинаний для выбора не определены. Прототип: три заклинания
## на каждый уровень (индексы 0..2 => уровни 25, 50, 75).
var choice_spells := {25: [], 50: [], 75: []}

## Дополнительные атаки и ссылки на визуальные ресурсы вида.
var special_attacks: Array = []
var visual_resources := {"portrait": "", "scene": "", "sprite": ""}

func _init(p: Dictionary = {}) -> void:
	if p.is_empty():
		return
	id = p.get("id", id)
	display_name = p.get("name", display_name)
	species_type = p.get("type", species_type)
	element = p.get("element", element)
	rarity = p.get("rarity", rarity)
	base_stats = p.get("base_stats", base_stats)
	growth = p.get("growth", growth)
	starting_spell = p.get("starting_spell", starting_spell)
	choice_spells = p.get("choice_spells", choice_spells)
	special_attacks = p.get("special_attacks", special_attacks)
	visual_resources = p.get("visual_resources", visual_resources)

func to_dict() -> Dictionary:
	return {
		"id": id, "name": display_name, "type": species_type, "element": element,
		"rarity": rarity, "base_stats": base_stats.duplicate(true),
		"growth": growth.duplicate(true), "starting_spell": starting_spell,
		"choice_spells": choice_spells.duplicate(true),
		"special_attacks": special_attacks.duplicate(),
		"visual_resources": visual_resources.duplicate(true),
	}
