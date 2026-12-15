class_name DungeonGenerator
extends RefCounted
## Генератор подземелья (часть 2 спецификации: правила прототипа подземелья).
##
## CONFIRMED (часть 2):
##   - многоэтажное подземелье; этаж = сетка комнат и проходов;
##   - комнаты с отступами (margins) от краёв ячейки;
##   - проходы между комнатами, а не вдоль стен;
##   - двери в стенах там, где проходы примыкают к комнатам;
##   - сундуки, лечебная точка, лестницы;
##   - босс на последнем этаже;
##   - диагональная смежность настраивается (GameConfig.DIAGONAL_ADJACENCY).
##
## Сетка: MAP_W × MAP_H тайлов. Ячейки CELLS_X × CELLS_Y размером
## CELL_W × CELL_H; комната внутри ячейки с отступом ROOM_INSET.
##
## Маршрутизация коридора A→B (4 сегмента):
##   1. горизонталь в строке центра A от центра A до gap-колонки xa;
##   2. вертикаль в gap-колонке xa от ay до gap-строки yg;
##   3. горизонталь в gap-строке yg от xa до колонки центра B;
##   4. вертикаль в колонке центра B от yg до центра B.
## Заходы в комнаты — перпендикулярно стенам (через центр комнаты), поэтому
## проходы не идут вдоль стен. Gap-колонки/gap-строки гарантируют, что
## длинные сегменты не пересекают чужие комнаты.

const TILE_FLOOR := 0
const TILE_WALL := 1
const TILE_DOOR := 2
const TILE_STAIRS_DOWN := 3
const TILE_STAIRS_UP := 4
const TILE_HEAL := 5
const TILE_CHEST := 6

static func generate(floor_number: int) -> Dictionary:
	var w := GameConfig.MAP_W
	var h := GameConfig.MAP_H
	var tiles: Array[int] = []
	tiles.resize(w * h)
	tiles.fill(TILE_WALL)

	# --- Комнаты по ячейкам ---------------------------------------------
	var rooms: Array = []
	for cy in range(GameConfig.CELLS_Y):
		for cx in range(GameConfig.CELLS_X):
			var rect := Rect2i(
				cx * GameConfig.CELL_W + GameConfig.ROOM_INSET,
				cy * GameConfig.CELL_H + GameConfig.ROOM_INSET,
				GameConfig.CELL_W - 2 * GameConfig.ROOM_INSET,
				GameConfig.CELL_H - 2 * GameConfig.ROOM_INSET)
			rooms.append({
				"rect": rect,
				"cell": Vector2i(cx, cy),
				"kind": "normal",
			})
	for room in rooms:
		_carve_rect(tiles, w, room.rect, TILE_FLOOR)

	# --- Связность: остовное дерево + петли -------------------------------
	for e in _generate_edges():
		_carve_corridor(tiles, w, rooms[e[0]], rooms[e[1]])

	# --- Двери ------------------------------------------------------------
	_place_doors(tiles, w, rooms)

	# --- Раскладка специальных комнат --------------------------------------
	var is_last_floor := floor_number >= GameConfig.DUNGEON_FLOORS
	var start_room: Dictionary = rooms[0]
	var boss_room: Dictionary = rooms[rooms.size() - 1]
	start_room.kind = "start"
	var down_room = null
	if is_last_floor:
		boss_room.kind = "boss"
	else:
		down_room = _pick_room(rooms, [start_room, boss_room])
	var heal_room := _pick_room(rooms, [start_room, boss_room] + ([down_room] if down_room != null else []))
	heal_room.kind = "heal"

	var start_pos := _room_center(start_room.rect)
	var heal_pos := _room_center(heal_room.rect)
	_set_tile(tiles, w, start_pos, TILE_STAIRS_UP)
	_set_tile(tiles, w, heal_pos, TILE_HEAL)
	var down_pos := Vector2i(-1, -1)
	if down_room != null:
		down_pos = _room_center(down_room.rect)
		_set_tile(tiles, w, down_pos, TILE_STAIRS_DOWN)

	# --- Сундуки -----------------------------------------------------------
	var chests: Array = []
	var chest_count := 4  # TODO: количество сундуков не определено.
	var shuffled := rooms.duplicate()
	shuffled.shuffle()
	for room in shuffled:
		if chests.size() >= chest_count or room.kind != "normal":
			continue
		var pos := _random_pos_in_room(w, room.rect)
		if pos.x >= 0 and tiles[pos.y * w + pos.x] == TILE_FLOOR:
			_set_tile(tiles, w, pos, TILE_CHEST)
			chests.append(pos)

	# --- Монстры -----------------------------------------------------------
	var monsters: Array = []
	for room in rooms:
		if room.kind == "start":
			continue
		if room.kind == "boss":
			var boss_pos := _room_center(room.rect)
			monsters.append({
				"pos": boss_pos,
				"room": room,
				"instance": _random_boss(),
				"is_boss": true,
				"alive": true,
			})
			continue
		# TODO: количество и сила монстров в комнате не определены.
		var count := 1 if floor_number == 1 else randi_range(2, 3)
		for i in range(count):
			var pos := _random_pos_in_room(w, room.rect)
			if pos.x < 0 or tiles[pos.y * w + pos.x] != TILE_FLOOR:
				continue
			monsters.append({
				"pos": pos,
				"room": room,
				"instance": _random_monster(),
				"is_boss": false,
				"alive": true,
			})

	return {
		"w": w, "h": h, "tiles": tiles, "rooms": rooms,
		"monsters": monsters, "chests": chests,
		"start_pos": start_pos, "heal_pos": heal_pos,
		"down_pos": down_pos,
		"floor": floor_number,
	}

