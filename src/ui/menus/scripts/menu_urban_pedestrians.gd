extends Node3D
## Circulação local pelas calçadas da avenida do protótipo.

const PEDESTRIAN_SCENE := preload("res://src/ui/menus/scenes/urban_pedestrian.tscn")
const Person := preload("res://src/ui/menus/scripts/urban_pedestrian.gd")
const Look := preload("res://src/ui/menus/scripts/urban_pedestrian_look.gd")
const NEAR_Z := 6.02
const FAR_Z := -5.58
const WALK_ACCELERATION := 2.8
const PAPER_TURN_SPEED := PI  # 180°/s, como no modo PAPER da recepção.
const PAVEMENT_HEIGHT := 0.16


class Walker:
	var person: Person
	var progress := 0.0
	var speed := 0.0
	var cruise_speed := 0.0
	var stop_at := INF
	var wait_remaining := 0.0
	var target_yaw := 0.0


class Sidewalk:
	var direction: float
	var z: float
	var stop_x: float
	var entry: float
	var exit: float
	var spawn_in: float
	var capacity: int
	# Progresso em metros no sentido da marcha, do primeiro ao último da fila.
	var walkers: Array[Walker] = []


@export var pedestrians_enabled := true:
	set(value):
		if pedestrians_enabled == value:
			return
		pedestrians_enabled = value
		if is_node_ready():
			_set_active()
## Capacidade preparada quando a circulação é ligada pela primeira vez.
@export_range(0, 24) var max_pedestrians := 10
@export_range(0.2, 3.0, 0.05, "suffix:m/s") var min_speed := 0.8
@export_range(0.2, 3.0, 0.05, "suffix:m/s") var max_speed := 1.6
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s") var min_spawn_interval := 3.0
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s") var max_spawn_interval := 8.0
## Separação entre os centros de dois personagens da mesma fila.
@export_range(1.30, 5.0, 0.05, "or_greater", "suffix:m") var min_spacing := 1.65
@export var looks: Array[Look] = [
	preload("res://src/ui/menus/assets/pedestrians/male_1.tres"),
	preload("res://src/ui/menus/assets/pedestrians/male_2.tres"),
	preload("res://src/ui/menus/assets/pedestrians/male_3.tres"),
	preload("res://src/ui/menus/assets/pedestrians/woman_1.tres"),
	preload("res://src/ui/menus/assets/pedestrians/woman_2.tres"),
]
@export_range(0.0, 1.0, 0.01) var wait_probability := 0.38
@export_range(0.0, 30.0, 0.1, "or_greater", "suffix:s") var min_wait := 3.0
@export_range(0.0, 30.0, 0.1, "or_greater", "suffix:s") var max_wait := 10.0
## Zero sorteia uma nova semente ao ligar.
@export var random_seed := 0

@export_group("Rotas locais")
## Intervalo em X para ambas as calçadas. Vazio usa o enquadramento do menu.
@export var fixed_route := Vector2.ZERO
@export var near_sidewalk_z := NEAR_Z
@export var far_sidewalk_z := FAR_Z
@export var sidewalk_height := PAVEMENT_HEIGHT

var _rng := RandomNumberGenerator.new()
var _sidewalks: Array[Sidewalk] = []
var _free: Array[Walker] = []
var _looks_to_use: Array[Look] = []
var _pool_size := 0


func _ready() -> void:
	get_viewport().size_changed.connect(_update_route_limits)
	_set_active()


func _set_active() -> void:
	set_process(pedestrians_enabled)
	if not pedestrians_enabled:
		for sidewalk in _sidewalks:
			while not sidewalk.walkers.is_empty():
				_retire(sidewalk.walkers.pop_back())
		_sidewalks.clear()
		return

	if random_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed
	_looks_to_use.clear()

	if _pool_size == 0:
		for index in max_pedestrians:
			var walker := Walker.new()
			walker.person = PEDESTRIAN_SCENE.instantiate() as Person
			walker.person.hide()
			add_child(walker.person)
			_free.append(walker)
		_pool_size = _free.size()

	var first_extra := _rng.randi_range(0, 1)
	for i in 2:
		var sidewalk := Sidewalk.new()
		sidewalk.direction = 1.0 if i == 0 else -1.0
		sidewalk.z = near_sidewalk_z if i == 0 else far_sidewalk_z
		sidewalk.stop_x = 10.6 if i == 0 else -22.0
		sidewalk.capacity = floori(_pool_size * 0.5)
		if i == first_extra and _pool_size % 2 == 1:
			sidewalk.capacity += 1
		_sidewalks.append(sidewalk)
	_update_route_limits()

	for sidewalk in _sidewalks:
		sidewalk.spawn_in = _random_between(min_spawn_interval, max_spawn_interval)
		for i in sidewalk.capacity:
			var fraction := (float(i) + _rng.randf_range(0.17, 0.78)) / sidewalk.capacity
			var progress := lerpf(sidewalk.exit, sidewalk.entry, fraction)
			_spawn(sidewalk, progress)


