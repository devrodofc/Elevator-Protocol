extends Node
## Perseguição do Dia 5 (roteiro v4.1, D5-07): Boris persegue a jogadora de volta ao E3.
## Começa em `start`, ligado ao `chase_ready` da sala. Depois da vantagem, Boris anda a `speed`
## direto até a jogadora quando a passagem está livre; sem passagem, segue o rastro dela, que só
## tem pontos por onde a cápsula da jogadora passou. Paredes e obstáculos valem para os dois.
## Termina em exatamente um de `escaped` (E na janela do E3) ou `captured` (Boris a alcança).
## D5-CENA: antes do golpe, se a jogadora chega perto demais de Boris, de Tião ou da frente de
## Marta (`alert_range`), Boris grita "EI VOCÊ!", corre até ela (travada) e a alcança: `captured`
## (Game Over). Não dispara antes de a jogadora entrar na sala, no golpe nem depois da perseguição.
## D5-AJUSTES: depois do E aceito (`escaped`, sem captura possível), a encenação da fuga chama
## `rush_to_door`: Boris segue até a frente do E3 gritando "NÃO!" a cada `shout_interval` e para a
## `door_stop_distance` da porta. `stop_shouting` fecha o balão; `stop_rush` o para onde estiver.

signal escaped
signal captured
signal state_changed(state: State)
## Boris viu a jogadora perto demais antes do golpe e vai pegá-la.
signal alerted

enum State { IDLE, HEAD_START, CHASING, ESCAPED, CAPTURED, ALERTED }

const Lines := preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const HEARTBEAT_BPM := 110.0
const HEARTBEAT_DB := -4.0
## Interior da cabine do E3 e ponto da porta, em XZ local ao Subsolo.
const CABIN := Rect2(-1.1, -2.4, 2.2, 2.3)
const E3_DOOR := Vector2(0.0, -0.1)
## Altura das varreduras: acima do chão, na faixa de paredes, cadeira e corpos.
const SWEEP_HEIGHT := 0.9
const MAX_TRAIL_CHECKS := 32

@export_group("Perseguição")
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var speed: float = 4.3
@export_range(0.0, 10.0, 0.1, "suffix:s") var head_start: float = 2.0
## Distância entre os centros de Boris e da jogadora em que ele a alcança.
@export_range(0.5, 3.0, 0.05, "suffix:m") var capture_range: float = 1.2
## Janela do E: até esta distância da porta do E3, ou dentro da cabine.
@export_range(0.5, 4.0, 0.1, "suffix:m") var escape_range: float = 1.2
@export_range(0.5, 5.0, 0.1, "suffix:s") var thought_time: float = 2.5
@export_group("Alerta")
## Distância (no chão) de Boris, de Tião ou da frente de Marta em que a jogadora é vista antes do
## golpe. Por trás de Marta não conta: é a aproximação do golpe. 0 desliga o alerta.
@export_range(0.0, 5.0, 0.05, "suffix:m") var alert_range: float = 1.6
## Velocidade de Boris correndo até a jogadora depois do grito.
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var alert_speed: float = 5.0
## Tempo do grito antes de ele correr.
@export_range(0.0, 3.0, 0.05, "suffix:s") var alert_delay: float = 0.6
@export_group("Fuga")
## Intervalo entre os balões "NÃO!" de Boris enquanto a porta do E3 abre e fecha.
@export_range(0.2, 3.0, 0.05, "suffix:s") var shout_interval: float = 1.0
## Distância (no chão) do ponto da porta do E3 em que Boris para, do lado de fora.
@export_range(0.5, 3.0, 0.05, "suffix:m") var door_stop_distance: float = 1.0
@export_group("Rota")
@export_range(0.1, 1.0, 0.05, "suffix:m") var trail_spacing: float = 0.3
## Raio da varredura de passagem livre de Boris.
@export_range(0.1, 0.5, 0.01, "suffix:m") var clearance: float = 0.25
@export_group("Som")
## Slots vazios: passos e impacto da captura estão pendentes de produção. A música da perseguição
## é a faixa TRACK_PERSEGUICAO do Audio; `tension_music`, se preenchido, a substitui.
@export var footsteps_sound: AudioStream
@export var capture_sound: AudioStream
@export var tension_music: AudioStream

var state: State = State.IDLE
## Segundos desde `start`, vantagem incluída.
var elapsed: float = 0.0
## Depois da fuga: Boris anda até a frente do E3 (sem captura).
var rushing: bool = false
## Balões "NÃO!" já mostrados nesta fuga.
var shouts: int = 0

var _heart_phase: float = 0.0
var _player: CharacterBody3D
var _shouting: bool = false
var _shout_left: float = 0.0
var _room: Node3D
var _hud: CanvasLayer
var _boris: Node3D
## Posições globais por onde a jogadora passou e que Boris ainda não alcançou.
var _trail: Array[Vector3] = []
var _query := PhysicsShapeQueryParameters3D.new()


