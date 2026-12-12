class_name ReceptionManager
extends Node2D

const SessionScript := preload("res://src/gameplay/scripts/reception_session.gd")

@export_group("Configuração do Turno")
@export var schedule_config: DayScheduleConfig:
	get:
		return session.schedule_config if is_instance_valid(session) and session.state != SessionScript.State.IDLE else schedule_config

@export_group("Cadência do Atendimento")
## Tempo de espera antes de o próximo visitante surgir pela porta
@export var delay_between_visitors: float = 2.0

@export_group("Cenas e Instanciação")
## Cena visual da Marta/Clara
@export var marta_scene: PackedScene
## Cena base do visitante comum
@export var visitor_base_scene: PackedScene = preload("res://src/npcs/scenes/visitor.tscn")
## Escala do visitante dentro da janela (3.46 = arte 256 px em tamanho real)
@export var visitor_scale: Vector2 = Vector2.ONE
## Velocidade do visitante ao entrar e sair da janela, em px/s (0 = usa a da cena do visitante)
@export var visitor_move_speed: float = 0.0

@export_group("Escala e Profundidade da Marta")
@export var marta_start_scale: Vector2 = Vector2(0.75, 0.75)
@export var marta_focus_scale: Vector2 = Vector2(3.0, 3.0)

@export_group("Nós do Cenário")
@onready var spawn_point: Node2D = %VisitorSpawnPoint
@onready var marta_point: Node2D = %MartaPoint
## Entrada e saída da Marta na altura dela (opcionais; sem eles usa os pontos do visitante)
@onready var marta_spawn_point: Node2D = get_node_or_null("%MartaSpawnPoint")
@onready var marta_exit_point: Node2D = get_node_or_null("%MartaExitPoint")
## Usamos o DeskPoint1 como o balcão único de atendimento
@onready var desk_point: Node2D = %VisitorDeskPoint1
@onready var exit_point: Node2D = %VisitorExitPoint
## Atores (visitante e Marta) ficam aqui dentro para serem recortados pela janela
@onready var actors_root: Node = get_node_or_null("%Actors")
## Elevador na parede: quem é mandado para um andar entra nele (opcional)
@onready var elevator: Node2D = get_node_or_null("Elevator")

@export_group("Interface & Áudio")
@onready var ui_canvas_layer: CanvasLayer = $UI_CanvasLayer
@onready var elevator_panel: ElevatorPanel = $UI_CanvasLayer/ElevatorPanel as ElevatorPanel
@onready var reception_hud: Control = $UI_CanvasLayer/ReceptionHUD
@onready var feedback_audio: AudioStreamPlayer2D = $FeedbackAudio

@onready var session: ReceptionSession = _create_session()
## Fachada de consulta para os consumidores 2D; a sessão é a única autoridade.
var queue_data: Array[Dictionary]:
	get: return session.queue_data
var current_entry: Dictionary:
	get: return session.current_entry
var current_visitor_node: Visitor = null
var is_processing_decision: bool:
	get: return session.is_processing_decision
var _badge_locked_panel: bool = false
var marta_instance: Node2D = null
## Regras da Marta já ditadas hoje (valem para a validação a partir de quando ela fala)
var active_rules: Array[MartaRule]:
	get: return session.active_rules
var _served_count: int:
	get: return session.served_count
var _next_rule_index: int:
	get: return session.next_rule_index
## Regras da Marta na ordem sorteada para hoje (montada junto com a fila)
var _rules_today: Array[MartaRule]:
	get: return session.rules_today
var _badge_arrival_callback: Callable
var _decision_callback: Callable
var _incoming_transition: bool = false
var _failure_presenting: bool = false

## Dia em andamento entre trocas de cena: a recepção é recarregada para o dia seguinte e
## ao falhar (reload). null = usa o schedule_config da cena (dia 1). O tutorial zera.
static var dia_em_andamento: DayScheduleConfig = null

## Hack de teste: esta tecla pula para o próximo dia (dia 1 → 2 → 3) e, no último dia, para a tela
## final (créditos). Funciona a qualquer momento na recepção, menos com o jogo pausado.
const TECLA_PULAR_DIA: Key = KEY_F9

## true depois de pedir a troca de dia: durante o escurecimento a cena antiga ainda roda, e nenhuma
## fala dela pode aparecer por cima do dia seguinte.
var _saindo: bool = false


