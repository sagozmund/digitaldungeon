class_name ItemDatabase
extends RefCounted
## База данных предметов (раздел 7.2, ItemData).
## TODO: полный список предметов, свойства и цены не определены.
## Ниже — минимальный набор прототипа: предмет приручения (CONFIRMED:
## выдаётся при покупке Van 2, лежит в сундуках, покупается в магазине)
## и пример продаваемого предмета.

static var _items: Dictionary = {}

static func _static_init() -> void:
	_register(ItemData.new({
		"id": GameConfig.TAMING_ITEM_ID,
		"name": "Предмет приручения",
		"description": "Позволяет приручить поверженного противника после боя.",
		"consumable": true,
		"buy_price": GameConfig.TAMING_ITEM_BUY_PRICE,
		"sell_price": 75,
	}))
	_register(ItemData.new({
		"id": GameConfig.TRINKET_ID,
		"name": "Древность",
		"description": "Ненужный предмет. Можно продать в магазине.",
		"consumable": true,
		"buy_price": 0,
		"sell_price": GameConfig.TRINKET_SELL_PRICE,
	}))

static func _register(item: ItemData) -> void:
	_items[item.id] = item

static func get_item(item_id: String) -> ItemData:
	return _items.get(item_id)

static func all_items() -> Array:
	return _items.values()
