extends RefCounted
## Trajetória, balanço e eventos da cena em função do tempo: da calçada (P-01) até sentar (P-02).
## O tempo `t` começa no início do fade. Trechos, em ordem, cada um com duração calculada:
##   A  calçada, durante todo P-01 (fade + legendas), velocidade constante
##   B  da calçada até diante da porta, na primeira fala de P-02
##   C  ação `enter_building`: porta, soleira e escada de 4 degraus
##   D  fala "Ué... cadê todo mundo?": olha o balcão enquanto anda
##   E  fala "Disseram pra eu vir...": olha os elevadores e contorna a mesa até a cadeira
##   F  ação `sit_down`: puxa a cadeira e senta (a pose final é a do tutorial)
##   G  ação `marta_appears`: depois de olhar os documentos, olha para a direita, para a esquerda
##      (a Marta surge aqui, fora do quadro) e volta ao centro, com um tranco curto ao vê-la

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Lobby = preload("res://src/gameplay/prologue/prologue_lobby.gd")

const PACE := Lines.PACE_SCALE
const SPEED := 1.3 / PACE  # m/s na rua e na escada
const A_END_Z := World.DOOR_Z - 2.5
const STOP_X := -10.0  # a 2,4 m da fachada (x = -7,6) e 1,0 m do toldo
const STOP_Z := World.DOOR_Z

## Pose de jogo do tutorial (reception_3d.gd: CAMERA_POSITION e CAMERA_PITCH_DEG; fov da base).
const FINAL_POSITION := Vector3(0.0, 1.62, 2.4)
const FINAL_PITCH_DEG := -14.0
const FINAL_YAW_DEG := 360.0  # olhando para -Z, como o balcão do jogo

## Pontos do contorno da mesa no saguão (plano XZ). A mesa ocupa x ±2,2, z até 2,65.
const WAYPOINT_1 := Vector2(-3.0, 3.6)
const WAYPOINT_2 := Vector2(-0.7, 3.7)

const YAW_STREET := 180.0  # olhando para +Z
const YAW_APPROACH := 205.0
const YAW_DOOR := 270.0  # olhando para +X
const YAW_DESK := 282.2  # do pé da escada para o balcão
const YAW_ELEVATORS := 297.0  # do pé da escada para os elevadores (x = 7,5, z = -5,2)
const ELEVATOR_LOOK_SHARE := 0.55

const PULL_SECONDS := 0.5 * PACE  # puxar a cadeira
const SIT_SECONDS := 1.1 * PACE  # sentar e se ajeitar
const SIT_DIP := 0.27  # quanto os olhos descem ao sentar (de 1,55 para 1,28)
const GLANCE_PITCH_DEG := -7.0  # a mais, para baixo
const GLANCE_RISE := 0.4 * PACE
const LOOK_LEG_SECONDS := 1.35 * PACE  # cada trecho: centro→direita, direita→esquerda, volta
const LOOK_MARGIN_DEG := 8.0  # folga além do yaw mínimo que tira a Marta do quadro
const JOLT_SECONDS := 0.5  # duração do tranco (some por completo)
const JOLT_PITCH_DEG := 5.0
const JOLT_YAW_DEG := -2.5
const JOLT_DECAY := 0.1
const DOOR_SECONDS := 0.7 * PACE
const DOOR_CLOSE_DELAY := 0.8 * PACE  # depois de cruzar a porta
const STRIDE := 0.75  # metros por passo
const BOB_VERTICAL := 0.018
const BOB_SWAY := 0.012
const BOB_ROLL_DEG := 0.5

var start_z: float
var t_phone_away: float
var t_a: float
var t_b: float
var t_c: float
var t_d: float
var t_e: float
var t_f: float
## Instante em que a Marta surge. Definido em tempo de execução (a ação dispara depois do
## pensamento de "esperar alguém"); até lá a protagonista olha os documentos sobre o balcão.
var t_marta: float = INF
## Início da virada da câmera (definido em tempo de execução) e amplitude dela, em graus.
var t_look: float = INF
var look_yaw_deg: float = 0.0
var enter_seconds: float
var sit_seconds: float = PULL_SECONDS + SIT_SECONDS

var _b_length: float
var _lobby_length: float
var _yaw_keys: Array[Vector2] = []  # (tempo, yaw em graus)


