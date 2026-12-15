class_name CampView
extends Control
## Экран лагеря (раздел 6 спецификации): отряд К1–К6, Van, постройки
## (магазин, объединение), отдых, вход в подземелье, сохранение.
##
## CONFIRMED (6.1): постройки — магазин (500 Scrap) и объединение (1000, TODO).
## CONFIRMED (7.2/2.5): магазин продаёт предмет приручения; древности продаются.
## CONFIRMED (9.2/3.9): отдых в лагере исцеляет и поднимает команду.
## TODO: цены/детали посторонок не определены — значения в GameConfig.

signal enter_dungeon_requested

var selected_slot := GameConfig.PARTIES_START_SLOT
var fusion_pick := -1

## Оверлей выбора заклинания (25/50/75 уровни).
var spell_overlay: Control = null
var spell_choice_ids: Array[String] = []
var spell_choice_slot := -1
var creature_overlay: Control = null
var workshop_panel: Control
var workshop_open := false

var main: Node

var scrap_label: Label
var van_label: Label
var items_label: Label
var party_buttons: Array[Button] = []
var detail_label: Label
var detail_buttons: VBoxContainer
var action_box: VBoxContainer
var inventory_label: Label
var log_label: RichTextLabel
var log_lines: Array[String] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	_refresh()
	GameState.state_changed.connect(_refresh)

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var title := Label.new()
	title.text = "ЛАГЕРЬ"
	title.position = Vector2(12, 8)
	title.add_theme_font_size_override("font_size", 22)
	add_child(title)

	scrap_label = Label.new()
	scrap_label.position = Vector2(300, 12)
	scrap_label.add_theme_font_size_override("font_size", 16)
	add_child(scrap_label)

	van_label = Label.new()
	van_label.position = Vector2(560, 12)
	van_label.add_theme_font_size_override("font_size", 16)
	add_child(van_label)

	items_label = Label.new()
	items_label.position = Vector2(820, 12)
	items_label.add_theme_font_size_override("font_size", 16)
	add_child(items_label)
	var workshop_tab := Button.new()
	workshop_tab.text = "Мастерская"
	workshop_tab.position = Vector2(1080, 8)
	workshop_tab.size = Vector2(188, 32)
	workshop_tab.pressed.connect(_toggle_workshop)
	add_child(workshop_tab)

	# Отряд (слоты К1..К6).
	var party_title := Label.new()
	party_title.text = "Отряд · 6-pack"
	party_title.position = Vector2(12, 44)
	party_title.add_theme_font_size_override("font_size", 16)
	add_child(party_title)
	for i in range(6):
		var btn := CampSlotButton.new()
		btn.slot_index = i
		btn.position = Vector2(12 + (i % 3) * 164, 72 + int(i / 3) * 108)
		btn.size = Vector2(154, 96)
		btn.pressed.connect(_on_slot_pressed.bind(i))
		btn.creature_dropped.connect(_on_creature_dropped)
		add_child(btn)
		party_buttons.append(btn)

	# Детали существа.
	detail_label = Label.new()
	detail_label.position = Vector2(516, 44)
	detail_label.size = Vector2(360, 290)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_label.add_theme_font_size_override("font_size", 14)
	add_child(detail_label)

	detail_buttons = VBoxContainer.new()
	detail_buttons.position = Vector2(516, 340)
	detail_buttons.size = Vector2(360, 204)
	add_child(detail_buttons)

	# Действия.
	action_box = VBoxContainer.new()
	action_box.position = Vector2(900, 44)
	action_box.size = Vector2(368, 500)
	add_child(action_box)

	inventory_label = Label.new()
	inventory_label.position = Vector2(900, 552)
	inventory_label.size = Vector2(368, 40)
	inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inventory_label.add_theme_font_size_override("font_size", 13)
	add_child(inventory_label)

	log_label = RichTextLabel.new()
	log_label.position = Vector2(12, 596)
	log_label.size = Vector2(1256, 116)
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 13)
	add_child(log_label)

	workshop_panel = Panel.new()
	workshop_panel.position = Vector2(12, 44)
	workshop_panel.size = Vector2(1256, 532)
	workshop_panel.visible = false
	add_child(workshop_panel)

