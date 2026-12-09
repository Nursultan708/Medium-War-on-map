extends RefCounted

const WORLD := Vector2(2400, 1350)
const CELL := 30.0
const SC := 2.5
const NAMES := ["Долина двух знамён", "Вересковое поле", "Сосновая ложбина", "Сланцевый перевал"]
const CROSSINGS := [390.0, 960.0]

const T_GRASS := 0
const T_FOREST := 1
const T_HILL := 2
const T_MOUNTAIN := 3
const T_WATER := 4
const T_ROAD := 5
const SPEED := [1.0, 0.76, 0.86, 0.0, 0.0, 1.06]
const DEFENSE := [1.0, 0.88, 0.92, 1.0, 1.0, 1.0]

var bridge_broken := false
var texture: ImageTexture
var trees := PackedVector2Array()
var nav: AStarGrid2D
var grid := PackedByteArray()
var open_field := false
var layout := 0
var detail := FastNoiseLite.new()
var grain := FastNoiseLite.new()


func generate(map_id: int, seed_value: int, with_texture:=true) -> void:
	layout = clampi(map_id, 0, NAMES.size() - 1)
	open_field = layout != 0
	trees.clear()
	nav = AStarGrid2D.new()
	detail.seed = seed_value
	detail.frequency = 0.026
	detail.fractal_octaves = 2
	grain.seed = seed_value + 44
	grain.frequency = 0.008
	grain.fractal_octaves = 3
	nav.region = Rect2i(Vector2i.ZERO, Vector2i(WORLD / CELL))
	nav.cell_size = Vector2.ONE * CELL
	nav.offset = Vector2.ONE * CELL * 0.5
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	var dims: Vector2i = nav.region.size
	grid.resize(dims.x * dims.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for y in dims.y:
		for x in dims.x:
			var cell := Vector2i(x, y)
			var p: Vector2 = nav.get_point_position(cell)
			var terrain := _terrain(p)
			grid[y * dims.x + x] = terrain
			if terrain == T_WATER or terrain == T_MOUNTAIN:
				nav.set_point_solid(cell)
			elif terrain == T_FOREST or terrain == T_HILL:
				nav.set_point_weight_scale(cell, 1.0 / SPEED[terrain])
			if terrain == T_FOREST:
				for i in 2:
					trees.append(p + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)))
	if with_texture:_build_texture()


func river_pass(p: Vector2) -> bool:
	return layout == 0 and absf(p.x-_river_center(p.y)) < 90 and walkable(p)

func break_bridge() -> void:
	if layout != 0 or bridge_broken:
		return
	bridge_broken = true
	for y in nav.region.size.y:
		for x in nav.region.size.x:
			var cell := Vector2i(x,y)
			var p := nav.get_point_position(cell)
			if absf(p.y-CROSSINGS[0]) < 95 and absf(p.x-_river_center(p.y)) < 76:
				nav.set_point_solid(cell)
				grid[y*nav.region.size.x+x] = T_WATER

func _river_center(y: float) -> float:
	return 1200.0 + 85.0 * sin(y * TAU / WORLD.y)


func _road_distance(p: Vector2) -> float:
	if layout == 2:
		return minf(absf(p.y - 445.0 - 53.0 * sin(p.x / 190.0)), absf(p.y - 925.0 + 53.0 * sin(p.x / 190.0)))
	if layout == 3:
		return absf(p.y - 675.0 - 35.0 * sin(p.x / 340.0))
	if open_field:
		return absf(p.y - 680.0 - 122.0 * sin(p.x / 381.0) - 32.0 * cos(p.x / 104.0))
	var bend: float = 48.0 * sin((p.x - 1200.0) / 295.0)
	bend *= clampf((absf(p.x - 1200.0) - 160.0) / 340.0, 0.0, 1.0)
	return minf(absf(p.y - CROSSINGS[0] - bend), absf(p.y - CROSSINGS[1] + bend))


func _ridge(p: Vector2) -> float:
	var x := minf(p.x, WORLD.x - p.x)
	var warped := Vector2(x + 28.0 * sin(p.y / 57.0) + 10.0 * cos((x + p.y) / 25.0),
		p.y + 19.0 * sin(x / 44.0) + 12.0 * cos((p.y - x) / 32.0))
	var top := Vector2((warped.x - 780.0) / 236.0, (warped.y - 105.0) / 185.0)
	var center := Vector2((warped.x - 850.0) / 215.0, (warped.y - 672.0) / 210.0)
	var bottom := Vector2((warped.x - 755.0) / 215.0, (warped.y - 1255.0) / 160.0)
	if layout == 2:
		var ledge := Vector2((warped.x - 1015.0) / 140.0, (warped.y - 680.0) / 112.0)
		return ledge.length_squared()
	if layout == 3:
		var north := Vector2((warped.x - 1070.0) / 405.0, (warped.y - 245.0) / 385.0)
		var south := Vector2((warped.x - 1050.0) / 426.0, (warped.y - 1100.0) / 365.0)
		return minf(north.length_squared(), south.length_squared())
	if open_field:
		top.x = (warped.x - 927.0) / 128.0
		bottom.x = (warped.x - 585.0) / 176.0
		return minf(top.length_squared(), bottom.length_squared())
	return minf(top.length_squared(), minf(center.length_squared(), bottom.length_squared()))