## `a`: fade + P-01; `away`: instante de guardar o celular; `b`, `d`, `e`: durações das falas
## "decente", "Ué..." e "Disseram...".
func _init(a: float, away: float, b: float, d: float, e: float) -> void:
	t_phone_away = away
	t_a = a
	t_b = a + b
	enter_seconds = (Lobby.STAIR_FOOT_X - STOP_X) / SPEED
	t_c = t_b + enter_seconds
	t_d = t_c + d
	t_e = t_d + e
	t_f = t_e + sit_seconds
	start_z = A_END_Z - SPEED * a
	_b_length = Vector2(STOP_X - World.walk_lane_x(), STOP_Z - A_END_Z).length()
	_lobby_length = _lobby_waypoints_length()
	_yaw_keys = [
		Vector2(0.0, YAW_STREET), Vector2(away, YAW_STREET), Vector2(t_a, YAW_APPROACH),
		Vector2(t_b, YAW_DOOR), Vector2(t_c, YAW_DOOR), Vector2(t_d, YAW_DESK),
		Vector2(t_d + (t_e - t_d) * ELEVATOR_LOOK_SHARE, YAW_ELEVATORS),
		Vector2(t_e, FINAL_YAW_DEG),
	]


## Último instante com movimento de câmera (fim do tranco). Dali em diante, a pose é a final.
## Enquanto a Marta não surge, não há fim.
func end_time() -> float:
	return t_marta + JOLT_SECONDS  # INF até a Marta surgir


## Velocidade média (m/s) do trecho D+E, dentro do saguão.
func lobby_speed() -> float:
	return _lobby_length / (t_e - t_c)


func position_at(t: float) -> Vector3:
	var lane := World.walk_lane_x()
	if t <= t_a:
		return Vector3(lane, World.eye_y(), lerpf(start_z, A_END_Z, maxf(t, 0.0) / t_a))
	if t <= t_b:
		var u := (t - t_a) / (t_b - t_a)
		return Vector3(lerpf(lane, STOP_X, u), World.eye_y(), lerpf(A_END_Z, STOP_Z, u))
	if t <= t_c:
		var x := lerpf(STOP_X, Lobby.STAIR_FOOT_X, (t - t_b) / enter_seconds)
		return Vector3(x, Lobby.floor_height(x) + World.EYE_HEIGHT, STOP_Z)
	if t <= t_e:
		var along := (t - t_c) / (t_e - t_c) * _lobby_length
		var p := _along_waypoints(along)
		return Vector3(p.x, World.EYE_HEIGHT, p.y)
	var sit_start := t_e + PULL_SECONDS
	var base := Vector3(WAYPOINT_2.x, World.EYE_HEIGHT, WAYPOINT_2.y)
	if t <= sit_start:
		return base
	var u := clampf((t - sit_start) / SIT_SECONDS, 0.0, 1.0)
	var k := smoothstep(0.0, 1.0, u)
	var y := World.EYE_HEIGHT
	var low := World.EYE_HEIGHT - SIT_DIP
	if u < 0.55:
		y = lerpf(World.EYE_HEIGHT, low, smoothstep(0.0, 1.0, u / 0.55))
	else:
		y = lerpf(low, FINAL_POSITION.y, smoothstep(0.0, 1.0, (u - 0.55) / 0.45))
	return Vector3(
		lerpf(base.x, FINAL_POSITION.x, k), y, lerpf(base.z, FINAL_POSITION.z, k)
	)


func yaw_deg_at(t: float) -> float:
	for i in range(1, _yaw_keys.size()):
		if t <= _yaw_keys[i].x:
			var from := _yaw_keys[i - 1]
			var to := _yaw_keys[i]
			if to.x <= from.x:
				return to.y
			return lerpf(from.y, to.y, smoothstep(0.0, 1.0, (t - from.x) / (to.x - from.x)))
	return _yaw_keys[-1].y


## Inclinação própria da cena: só muda ao sentar, até a inclinação de jogo.
func pitch_deg_at(t: float) -> float:
	var start := t_e + PULL_SECONDS + SIT_SECONDS * 0.4
	return lerpf(0.0, FINAL_PITCH_DEG, smoothstep(0.0, 1.0, (t - start) / (t_f - start)))


## Olhar para os documentos, em graus de inclinação a mais: desce após sentar e volta durante o
## primeiro trecho da virada.
func glance_pitch_deg_at(t: float) -> float:
	if t < t_f or t >= t_marta:
		return 0.0
	var amount := smoothstep(0.0, 1.0, (t - t_f) / GLANCE_RISE)
	if t > t_look:
		amount *= 1.0 - smoothstep(0.0, 1.0, (t - t_look) / LOOK_LEG_SECONDS)
	return GLANCE_PITCH_DEG * amount


## Guinada da câmera na virada, em graus (negativo = direita).
func look_yaw_deg_at(t: float) -> float:
	if t <= t_look:
		return 0.0
	var u := (t - t_look) / LOOK_LEG_SECONDS
	if u < 1.0:
		return -look_yaw_deg * smoothstep(0.0, 1.0, u)
	if u < 2.0:
		return lerpf(-look_yaw_deg, look_yaw_deg, smoothstep(0.0, 1.0, u - 1.0))
	return look_yaw_deg * (1.0 - smoothstep(0.0, 1.0, u - 2.0))


