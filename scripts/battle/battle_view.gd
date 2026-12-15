class_name BattleView
extends Control
## Боевой экран (раздел 3): сетка 3×4, панель действий, лог,
## ручной/автоматический режимы (управление — раздел 10).
##
## CONFIRMED (раздел 10, бой):
##   M  — авто/ручной режим; F — скорость; Space/Enter — продолжить;
##   ручной режим: стрелки — выбор цели, A/Enter — атака, G — защита.
## TODO: полный расклад клавиш/manual-детали не определены; прототип:
##   1-4 — заклинания, ←/→ — выбор цели, Esc — отмена выбора.

signal finished(result: String, outcome: Dictionary, survivors: Array)

const CELL_W := 248.0
const CELL_H := 130.0
const GRID_X := 20.0
const GRID_Y := 104.0
const GAP := 8.0
const LOG_X := 1052.0
const LOG_W := 208.0

var manager: BattleManager

var auto_mode := false
var fast_mode := false
var auto_timer := 0.0
var last_current: BattleUnit = null

## Ручной режим: idle — выбор действия; targeting — выбор цели заклинания.
var manual_phase := "idle"
var valid_targets: Array = []
var target_index := 0
var pending_spell_id := ""

var log_lines: Array[String] = []
var end_visible := false
var tame_message := ""

var mode_label: Label
var info_label: Label
var attack_btn: Button
var guard_btn: Button
var spell_btns: Array[Button] = []
var log_label: RichTextLabel

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

func setup(party: Array, enemies: Array) -> void:
	manager = BattleManager.new()
	add_child(manager)
	manager.log_emitted.connect(_append_log)
	manager.units_changed.connect(_update_ui)
	manager.battle_ended.connect(_on_battle_ended)
	manager.setup_battle(party, enemies)
	_update_ui()

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	# Верхняя панель.
	var title := Label.new()
	title.text = "БОЙ"
	title.add_theme_font_size_override("font_size", 26)
	title.position = Vector2(20, 12)
	add_child(title)
	mode_label = Label.new()
	mode_label.position = Vector2(120, 20)
	mode_label.add_theme_font_size_override("font_size", 16)
	add_child(mode_label)

	# Панель действий (низ).
	var panel := Panel.new()
	panel.position = Vector2(20, 552)
	panel.size = Vector2(1032, 150)
	add_child(panel)

	info_label = Label.new()
	info_label.position = Vector2(36, 560)
	info_label.size = Vector2(1000, 40)
	info_label.add_theme_font_size_override("font_size", 15)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(info_label)

	attack_btn = Button.new()
	attack_btn.text = "Атака (A)"
	attack_btn.position = Vector2(36, 610)
	attack_btn.size = Vector2(150, 40)
	attack_btn.pressed.connect(_on_attack_pressed)
	add_child(attack_btn)

	guard_btn = Button.new()
	guard_btn.text = "Защита (G)"
	guard_btn.position = Vector2(196, 610)
	guard_btn.size = Vector2(150, 40)
	guard_btn.pressed.connect(_on_guard_pressed)
	add_child(guard_btn)

	for i in range(4):
		var btn := Button.new()
		btn.position = Vector2(360 + i * 175, 610)
		btn.size = Vector2(165, 40)
		btn.pressed.connect(_on_spell_pressed.bind(i))
		add_child(btn)
		spell_btns.append(btn)

	var hint := Label.new()
	hint.text = "M — авто/ручной, F — скорость, 1-4 — заклинания, ←/→ — цель, Esc — отмена" if GameState.auto_battle_unlocked else "Ручной бой; F — скорость, 1-4 — заклинания, ←/→ — цель, Esc — отмена"
	hint.position = Vector2(36, 662)
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1, 1, 1, 0.6)
	add_child(hint)

	# Лог.
	log_label = RichTextLabel.new()
	log_label.position = Vector2(LOG_X, GRID_Y)
	log_label.size = Vector2(LOG_W, 440)
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 13)
	add_child(log_label)

	queue_redraw()

func _cell_rect(slot: int, side: int) -> Rect2:
	var rc := GameConfig.slot_row_col(slot, side)
	var col := rc.x
	var row := rc.y
	return Rect2(GRID_X + col * (CELL_W + GAP), GRID_Y + row * (CELL_H + GAP), CELL_W, CELL_H)

