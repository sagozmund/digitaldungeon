extends Node
## Регрессионный smoke-тест: данные, статы и уровни, генератор подземелья,
## наведение, полные бои до конца, GameState, сохранение/загрузка.
## Запуск: godot --headless --path <проект> res://tests/smoke_test.tscn
## Вывод: "SMOKE TEST END: N checks, M failures"; код возврата 0 (успех) / 1.

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	print("=== SMOKE TEST START ===")
	print("[1/7] data")
	_test_data()
	print("[2/7] stats")
	_test_stats()
	print("[3/7] dungeon")
	_test_dungeon()
	print("[4/7] targeting")
	_test_targeting()
	print("[5/7] battle")
	_test_battle()
	print("[6/7] game_state")
	_test_game_state()
	print("[7/7] save")
	_test_save()
	print("=== SMOKE TEST END: %d checks, %d failures ===" % [checks, failures.size()])
	for f in failures:
		print("  FAIL: " + f)
	get_tree().quit(0 if failures.is_empty() else 1)


func _check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures.append(label)


# ---------------------------------------------------------------------------
# Данные
# ---------------------------------------------------------------------------

func _test_data() -> void:
	var ids := CreatureDatabase.all_ids()
	_check(ids.size() == 17, "creature count == 17 (got %d)" % ids.size())
	_check(CreatureDatabase.starter_species() != null, "starter species exists")
	for id in ids:
		_check(CreatureDatabase.get_species(id) != null, "species %s loads" % id)
	_check(SpellDatabase.all_spells().size() == 19, "spell count == 19")
	var choices := SpellDatabase.offer_choices(25, [])
	_check(choices.size() == 3, "offer_choices(25) == 3")
	for cid in choices:
		_check(SpellDatabase.get_spell(cid) != null, "choice %s valid" % cid)
	_check(SpellDatabase.offer_choices(75, []).size() == 3, "offer_choices(75) == 3")
	# стихии (CONFIRMED 3.8, таблица спецификации): все не-1x ячейки.
	_check(ElementChart.multiplier("Light", "Darkness") == 2.0, "Light->Darkness 2.0")
	_check(ElementChart.multiplier("Light", "Earth") == 0.5, "Light->Earth 0.5")
	_check(ElementChart.multiplier("Darkness", "Light") == 0.5, "Darkness->Light 0.5")
	_check(ElementChart.multiplier("Darkness", "Water") == 2.0, "Darkness->Water 2.0")
	_check(ElementChart.multiplier("Water", "Darkness") == 0.5, "Water->Darkness 0.5")
	_check(ElementChart.multiplier("Water", "Fire") == 2.0, "Water->Fire 2.0")
	_check(ElementChart.multiplier("Fire", "Water") == 0.5, "Fire->Water 0.5")
	_check(ElementChart.multiplier("Fire", "Nature") == 2.0, "Fire->Nature 2.0")
	_check(ElementChart.multiplier("Nature", "Fire") == 0.5, "Nature->Fire 0.5")
	_check(ElementChart.multiplier("Nature", "Earth") == 2.0, "Nature->Earth 2.0")
	_check(ElementChart.multiplier("Earth", "Nature") == 0.5, "Earth->Nature 0.5")
	_check(ElementChart.multiplier("Earth", "Light") == 2.0, "Earth->Light 2.0")
	_check(ElementChart.multiplier("Fire", "Fire") == 1.0, "same element 1.0")
	_check(ElementChart.multiplier("Light", "Water") == 1.0, "neutral pair 1.0")
	_check(ItemDatabase.all_items().size() >= 2, "items >= 2")
	for item in ItemDatabase.all_items():
		_check(ItemDatabase.get_item(item.id) != null, "item %s roundtrip" % item.id)


# ---------------------------------------------------------------------------
# Статы и уровни
# ---------------------------------------------------------------------------

func _test_stats() -> void:
	var data := CreatureDatabase.starter_species()
	var inst := CreatureInstance.new(data, 1)
	_check(inst.max_hp() > 0, "max_hp > 0")
	_check(inst.max_mp() > 0, "max_mp > 0")
	_check(inst.base_damage() > 0, "base_damage > 0")
	_check(inst.base_initiative() > 0, "base_initiative > 0")
	_check(StatCalculator.max_hp(inst) == inst.max_hp(), "StatCalculator consistency")
	var hi := CreatureInstance.new(data, 75)
	_check(hi.max_hp() > inst.max_hp(), "level 75 hp > level 1 hp")
	#CONFIRMED: xp_to_next_level(1) = 15.
	var xp_inst := CreatureInstance.new(data, 1)
	xp_inst.add_xp(GameConfig.xp_to_next_level(1))
	_check(xp_inst.level == 2, "level up after threshold xp (got level %d)" % xp_inst.level)


