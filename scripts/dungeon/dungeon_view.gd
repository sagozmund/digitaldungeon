class_name DungeonView
extends Control
## Экран подземелья (часть 2 спецификации): карта, туман войны, движение,
## преследование монстров в комнатах, сундуки, лечебная точка, лестницы, босс.
##
## CONFIRMED (часть 2):
##   - WASD/стрелки — пошаговое движение;
##   - Space/Enter — лестница (вниз на следующий этаж / выход);
##   - R — новый забег;
##   - туман войны; лечебная точка исцеляет и поднимает команду;
##   - монстры преследуют игрока в комнатах; босс на последнем этаже;
##   - диагональная смежность настраивается (GameConfig.DIAGONAL_ADJACENCY).
##
## TODO: награда за победу над боссом, поведение сундуков, правила
## враждебности не определены — прототип-заглушки помечены в коде.

signal battle_requested(enemies: Array, context: Dictionary)
signal run_ended(victory: bool)

const TILE := 16
const MAP_OFFSET := Vector2(12, 12)
const SIDE_X := 748.0

var data: Dictionary = {}
var floor_number := 1
var player_pos := Vector2i.ZERO
var explored := PackedByteArray()
var explored_rooms := {}
var opened_chests := {}
var battle_busy := false

var log_lines: Array[String] = []
var info_label: Label
var log_label: RichTextLabel

var main: Node ## ссылка на Main (выставляется main.gd)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

func _build_ui() -> void:
	info_label = Label.new()
	info_label.position = Vector2(SIDE_X, 12)
	info_label.size = Vector2(510, 30)
	info_label.add_theme_font_size_override("font_size", 18)
	add_child(info_label)

	log_label = RichTextLabel.new()
	log_label.position = Vector2(SIDE_X, 190)
	log_label.size = Vector2(510, 480)
	log_label.scroll_following = true
	log_label.add_theme_font_size_override("normal_font_size", 14)
	add_child(log_label)

	var hint := Label.new()
	hint.text = "WASD/стрелки — движение, Space — лестница, R — новый забег"
	hint.position = Vector2(SIDE_X, 676)
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1, 1, 1, 0.6)
	add_child(hint)