func _unit_at(slot: int, side: int) -> BattleUnit:
	for u in manager.units:
		if u.slot == slot and u.side == side:
			return u
	return null

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.09, 0.09, 0.12))
	if manager == null:
		return
	var font := ThemeDB.fallback_font
	# Ячейки сетки.
	for slot in range(6):
		for side in range(2):
			var r := _cell_rect(slot, side)
			var u := _unit_at(slot, side)
			var bg := Color(0.13, 0.16, 0.22) if side == 0 else Color(0.22, 0.13, 0.13)
			draw_rect(r, bg)
			var border := Color(0.35, 0.35, 0.4)
			var width := 1.0
			if u != null and manager.current_unit == u and not manager.finished:
				border = Color(1.0, 0.85, 0.2)
				width = 3.0
			elif u != null and _is_target_highlighted(u):
				border = Color(1.0, 0.5, 0.15)
				width = 3.0
			draw_rect(r, border, false, width)
			# Метка слота.
			var label := ("К" if side == 0 else "В") + str(slot + 1)
			draw_string(font, r.position + Vector2(6, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45))
			if u == null:
				continue
			# Панель существа.
			draw_string(font, r.position + Vector2(40, 20), u.instance.data.display_name,
				HORIZONTAL_ALIGNMENT_LEFT, CELL_W - 48, 16, Color.WHITE)
			draw_string(font, r.position + Vector2(CELL_W - 60, 20), "Lv%d" % u.instance.level,
				HORIZONTAL_ALIGNMENT_LEFT, 56, 13, Color(0.8, 0.8, 0.9))
			# HP-бар.
			var hp_ratio := float(u.hp) / maxf(float(u.max_hp()), 1.0)
			draw_rect(Rect2(r.position + Vector2(10, 34), Vector2(CELL_W - 20, 14)), Color(0.1, 0.1, 0.1))
			draw_rect(Rect2(r.position + Vector2(10, 34), Vector2((CELL_W - 20) * hp_ratio, 14)),
				Color(0.3, 0.85, 0.35) if hp_ratio > 0.35 else Color(0.9, 0.3, 0.25))
			draw_string(font, r.position + Vector2(14, 45), "%d/%d" % [u.hp, u.max_hp()],
				HORIZONTAL_ALIGNMENT_LEFT, 100, 11, Color.WHITE)
			# MP-бар.
			var mp_ratio := float(u.mp) / maxf(float(u.max_mp()), 1.0)
			draw_rect(Rect2(r.position + Vector2(10, 52), Vector2(CELL_W - 20, 10)), Color(0.1, 0.1, 0.1))
			draw_rect(Rect2(r.position + Vector2(10, 52), Vector2((CELL_W - 20) * mp_ratio, 10)), Color(0.3, 0.55, 0.95))
			draw_string(font, r.position + Vector2(14, 61), "MP %d/%d" % [u.mp, u.max_mp()],
				HORIZONTAL_ALIGNMENT_LEFT, 100, 10, Color.WHITE)
			# Статусы.
			var status := u.status_text()
			if status != "":
				draw_string(font, r.position + Vector2(10, 82), status,
					HORIZONTAL_ALIGNMENT_LEFT, CELL_W - 20, 12, Color(1.0, 0.8, 0.4))
			# Инициатива.
			draw_string(font, r.position + Vector2(10, 100), "Иниц: %d" % u.effective_initiative(),
				HORIZONTAL_ALIGNMENT_LEFT, 120, 12, Color(0.7, 0.7, 0.8))
			if not u.alive:
				draw_string(font, r.position + Vector2(CELL_W / 2 - 40, 70), "ПОВЕРЖЕН",
					HORIZONTAL_ALIGNMENT_LEFT, 120, 16, Color(0.9, 0.2, 0.2))
	# End-панель.
	if end_visible:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
		draw_string(font, Vector2(size.x / 2 - 200, 250),
			"ПОБЕДА!" if manager.result == "victory" else "ПОРАЖЕНИЕ",
			HORIZONTAL_ALIGNMENT_LEFT, 400, 40, Color.WHITE)
		var y := 300.0
		if manager.result == "victory":
			draw_string(font, Vector2(size.x / 2 - 250, y),
				"Награда: %d Scrap, %d XP (выжившим)" % [manager.outcome.scrap, manager.outcome.xp],
				HORIZONTAL_ALIGNMENT_LEFT, 500, 18, Color(0.9, 0.9, 0.6))
			y += 34
			if tame_message != "":
				draw_string(font, Vector2(size.x / 2 - 250, y), tame_message,
					HORIZONTAL_ALIGNMENT_LEFT, 500, 16, Color(0.7, 1.0, 0.7))
				y += 34
			if not manager.outcome.enemies.is_empty() and GameState.item_count(GameConfig.TAMING_ITEM_ID) > 0:
				draw_string(font, Vector2(size.x / 2 - 250, y),
					"T — приручить поверженного (%s)" % manager.outcome.enemies[0].data.display_name,
					HORIZONTAL_ALIGNMENT_LEFT, 500, 16, Color(0.7, 0.9, 1.0))
				y += 34
		else:
			draw_string(font, Vector2(size.x / 2 - 250, y),
				"Отряд повержен. Возвращение в лагерь…", HORIZONTAL_ALIGNMENT_LEFT, 500, 18, Color(0.9, 0.6, 0.6))
			y += 34
		draw_string(font, Vector2(size.x / 2 - 150, y + 20),
			"Space / Enter — продолжить", HORIZONTAL_ALIGNMENT_LEFT, 300, 16, Color.WHITE)