# ---------------------------------------------------------------------------
# Генератор подземелья
# ---------------------------------------------------------------------------

func _test_dungeon() -> void:
	seed(12345)
	for floor_number in range(1, GameConfig.DUNGEON_FLOORS + 1):
		var d: Dictionary = DungeonGenerator.generate(floor_number)
		var tag := "floor %d: " % floor_number
		var w: int = d.w
		var h: int = d.h
		_check(w == 45 and h == 32, tag + "map 45x32")
		var tiles: Array = d.tiles
		_check(tiles.size() == 45 * 32, tag + "tiles size")
		_check(d.rooms.size() == 20, tag + "20 rooms")
		var start: Vector2i = d.start_pos
		_check(tiles[start.y * w + start.x] == DungeonGenerator.TILE_STAIRS_UP, tag + "start tile")
		var heal: Vector2i = d.heal_pos
		_check(tiles[heal.y * w + heal.x] == DungeonGenerator.TILE_HEAL, tag + "heal tile")
		var is_last: bool = floor_number >= GameConfig.DUNGEON_FLOORS
		if is_last:
			_check(d.down_pos == Vector2i(-1, -1), tag + "no stairs down on last floor")
			_check(d.rooms[-1].kind == "boss", tag + "last room is boss")
		else:
			var down: Vector2i = d.down_pos
			_check(down.x >= 0, tag + "stairs down exists")
			_check(tiles[down.y * w + down.x] == DungeonGenerator.TILE_STAIRS_DOWN, tag + "down tile")
		_check(d.chests.size() <= 4, tag + "chests <= 4")
		for pos in d.chests:
			_check(tiles[pos.y * w + pos.x] == DungeonGenerator.TILE_CHEST, tag + "chest tile")
		_check(not d.monsters.is_empty(), tag + "monsters exist")
		var boss_count := 0
		for m in d.monsters:
			var mp: Vector2i = m.pos
			_check(mp.x >= 0 and mp.x < w and mp.y >= 0 and mp.y < h, tag + "monster pos in bounds")
			_check(m.instance != null, tag + "monster instance")
			if m.is_boss:
				boss_count += 1
		if is_last:
			_check(boss_count == 1, tag + "exactly one boss")
		else:
			_check(boss_count == 0, tag + "no boss on non-last floor")


# ---------------------------------------------------------------------------
# Наведение
# ---------------------------------------------------------------------------

func _test_targeting() -> void:
	var data := CreatureDatabase.starter_species()
	var p_unit := BattleUnit.new(CreatureInstance.new(data, 5), 0, 1)  # К2: row 0, col 1
	var enemies: Array = []
	for slot in [0, 2, 4]:
		enemies.append(BattleUnit.new(CreatureInstance.new(data, 5), 1, slot))
	# CONFIRMED (3.6): ближний бой — передний ряд, ±1 строка.
	var melee: Array = TargetingSystem.melee_targets(p_unit, enemies)
	_check(melee.size() == 2, "melee from К2 reaches 2 enemies (got %d)" % melee.size())
	# Plants/Whip — любая живая цель.
	var plants_id := ""
	for id in CreatureDatabase.all_ids():
		if CreatureDatabase.get_species(id).species_type == "Plants":
			plants_id = id
			break
	_check(plants_id != "", "Plants species exists")
	if plants_id != "":
		var p_plants := BattleUnit.new(
			CreatureInstance.new(CreatureDatabase.get_species(plants_id), 5), 0, 1)
		var all_melee: Array = TargetingSystem.melee_targets(p_plants, enemies)
		_check(all_melee.size() == 3, "Plants melee hits all 3")
	# Заклинания: сторона цели по категории (PROPOSED §11).
	var dmg_spell: SpellData = null
	var heal_spell: SpellData = null
	for spell in SpellDatabase.all_spells():
		if dmg_spell == null and spell.category == "Damage" \
				and spell.target_type == "AllEnemies":
			dmg_spell = spell
		if heal_spell == null and spell.category == "Healing":
			heal_spell = spell
	_check(dmg_spell != null, "AllEnemies damage spell exists")
	_check(heal_spell != null, "Healing spell exists")
	var all_units: Array = [p_unit]
	for e in enemies:
		all_units.append(e)
	if dmg_spell != null:
		var dmg_targets: Array = TargetingSystem.spell_targets(p_unit, dmg_spell, all_units)
		_check(dmg_targets.size() == 3, "AllEnemies damage hits 3 enemies")
	if heal_spell != null:
		var ally2 := BattleUnit.new(CreatureInstance.new(data, 5), 0, 0)
		all_units.append(ally2)
		var heal_targets: Array = TargetingSystem.spell_targets(p_unit, heal_spell, all_units)
		if heal_spell.target_type in ["SingleTarget", "SelectedTargets"]:
			_check(heal_targets.is_empty(), "SingleTarget heal -> empty from spell_targets")
		else:
			var own_side := true
			for t in heal_targets:
				if t.side != 0:
					own_side = false
			_check(own_side and not heal_targets.is_empty(), "Healing targets own side")