func setup(player: CharacterBody3D, room: Node3D, hud: CanvasLayer) -> void:
	_player = player
	_room = room
	_hud = hud
	_boris = room.boris
	var sphere := SphereShape3D.new()
	sphere.radius = clearance
	_query.shape = sphere
	_query.exclude = [player.get_rid(), _boris.get_node("Body").get_rid()]


func is_active() -> bool:
	return state == State.HEAD_START or state == State.CHASING


func start() -> void:
	if state != State.IDLE:
		return
	_heart_phase = 0.95 # o primeiro batimento vem logo após o início
	elapsed = 0.0
	_trail = [_player.global_position]
	_set_state(State.HEAD_START)
	_hud.set_thought(Lines.CHASE_THOUGHT)
	Audio.play_track(Audio.TRACK_PERSEGUICAO, tension_music)


func can_escape() -> bool:
	if not is_active():
		return false
	var local: Vector3 = _area().to_local(_player.global_position)
	var flat := Vector2(local.x, local.z)
	return (
		absf(local.y) < 2.0 and (flat.distance_to(E3_DOOR) <= escape_range or CABIN.has_point(flat))
	)


## Devolve true se a jogadora estava na janela e a fuga foi travada.
func escape() -> bool:
	if not can_escape():
		return false
	_finish(State.ESCAPED)
	return true


## Depois do E aceito: Boris segue até a frente do E3 gritando. Só vale depois da fuga.
func rush_to_door() -> void:
	if state != State.ESCAPED or rushing:
		return
	rushing = true
	_shouting = true
	_shout_left = 0.0


## Fecha o balão do grito; Boris continua até parar na frente do E3.
func stop_shouting() -> void:
	if not _shouting:
		return
	_shouting = false
	_hud.say("", "")


## Para Boris onde estiver (final bom: os policiais saem da cabine).
func stop_rush() -> void:
	stop_shouting()
	rushing = false
	_room.boris_speed = 0.0


## Onde Boris para na fuga, do lado de fora da porta do E3 (global).
func door_stop_point() -> Vector3:
	var point: Vector3 = _area().to_global(Vector3(E3_DOOR.x, 0.0, E3_DOOR.y + door_stop_distance))
	point.y = _boris.global_position.y
	return point


## Comprimento do caminho que Boris ainda faria até a jogadora: rastro visível e trecho final.
func pursuit_distance() -> float:
	var total: float = 0.0
	var from: Vector3 = _boris.global_position
	for point: Vector3 in _trail + [_player.global_position]:
		total += _flat_distance(from, point)
		from = point
	return total


func _physics_process(delta: float) -> void:
	if state == State.IDLE:
		if is_alert_zone():
			_alert()
		return
	if state == State.ALERTED:
		elapsed += delta
		_trail = [_player.global_position]
		if elapsed >= alert_delay:
			_advance(minf(delta, elapsed - alert_delay), alert_speed)
		return
	if state == State.ESCAPED:
		if rushing:
			_rush(delta)
		return
	if not is_active():
		return
	elapsed += delta
	_pulse_heartbeat(delta)
	_record_trail()
	if elapsed >= thought_time:
		_hud.set_thought("")
	if state == State.HEAD_START:
		# Durante a vantagem Boris não anda nem alcança.
		if elapsed < head_start:
			return
		_set_state(State.CHASING)
		if footsteps_sound:
			Audio.start_loop(footsteps_sound)
		# Só a parte do quadro depois da vantagem conta como corrida.
		_advance(elapsed - head_start)
	else:
		_advance(delta)


## Fuga travada: Boris anda até `door_stop_point` (sem captura) e repete o grito.
func _rush(delta: float) -> void:
	if _shouting:
		_shout_left -= delta
		if _shout_left <= 0.0:
			_shout_left += shout_interval
			shouts += 1
			# Fecha e reabre: o mesmo texto seguido não reiniciaria o balão.
			_hud.say("", "")
			_hud.say(Lines.speaker_name("BORIS"), Lines.NO, _boris)
	var goal: Vector3 = door_stop_point()
	if _flat_distance(_boris.global_position, goal) <= 0.0001:
		_room.boris_speed = 0.0
		var door: Vector3 = _area().to_global(Vector3(E3_DOOR.x, 0.0, E3_DOOR.y))
		_boris.global_rotation.y = atan2(door.x - goal.x, door.z - goal.z)
		return
	_advance(delta, speed, goal)


## `goal` nulo: persegue a jogadora e pode capturá-la. Com `goal`, só anda até ele.
func _advance(time: float, pace: float = speed, goal: Variant = null) -> void:
	var budget: float = pace * time
	var moved: float = 0.0
	for attempt in 8:
		if budget <= 0.000001:
			break
		var here: Vector3 = _boris.global_position
		var target: Vector3 = _next_target(_player.global_position if goal == null else goal)
		var offset := Vector3(target.x - here.x, 0.0, target.z - here.z)
		var distance: float = offset.length()
		if distance <= 0.000001:
			if _trail.size() > 1:
				_trail.pop_front()
				continue
			break
		var step: float = minf(budget, distance)
		_boris.global_position = here + offset / distance * step
		_boris.global_rotation.y = atan2(offset.x, offset.z)
		budget -= step
		moved += step
		if goal == null and _check_capture():
			return
	_room.boris_speed = moved / time if time > 0.0 else 0.0