func _is_target_highlighted(u: BattleUnit) -> bool:
	if manual_phase != "targeting" and valid_targets.is_empty():
		return false
	return valid_targets.has(u)

# ---------------------------------------------------------------------------
# Лог и обновление
# ---------------------------------------------------------------------------

func _append_log(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 200:
		log_lines.pop_front()
	log_label.clear()
	for line in log_lines:
		log_label.append_text(line + "\n")

func _update_ui() -> void:
	if manager == null:
		return
	if GameState.auto_battle_unlocked:
		mode_label.text = "Режим: %s   Скорость: %s   Раунд: %d" % [
			"АВТО" if auto_mode else "РУЧНОЙ", "быстрая" if fast_mode else "обычная",
			manager.round_number]
	else:
		mode_label.text = "РУЧНОЙ бой   Скорость: %s   Раунд: %d" % [
			"быстрая" if fast_mode else "обычная", manager.round_number]
	var cu := manager.current_unit
	var is_player_turn := cu != null and cu.side == BattleManager.SIDE_PLAYER and not manager.finished
	if is_player_turn and not auto_mode:
		attack_btn.disabled = false
		guard_btn.disabled = false
		_update_spell_buttons(cu)
		if manual_phase == "targeting":
			var t: BattleUnit = valid_targets[target_index] if target_index < valid_targets.size() else null
			info_label.text = "Цель: %s — ←/→ выбор, Enter/A — применить, Esc — отмена" % (
				manager.slot_label(t) + " " + t.instance.display_name() if t != null else "?")
		else:
			info_label.text = "%s — ход. A — атака, G — защита, 1-4 — заклинания." % cu.instance.display_name()
	else:
		attack_btn.disabled = true
		guard_btn.disabled = true
		for btn in spell_btns:
			btn.disabled = true
		if manager.finished:
			info_label.text = "Бой окончен."
		elif cu != null:
			info_label.text = "Ход: %s (%s)" % [cu.instance.display_name(),
				"игрок" if cu.side == 0 else "противник"]
		else:
			info_label.text = ""
	queue_redraw()

func _update_spell_buttons(cu: BattleUnit) -> void:
	for i in range(4):
		var btn := spell_btns[i]
		if i < cu.instance.spells.size():
			var spell := SpellDatabase.get_spell(cu.instance.spells[i])
			var cd := int(cu.cooldowns.get(spell.id, 0)) if spell != null else 0
			var ready := spell != null and cu.mp >= spell.mp_cost and cd <= 0
			btn.disabled = not ready
			btn.text = "%d. %s (%d MP)%s" % [i + 1, spell.display_name if spell != null else "?",
				spell.mp_cost if spell != null else 0,
				" [КД %d]" % cd if cd > 0 else ""]
		else:
			btn.disabled = true
			btn.text = "%d. —" % (i + 1)

# ---------------------------------------------------------------------------
# Действия игрока (ручной режим)
# ---------------------------------------------------------------------------

func _auto_delay() -> float:
	return 0.3 if fast_mode else 0.85

func _process(delta: float) -> void:
	if manager == null or manager.finished:
		return
	var cu := manager.current_unit
	if cu == null:
		return
	if cu != last_current:
		last_current = cu
		auto_timer = _auto_delay()
		manual_phase = "idle"
		valid_targets.clear()
		target_index = 0
		pending_spell_id = ""
		_update_ui()
	if cu.side == BattleManager.SIDE_ENEMY or auto_mode:
		auto_timer -= delta
		if auto_timer <= 0.0:
			auto_timer = _auto_delay()
			_do_ai_action()

func _do_ai_action() -> void:
	if manager == null or manager.finished or manager.current_unit == null:
		return
	var unit := manager.current_unit
	var action := BattleAI.choose_action(manager, unit)
	match action.kind:
		"attack":
			manager.perform_attack(unit, action.target)
		"guard":
			manager.perform_guard(unit)
		"spell":
			manager.perform_spell(unit, action.spell_id, action.targets)

func _on_attack_pressed() -> void:
	if manager == null or manager.finished or auto_mode:
		return
	var cu := manager.current_unit
	if cu == null or cu.side != BattleManager.SIDE_PLAYER:
		return
	if manual_phase == "targeting":
		_confirm_target()
		return
	var enemies := manager.units_of_side(BattleManager.SIDE_ENEMY)
	valid_targets = TargetingSystem.melee_targets(cu, enemies)
	if valid_targets.is_empty():
		return
	target_index = 0
	manual_phase = "targeting"
	_update_ui()

func _on_guard_pressed() -> void:
	if manager == null or manager.finished or auto_mode:
		return
	var cu := manager.current_unit
	if cu != null and cu.side == BattleManager.SIDE_PLAYER:
		manager.perform_guard(cu)

func _on_spell_pressed(index: int) -> void:
	if manager == null or manager.finished or auto_mode:
		return
	var cu := manager.current_unit
	if cu == null or cu.side != BattleManager.SIDE_PLAYER:
		return
	if index >= cu.instance.spells.size():
		return
	var spell := SpellDatabase.get_spell(cu.instance.spells[index])
	if spell == null or cu.mp < spell.mp_cost or int(cu.cooldowns.get(spell.id, 0)) > 0:
		return
	if manual_phase == "targeting" and pending_spell_id == spell.id:
		_confirm_target()
		return
	if spell.target_type in ["SingleTarget", "SelectedTargets"]:
		valid_targets = TargetingSystem.selectable_targets(cu, spell, manager.units)
		if valid_targets.is_empty():
			return
		pending_spell_id = spell.id
		target_index = 0
		manual_phase = "targeting"
		_update_ui()
	else:
		var targets := TargetingSystem.spell_targets(cu, spell, manager.units)
		if targets.is_empty():
			return
		manager.perform_spell(cu, spell.id, targets)

func _confirm_target() -> void:
	if valid_targets.is_empty() or target_index >= valid_targets.size():
		manual_phase = "idle"
		valid_targets.clear()
		_update_ui()
		return
	var cu := manager.current_unit
	var target: BattleUnit = valid_targets[target_index]
	manual_phase = "idle"
	valid_targets.clear()
	if pending_spell_id != "":
		manager.perform_spell(cu, pending_spell_id, [target])
	else:
		manager.perform_attack(cu, target)
	pending_spell_id = ""
	_update_ui()

# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if manager == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := int(event.keycode)
		if end_visible:
			if key == KEY_SPACE or key == KEY_ENTER:
				_finish()
			elif key == KEY_T and manager.result == "victory":
				_try_tame()
			return
		match key:
			KEY_M:
				if GameState.auto_battle_unlocked:
					auto_mode = not auto_mode
					_update_ui()
				return
			KEY_F:
				fast_mode = not fast_mode
				_update_ui()
				return
		if auto_mode:
			return
		var cu := manager.current_unit
		if cu == null or cu.side != BattleManager.SIDE_PLAYER or manager.finished:
			return
		match key:
			KEY_LEFT, KEY_UP:
				if not valid_targets.is_empty():
					target_index = (target_index - 1 + valid_targets.size()) % valid_targets.size()
					_update_ui()
			KEY_RIGHT, KEY_DOWN:
				if not valid_targets.is_empty():
					target_index = (target_index + 1) % valid_targets.size()
					_update_ui()
			KEY_A, KEY_ENTER:
				if manual_phase == "targeting":
					_confirm_target()
				else:
					_on_attack_pressed()
			KEY_G:
				_on_guard_pressed()
			KEY_ESCAPE:
				manual_phase = "idle"
				valid_targets.clear()
				pending_spell_id = ""
				_update_ui()
			KEY_1, KEY_2, KEY_3, KEY_4:
				_on_spell_pressed(key - KEY_1)

# ---------------------------------------------------------------------------
# Завершение
# ---------------------------------------------------------------------------

func _on_battle_ended(_result: String, _outcome: Dictionary) -> void:
	end_visible = true
	tame_message = ""
	_update_ui()

func _try_tame() -> void:
	if manager.outcome.enemies.is_empty():
		tame_message = "Нет поверженных противников."
		return
	var res := GameState.try_tame(manager.outcome.enemies[0])
	tame_message = res.message
	_update_ui()

func _finish() -> void:
	var survivors: Array = []
	for u in manager.alive_units_of_side(BattleManager.SIDE_PLAYER):
		survivors.append(u.instance)
	finished.emit(manager.result, manager.outcome, survivors)