## Instante em que a Marta passa a existir em cena: o extremo esquerdo da virada.
func appear_time() -> float:
	return t_look + 2.0 * LOOK_LEG_SECONDS


## Menor guinada à esquerda (graus) em que todos os `points` ficam além do plano direito do
## frustum da câmera na pose final, e portanto fora do quadro.
static func min_yaw_out(points: PackedVector3Array, fov_deg: float, aspect: float) -> float:
	var tan_h := tan(deg_to_rad(fov_deg) * 0.5) * aspect
	var low := 0.0
	var high := 150.0
	for i in 30:
		var mid := (low + high) * 0.5
		var basis := Basis.from_euler(Vector3(deg_to_rad(FINAL_PITCH_DEG), deg_to_rad(mid), 0.0))
		var outside := true
		for point in points:
			var local := (point - FINAL_POSITION) * basis
			if local.x <= -local.z * tan_h:
				outside = false
				break
		if outside:
			high = mid
		else:
			low = mid
	return high


## Tranco ao surgir a Marta: (inclinação, guinada) em graus, voltando a zero em JOLT_SECONDS.
func jolt_deg_at(t: float) -> Vector2:
	var u := t - t_marta
	if u < 0.0 or u >= JOLT_SECONDS:
		return Vector2.ZERO
	var decay := exp(-u / JOLT_DECAY) * (1.0 - smoothstep(JOLT_SECONDS * 0.6, JOLT_SECONDS, u))
	return Vector2(JOLT_PITCH_DEG, JOLT_YAW_DEG) * decay


## Distância percorrida até `t` (alimenta o balanço dos passos).
func distance_at(t: float) -> float:
	if t <= t_a:
		return SPEED * maxf(t, 0.0)
	var done := SPEED * t_a
	if t <= t_b:
		return done + _b_length * (t - t_a) / (t_b - t_a)
	done += _b_length
	if t <= t_c:
		return done + SPEED * (t - t_b)
	done += SPEED * enter_seconds
	return done + _lobby_length * clampf((t - t_c) / (t_e - t_c), 0.0, 1.0)


## Deslocamento local da câmera (x = lateral, y = vertical) e rolagem em graus. Some ao parar.
func bob_at(t: float) -> Vector3:
	var gain := 1.0 - smoothstep(t_e - 0.8 * PACE, t_e, t)
	var phase := distance_at(t) / STRIDE * TAU
	return Vector3(
		BOB_SWAY * sin(phase * 0.5) * gain,
		BOB_VERTICAL * sin(phase) * gain,
		BOB_ROLL_DEG * sin(phase * 0.5) * gain,
	)


## Abertura das folhas da porta (0 fechada, 1 aberta): abre ao começar C e fecha depois da passagem.
func door_open_at(t: float) -> float:
	var crossing := t_b + (World.FACADE_FRONT_X - STOP_X) / SPEED
	var opening := smoothstep(0.0, 1.0, (t - t_b) / DOOR_SECONDS)
	var closing := smoothstep(0.0, 1.0, (t - (crossing + DOOR_CLOSE_DELAY)) / DOOR_SECONDS)
	return opening * (1.0 - closing)


## 0 = cadeira sob a mesa, 1 = puxada.
func chair_pull_at(t: float) -> float:
	return smoothstep(0.0, 1.0, (t - t_e) / PULL_SECONDS)


## 0 = rua, 1 = saguão (clima e luz): vira na passagem da porta até o pé da escada.
func interior_at(t: float) -> float:
	var crossing := t_b + (World.FACADE_FRONT_X - STOP_X) / SPEED
	return smoothstep(0.0, 1.0, (t - (crossing - 0.2 * PACE)) / (t_c - crossing + 0.2 * PACE))


func _lobby_waypoints_length() -> float:
	var start := Vector2(Lobby.STAIR_FOOT_X, World.DOOR_Z)
	return start.distance_to(WAYPOINT_1) + WAYPOINT_1.distance_to(WAYPOINT_2)


func _along_waypoints(distance: float) -> Vector2:
	var start := Vector2(Lobby.STAIR_FOOT_X, World.DOOR_Z)
	var first := start.distance_to(WAYPOINT_1)
	if distance <= first:
		return start.lerp(WAYPOINT_1, distance / first)
	return WAYPOINT_1.lerp(WAYPOINT_2, (distance - first) / WAYPOINT_1.distance_to(WAYPOINT_2))