func _ready() -> void:
	_incoming_transition = SceneTransition.is_busy()
	reception_hud.badge_details.toggled.connect(_on_badge_toggled)
	reception_hud.set_current_visitor(null)
	if elevator_panel:
		elevator_panel.set_panel_locked(true)
		
	if dia_em_andamento:
		schedule_config = dia_em_andamento
	_clear_dialogue_via_autoload() # nada da cena anterior fica no balão
	_build_schedule_data()
	if not session.agenda_error.is_empty():
		push_error(session.agenda_error)
		return
	# Dias 1 e 2: música do gameplay; a partir do dia 3: música "errada"
	var dia: int = schedule_config.dia_numero if schedule_config else 1
	Audio.play_music(Audio.MUSICA_ERRADA if dia >= 3 else Audio.MUSICA_GAMEPLAY)
	_start_day_intro()


## Monta a lista completa de atendimentos do dia
func _build_schedule_data() -> void:
	session.start_day(schedule_config)


func _create_session() -> ReceptionSession:
	var instance := SessionScript.new()
	instance.name = "ReceptionSession"
	add_child(instance)
	return instance


func _process(_delta: float) -> void:
	if _incoming_transition and not SceneTransition.is_busy():
		_incoming_transition = false
	_presentation_valid()


## Também detecta transições iniciadas fora do manager (CheatMenu/pause).
func _presentation_valid(expected_generation: int = -1) -> bool:
	if not is_inside_tree() or _saindo:
		return false
	if not _incoming_transition and SceneTransition.is_busy():
		_saindo = true
		session.begin_transition()
		if elevator_panel:
			elevator_panel.set_panel_locked(true)
		return false
	return expected_generation < 0 or expected_generation == session.generation


func _exit_tree() -> void:
	if is_instance_valid(session):
		session.close()


## Rotina de Introdução da Marta
func _start_day_intro() -> void:
	var generation: int = session.generation
	if marta_scene == null:
		session.finish_intro(generation)
		_call_next_visitor()
		return

	# Primeira aparição do dia: a Marta chega pela esquerda...
	await _marta_arrive(false)
	if not _presentation_valid(generation):
		return
	var texto_inicio: String = schedule_config.mensagem_inicio if schedule_config else "Bom dia!"
	_show_dialogue_via_autoload("Marta", texto_inicio, true)
	await _wait_dialogue(0.0) # sem tempo limite: a Marta só sai quando o jogador aperta Espaço
	if not _presentation_valid(generation):
		return
	_clear_dialogue_via_autoload()

	# ...e vai embora pelo elevador
	await _marta_leave()
	if not _presentation_valid(generation):
		return
	if delay_between_visitors > 0.0:
		await get_tree().create_timer(delay_between_visitors).timeout
	if not _presentation_valid(generation):
		return
	if session.finish_intro(generation):
		_call_next_visitor()


## Spawna o próximo visitante e o move diretamente para o balcão
func _call_next_visitor() -> void:
	if not _presentation_valid() or session.state != SessionScript.State.READY:
		return
	if session.request_next_visit(session.generation).is_empty():
		if session.state == SessionScript.State.CONCLUDING:
			_conclude_day()
		return
	var visit_id: String = session.current_visit_id
	var v_data: VisitorData = current_entry["visitor"]
	
	current_visitor_node = visitor_base_scene.instantiate() as Visitor
	# Na janela o visitante entra de lado: mesma escala na fila e no balcão
	current_visitor_node.queue_scale = visitor_scale
	current_visitor_node.desk_scale = visitor_scale
	if visitor_move_speed > 0.0:
		current_visitor_node.move_speed = visitor_move_speed
	_add_actor(current_visitor_node)
	current_visitor_node.global_position = spawn_point.global_position
	current_visitor_node.setup(v_data, current_entry.get("sprite"))
	# O sinal já existente marca o início do atendimento no balcão.
	_badge_arrival_callback = _update_badge_visitor.bind(visit_id)
	current_visitor_node.arrived.connect(_badge_arrival_callback)
	if elevator_panel:
		if _decision_callback.is_valid() and elevator_panel.floor_selected.is_connected(_decision_callback):
			elevator_panel.floor_selected.disconnect(_decision_callback)
		_decision_callback = _on_floor_selected.bind(visit_id)
		elevator_panel.floor_selected.connect(_decision_callback)
	
	current_visitor_node.move_to_slot(desk_point.global_position, _on_visitor_arrived_at_desk.bind(visit_id), true)


