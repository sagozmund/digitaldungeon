class_name ItemData
extends RefCounted
## Данные предмета (раздел 10: ItemData, раздел 7.2).
## CONFIRMED: предметы могут быть одноразовыми или многоразовыми —
## зависит от конкретного типа предмета.

var id := ""
var display_name := ""
var description := ""
## одноразовый (расходуется при использовании) или многоразовый.
var consumable := true
## Цена покупки в магазине (0 — не продаётся). TODO: цены не определены.
var buy_price := 0
## Цена продажи в магазине. TODO: цены не определены.
var sell_price := 0

func _init(p: Dictionary = {}) -> void:
	if p.is_empty():
		return
	id = p.get("id", id)
	display_name = p.get("name", display_name)
	description = p.get("description", description)
	consumable = p.get("consumable", consumable)
	buy_price = p.get("buy_price", buy_price)
	sell_price = p.get("sell_price", sell_price)
