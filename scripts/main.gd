extends Control
## Main — корень приложения: переключение экранов (лагерь / подземелье / бой)
## и применение результатов боя к постоянному состоянию (GameState).
##
## CONFIRMED (3.9/7.1/9.x): после боя — Scrap и XP выжившим, восстановление
## MP, при поражении — штраф 75% Scrap и возрождение команды в лагере.

var camp: CampView
var dungeon: DungeonView
var battle: BattleView = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	camp = CampView.new()
	camp.main = self
	camp.enter_dungeon_requested.connect(_enter_dungeon)
	add_child(camp)

	dungeon = DungeonView.new()
	dungeon.main = self
	dungeon.battle_requested.connect(_on_battle_requested)
	dungeon.run_ended.connect(_on_run_ended)
	add_child(dungeon)
	dungeon.visible = false

	_show_camp()

# ---------------------------------------------------------------------------
# Экраны
# ---------------------------------------------------------------------------

func _show_camp() -> void:
	dungeon.visible = false
	if battle != null:
		battle.queue_free()
		battle = null
	camp.visible = true
	camp.refresh()

func _enter_dungeon() -> void:
	camp.visible = false
	dungeon.visible = true
	dungeon.start_run()

# ---------------------------------------------------------------------------
# Бой
# ---------------------------------------------------------------------------

func _on_battle_requested(enemies: Array, context: Dictionary) -> void:
	battle = BattleView.new()
	battle.finished.connect(_on_battle_finished.bind(context))
	add_child(battle)
	battle.setup(GameState.party, enemies)

func _on_battle_finished(result: String, outcome: Dictionary, survivors: Array, context: Dictionary) -> void:
	var b := battle
	battle = null
	if b != null:
		b.queue_free()
	if result == "victory":
		# CONFIRMED (7.1): Scrap за победу. CONFIRMED (3.9): MP восстанавливается.
		# CONFIRMED (2.3): XP — только выжившим.
		if outcome.scrap > 0:
			GameState.add_scrap(int(outcome.scrap))
		GameState.restore_party_mp()
		if outcome.xp > 0:
			GameState.award_battle_xp(int(outcome.xp), survivors)
		dungeon.after_battle("victory", context)
	else:
		# CONFIRMED (9.1/9.2): штраф 75% Scrap, команда возрождается в лагере.
		var lost := GameState.apply_defeat_penalty()
		GameState.revive_all()
		_show_camp()
		camp.log_line("Поражение в подземелье! Потеряно %d Scrap. Команда поднята в лагере." % lost)

func _on_run_ended(victory: bool) -> void:
	if victory and dungeon.floor_number >= GameConfig.AUTO_BATTLE_UNLOCK_FLOOR:
		GameState.record_dungeon_victory(dungeon.floor_number)
	_show_camp()
	if victory:
		camp.log_line("Подземелье пройдено! Команда возвращена в лагерь.")
	else:
		camp.log_line("Добровольный выход из подземелья. Команда цела.")
