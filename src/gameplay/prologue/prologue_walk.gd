extends RefCounted
## Trajetória e balanço da caminhada em primeira pessoa (P-01 até a porta), em função do tempo.
## Parte do relógio da linha do tempo: a 1x, `t` é o tempo desde o início do fade.
## Trecho A: calçada, em linha reta e velocidade constante, durante todo P-01.
## Trecho B: da calçada até diante da porta, durante a primeira fala de P-02.

const World = preload("res://src/gameplay/prologue/prologue_world.gd")

const SPEED := 1.3  # m/s, ritmo de quem lê o celular
const A_END_Z := -5.0
const STOP_X := -10.0  # a 2,2 m da fachada (x = -7,8) e 1,0 m do toldo
const STOP_Z := World.DOOR_Z
const YAW_SOUTH_TO_NORTH := 180.0  # olhando para +Z
const YAW_TO_FACADE := 270.0  # olhando para +X (a fachada)
const YAW_APPROACH := 205.0
const STRIDE := 0.75  # metros por passo
const BOB_VERTICAL := 0.018
const BOB_SWAY := 0.012
const BOB_ROLL_DEG := 0.5

var seconds_a: float
var seconds_b: float
var seconds_phone_away: float
var start_z: float
var _b_length: float


## `a`: duração do trecho A (fade + P-01); `b`: duração do trecho B; `away`: instante de guardar o celular.
func _init(a: float, b: float, away: float) -> void:
	seconds_a = a
	seconds_b = b
	seconds_phone_away = away
	start_z = A_END_Z - SPEED * a
	_b_length = Vector2(STOP_X - World.walk_lane_x(), STOP_Z - A_END_Z).length()


func end_time() -> float:
	return seconds_a + seconds_b


func position_at(t: float) -> Vector3:
	var x := World.walk_lane_x()
	if t <= seconds_a:
		return Vector3(x, World.eye_y(), lerpf(start_z, A_END_Z, maxf(t, 0.0) / seconds_a))
	var u := _b_progress(t)
	return Vector3(lerpf(x, STOP_X, u), World.eye_y(), lerpf(A_END_Z, STOP_Z, u))


func yaw_deg_at(t: float) -> float:
	if t <= seconds_phone_away:
		return YAW_SOUTH_TO_NORTH
	if t <= seconds_a:
		var k := smoothstep(0.0, 1.0, (t - seconds_phone_away) / (seconds_a - seconds_phone_away))
		return lerpf(YAW_SOUTH_TO_NORTH, YAW_APPROACH, k)
	return lerpf(YAW_APPROACH, YAW_TO_FACADE, smoothstep(0.0, 1.0, _b_progress(t)))


## Distância percorrida até `t` (alimenta o balanço dos passos).
func distance_at(t: float) -> float:
	if t <= seconds_a:
		return SPEED * maxf(t, 0.0)
	return SPEED * seconds_a + _b_length * _b_progress(t)


## Deslocamento local da câmera (x = lateral, y = vertical) e rolagem em graus.
func bob_at(t: float) -> Vector3:
	var phase := distance_at(t) / STRIDE * TAU
	var gain := 1.0
	if t > seconds_a:
		gain = 1.0 - _b_progress_linear(t)
	return Vector3(
		BOB_SWAY * sin(phase * 0.5) * gain,
		BOB_VERTICAL * sin(phase) * gain,
		BOB_ROLL_DEG * sin(phase * 0.5) * gain,
	)


func _b_progress_linear(t: float) -> float:
	return clampf((t - seconds_a) / seconds_b, 0.0, 1.0)


## Velocidade média do trecho B ≈ SPEED: o passo não muda de ritmo na curva.
func _b_progress(t: float) -> float:
	return _b_progress_linear(t)