# ---------------------------------------------------------------------------
# Внутреннее
# ---------------------------------------------------------------------------

static func _in_bounds(w: int, h: int, p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < w and p.y < h

static func _set_tile(tiles: Array, w: int, p: Vector2i, value: int) -> void:
	if _in_bounds(w, GameConfig.MAP_H, p):
		tiles[p.y * w + p.x] = value

static func _carve_rect(tiles: Array, w: int, rect: Rect2i, value: int) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			tiles[y * w + x] = value

static func _room_center(rect: Rect2i) -> Vector2i:
	return rect.position + rect.size / 2

static func _generate_edges() -> Array:
	## Рёбра между ячейками: остовное дерево (случайный обход) + петли.
	var cells := GameConfig.CELLS_X * GameConfig.CELLS_Y
	var visited := {}
	visited[0] = true
	var stack := [0]
	var edges: Array = []
	while not stack.is_empty():
		var c: int = stack.pop_back()
		var cx := c % GameConfig.CELLS_X
		var cy := c / GameConfig.CELLS_X
		var neighbors: Array = []
		if cx > 0:
			neighbors.append(c - 1)
		if cx < GameConfig.CELLS_X - 1:
			neighbors.append(c + 1)
		if cy > 0:
			neighbors.append(c - GameConfig.CELLS_X)
		if cy < GameConfig.CELLS_Y - 1:
			neighbors.append(c + GameConfig.CELLS_X)
		neighbors.shuffle()
		for n in neighbors:
			if not visited.has(n):
				visited[n] = true
				edges.append([c, n])
				stack.append(n)
	# Петли (дополнительные рёбра) — цикличность карты.
	var loop_count := 2  # TODO: количество петель не определено.
	for i in range(loop_count):
		var cx := randi() % GameConfig.CELLS_X
		var cy := randi() % GameConfig.CELLS_Y
		var c := cy * GameConfig.CELLS_X + cx
		if cx < GameConfig.CELLS_X - 1:
			edges.append([c, c + 1])
		if cy < GameConfig.CELLS_Y - 1:
			edges.append([c, c + GameConfig.CELLS_X])
	return edges

static func _carve_corridor(tiles: Array, w: int, a: Dictionary, b: Dictionary) -> void:
	var ca: Vector2i = a.cell
	var cb: Vector2i = b.cell
	var ax := ca.x * GameConfig.CELL_W + GameConfig.CELL_W / 2
	var ay := ca.y * GameConfig.CELL_H + GameConfig.CELL_H / 2
	var bx := cb.x * GameConfig.CELL_W + GameConfig.CELL_W / 2
	var by := cb.y * GameConfig.CELL_H + GameConfig.CELL_H / 2
	# Gap-колонка A (в сторону B).
	var xa: int
	if cb.x > ca.x:
		xa = ca.x * GameConfig.CELL_W + GameConfig.CELL_W - 1
	elif cb.x < ca.x:
		xa = ca.x * GameConfig.CELL_W
	else:
		xa = ca.x * GameConfig.CELL_W + GameConfig.CELL_W - 1
	# Gap-строка: рядом с комнатой B со стороны A (иначе вертикальный
	# сегмент в колонке центра B пересёк бы промежуточные ячейки).
	var yg: int
	if cb.y > ca.y:
		yg = cb.y * GameConfig.CELL_H - 1
	elif cb.y < ca.y:
		yg = cb.y * GameConfig.CELL_H + GameConfig.CELL_H
	else:
		yg = ay
	# Сегмент 1: горизонталь от центра A до gap-колонки (строка ay).
	_carve_h(tiles, w, ay, ax, xa)
	# Сегмент 2: вертикаль в gap-колонке от ay до yg.
	_carve_v(tiles, w, xa, ay, yg)
	# Сегмент 3: горизонталь в gap-строке от xa до колонки центра B.
	_carve_h(tiles, w, yg, xa, bx)
	# Сегмент 4: вертикаль в колонке центра B от yg до by.
	_carve_v(tiles, w, bx, yg, by)

static func _carve_h(tiles: Array, w: int, y: int, x0: int, x1: int) -> void:
	var step := 1 if x1 >= x0 else -1
	var x := x0
	while true:
		if tiles[y * w + x] == TILE_WALL:
			tiles[y * w + x] = TILE_FLOOR
		if x == x1:
			break
		x += step

static func _carve_v(tiles: Array, w: int, x: int, y0: int, y1: int) -> void:
	var step := 1 if y1 >= y0 else -1
	var y := y0
	while true:
		if tiles[y * w + x] == TILE_WALL:
			tiles[y * w + x] = TILE_FLOOR
		if y == y1:
			break
		y += step

static func _place_doors(tiles: Array, w: int, rooms: Array) -> void:
	for room in rooms:
		var rect: Rect2i = room.rect
		for x in range(rect.position.x - 1, rect.position.x + rect.size.x + 1):
			_check_door(tiles, w, Vector2i(x, rect.position.y - 1), rect)
			_check_door(tiles, w, Vector2i(x, rect.position.y + rect.size.y), rect)
		for y in range(rect.position.y, rect.position.y + rect.size.y):
			_check_door(tiles, w, Vector2i(rect.position.x - 1, y), rect)
			_check_door(tiles, w, Vector2i(rect.position.x + rect.size.x, y), rect)

static func _check_door(tiles: Array, w: int, p: Vector2i, rect: Rect2i) -> void:
	if p.x < 0 or p.y < 0 or p.x >= w or p.y >= GameConfig.MAP_H:
		return
	if tiles[p.y * w + p.x] != TILE_FLOOR:
		return
	# Кольцо (room, расширенное на 1) — тайл прохода у границы комнаты.
	var expanded := Rect2i(rect.position - Vector2i(1, 1), rect.size + Vector2i(2, 2))
	if expanded.has_point(p):
		tiles[p.y * w + p.x] = TILE_DOOR

static func _pick_room(rooms: Array, excluded: Array) -> Dictionary:
	var candidates: Array = []
	for room in rooms:
		if not excluded.has(room) and room.kind == "normal":
			candidates.append(room)
	if candidates.is_empty():
		return rooms[rooms.size() / 2]
	return candidates[randi() % candidates.size()]

static func _random_pos_in_room(w: int, rect: Rect2i) -> Vector2i:
	for attempt in range(30):
		var x := randi_range(rect.position.x, rect.position.x + rect.size.x - 1)
		var y := randi_range(rect.position.y, rect.position.y + rect.size.y - 1)
		var p := Vector2i(x, y)
		if p.x >= 0 and p.y >= 0 and p.x < w and p.y < GameConfig.MAP_H:
			return p
	return Vector2i(-1, -1)

static func _random_monster() -> CreatureInstance:
	# TODO: редкость случайных монстров не определена.
	var rarity := 0
	var roll := randf()
	if roll > 0.9:
		rarity = 2
	elif roll > 0.6:
		rarity = 1
	var data := CreatureDatabase.random_species()
	return CreatureInstance.new(data, GameConfig.ENEMY_LEVEL, rarity)

static func _random_boss() -> CreatureInstance:
	# TODO: уровень/редкость босса не определены (см. GameConfig.BOSS_LEVEL).
	var data := CreatureDatabase.random_species()
	return CreatureInstance.new(data, GameConfig.BOSS_LEVEL, 3)
