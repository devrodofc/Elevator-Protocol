extends Node
## Pisca dos plafons da recepção do Dia 5 (reception_decor.gd): a luz e o difusor emissivo de cada
## plafon oscilam juntos. Acesos quase sempre; a cada 4–12 s vem uma queda curta (0,05–0,3 s),
## às vezes dois piscados seguidos e, raramente, um apagão (no máximo 0,2 s).
## Segurança (fotossensibilidade): no máximo MAX_TRANSITIONS_PER_SECOND mudanças de nível em
## qualquer janela de 1 s, nada de estroboscópico e apagão total nunca passa de MAX_BLACKOUT.
## O nó roda no process_mode herdado: na pausa o _process para e o nível congela.

const MIN_WAIT := 4.0
const MAX_WAIT := 12.0
const MIN_DIP := 0.05
const MAX_DIP := 0.3
const MAX_BLACKOUT := 0.2
## Dois piscados seguidos: 4 transições que precisam caber em >= 1 s para respeitar o limite de 3/s.
const PAIR_SPAN := 1.05
const PAIR_CHANCE := 0.25
const BLACKOUT_CHANCE := 0.06
const MAX_TRANSITIONS_PER_SECOND := 3
const DIP_LEVEL_MIN := 0.25
const DIP_LEVEL_MAX := 0.6

signal level_changed(level: float)

## Fator atual (1 = aceso). Aplicado a todas as luzes e aos difusores a cada mudança.
var level: float = 1.0
var _lights: Array[Light3D] = []
var _base_energy: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## Segmentos pendentes [duração, nível] do evento em curso; vazio = aceso, esperando.
var _segments: Array = []
var _wait_left: float = 0.0
var _segment_left: float = 0.0


## `seed_value` < 0 sorteia; qualquer outro valor torna a sequência determinística (testes).
func setup(lights: Array[Light3D], seed_value: int = -1) -> void:
	_lights = lights
	_base_energy.clear()
	for light in _lights:
		_base_energy[light] = light.light_energy
	if seed_value < 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value
	level = 1.0
	_segments.clear()
	_wait_left = _rng.randf_range(MIN_WAIT, MAX_WAIT)
	_apply()


func _process(delta: float) -> void:
	advance(delta)


## Avança o relógio do pisca (separado do _process para os testes darem passos exatos).
func advance(delta: float) -> void:
	var left := delta
	while left > 0.0:
		if _segments.is_empty():
			if _wait_left > left:
				_wait_left -= left
				return
			left -= _wait_left
			_start_event()
			continue
		if _segment_left > left:
			_segment_left -= left
			return
		left -= _segment_left
		_next_segment()


func _start_event() -> void:
	var roll := _rng.randf()
	if roll < BLACKOUT_CHANCE:
		_segments = [[_rng.randf_range(0.1, MAX_BLACKOUT), 0.0]]
	elif roll < BLACKOUT_CHANCE + PAIR_CHANCE:
		var first := _rng.randf_range(MIN_DIP, 0.2)
		var second := _rng.randf_range(MIN_DIP, 0.2)
		var gap := PAIR_SPAN - first - second + _rng.randf_range(0.0, 0.15)
		_segments = [[first, _dip_level()], [gap, 1.0], [second, _dip_level()]]
	else:
		_segments = [[_rng.randf_range(MIN_DIP, MAX_DIP), _dip_level()]]
	_next_segment(true)


func _dip_level() -> float:
	return _rng.randf_range(DIP_LEVEL_MIN, DIP_LEVEL_MAX)


## Entra no próximo segmento (ou volta ao nível 1 e sorteia a espera seguinte).
func _next_segment(first: bool = false) -> void:
	if not first:
		_segments.pop_front()
	if _segments.is_empty():
		_wait_left = _rng.randf_range(MIN_WAIT, MAX_WAIT)
		_set_level(1.0)
		return
	var segment: Array = _segments[0]
	_segment_left = segment[0]
	_set_level(segment[1])


func _set_level(value: float) -> void:
	if is_equal_approx(level, value):
		return
	level = value
	_apply()
	level_changed.emit(level)


## Luz e emissivo do difusor sempre pelo mesmo fator.
func _apply() -> void:
	for light in _lights:
		if not is_instance_valid(light):
			continue
		light.light_energy = float(_base_energy[light]) * level
		if light.has_meta("diffuser"):
			var lens := light.get_meta("diffuser") as StandardMaterial3D
			lens.emission_energy_multiplier = float(light.get_meta("diffuser_energy", 1.0)) * level