func _log(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 150:
		log_lines.pop_front()
	log_label.clear()
	for line in log_lines:
		log_label.append_text(line + "\n")

# ---------------------------------------------------------------------------
# Забег / этаж
# ---------------------------------------------------------------------------

func start_run() -> void:
	floor_number = 1
	log_lines.clear()
	log_label.clear()
	_load_floor(floor_number)
	_log("Запуск в подземелье. Этаж 1.")

func _load_floor(n: int) -> void:
	floor_number = n
	data = DungeonGenerator.generate(n)
	explored.resize(data.w * data.h)
	explored.fill(0)
	explored_rooms = {}
	opened_chests = {}
	battle_busy = false
	player_pos = data.start_pos
	_reveal_room_at(player_pos)
	_reveal_around(player_pos)
	info_label.text = "Этаж %d / %d" % [n, GameConfig.DUNGEON_FLOORS]
	queue_redraw()

func _tiles() -> Array:
	return data.tiles

func _tile_at(p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= data.w or p.y >= data.h:
		return DungeonGenerator.TILE_WALL
	return _tiles()[p.y * data.w + p.x]

func _room_at(p: Vector2i) -> Dictionary:
	for room in data.rooms:
		var rect: Rect2i = room.rect
		if rect.has_point(p):
			return room
	return {}

func _monster_at(p: Vector2i) -> Dictionary:
	for m in data.monsters:
		if m.alive and m.pos == p:
			return m
	return {}

# ---------------------------------------------------------------------------
# Туман войны
# ---------------------------------------------------------------------------

func _reveal_around(p: Vector2i) -> void:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q := p + Vector2i(dx, dy)
			if q.x >= 0 and q.y >= 0 and q.x < data.w and q.y < data.h:
				explored[q.y * data.w + q.x] = 1

func _reveal_room_at(p: Vector2i) -> void:
	var room := _room_at(p)
	if room.is_empty():
		_reveal_around(p)
		return
	if explored_rooms.has(room):
		return
	explored_rooms[room] = true
	var rect: Rect2i = room.rect
	for y in range(rect.position.y - 1, rect.position.y + rect.size.y + 1):
		for x in range(rect.position.x - 1, rect.position.x + rect.size.x + 1):
			if x >= 0 and y >= 0 and x < data.w and y < data.h:
				explored[y * data.w + x] = 1

# ---------------------------------------------------------------------------
# Движение
# ---------------------------------------------------------------------------

func _walkable(p: Vector2i) -> bool:
	var t := _tile_at(p)
	if t in [DungeonGenerator.TILE_FLOOR, DungeonGenerator.TILE_DOOR,
			DungeonGenerator.TILE_STAIRS_DOWN, DungeonGenerator.TILE_STAIRS_UP,
			DungeonGenerator.TILE_HEAL, DungeonGenerator.TILE_CHEST]:
		return _monster_at(p).is_empty()
	return false

func _try_move(dir: Vector2i) -> void:
	if battle_busy:
		return
	var np := player_pos + dir
	if not _walkable(np):
		return
	player_pos = np
	_reveal_around(np)
	_reveal_room_at(np)
	_on_step(np)
	queue_redraw()

func _on_step(p: Vector2i) -> void:
	var t := _tile_at(p)
	# Сундук.
	if t == DungeonGenerator.TILE_CHEST and not opened_chests.has(p):
		opened_chests[p] = true
		_tiles()[p.y * data.w + p.x] = DungeonGenerator.TILE_FLOOR
		_open_chest()
	# Лечебная точка.
	elif t == DungeonGenerator.TILE_HEAL:
		# CONFIRMED (часть 2): лечебная точка исцеляет и поднимает команду.
		GameState.revive_all()
		for inst in GameState.party:
			if inst != null:
				inst.full_restore()
		_log("Лечебная точка: команда исцелена и поднята.")
	# Преследование в комнате.
	_chase_phase()

func _open_chest() -> void:
	# TODO: содержимое сундуков не определено спецификацией. Прототип:
	# случайная награда (Scrap / предмет приручения / древность).
	var roll := randf()
	if roll < 0.55:
		var amount := randi_range(10, 30)
		GameState.add_scrap(amount)
		_log("Сундук: +%d Scrap." % amount)
	elif roll < 0.8:
		GameState.add_item(GameConfig.TAMING_ITEM_ID)
		_log("Сундук: предмет приручения!")
	else:
		GameState.add_item(GameConfig.TRINKET_ID)
		_log("Сундук: древность (можно продать в магазине).")

# ---------------------------------------------------------------------------
# Преследование монстров (часть 2)
# ---------------------------------------------------------------------------

func _chase_phase() -> void:
	var room := _room_at(player_pos)
	if room.is_empty():
		return
	var moved := true
	var guard := 0
	while moved and guard < 8:
		moved = false
		guard += 1
		for m in data.monsters:
			if not m.alive or m.room != room:
				continue
			if m.pos == player_pos:
				continue
			var step := _monster_step(m, room)
			if step != Vector2i.ZERO:
				m.pos += step
				moved = true
	# Бой, если монстр рядом.
	var adjacent: Array = []
	for m in data.monsters:
		if m.alive and m.room == room and _is_adjacent(m.pos, player_pos):
			adjacent.append(m)
	if not adjacent.is_empty():
		_start_battle(adjacent)

func _monster_step(m: Dictionary, room: Dictionary) -> Vector2i:
	var rect: Rect2i = room.rect
	var delta: Vector2i = player_pos - m.pos
	var step := Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y) and delta.x != 0:
		step = Vector2i(signi(delta.x), 0)
	elif delta.y != 0:
		step = Vector2i(0, signi(delta.y))
	if step == Vector2i.ZERO:
		return Vector2i.ZERO
	var np: Vector2i = m.pos + step
	# Монстры остаются в своей комнате и не встают на игрока/других монстров.
	if not rect.has_point(np):
		return Vector2i.ZERO
	if np == player_pos:
		return Vector2i.ZERO
	if _tile_at(np) == DungeonGenerator.TILE_WALL:
		return Vector2i.ZERO
	for other in data.monsters:
		if other.alive and other != m and other.pos == np:
			return Vector2i.ZERO
	return step

func _is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	if GameConfig.DIAGONAL_ADJACENCY:
		return maxi(dx, dy) == 1
	return dx + dy == 1

func _start_battle(adjacent: Array) -> void:
	battle_busy = true
	var encounter_monsters := adjacent
	if floor_number == 1 and adjacent.size() > 1:
		encounter_monsters = [adjacent[0]]
	var enemies: Array = []
	for m in encounter_monsters:
		enemies.append(m.instance)
	var context := {"kind": "room", "monsters": encounter_monsters}
	var names: PackedStringArray = PackedStringArray()
	for e in enemies:
		names.append(e.data.display_name)
	_log("Бой: %s!" % ", ".join(names))
	battle_requested.emit(enemies, context)

## Вызывается Main после окончания боя в подземелье.
func after_battle(result: String, context: Dictionary) -> void:
	battle_busy = false
	if result == "victory":
		var was_boss := false
		for m in context.monsters:
			m.alive = false
			if m.is_boss:
				was_boss = true
		if was_boss:
			# TODO: награда за босса не определена. Прототип: в комнате
			# босса появляется лестница вверх — добровольный выход.
			var boss_room: Dictionary = context.monsters[0].room
			var pos := _room_center_safe(boss_room.rect)
			_tiles()[pos.y * data.w + pos.x] = DungeonGenerator.TILE_STAIRS_UP
			_log("Босс повержен! В комнате босса появилась лестница вверх.")
	queue_redraw()

func _room_center_safe(rect: Rect2i) -> Vector2i:
	return rect.position + rect.size / 2

# ---------------------------------------------------------------------------
# Лестницы и выход
# ---------------------------------------------------------------------------

func _use_stairs() -> void:
	var t := _tile_at(player_pos)
	if t == DungeonGenerator.TILE_STAIRS_DOWN:
		if floor_number >= GameConfig.DUNGEON_FLOORS:
			_log("Ниже — последний этаж. Босс уже здесь?")
			return
		_load_floor(floor_number + 1)
		_log("Спуск на этаж %d." % floor_number)
	elif t == DungeonGenerator.TILE_STAIRS_UP:
		# CONFIRMED (9.3): добровольный выход — без штрафа.
		var room := _room_at(player_pos)
		var boss_exit: bool = not room.is_empty() and room.kind == "boss"
		if boss_exit:
			_log("Подземелье пройдено! Возвращение в лагерь.")
		else:
			_log("Добровольный выход из подземелья.")
		run_ended.emit(not room.is_empty() and room.kind == "boss")
	else:
		_log("Здесь нет лестницы.")

# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if battle_busy:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_W, KEY_UP:
				_try_move(Vector2i(0, -1))
			KEY_S, KEY_DOWN:
				_try_move(Vector2i(0, 1))
			KEY_A, KEY_LEFT:
				_try_move(Vector2i(-1, 0))
			KEY_D, KEY_RIGHT:
				_try_move(Vector2i(1, 0))
			KEY_Q:
				if GameConfig.DIAGONAL_ADJACENCY:
					_try_move(Vector2i(-1, -1))
			KEY_E:
				if GameConfig.DIAGONAL_ADJACENCY:
					_try_move(Vector2i(1, -1))
			KEY_Z:
				if GameConfig.DIAGONAL_ADJACENCY:
					_try_move(Vector2i(-1, 1))
			KEY_C:
				if GameConfig.DIAGONAL_ADJACENCY:
					_try_move(Vector2i(1, 1))
			KEY_SPACE, KEY_ENTER:
				_use_stairs()
			KEY_R:
				_log("Новый забег.")
				start_run()

# ---------------------------------------------------------------------------
# Отрисовка
# ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.07, 0.09))
	if data.is_empty():
		return
	var font := ThemeDB.fallback_font
	var w: int = data.w
	# Тайлы.
	var colors := {
		DungeonGenerator.TILE_WALL: Color(0.13, 0.13, 0.17),
		DungeonGenerator.TILE_FLOOR: Color(0.28, 0.3, 0.36),
		DungeonGenerator.TILE_DOOR: Color(0.55, 0.42, 0.22),
		DungeonGenerator.TILE_STAIRS_DOWN: Color(0.3, 0.55, 0.85),
		DungeonGenerator.TILE_STAIRS_UP: Color(0.85, 0.75, 0.3),
		DungeonGenerator.TILE_HEAL: Color(0.3, 0.75, 0.45),
		DungeonGenerator.TILE_CHEST: Color(0.8, 0.65, 0.2),
	}
	for y in range(data.h):
		for x in range(w):
			var idx := y * w + x
			if explored[idx] == 0:
				continue
			var t: int = data.tiles[idx]
			var r := Rect2(MAP_OFFSET + Vector2(x * TILE, y * TILE), Vector2(TILE - 1, TILE - 1))
			draw_rect(r, colors.get(t, Color.MAGENTA))
	# Монстры (видны только в исследованных комнатах).
	for m in data.monsters:
		if not m.alive:
			continue
		if not explored_rooms.has(m.room):
			continue
		var c := Color(0.9, 0.25, 0.2) if not m.is_boss else Color(0.95, 0.6, 0.1)
		var center := MAP_OFFSET + Vector2(m.pos.x * TILE + TILE / 2.0, m.pos.y * TILE + TILE / 2.0)
		var radius := 7.0 if not m.is_boss else 9.0
		draw_circle(center, radius, c)
		if m.is_boss:
			draw_string(font, center + Vector2(-14, -12), "BOSS", HORIZONTAL_ALIGNMENT_LEFT, 40, 11, c)
	# Игрок.
	var pcenter := MAP_OFFSET + Vector2(player_pos.x * TILE + TILE / 2.0, player_pos.y * TILE + TILE / 2.0)
	draw_circle(pcenter, 7.0, Color(0.35, 0.65, 1.0))
	draw_circle(pcenter, 7.0, Color(1, 1, 1, 0.5), false, 1.0)
	# Миникарта.
	_draw_minimap(font)

func _draw_minimap(font: Font) -> void:
	var scale := 4
	var origin := Vector2(SIDE_X, 50)
	draw_rect(Rect2(origin - Vector2(4, 22), Vector2(data.w * scale + 8, data.h * scale + 30)),
		Color(0.1, 0.1, 0.13))
	draw_string(font, origin + Vector2(0, -6), "Карта этажа", HORIZONTAL_ALIGNMENT_LEFT, 200, 13, Color.WHITE)
	for y in range(data.h):
		for x in range(data.w):
			if explored[y * data.w + x] == 0:
				continue
			var t: int = data.tiles[y * data.w + x]
			if t == DungeonGenerator.TILE_WALL:
				continue
			var c := Color(0.35, 0.38, 0.45)
			if t == DungeonGenerator.TILE_HEAL:
				c = Color(0.3, 0.75, 0.45)
			elif t == DungeonGenerator.TILE_CHEST:
				c = Color(0.8, 0.65, 0.2)
			elif t in [DungeonGenerator.TILE_STAIRS_DOWN, DungeonGenerator.TILE_STAIRS_UP]:
				c = Color(0.85, 0.75, 0.3)
			draw_rect(Rect2(origin + Vector2(x * scale, y * scale), Vector2(scale, scale)), c)
	var pp := origin + Vector2(player_pos.x * scale - 1, player_pos.y * scale - 1)
	draw_rect(Rect2(pp, Vector2(scale + 2, scale + 2)), Color(0.35, 0.65, 1.0))