## Quando o visitante chega no balcão: mostra fala e libera o elevador
func _on_visitor_arrived_at_desk(visit_id: String) -> void:
	if not _presentation_valid() or not session.service_reached(visit_id):
		return
		
	var v_data: VisitorData = current_entry["visitor"]
	var d_data: NPCDialogue = current_entry["dialogue"]
	
	var speaker_name: String = current_entry.get("nome", v_data.nome if v_data else "")
	var speech_text: String = d_data.texto if d_data else ""
	
	_show_dialogue_via_autoload(speaker_name, speech_text)
		
	if elevator_panel:
		elevator_panel.set_panel_locked(false)


## Trata o clique do jogador nos botões do elevador
func _on_floor_selected(floor_code: int, visit_id: String) -> void:
	if not _presentation_valid() or reception_hud.badge_details.visible:
		return
	var result: Dictionary = session.submit_decision(visit_id, floor_code)
	if result.is_empty():
		return
	
	if elevator_panel:
		elevator_panel.set_panel_locked(true)
	_clear_dialogue_via_autoload()
		
	if result.correct:
		_process_success(floor_code, visit_id)
	else:
		fail()


## Sucesso: o visitante vai embora e, após o delay, surge o próximo
func _process_success(floor_code: int, visit_id: String) -> void:
	if not _presentation_valid() or not session.complete_visit(visit_id):
		return
	var generation: int = session.generation
	Audio.play_sfx(Audio.SUCESSO)
	reception_hud.set_current_visitor(null)
	if is_instance_valid(current_visitor_node):
		# A chegada dele no elevador não pode atualizar o crachá do próximo visitante
		if current_visitor_node.arrived.is_connected(_badge_arrival_callback):
			current_visitor_node.arrived.disconnect(_badge_arrival_callback)
		if elevator and elevator.has_method("receive") and floor_code != RuleValidator.DENY_ACTION:
			# Mandado para um andar: anda até o elevador e entra (sem esperar, a fila segue)
			elevator.receive(current_visitor_node)
		else:
			# Negado: volta pelo mesmo caminho por onde chegou
			current_visitor_node.leave_to(spawn_point.global_position)
		current_visitor_node = null
		
	if delay_between_visitors > 0.0:
		await get_tree().create_timer(delay_between_visitors).timeout
	if not _presentation_valid(generation):
		return
	
	# A cada N atendimentos a Marta aparece para ditar uma regra nova
	var rule: MartaRule = _rule_due()
	if rule:
		await _marta_announce_rule(rule)
		if not _presentation_valid(generation):
			return
	else:
		session.finish_interval(visit_id)
	_call_next_visitor()