func _update_route_limits() -> void:
	if _sidewalks.is_empty():
		return
	if fixed_route.x < fixed_route.y:
		_sidewalks[0].entry = fixed_route.x
		_sidewalks[0].exit = fixed_route.y
		_sidewalks[1].entry = -fixed_route.y
		_sidewalks[1].exit = -fixed_route.x
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	# Intervalos conservadores para toda a órbita, incluindo a sombra da pessoa.
	# São recalculados no redimensionamento para manter o fluxo no enquadramento padrão.
	var near_bounds := Vector2(-35.0, 29.0)
	var far_bounds := Vector2(-38.0, 42.0)
	if aspect > 16.0 / 9.0 + 0.005:
		near_bounds = Vector2(-40.0, 40.0)
		far_bounds = Vector2(-50.0, 67.0)
	if aspect > 21.0 / 9.0 + 0.005:
		near_bounds = Vector2(-62.0, 105.0)
		far_bounds = Vector2(-78.0, 151.0)
	_sidewalks[0].entry = near_bounds.x
	_sidewalks[0].exit = near_bounds.y
	_sidewalks[1].entry = -far_bounds.y
	_sidewalks[1].exit = -far_bounds.x


func _process(delta: float) -> void:
	for sidewalk in _sidewalks:
		_walk(sidewalk, delta)
		sidewalk.spawn_in -= delta
		if sidewalk.spawn_in <= 0.0 and _spawn(sidewalk, sidewalk.entry):
			sidewalk.spawn_in = _random_between(min_spawn_interval, max_spawn_interval)


func _walk(sidewalk: Sidewalk, delta: float) -> void:
	var ahead := INF
	for walker in sidewalk.walkers:
		var limit := minf(ahead - min_spacing, sidewalk.exit)
		var target_speed := walker.cruise_speed
		if walker.wait_remaining > 0.0:
			walker.wait_remaining = maxf(walker.wait_remaining - delta, 0.0)
			limit = walker.progress
		else:
			limit = minf(limit, walker.stop_at)
		var room := maxf(limit - walker.progress, 0.0)
		target_speed = minf(target_speed, sqrt(2.0 * WALK_ACCELERATION * room))
		var speed := move_toward(walker.speed, target_speed, WALK_ACCELERATION * delta)
		var step := minf(speed * delta, room)
		walker.speed = step / delta if delta > 0.0 else speed
		walker.progress += step
		if walker.progress >= walker.stop_at:
			walker.stop_at = INF
			walker.wait_remaining = _random_between(min_wait, max_wait)
		_place(walker, sidewalk)
		if step > 0.0:
			# O +Z local aponta na direção do movimento horizontal, como na recepção.
			walker.target_yaw = atan2(step * sidewalk.direction, 0.0)
		walker.person.rotation.y = rotate_toward(
			walker.person.rotation.y, walker.target_yaw, PAPER_TURN_SPEED * delta
		)
		walker.person.animate(delta, walker.speed)
		ahead = walker.progress

	while not sidewalk.walkers.is_empty() and sidewalk.walkers[0].progress >= sidewalk.exit:
		_retire(sidewalk.walkers.pop_front())


func _spawn(sidewalk: Sidewalk, progress: float) -> bool:
	if _free.is_empty() or sidewalk.walkers.size() >= sidewalk.capacity or looks.is_empty():
		return false
	if not sidewalk.walkers.is_empty() and sidewalk.walkers[-1].progress - progress < min_spacing:
		return false
	var walker: Walker = _free.pop_back()
	if _looks_to_use.is_empty():
		_looks_to_use.assign(looks)
	var index := _rng.randi_range(0, _looks_to_use.size() - 1)
	var style: Look = _looks_to_use.pop_at(index)
	var stature := _rng.randf_range(0.89, 1.06)
	walker.person.configure(style, stature, _rng.randf())
	walker.target_yaw = atan2(sidewalk.direction, 0.0)
	walker.person.rotation.y = walker.target_yaw
	walker.progress = progress
	walker.cruise_speed = _random_between(min_speed, max_speed)
	walker.speed = walker.cruise_speed
	walker.stop_at = INF
	walker.wait_remaining = 0.0
	var pause := sidewalk.stop_x * sidewalk.direction + _rng.randf_range(-0.55, 0.55)
	if pause - progress > 1.0 and _rng.randf() < wait_probability:
		walker.stop_at = pause
	_place(walker, sidewalk)
	walker.person.animate(0.0, walker.speed)
	walker.person.show()
	sidewalk.walkers.append(walker)
	return true


func _place(walker: Walker, sidewalk: Sidewalk) -> void:
	var x := walker.progress * sidewalk.direction
	var y := sidewalk_height if fixed_route.x < fixed_route.y else _paving_height(
		x, sidewalk.direction < 0.0
	)
	walker.person.position = Vector3(x, y, sidewalk.z)


func _retire(walker: Walker) -> void:
	walker.person.deactivate()
	_free.append(walker)


func _random_between(low: float, high: float) -> float:
	return _rng.randf_range(minf(low, high), maxf(low, high))


static func _paving_height(x: float, far: bool) -> float:
	if not far:
		return _surface_band(x, -28.815, -26.485, 0.1815, PAVEMENT_HEIGHT)

	# A calçada oposta passa pela rua lateral, pela rampa e por dois acessos de garagem.
	var height := _surface_band(x, -36.275, -30.525, 0.05, PAVEMENT_HEIGHT)
	height = _surface_band(x, -29.03, -26.27, 0.142, height)
	height = _surface_band(x, -5.56, -2.20, 0.092, height)
	return _surface_band(x, 23.27, 25.58, 0.092, height)


static func _surface_band(x: float, start: float, finish: float, top: float, base: float) -> float:
	var blend := smoothstep(start - 0.14, start + 0.14, x)
	blend *= 1.0 - smoothstep(finish - 0.14, finish + 0.14, x)
	return lerpf(base, top, blend)