func _terrain(p: Vector2) -> int:
	var river: float = absf(p.x - _river_center(p.y))
	var road := _road_distance(p)
	if not open_field and river < 76.0:
		return T_ROAD if road < 76.0 else T_WATER
	var ridge := _ridge(p)
	if ridge < 0.60:
		return T_MOUNTAIN
	if road < 27.0:
		return T_ROAD
	if ridge < 1.15:
		return T_HILL
	return T_FOREST if _woodland(p) < 1.0 else T_GRASS


func _woodland(p: Vector2) -> float:
	if layout == 2:
		var x := minf(p.x, WORLD.x - p.x)
		var belt := absf(p.y - 680.0 + 52.0 * sin(x / 103.0)) / 350.0
		return 0.53 + belt + grain.get_noise_2d(x * 0.6, p.y * 0.7) * 0.8
	if open_field:
		var clearance := smoothstep(270.0, 430.0, absf(p.y - 675.0))
		var clumps := grain.get_noise_2d(p.x * 0.53, p.y * 0.77)
		return 1.44 - clearance * 0.59 - clumps * 1.23
	var x := minf(p.x, WORLD.x - p.x) + 18.0 * sin(p.y / 25.0)
	var y := p.y + 14.0 * cos(x / 29.0)
	var orchard := Vector2((x - 380.0) / 165.0, (y - 180.0) / 132.0)
	var woods := Vector2((x - 465.0) / 174.0, (y - 1110.0) / 136.0)
	var copse := Vector2((x - 480.0) / 184.0, (y - 701.0) / 123.0)
	return minf(copse.length_squared(), minf(orchard.length_squared(), woods.length_squared()))


func _build_texture() -> void:
	var size := Vector2i(WORLD / SC)
	var pixels := PackedByteArray()
	pixels.resize(size.x * size.y * 3)
	var palette := [
		Color("#a29b69"), Color("#676949"), Color("#b5aa78"),
		Color("#898372"), Color("#4d6b71"), Color("#c6b080")
	]
	if layout == 2:
		palette[T_GRASS] = Color("#8b9364")
		palette[T_FOREST] = Color("#4c5e43")
	elif layout == 3:
		palette[T_GRASS] = Color("#9e987f")
		palette[T_MOUNTAIN] = Color("#676975")
	var k := 0
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) * SC
			var noise: float = detail.get_noise_2d(p.x, p.y)
			var mottles: float = grain.get_noise_2d(p.x, p.y)
			var road := _road_distance(p)
			var ridge := _ridge(p)
			var forest: float = 1.0 - smoothstep(0.64, 1.3, _woodland(p))
			var foothill: float = 1.0 - smoothstep(0.68, 1.5, ridge + 0.16 * noise)
			var rock: float = 1.0 - smoothstep(0.35, 0.76, ridge + 0.06 * noise)
			var color: Color = (palette[T_GRASS] as Color).lerp(palette[T_FOREST], forest)
			color = color.lerp(palette[T_HILL], foothill).lerp(palette[T_MOUNTAIN], rock)
			var road_alpha := (1.0 - smoothstep(16.0, 30.0, road + noise * 10.0)) * 0.8
			color = color.lerp(palette[T_ROAD], road_alpha * smoothstep(0.60, 0.78, ridge))
			var shade := 1.0 + 0.14 * noise + 0.19 * mottles
			var ridge_line: float = smoothstep(0.86, 0.98, cos(29.0 * ridge + 0.60 * mottles))
			shade -= ridge_line * foothill * 0.10
			if forest > 0.40:
				var fleck: float = grain.get_noise_2d(p.x * 5.0, p.y * 5.0)
				shade -= smoothstep(0.09, 0.35, fleck) * forest * 0.27
			var river: float = absf(p.x - _river_center(p.y))
			var crossing_y: float = CROSSINGS[0] if p.y < WORLD.y * 0.5 else CROSSINGS[1]
			if not open_field and absf(p.x - _river_center(crossing_y)) < 101.0 and absf(p.y - crossing_y) < 76.0:

				var row := floori(p.y / 14.0)
				var course := fposmod(p.y, 14.0)
				var joint := fposmod(p.x + float(row % 2) * 12.0, 24.0)
				color = Color("#9ca495") if course > 1.9 and joint > 1.8 else Color("#4d5b58")
				if crossing_y == CROSSINGS[1]:
					color = Color("#739b98").lerp(Color("#aaa582"), 0.4+0.2*noise)
				if absf(p.y - crossing_y) > 65.0:
					color = color.darkened(0.42)
			elif not open_field and river < 76.0 and road >= 76.0:
				var current: float = sin(p.y * 0.17 + p.x * 0.09 + noise * 1.5)
				color = (palette[T_WATER] as Color).lerp(Color("#80a7a0"), smoothstep(53.0, 76.0, river) * 0.63)
				shade = 1.0 + 0.055 * current + 0.035 * noise
			else:
				shade += clampf((_ridge(p + Vector2(12, 10)) - ridge) * 2.0, -0.20, 0.24) * foothill
			pixels[k] = int(clampf(color.r * shade, 0.0, 1.0) * 255.0)
			pixels[k + 1] = int(clampf(color.g * shade, 0.0, 1.0) * 255.0)
			pixels[k + 2] = int(clampf(color.b * shade, 0.0, 1.0) * 255.0)
			k += 3
	texture = ImageTexture.create_from_image(Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, pixels))


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(p / CELL).clamp(Vector2i.ZERO, nav.region.size - Vector2i.ONE)