## Função de falha com transição de tela vermelha lenta e aparição da Marta
func fail() -> void:
	if not _presentation_valid() or session.state != SessionScript.State.FAILED or _failure_presenting:
		return
	_failure_presenting = true
	var generation: int = session.generation
	Audio.play_sfx(Audio.ERRO)
	reception_hud.set_current_visitor(null)
	if elevator_panel:
		elevator_panel.set_panel_locked(true)
		
	if feedback_audio and feedback_audio.playing:
		feedback_audio.stop()
		
	# 1. Espera um momento de choque antes da reação
	await get_tree().create_timer(1.0).timeout
	if not _presentation_valid(generation):
		return
	
	# 2. Cria overlay para avermelhar a tela lentamente
	var red_overlay: ColorRect = ColorRect.new()
	red_overlay.color = Color(0.7, 0.0, 0.0, 0.0)
	red_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	red_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	if ui_canvas_layer:
		ui_canvas_layer.add_child(red_overlay)
	else:
		add_child(red_overlay)
		
	var red_tween: Tween = create_tween()
	red_tween.tween_property(red_overlay, "color:a", 0.15, 3.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	# 3. O visitante que estava no balcão vai embora pela porta (esquerda) enquanto a Marta chega
	if is_instance_valid(current_visitor_node):
		if current_visitor_node.arrived.is_connected(_badge_arrival_callback):
			current_visitor_node.arrived.disconnect(_badge_arrival_callback)
		current_visitor_node.leave_to(spawn_point.global_position)
		current_visitor_node = null
		
	# 4. Marta sai do elevador e assume a posição
	if marta_scene != null:
		var sprite_raiva: Texture2D = preload("res://src/npcs/assets/marta/marta_anger.png") if schedule_config == null or schedule_config.dia_numero == 1 else null
		await _marta_arrive(true, null, sprite_raiva) # troca o sprite somente ao chegar
	if not _presentation_valid(generation):
		return
	var msg_falha: String = schedule_config.mensagem_falha if schedule_config else "Você falhou. Vamos tentar de novo."
	_show_dialogue_via_autoload("Marta", msg_falha, true)
		
	# 5. Tempo total com a tela avermelhada e diálogo antes de reiniciar a cena
	await _wait_dialogue(6.0) # Espaço encerra antes
	if not _presentation_valid(generation):
		return
	_clear_dialogue_via_autoload()
	session.begin_transition()
	get_tree().reload_current_scene()


## Encerramento do dia
func _conclude_day() -> void:
	if not _presentation_valid() or session.state != SessionScript.State.CONCLUDING:
		return
	var generation: int = session.generation
	reception_hud.set_current_visitor(null)
	if elevator_panel:
		elevator_panel.set_panel_locked(true)
		
	var escuro: ColorRect = null
	var suspense: float = schedule_config.suspense_antes_do_fim if schedule_config else 0.0
	var som_escuro: AudioStream = schedule_config.som_no_escuro if schedule_config else null
	if suspense > 0.0:
		escuro = await _apagar_luzes(suspense, som_escuro)
		if not _presentation_valid(generation):
			return

	if marta_scene != null:
		# No fim do dia a Marta pode vir com outro sprite (dia 2: ensanguentada)
		var sprite_fim: Texture2D = schedule_config.sprite_marta_fim if schedule_config else null
		await _marta_arrive(true, sprite_fim) # sai do elevador e vem até a mesa
	if not _presentation_valid(generation):
		return
	if escuro and som_escuro:
		# Ela para e encara em silêncio; a luz volta pouco e vermelha, pulsando enquanto ela fala
		var luz := create_tween()
		luz.tween_property(escuro, "color", Color(0.3, 0.0, 0.0, 0.42), 1.6)			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		luz.tween_callback(func():
			var pulso := create_tween().set_loops()
			pulso.tween_property(escuro, "color:a", 0.3, 1.1).set_trans(Tween.TRANS_SINE)
			pulso.tween_property(escuro, "color:a", 0.42, 1.1).set_trans(Tween.TRANS_SINE)
		)
		await get_tree().create_timer(1.8).timeout
		if not _presentation_valid(generation):
			return
	elif escuro:
		# A luz volta só um pouco enquanto ela fala
		create_tween().tween_property(escuro, "color:a", 0.25, 1.2)
	var msg_fim: String = schedule_config.mensagem_fim if schedule_config else "Expediente encerrado. Você concluiu o dia!"
	_show_dialogue_via_autoload("Marta", msg_fim, true)
		
	print("Dia concluído com sucesso!")

	# Depois do Espaço: próximo dia (a recepção é recarregada com a agenda seguinte) ou, no último
	# dia, a cena final (tela de fim de jogo)
	if not _tem_proximo_dia():
		return
	await _wait_dialogue(0.0)
	if not _presentation_valid(generation):
		return
	_ir_para_proximo_dia()


## Há para onde ir depois deste dia? (próximo dia ou cena final)
func _tem_proximo_dia() -> bool:
	return session.has_next_day()


## Troca para o próximo dia (transição "Dia N") ou, no último dia, para a cena final.
func _ir_para_proximo_dia() -> void:
	if not _tem_proximo_dia() or _saindo:
		return
	_saindo = true
	session.begin_transition()
	if elevator_panel:
		elevator_panel.set_panel_locked(true)
	_clear_dialogue_via_autoload()
	var proximo: DayScheduleConfig = schedule_config.proximo_dia
	var destino: String = scene_file_path
	var titulo: String = ""
	if proximo:
		dia_em_andamento = proximo
		titulo = "Dia %d" % proximo.dia_numero
	else:
		dia_em_andamento = null
		destino = schedule_config.cena_final
	var transicao = get_node_or_null("/root/SceneTransition")
	if transicao:
		transicao.transition_to(destino, titulo)
	else:
		get_tree().change_scene_to_file(destino)


## Hack de teste (TECLA_PULAR_DIA): pula o resto do dia.
func _unhandled_key_input(event: InputEvent) -> void:
	var tecla := event as InputEventKey
	if tecla == null or not tecla.pressed or tecla.echo or tecla.keycode != TECLA_PULAR_DIA:
		return
	var transicao = get_node_or_null("/root/SceneTransition")
	if transicao and transicao.has_method("is_busy") and transicao.is_busy():
		return
	get_viewport().set_input_as_handled()
	_ir_para_proximo_dia()


## Suspense do fim do dia: espera o último visitante sumir no elevador, a música some, as luzes
## piscam e a sala fica escura e em silêncio por "segundos". Com "som", ele toca no escuro (vindo do
## subsolo) com o cenário tremendo. Devolve o escurecimento (continua na tela).
func _apagar_luzes(segundos: float, som: AudioStream = null) -> ColorRect:
	var generation: int = session.generation
	while elevator and elevator.has_method("is_busy") and elevator.is_busy():
		await get_tree().process_frame
		if not _presentation_valid(generation):
			return null
	Audio.fade_out_music(1.2)
	await get_tree().create_timer(1.4 if som else 0.6).timeout
	if not _presentation_valid(generation):
		return null

	var escuro := ColorRect.new()
	escuro.color = Color(0.0, 0.0, 0.02, 0.0)
	escuro.set_anchors_preset(Control.PRESET_FULL_RECT)
	escuro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ui_canvas_layer:
		ui_canvas_layer.add_child(escuro)
	else:
		add_child(escuro)

	# Pisca como lâmpada falhando e apaga
	var pisca := create_tween()
	for alvo in [0.55, 0.1, 0.7, 0.2, 0.75, 0.35]:
		pisca.tween_property(escuro, "color:a", alvo, 0.07)
		pisca.tween_interval(randf_range(0.05, 0.2))
	pisca.tween_property(escuro, "color:a", 0.9 if som else 0.7, 0.6)
	await pisca.finished
	if not _presentation_valid(generation):
		return null

	if som:
		await get_tree().create_timer(1.0).timeout
		if not _presentation_valid(generation):
			return null
		var duracao: float = maxf(som.get_length(), 0.5)
		Audio.play_sfx(som)
		_tremer(duracao, 3.0)
		# Um vermelho fraco no escuro enquanto o som vem lá de baixo
		var brilho := create_tween()
		brilho.tween_property(escuro, "color", Color(0.18, 0.0, 0.0, 0.92), duracao * 0.3)
		brilho.tween_property(escuro, "color", Color(0.0, 0.0, 0.02, 0.9), duracao * 0.7)
		await get_tree().create_timer(duracao).timeout
		if not _presentation_valid(generation):
			return null
	await get_tree().create_timer(segundos).timeout
	return escuro


## Treme o cenário (a HUD fica parada) por "segundos", com a força diminuindo até parar.
func _tremer(segundos: float, forca: float) -> void:
	var origem: Vector2 = position
	var passos: int = maxi(1, int(segundos / 0.05))
	var tween := create_tween()
	for i in passos:
		var f: float = forca * (1.0 - float(i) / passos)
		tween.tween_property(self, "position", origem + Vector2(randf_range(-f, f), randf_range(-f, f)), 0.05)
	tween.tween_property(self, "position", origem, 0.05)


func _update_badge_visitor(visit_id: String) -> void:
	if not _presentation_valid() or visit_id != session.current_visit_id \
			or session.state not in [SessionScript.State.ARRIVING, SessionScript.State.SERVING] \
			or not is_instance_valid(current_visitor_node) or current_entry.is_empty():
		return
	var data: VisitorData = current_entry["visitor"]
	reception_hud.set_current_visitor(current_visitor_node, current_entry.get("nome", data.nome), current_entry.get("cracha", {}))


func _on_badge_toggled(is_open: bool) -> void:
	if is_open:
		# Inclui os 0,15 s da animação de confirmação já iniciada no painel.
		if not _presentation_valid() or session.state != SessionScript.State.SERVING or not elevator_panel or elevator_panel.locked:
			reception_hud.badge_details.close()
			return
		_badge_locked_panel = true
		elevator_panel.set_panel_locked(true)
	elif _badge_locked_panel:
		_badge_locked_panel = false
		if _presentation_valid() and elevator_panel and session.state == SessionScript.State.SERVING \
				and is_instance_valid(current_visitor_node) and not current_visitor_node.is_moving:
			elevator_panel.set_panel_locked(false)


## Movimentação de atores auxiliares (Marta) com interpolação de escala
func _move_actor(actor: Node2D, target_pos: Vector2, on_finished: Callable = Callable()) -> void:
	if actor.has_method("move_to_slot"):
		actor.call("move_to_slot", target_pos, on_finished, true)
	else:
		var tween: Tween = create_tween().set_parallel(true)
		tween.tween_property(actor, "global_position", target_pos, 1.2)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(actor, "scale", marta_focus_scale, 1.2)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if on_finished.is_valid():
			tween.chain().tween_callback(on_finished)


func _leave_actor(actor: Node2D, target_pos: Vector2, on_finished: Callable = Callable()) -> void:
	if actor.has_method("leave_to"):
		actor.call("leave_to", target_pos)
		if on_finished.is_valid():
			get_tree().create_timer(1.2).timeout.connect(on_finished)
	else:
		var tween: Tween = create_tween().set_parallel(true)
		tween.tween_property(actor, "global_position", target_pos, 1.2)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(actor, "scale", marta_start_scale, 1.2)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.chain().tween_callback(func():
			actor.queue_free()
			if on_finished.is_valid():
				on_finished.call()
		)


## skippable: mostra "[Espaço] acelerar" e deixa o jogador apressar a fala (usado pela Marta).
func _show_dialogue_via_autoload(speaker_name: String, speech_text: String, skippable: bool = false) -> void:
	if not _presentation_valid():
		return
	var dialogue_singleton = get_node_or_null("/root/Dialogue")
	if dialogue_singleton == null:
		return
	
	if "visible" in dialogue_singleton:
		dialogue_singleton.visible = true
		
	if dialogue_singleton.has_method("display_dialogue"):
		dialogue_singleton.call("display_dialogue", speaker_name, speech_text, skippable)
	elif dialogue_singleton.has_method("start_dialogue"):
		dialogue_singleton.call("start_dialogue", speech_text)
	elif dialogue_singleton.has_method("show_dialogue"):
		dialogue_singleton.call("show_dialogue", speaker_name, speech_text)
	elif dialogue_singleton.has_method("set_dialogue"):
		dialogue_singleton.call("set_dialogue", speech_text)
	else:
		for child in dialogue_singleton.find_children("*", "Label", true, false):
			if child is Label:
				child.text = speech_text
				child.visible = true
				break
		for child in dialogue_singleton.find_children("*", "RichTextLabel", true, false):
			if child is RichTextLabel:
				child.text = speech_text
				child.visible = true
				break


func _clear_dialogue_via_autoload() -> void:
	var dialogue_singleton = get_node_or_null("/root/Dialogue")
	if dialogue_singleton == null:
		return
		
	if dialogue_singleton.has_method("clear_dialogue"):
		dialogue_singleton.call("clear_dialogue")
	elif dialogue_singleton.has_method("hide_dialogue"):
		dialogue_singleton.call("hide_dialogue")
	elif "visible" in dialogue_singleton:
		dialogue_singleton.visible = false


## Adiciona um ator (visitante/Marta) dentro da janela recortada, ou na raiz se não houver.
func _add_actor(actor: Node) -> void:
	if actors_root:
		actors_root.add_child(actor)
	else:
		add_child(actor)


## Espera a fala acelerável: termina em "seconds" ou quando o jogador aperta Espaço.
## seconds <= 0: espera só o jogador.
func _wait_dialogue(seconds: float) -> void:
	var dialogue_singleton = get_node_or_null("/root/Dialogue")
	if dialogue_singleton and dialogue_singleton.has_method("wait_for_advance"):
		await dialogue_singleton.wait_for_advance(seconds)
	else:
		# Sem a caixa de fala não há como apertar Espaço: usa um tempo fixo
		if is_inside_tree():
			await get_tree().create_timer(seconds if seconds > 0.0 else 10.0).timeout


## Cria a Marta dentro da janela. Ela usa o script do visitante, que muda de escala sozinho
## entre fila e balcão; aqui a escala fica fixa em marta_focus_scale do começo ao fim.
func _spawn_marta(at_position: Vector2, sprite: Texture2D = null, arrival_sprite: Texture2D = null) -> Node2D:
	var marta: Node2D = marta_scene.instantiate() as Node2D
	if "queue_scale" in marta:
		marta.queue_scale = marta_focus_scale
		marta.desk_scale = marta_focus_scale
	# Sprite diferente do padrão (mesmo tamanho), ex.: fim do dia 2
	var sprite_node := marta.get_node_or_null("Sprite2D") as Sprite2D
	if sprite and sprite_node:
		sprite_node.texture = sprite
	if arrival_sprite and sprite_node:
		marta.arrived.connect(func(): sprite_node.texture = arrival_sprite, CONNECT_ONE_SHOT)
	_add_actor(marta)
	marta.global_position = at_position
	marta.scale = marta_focus_scale
	return marta


func _marta_spawn_pos() -> Vector2:
	return (marta_spawn_point if marta_spawn_point else spawn_point).global_position


func _marta_exit_pos() -> Vector2:
	return (marta_exit_point if marta_exit_point else exit_point).global_position


## Próxima regra da Marta, se já for a vez dela (a cada intervalo_regras atendimentos).
## Não aparece depois do último visitante: aí quem fala é o encerramento do dia.
func _rule_due() -> MartaRule:
	if not _presentation_valid() or marta_scene == null:
		return null
	return session.take_due_rule(session.current_visit_id)


## A Marta entra, dita a regra (Espaço continua), a regra é anotada na prancheta e ela sai.
func _marta_announce_rule(rule: MartaRule) -> void:
	var generation: int = session.generation
	await _marta_arrive(true)
	if not _presentation_valid(generation):
		return

	_show_dialogue_via_autoload("Marta", rule.fala, true)
	await _wait_dialogue(0.0)
	if not _presentation_valid(generation):
		return
	_clear_dialogue_via_autoload()

	if not session.activate_pending_rule(generation, rule):
		return
	var rules_board: Control = reception_hud.get_node_or_null("RulesBoard")
	if rules_board and rules_board.has_method("add_rule"):
		rules_board.add_rule(rule.texto_prancheta if not rule.texto_prancheta.is_empty() else rule.fala)
		_flash_rules_board(rules_board)

	await _marta_leave()
	if not _presentation_valid(generation):
		return
	if delay_between_visitors > 0.0:
		await get_tree().create_timer(delay_between_visitors).timeout
	if _presentation_valid(generation):
		session.finish_rule(generation, rule)


## Mostra a prancheta aberta por um instante para o jogador ver a regra anotada.
func _flash_rules_board(rules_board: Control) -> void:
	var generation: int = session.generation
	if rules_board.is_open:
		return
	rules_board.open()
	await get_tree().create_timer(1.8).timeout
	if _presentation_valid(generation) and is_instance_valid(rules_board) and rules_board.is_inside_tree():
		rules_board.close()


## Chama uma função que recebe um callback de "terminou" e espera ele ser chamado.
func _await_callback(starter: Callable) -> void:
	var generation: int = session.generation
	var finished: Array[bool] = [false]
	starter.call(func(): finished[0] = true)
	while not finished[0] and _presentation_valid(generation):
		await get_tree().process_frame


## A Marta chega até a mesa: pela esquerda (from_elevator = false) ou saindo do elevador.
func _marta_arrive(from_elevator: bool, sprite: Texture2D = null, arrival_sprite: Texture2D = null) -> void:
	if not _presentation_valid():
		return
	var target_pos: Vector2 = marta_point.global_position if marta_point else desk_point.global_position
	if from_elevator and elevator and elevator.has_method("release"):
		marta_instance = _spawn_marta(elevator.door_position(), sprite, arrival_sprite)
		await elevator.release(marta_instance, target_pos, true)
	else:
		marta_instance = _spawn_marta(_marta_spawn_pos(), sprite, arrival_sprite)
		await _await_callback(func(done: Callable): _move_actor(marta_instance, target_pos, done))


## A Marta vai embora entrando no elevador (sem elevador na cena, sai pela esquerda).
func _marta_leave() -> void:
	var generation: int = session.generation
	if not _presentation_valid(generation) or not is_instance_valid(marta_instance):
		return
	if elevator and elevator.has_method("receive"):
		await elevator.receive(marta_instance)
	else:
		await _await_callback(func(done: Callable): _leave_actor(marta_instance, _marta_exit_pos(), done))
	if _presentation_valid(generation):
		marta_instance = null
