class_name ElementChart
extends RefCounted
## Таблица взаимодействия стихий (спецификация 3.8).
## CONFIRMED: множители применяются только к магическому урону;
## физический урон не зависит от стихий.

const ELEMENTS := ["Light", "Darkness", "Water", "Fire", "Nature", "Earth"]

## CONFIRMED (таблица 3.8). Ключи: атакующий => защищающийся => множитель.
## Отсутствующие пары = 1x (нейтральный).
static var _table := {
	"Light": {"Darkness": 2.0, "Earth": 0.5},
	"Darkness": {"Light": 0.5, "Water": 2.0},
	"Water": {"Fire": 2.0, "Darkness": 0.5},
	"Fire": {"Nature": 2.0, "Water": 0.5},
	"Nature": {"Earth": 2.0, "Fire": 0.5},
	"Earth": {"Light": 2.0, "Nature": 0.5},
}

## Множитель магического урона: attacker_element => defender_element.
## Пустая/отсутствующая стихия = 1x.
static func multiplier(attacker_element: String, defender_element: String) -> float:
	if attacker_element == "" or defender_element == "":
		return 1.0
	if not _table.has(attacker_element):
		return 1.0
	var row: Dictionary = _table[attacker_element]
	if row.has(defender_element):
		return float(row[defender_element])
	return 1.0