## Alvo (`goal`: a jogadora ou, na fuga, a frente do E3) à vista: vai direto e o rastro recomeça
## nele. Senão, o ponto mais adiantado do rastro com passagem livre; os anteriores ficam para trás.
func _next_target(goal: Vector3) -> Vector3:
	var here: Vector3 = _boris.global_position
	if _clear(here, goal):
		_trail = [goal]
		return goal
	var farthest: int = 0
	for index in range(1, mini(_trail.size(), MAX_TRAIL_CHECKS)):
		if not _clear(here, _trail[index]):
			break
		farthest = index
	_trail = _trail.slice(farthest)
	return _trail[0]


func _record_trail() -> void:
	var at: Vector3 = _player.global_position
	if _trail.is_empty() or _flat_distance(_trail.back(), at) >= trail_spacing:
		_trail.append(at)


func _check_capture() -> bool:
	var offset: Vector3 = _player.global_position - _boris.global_position
	if absf(offset.y) > 1.0 or Vector2(offset.x, offset.z).length() > capture_range:
		return false
	if not _clear(_boris.global_position, _player.global_position):
		return false
	_finish(State.CAPTURED)
	return true


## Uma esfera de raio `clearance` vai de `from` a `to` sem tocar parede nem obstáculo.
func _clear(from: Vector3, to: Vector3) -> bool:
	_query.transform = Transform3D(Basis.IDENTITY, from + Vector3.UP * SWEEP_HEIGHT)
	_query.motion = Vector3(to.x - from.x, 0.0, to.z - from.z)
	var space: PhysicsDirectSpaceState3D = _boris.get_world_3d().direct_space_state
	return space.cast_motion(_query)[0] >= 1.0


## Batimento (C05) só durante a perseguição: um pulso por ciclo de HEARTBEAT_BPM.
func _pulse_heartbeat(delta: float) -> void:
	_heart_phase += delta * HEARTBEAT_BPM / 60.0
	if _heart_phase >= 1.0:
		_heart_phase = fmod(_heart_phase, 1.0)
		Audio.play_id(&"C05", HEARTBEAT_DB)


func _finish(outcome: State) -> void:
	_set_state(outcome)
	_player.locked = true
	_room.boris_speed = 0.0
	_hud.set_thought("")
	if _room.boris_alerted:
		_hud.say("", "")
	if footsteps_sound:
		Audio.stop_loop()
	Audio.fade_out_music() # a música da perseguição não toca fora dela
	if outcome == State.CAPTURED:
		if capture_sound:
			Audio.play_sfx(capture_sound)
		captured.emit()
	else:
		escaped.emit()


## A jogadora está perto demais de Boris, de Tião (enquanto na sala) ou da frente de Marta, numa
## etapa da sala em que eles a veriam: depois de ela entrar e antes do golpe.
func is_alert_zone() -> bool:
	if alert_range <= 0.0 or state != State.IDLE or _room == null:
		return false
	if not _room.is_visible_in_tree() or not _room.player_inside():
		return false
	if _room.step == _room.Step.WAITING or _room.step >= _room.Step.STRIKING:
		return false
	return alert_distance(_player.global_position) < alert_range


## Menor distância (no chão) de `point` (global) aos que podem vê-la: Boris, Tião (se visível) e
## Marta, que só vê pela frente (atrás e ao lado dela, INF).
func alert_distance(point: Vector3) -> float:
	var nearest: float = _flat_distance(point, _boris.global_position)
	if _room.tiao.visible:
		nearest = minf(nearest, _flat_distance(point, _room.tiao.global_position))
	var marta: Node3D = _room.marta
	if marta.visible:
		var offset: Vector3 = point - marta.global_position
		offset.y = 0.0
		if offset.dot(marta.global_basis.z) > 0.0:
			nearest = minf(nearest, offset.length())
	return nearest


func _alert() -> void:
	elapsed = 0.0
	_trail = [_player.global_position]
	_player.locked = true
	_room.boris_alerted = true
	_hud.set_thought("")
	var to_player: Vector3 = _player.global_position - _boris.global_position
	_boris.global_rotation.y = atan2(to_player.x, to_player.z)
	_hud.say(Lines.speaker_name("BORIS"), Lines.ALERT, _boris)
	_set_state(State.ALERTED)
	alerted.emit()


func _set_state(next: State) -> void:
	state = next
	state_changed.emit(next)


func _area() -> Node3D:
	return _room.get_parent() as Node3D


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
