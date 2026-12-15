class_name StatCalculator
extends RefCounted
## Расчёт характеристик существа (раздел 2.4).
##
## Формула (НЕ МЕНЯТЬ):
##   Stat(L) = (BaseStat + Rarity) + ((L - 1) * Growth + Rarity)
## эквивалентно:
##   Stat(L) = BaseStat + (L - 1) * Growth + 2 * Rarity
##
## Бонус редкости добавляется дважды: к базовой характеристике и в часть
## формулы роста.
##
## TODO: является ли бонус редкости общим для всех характеристик или
## индивидуальным — не определено. Прототип: общий бонус
## (GameConfig.RARITY_BONUS[rarity]) для всех характеристик.
## TODO: значения BaseStat/Growth/Rarity — заглушки (часть 3.2).

static func max_stat(data: CreatureData, level: int, rarity: int, stat_key: String) -> int:
	var base: float = float(data.base_stats.get(stat_key, 0))
	var growth: float = float(data.growth.get(stat_key, 0))
	var raw := GameConfig.calc_stat(base, growth, level, rarity)
	return GameConfig.round_value(raw)

## Все максимальные характеристики экземпляра: hp, mp, damage, initiative.
static func all_stats(instance: CreatureInstance) -> Dictionary:
	var result := {}
	for key in ["hp", "mp", "damage", "initiative"]:
		result[key] = max_stat(instance.data, instance.level, instance.rarity, key)
	return result

static func max_hp(instance: CreatureInstance) -> int:
	return max_stat(instance.data, instance.level, instance.rarity, "hp")

static func max_mp(instance: CreatureInstance) -> int:
	return max_stat(instance.data, instance.level, instance.rarity, "mp")

static func damage(instance: CreatureInstance) -> int:
	return max_stat(instance.data, instance.level, instance.rarity, "damage")

static func initiative(instance: CreatureInstance) -> int:
	return max_stat(instance.data, instance.level, instance.rarity, "initiative")