func type_at(p: Vector2) -> int:
	var cell := _cell(p)
	return grid[cell.y * nav.region.size.x + cell.x]


func walkable(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, WORLD).has_point(p) and not nav.is_point_solid(_cell(p))


func nearest_walkable(p: Vector2) -> Vector2:
	p = p.clamp(Vector2(20, 20), WORLD - Vector2(20, 20))
	if walkable(p):
		return p
	var center := _cell(p)
	var closest := p
	var best := INF
	for radius in range(1, 20):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var cell := center + Vector2i(x, y)
				if not nav.region.has_point(cell) or nav.is_point_solid(cell):
					continue
				var point: Vector2 = nav.get_point_position(cell)
				var distance := p.distance_squared_to(point)
				if distance < best:
					best = distance
					closest = point
		if best <= pow(float(radius) * CELL, 2):
			break
	return closest


func clear_segment(a: Vector2, b: Vector2) -> bool:
	if not walkable(a) or not walkable(b):
		return false
	var cell := _cell(a)
	var end := _cell(b)
	var ray := b - a
	var step := Vector2i(signf(ray.x), signf(ray.y))
	var edge := Vector2(cell) * CELL + Vector2(maxi(0, step.x), maxi(0, step.y)) * CELL
	var tx: float = (edge.x - a.x) / ray.x if step.x != 0 else INF
	var ty: float = (edge.y - a.y) / ray.y if step.y != 0 else INF
	var sx: float = CELL / absf(ray.x) if step.x != 0 else INF
	var sy: float = CELL / absf(ray.y) if step.y != 0 else INF
	while cell != end:
		if cell.x == end.x:
			tx = INF
		if cell.y == end.y:
			ty = INF
		if is_equal_approx(tx, ty) and is_finite(tx) and is_finite(ty):
			if nav.is_point_solid(cell + Vector2i(step.x, 0)) or nav.is_point_solid(cell + Vector2i(0, step.y)):
				return false
			cell += step
			tx += sx
			ty += sy
		elif tx < ty:
			cell.x += step.x
			tx += sx
		else:
			cell.y += step.y
			ty += sy
		if nav.is_point_solid(cell):
			return false
	return true


func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var start := nearest_walkable(a)
	var end := nearest_walkable(b)
	if clear_segment(start, end):
		return PackedVector2Array([end])
	var cells := nav.get_point_path(_cell(start), _cell(end))
	if cells.is_empty():
		return cells
	cells.append(end)
	var route := PackedVector2Array()
	var anchor := start
	var i := 0
	while i < cells.size():
		var j := i + 1
		while j < cells.size() and clear_segment(anchor, cells[j]):
			j += 1
		anchor = cells[j - 1]
		route.append(anchor)
		i = j
	return route


func speed_mult(terrain: int, _unit_type: int) -> float:
	return SPEED[terrain]


func def_mult(terrain: int) -> float:
	return DEFENSE[terrain]


func clear_shot(a: Vector2, b: Vector2) -> bool:
	var samples := maxi(1, ceili(a.distance_to(b) / 15.0))
	for i in range(1, samples):
		if type_at(a.lerp(b, float(i) / float(samples))) == T_MOUNTAIN:
			return false
	return true


func approach_cost(a: Vector2, b: Vector2) -> float:
	if open_field or (a.x - _river_center(a.y)) * (b.x - _river_center(b.y)) >= 0.0:
		return a.distance_to(b)
	var best := INF
	for y: float in CROSSINGS:
		var crossing := Vector2(_river_center(y), y)
		best = minf(best, a.distance_to(crossing) + b.distance_to(crossing))
	return best