func _log(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 100:
		log_lines.pop_front()
	log_label.clear()
	for line in log_lines:
		log_label.append_text(line + "\n")

## Публичные обёртки (используются из Main).
func refresh() -> void:
	_refresh()

func log_line(text: String) -> void:
	_log(text)

# ---------------------------------------------------------------------------
# Обновление
# ---------------------------------------------------------------------------

func _refresh() -> void:
	scrap_label.text = "Scrap: %d" % GameState.scrap
	van_label.text = "Van %d — слотов: %d/6" % [GameState.van_level, GameState.slot_count()]
	van_label.text += " · свободно %d/%d" % [GameState.free_slots(), GameState.slot_count()]
	items_label.text = "Приручение: %d" % GameState.item_count(GameConfig.TAMING_ITEM_ID)

	for i in range(6):
		var btn: Button = party_buttons[i]
		var inst = GameState.party[i]
		var text := "К%d\n＋" % (i + 1)
		if inst != null:
			var status := "" if inst.is_alive() else "\n[повержено]"
			text = "▮  К%d\n%s%s" % [i + 1, inst.display_name(), status]
		if i == selected_slot:
			text = "◆ " + text
		btn.text = text
		var available := inst != null or GameState.free_slots() > 0
		btn.modulate = Color.WHITE if available else Color(0.55, 0.58, 0.6, 0.65)
		var can_style := StyleBoxFlat.new()
		can_style.bg_color = Color(0.20, 0.32, 0.30) if inst != null else (Color(0.39, 0.53, 0.43) if available else Color(0.22, 0.24, 0.24))
		can_style.border_color = Color(0.78, 0.70, 0.43) if i == selected_slot else Color(0.54, 0.63, 0.53)
		can_style.set_border_width_all(3 if i == selected_slot else 2)
		can_style.set_corner_radius_all(15)
		can_style.content_margin_left = 8
		can_style.content_margin_right = 8
		can_style.content_margin_top = 8
		can_style.content_margin_bottom = 8
		btn.add_theme_stylebox_override("normal", can_style)
		var can_hover := can_style.duplicate() as StyleBoxFlat
		can_hover.bg_color = Color(0.47, 0.62, 0.49) if inst == null and available else Color(0.29, 0.42, 0.39)
		btn.add_theme_stylebox_override("hover", can_hover)
		btn.disabled = inst == null and GameState.free_slots() <= 0
		btn.tooltip_text = "Перетащите существо, чтобы поменять место" if inst != null else "Свободная ячейка"

	_refresh_detail()
	_refresh_actions()
	_refresh_inventory()
	_refresh_workshop()
	for i in range(party_buttons.size()):
		party_buttons[i].visible = not workshop_open
	workshop_panel.visible = workshop_open
	detail_label.visible = not workshop_open
	detail_buttons.visible = not workshop_open
	action_box.visible = not workshop_open
	inventory_label.visible = not workshop_open

func _refresh_detail() -> void:
	for child in detail_buttons.get_children():
		child.queue_free()
	var inst = GameState.party[selected_slot] if selected_slot < GameState.party.size() else null
	if inst == null:
		detail_label.text = "К%d — слот пуст." % (selected_slot + 1)
		if GameState.free_slots() > 0:
			_add_detail_button("Выбрать существо из репозитория", _open_creature_picker)
		return
	var spells_text := "—"
	if not inst.spells.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for sid in inst.spells:
			var sp = SpellDatabase.get_spell(sid)
			names.append(sp.display_name if sp != null else sid)
		spells_text = ", ".join(names)
	var xp: Dictionary = inst.xp_progress()
	var detail_fmt := "%s\nВид: %s | Стихия: %s | Редкость: %s\nHP %d/%d   MP %d/%d\n"
	detail_fmt += "Урон: %d   Инициатива: %d\nОпыт: %d/%d\nЗаклинания: %s"
	detail_label.text = detail_fmt % [
		inst.display_name(),
		inst.data.species_type, inst.data.element,
		GameConfig.RARITY_NAMES[clampi(inst.rarity, 0, GameConfig.MAX_RARITY)],
		inst.hp, inst.max_hp(), inst.mp, inst.max_mp(),
		inst.base_damage(), inst.base_initiative(),
		xp.have, xp.need,
		spells_text,
	]
	if inst.pending_spell_choice:
		_add_detail_button("Выбрать заклинание (уровень %d)" % inst.pending_choice_level,
			_open_spell_choice.bind(selected_slot))
	if selected_slot > 0:
		_add_detail_button("Поменять с К%d" % selected_slot,
			_swap_with.bind(selected_slot - 1))
	if selected_slot + 1 < GameState.party.size():
		_add_detail_button("Поменять с К%d" % (selected_slot + 2),
			_swap_with.bind(selected_slot + 1))
	if GameState.fusion_built and fusion_pick >= 0 and fusion_pick != selected_slot:
		var other = GameState.party[fusion_pick]
		if other != null and other.data.id == inst.data.id and other.rarity == inst.rarity:
			_add_detail_button("Объединить с К%d" % (fusion_pick + 1),
				_do_fuse.bind(selected_slot))
	if GameState.fusion_built and fusion_pick < 0:
		_add_detail_button("Объединить с другим…", func():
			fusion_pick = selected_slot
			_log("Объединение: выберите второе существо того же вида и редкости.")
			_refresh())
	_add_detail_button("Освободить слот", func():
		GameState.release(selected_slot)
		_log("К%d освобождён." % (selected_slot + 1))
		_refresh())

func _add_detail_button(text: String, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(callback)
	detail_buttons.add_child(btn)

func _refresh_actions() -> void:
	for child in action_box.get_children():
		child.queue_free()
	# Вход в подземелье.
	var has_creature := false
	for inst in GameState.party:
		if inst != null:
			has_creature = true
	var dungeon_btn := Button.new()
	dungeon_btn.text = "В подземелье" if has_creature else "В подземелье (нет существ)"
	dungeon_btn.disabled = not has_creature
	dungeon_btn.pressed.connect(func(): enter_dungeon_requested.emit())
	action_box.add_child(dungeon_btn)
	if GameState.floor_3_cleared and not GameState.auto_battle_unlocked:
		_add_action("Открыть автобой — %d Scrap" % GameConfig.AUTO_BATTLE_UNLOCK_COST, func():
			var res := GameState.unlock_auto_battle()
			_log(res.message)
			_refresh())

	_add_action("Отдохнуть (исцелить и поднять команду)", func():
		GameState.revive_all()
		for inst in GameState.party:
			if inst != null:
				inst.full_restore()
		GameState.restore_party_mp()
		_log("Команда отдыхает: HP/MP восстановлены, погибшие подняты.")
		_refresh())

	if not GameState.shop_built:
		_add_action("Построить магазин — %d Scrap" % GameConfig.SHOP_BUILD_COST, func():
			var res := GameState.build_shop()
			_log(res.message)
			_refresh())
	else:
		_add_action("Купить предмет приручения — %d Scrap" % GameConfig.TAMING_ITEM_BUY_PRICE, func():
			if not GameState.spend_scrap(GameConfig.TAMING_ITEM_BUY_PRICE):
				_log("Не хватает Scrap.")
				return
			GameState.add_item(GameConfig.TAMING_ITEM_ID, 1)
			_log("Куплен предмет приручения.")
			_refresh())
		var trinkets := GameState.item_count(GameConfig.TRINKET_ID)
		if trinkets > 0:
			_add_action("Продать древности (%d × %d Scrap)" % [
				trinkets, GameConfig.TRINKET_SELL_PRICE], func():
				GameState.remove_item(GameConfig.TRINKET_ID, trinkets)
				var gained := trinkets * GameConfig.TRINKET_SELL_PRICE
				GameState.add_scrap(gained)
				_log("Продано древностей: +%d Scrap." % gained)
				_refresh())

	if not GameState.fusion_built:
		_add_action("Построить объединение — %d Scrap" % GameConfig.FUSION_BUILD_COST, func():
			var res := GameState.build_fusion()
			_log(res.message)
			_refresh())

	_add_action("Сохранить игру", func():
		SaveManager.save(GameState)
		_log("Игра сохранена.")
		_refresh())
	if SaveManager.has_save():
		_add_action("Загрузить игру", func():
			SaveManager.load_state(GameState)
			fusion_pick = -1
			selected_slot = clampi(selected_slot, 0, GameState.slot_count() - 1)
			_log("Игра загружена.")
			_refresh())

func _add_action(text: String, callback: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(callback)
	action_box.add_child(btn)

func _refresh_inventory() -> void:
	var parts: PackedStringArray = PackedStringArray()
	for id in GameState.inventory:
		var count: int = GameState.inventory[id]
		if count <= 0:
			continue
		var item = ItemDatabase.get_item(id)
		parts.append("%s ×%d" % [item.display_name if item != null else id, count])
	inventory_label.text = "Инвентарь: " + (", ".join(parts) if not parts.is_empty() else "пусто")

func _toggle_workshop() -> void:
	workshop_open = not workshop_open
	_refresh()

func _refresh_workshop() -> void:
	for child in workshop_panel.get_children():
		child.queue_free()
	var title := Label.new()
	title.text = "МАСТЕРСКАЯ"
	title.position = Vector2(24, 20)
	title.add_theme_font_size_override("font_size", 24)
	workshop_panel.add_child(title)
	var intro := Label.new()
	intro.text = "Транспорт улучшается здесь после обнаружения чертежей."
	intro.position = Vector2(24, 64)
	intro.add_theme_font_size_override("font_size", 16)
	workshop_panel.add_child(intro)
	var found: Array[String] = []
	for item_id in GameState.inventory:
		if String(item_id).begins_with("blueprint_") and GameState.item_count(item_id) > 0:
			var item = ItemDatabase.get_item(item_id)
			found.append("%s ×%d" % [item.display_name if item != null else item_id, GameState.item_count(item_id)])
	var blueprint_label := Label.new()
	blueprint_label.position = Vector2(24, 112)
	blueprint_label.add_theme_font_size_override("font_size", 16)
	if found.is_empty():
		blueprint_label.text = "Чертежей пока нет. Найденные чертежи появятся в этом списке."
	else:
		blueprint_label.text = "Найденные чертежи:\n" + "\n".join(found)
	workshop_panel.add_child(blueprint_label)
	var van_card := Label.new()
	van_card.position = Vector2(24, 210)
	van_card.size = Vector2(760, 70)
	van_card.text = "Транспорт: Van %d  ·  вместимость отряда: %d/6" % [GameState.van_level, GameState.slot_count()]
	van_card.add_theme_font_size_override("font_size", 18)
	workshop_panel.add_child(van_card)
	if GameState.van_level < GameConfig.MAX_VAN_LEVEL:
		var upgrade := Button.new()
		upgrade.position = Vector2(24, 292)
		upgrade.size = Vector2(380, 44)
		upgrade.text = "Улучшить Van до %d — %d Scrap" % [GameState.van_level + 1, GameState.van_upgrade_cost()]
		upgrade.pressed.connect(func():
			var res := GameState.upgrade_van()
			_log(res.message)
			_refresh())
		workshop_panel.add_child(upgrade)
	var note := Label.new()
	note.position = Vector2(24, 356)
	note.size = Vector2(920, 90)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Новые модули транспорта будут открываться найденными чертежами."
	note.add_theme_font_size_override("font_size", 14)
	workshop_panel.add_child(note)

# ---------------------------------------------------------------------------
# Действия
# ---------------------------------------------------------------------------

func _on_slot_pressed(slot: int) -> void:
	selected_slot = slot
	fusion_pick = -1
	if GameState.party[slot] == null and GameState.free_slots() > 0:
		_open_creature_picker()
		return
	_refresh()

func _on_creature_dropped(from: int, to: int) -> void:
	if GameState.swap_slots(from, to):
		selected_slot = to
		_log("Существо перемещено в ячейку К%d." % (to + 1))
	_refresh()

func _open_creature_picker() -> void:
	if creature_overlay != null or GameState.free_slots() <= 0:
		return
	creature_overlay = Panel.new()
	creature_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var heading := Label.new()
	heading.text = "РЕПОЗИТОРИЙ СУЩЕСТВ"
	heading.position = Vector2(32, 24)
	heading.add_theme_font_size_override("font_size", 22)
	creature_overlay.add_child(heading)
	var close := Button.new()
	close.text = "Закрыть"
	close.position = Vector2(1070, 20)
	close.pressed.connect(_close_creature_picker)
	creature_overlay.add_child(close)
	var ids := CreatureDatabase.all_ids()
	for i in range(ids.size()):
		var data = CreatureDatabase.get_species(ids[i])
		var btn := Button.new()
		btn.position = Vector2(32 + (i % 3) * 396, 80 + int(i / 3) * 58)
		btn.size = Vector2(370, 48)
		btn.text = "%s  ·  %s / %s" % [data.display_name, data.species_type, data.element]
		btn.pressed.connect(_choose_creature.bind(data.id))
		creature_overlay.add_child(btn)
	add_child(creature_overlay)

func _choose_creature(species_id: String) -> void:
	var data = CreatureDatabase.get_species(species_id)
	if data == null:
		_close_creature_picker()
		return
	var inst := CreatureInstance.from_data(data)
	if GameState.place_creature(selected_slot, inst):
		_log("В ячейку К%d добавлено существо %s." % [selected_slot + 1, inst.display_name()])
	else:
		_log("Ячейка занята или свободных мест больше нет.")
	_close_creature_picker()
	_refresh()

func _close_creature_picker() -> void:
	if creature_overlay != null:
		creature_overlay.queue_free()
		creature_overlay = null

func _swap_with(other: int) -> void:
	if GameState.swap_slots(selected_slot, other):
		_log("Слоты К%d и К%d поменяны местами." % [selected_slot + 1, other + 1])
	_refresh()

func _do_fuse(slot: int) -> void:
	var src := fusion_pick
	var res := GameState.fuse_creatures(src, slot)
	_log(res.message)
	fusion_pick = -1
	if src >= 0:
		selected_slot = clampi(src, 0, 5)
	_refresh()

# ---------------------------------------------------------------------------
# Выбор заклинания (25/50/75)
# ---------------------------------------------------------------------------

func _open_spell_choice(slot: int) -> void:
	var inst = GameState.party[slot]
	if inst == null or not inst.pending_spell_choice:
		return
	if inst.spells.size() >= GameConfig.MAX_SPELLS:
		_log("У существа уже %d заклинания — максимум." % GameConfig.MAX_SPELLS)
		return
	spell_choice_slot = slot
	spell_choice_ids = SpellDatabase.offer_choices(inst.pending_choice_level, inst.spells, inst.data)
	spell_overlay = Panel.new()
	spell_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title := Label.new()
	title.text = "Выберите заклинание (уровень %d)" % inst.pending_choice_level
	title.position = Vector2(40, 30)
	title.add_theme_font_size_override("font_size", 20)
	spell_overlay.add_child(title)
	for i in range(spell_choice_ids.size()):
		var sid: String = spell_choice_ids[i]
		var sp = SpellDatabase.get_spell(sid)
		var btn := Button.new()
		btn.position = Vector2(40, 80 + i * 64)
		btn.size = Vector2(560, 56)
		btn.text = "%s — %s, %d MP" % [
			sp.display_name if sp != null else sid,
			sp.category if sp != null else "?",
			sp.mp_cost if sp != null else 0,
		]
		btn.pressed.connect(_choose_spell.bind(i))
		spell_overlay.add_child(btn)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.position = Vector2(40, 80 + spell_choice_ids.size() * 64 + 12)
	cancel.pressed.connect(_close_spell_choice)
	spell_overlay.add_child(cancel)
	add_child(spell_overlay)

func _choose_spell(index: int) -> void:
	var inst = GameState.party[spell_choice_slot]
	if inst == null or index >= spell_choice_ids.size():
		_close_spell_choice()
		return
	var sid: String = spell_choice_ids[index]
	if not inst.spells.has(sid):
		inst.spells.append(sid)
	inst.pending_spell_choice = false
	inst.pending_choice_level = 0
	var sp = SpellDatabase.get_spell(sid)
	_log("Выбрано заклинание: %s." % (sp.display_name if sp != null else sid))
	_close_spell_choice()
	_refresh()

func _close_spell_choice() -> void:
	if spell_overlay != null:
		spell_overlay.queue_free()
		spell_overlay = null
	_refresh()

class CampSlotButton extends Button:
	signal creature_dropped(from: int, to: int)
	var slot_index := -1

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if GameState.party[slot_index] == null:
			return null
		var preview := Label.new()
		preview.text = GameState.party[slot_index].display_name()
		set_drag_preview(preview)
		return {"party_slot": slot_index}

	func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("party_slot") and int(data.party_slot) != slot_index

	func _drop_data(_at_position: Vector2, data: Variant) -> void:
		creature_dropped.emit(int(data.party_slot), slot_index)
