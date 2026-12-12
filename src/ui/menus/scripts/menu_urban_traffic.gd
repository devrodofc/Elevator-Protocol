extends Node3D
## Tráfego ambiental em duas faixas retas, no espaço local do controlador.

const VEHICLE_SCENE := preload("res://src/ui/menus/scenes/urban_traffic_vehicle.tscn")
const Vehicle := preload("res://src/ui/menus/scripts/urban_traffic_vehicle.gd")
const KMH_TO_METERS_PER_SECOND := 1.0 / 3.6
const FOLLOWING_HEADWAY := 0.8
const ACCELERATION := 2.0
const BRAKING := 3.0


class Driver:
	var vehicle: Vehicle
	var distance := 0.0
	var speed := 0.0
	var cruise_speed := 0.0


class Lane:
	var start_x: float
	var direction: float
	var z: float
	var spawn_in: float
	# Ordem da frente para trás. Novos carros entram sempre no fim da fila.
	var drivers: Array[Driver] = []


@export var traffic_enabled := true:
	set(value):
		if traffic_enabled == value:
			return
		traffic_enabled = value
		if is_node_ready():
			_set_traffic_active(value)
## Capacidade do pool, preparada ao ativar o tráfego pela primeira vez.
@export_range(0, 24) var max_vehicles := 6
@export_range(1.0, 130.0, 0.5) var min_speed_kmh := 25.0
@export_range(1.0, 130.0, 0.5) var max_speed_kmh := 45.0
## Intervalos desejados por sentido. Uma faixa cheia aguarda uma vaga.
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s") var min_spawn_interval := 3.0
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:s") var max_spawn_interval := 8.0
## Distância livre mínima entre para-choques.
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:m") var min_gap := 7.0
@export var models: Array[Vehicle.Model] = [
	Vehicle.Model.HATCHBACK, Vehicle.Model.SEDAN, Vehicle.Model.PICKUP, Vehicle.Model.VAN,
]
@export var colors := PackedColorArray([
	Color(0.34, 0.4, 0.41), Color(0.52, 0.48, 0.41), Color(0.44, 0.32, 0.30),
	Color(0.34, 0.40, 0.34), Color(0.62, 0.62, 0.57), Color(0.29, 0.31, 0.35),
])
## Zero escolhe uma semente aleatória ao ativar.
@export var random_seed := 0

@export_group("Rotas locais")
@export var west_end_x := -70.0
@export var east_end_x := 132.0
@export var lane_offset := 1.12
@export var road_height := 0.052

var _rng := RandomNumberGenerator.new()
var _lanes: Array[Lane] = []
var _available: Array[Driver] = []
var _pool_size := 0
var _route_length: float
var _longest_half: float


func _ready() -> void:
	_set_traffic_active(traffic_enabled)


func _set_traffic_active(active: bool) -> void:
	_route_length = east_end_x - west_end_x
	set_process(active and _route_length > 0.0)
	if not is_processing():
		for lane in _lanes:
			while not lane.drivers.is_empty():
				_release(lane.drivers.pop_back())
		_lanes.clear()
		return
	if not _lanes.is_empty():
		return

	if random_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed
	_longest_half = Vehicle.warm_up(models, colors)

	if _pool_size == 0:
		for index in max_vehicles:
			var driver := Driver.new()
			driver.vehicle = VEHICLE_SCENE.instantiate() as Vehicle
			driver.vehicle.hide()
			add_child(driver.vehicle)
			_available.append(driver)
		_pool_size = _available.size()

	for direction: float in [1.0, -1.0]:
		var lane := Lane.new()
		lane.direction = direction
		lane.start_x = west_end_x if direction > 0.0 else east_end_x
		lane.z = direction * lane_offset
		lane.spawn_in = _next_interval()
		_lanes.append(lane)

	# Duas posições iniciais por faixa, com as filas desencontradas.
	if _rng.randf() < 0.5:
		_lanes.reverse()
	for fraction: float in [0.72, 0.42]:
		for lane in _lanes:
			var direction_offset := 0.09 if lane.direction < 0.0 else 0.0
			_spawn(lane, (fraction + direction_offset + _rng.randf_range(-0.03, 0.03))
				* _route_length)


func _process(delta: float) -> void:
	for lane in _lanes:
		_advance(lane, delta)
		lane.spawn_in -= delta

	# Se as duas faixas esperam uma vaga, entra primeiro a que espera há mais tempo.
	var first := 1 if _lanes[1].spawn_in < _lanes[0].spawn_in else 0
	_try_spawn(_lanes[first])
	_try_spawn(_lanes[1 - first])


func _advance(lane: Lane, delta: float) -> void:
	var leader: Driver
	for driver in lane.drivers:
		var target_speed := driver.cruise_speed
		var limit := _route_length
		if leader != null:
			limit = leader.distance - leader.vehicle.half_length - driver.vehicle.half_length
			limit -= min_gap
			var extra_gap := limit - driver.distance
			target_speed = minf(target_speed, leader.speed + extra_gap / FOLLOWING_HEADWAY)
		var acceleration := ACCELERATION if target_speed > driver.speed else BRAKING
		var speed := move_toward(driver.speed, target_speed, acceleration * delta)
		var step := clampf(speed * delta, 0.0, maxf(limit - driver.distance, 0.0))
		driver.distance += step
		driver.speed = step / delta if delta > 0.0 else speed
		_place(driver, lane)
		leader = driver

	if not lane.drivers.is_empty() and lane.drivers[0].distance >= _route_length:
		_release(lane.drivers.pop_front())


func _try_spawn(lane: Lane) -> void:
	if lane.spawn_in <= 0.0 and _spawn(lane, 0.0):
		lane.spawn_in = _next_interval()


func _spawn(lane: Lane, distance: float) -> bool:
	var lane_capacity := ceili(_pool_size * 0.5)
	if _available.is_empty() or lane.drivers.size() >= lane_capacity:
		return false
	if models.is_empty() or colors.is_empty():
		return false

	var leader: Driver = lane.drivers.back() if not lane.drivers.is_empty() else null
	if leader != null:
		var gap := leader.distance - distance - leader.vehicle.half_length - _longest_half
		if gap < min_gap:
			return false

	var driver: Driver = _available.pop_back()
	var model: Vehicle.Model = models[_rng.randi_range(0, models.size() - 1)]
	driver.vehicle.configure(model, colors[_rng.randi_range(0, colors.size() - 1)])
	driver.distance = distance
	driver.cruise_speed = _rng.randf_range(
		minf(min_speed_kmh, max_speed_kmh), maxf(min_speed_kmh, max_speed_kmh)
	) * KMH_TO_METERS_PER_SECOND
	driver.speed = driver.cruise_speed
	driver.vehicle.rotation.y = 0.0 if lane.direction > 0.0 else PI
	_place(driver, lane)
	driver.vehicle.show()
	lane.drivers.append(driver)
	return true


func _place(driver: Driver, lane: Lane) -> void:
	driver.vehicle.position = Vector3(
		lane.start_x + driver.distance * lane.direction, road_height, lane.z
	)
	driver.vehicle.roll_wheels(driver.distance)


func _release(driver: Driver) -> void:
	driver.vehicle.hide()
	_available.append(driver)


func _next_interval() -> float:
	return _rng.randf_range(
		minf(min_spawn_interval, max_spawn_interval), maxf(min_spawn_interval, max_spawn_interval)
	)