# ---------------------------------------------------------------------------
# Бой (полный прогон до конца)
# ---------------------------------------------------------------------------

func _run_battle(mgr: BattleManager, label: String) -> void:
	var iters := 0
	while not mgr.finished and iters < 600:
		iters += 1
		var u := mgr.current_unit
		if u == null:
			failures.append("%s: current_unit is null at iter %d" % [label, iters])
			return
		var action: Dictionary = BattleAI.choose_action(mgr, u)
		match action.kind:
			"spell":
				mgr.perform_spell(u, action.spell_id, action.targets)
			"attack":
				mgr.perform_attack(u, action.target)
			"guard":
				mgr.perform_guard(u)
			_:
				failures.append("%s: unknown action kind %s" % [label, action.kind])
				return


func _test_battle() -> void:
	var mgr := BattleManager.new()
	var data := CreatureDatabase.starter_species()
	var party: Array = []
	for i in range(3):
		party.append(CreatureInstance.new(data, 3 + i))
	var enemies: Array = []
	for i in range(3):
		enemies.append(CreatureInstance.new(CreatureDatabase.random_species(), 2))
	mgr.setup_battle(party, enemies)
	_check(mgr.units.size() == 6, "6 units in battle")
	_check(mgr.current_unit != null, "current unit set after setup")
	_run_battle(mgr, "battle1")
	_check(mgr.finished, "battle finished within 600 iterations")
	_check(mgr.result in ["victory", "defeat"], "result is victory/defeat")
	if mgr.result == "victory":
		_check(mgr.outcome.xp > 0, "victory gives xp")
		_check(mgr.outcome.scrap > 0, "victory gives scrap")
	for inst in party:
		_check(inst.hp >= 0, "party hp >= 0 after write_back")
	mgr.queue_free()
	# Второй бой: 1 слабый против 4 сильных — бой должен завершиться.
	var mgr2 := BattleManager.new()
	var weak: Array = [CreatureInstance.new(data, 1)]
	var strong: Array = []
	for i in range(4):
		strong.append(CreatureInstance.new(CreatureDatabase.random_species(), 8))
	mgr2.setup_battle(weak, strong)
	_run_battle(mgr2, "battle2")
	_check(mgr2.finished, "second battle finished")
	mgr2.queue_free()


# ---------------------------------------------------------------------------
# GameState
# ---------------------------------------------------------------------------

func _test_game_state() -> void:
	var gs: Node = get_node("/root/GameState")
	_check(gs.party[GameConfig.PARTIES_START_SLOT] != null, "starter in start slot")
	_check(gs.party[1] != null, "starter at slot index 1")
	var data := CreatureDatabase.starter_species()
	var inst := CreatureInstance.new(data, 2)
	_check(gs.add_creature(inst) == true, "add_creature succeeds")
	gs.add_scrap(10000)
	_check(gs.spend_scrap(5000), "spend_scrap ok")
	_check(not gs.spend_scrap(999999), "spend_scrap fails when poor")
	var cost: int = gs.van_upgrade_cost()
	gs.add_scrap(cost + 5000)
	gs.upgrade_van()
	_check(gs.van_level == 2, "van upgraded to level 2 (got %d)" % gs.van_level)
	_check(gs.shop_built == false, "shop not built yet")
	gs.add_scrap(5000)
	gs.build_shop()
	_check(gs.shop_built == true, "shop built")
	var before: Dictionary = gs.party[1].to_dict()
	gs.award_battle_xp(100, [gs.party[1]])
	var after: Dictionary = gs.party[1].to_dict()
	_check(before != after, "award_battle_xp changes party state")
	gs.revive_all()
	gs.restore_party_mp()
	_check(gs.alive_count() >= 1, "alive_count >= 1 after revive")


# ---------------------------------------------------------------------------
# Сохранение / загрузка
# ---------------------------------------------------------------------------

func _test_save() -> void:
	var gs: Node = get_node("/root/GameState")
	gs.add_scrap(777)
	var scrap_now: int = gs.scrap
	_check(SaveManager.save(gs), "save returns true")
	_check(SaveManager.has_save(), "has_save true")
	gs.scrap = 0
	gs.party[0] = null
	_check(SaveManager.load_state(gs), "load returns true")
	_check(gs.scrap == scrap_now, "scrap restored after load")
	_check(gs.party[0] != null, "party restored after load")