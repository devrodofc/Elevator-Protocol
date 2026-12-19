extends CanvasLayer
## The paper textures stay on their models throughout a consultation.
signal changed(opened: bool)

const Models = preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const Picker = preload("res://src/gameplay/reception_25d/scripts/desk_picker.gd")
const PhoneRule = preload("res://src/gameplay/scripts/phone_rule.gd")
const DIRECTORY = preload("res://src/gameplay/resources/company_directory.tres")
const FONT_BOLD = preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const INK := Color("302720")
const PAPER := Color("e8d8b8")
const BOARD_REST_COLOR := Color("#FFF0BD")

var kind := ""
var picker: Picker
var left_page: RichTextLabel
var right_page: RichTextLabel
var floors: RichTextLabel
var book: Node3D
var clipboard: Node3D:
	set(value):
		clipboard = value
		_clipboard_rest_pose = value.transform
var hinge: Node3D
var close_mark: Label
var clipboard_close: Label
var hinge_seconds := 0.30
var travel_seconds := 0.38
var return_seconds := 0.30
var book_offset := Vector3(0, 0, -0.78)
var clipboard_offset := Vector3(0, 0, -0.67)
var _clipboard_rest_pose: Transform3D
var _motion: Tween
var _opening: Tween
var _returning: Node3D
var _hovered := false
var _pointer_position := Vector2.ZERO
var _consume_release := false


func _ready() -> void:
	layer = 20
	left_page = _paper(Vector2i(450, 700), 29, 60)
	right_page = _paper(Vector2i(450, 700), 29, 60)
	left_page.scroll_active = true
	floors = _paper(Vector2i(640, 846), 32, 72, BOARD_REST_COLOR)
	floors.add_theme_color_override("default_color", Color.BLACK)
	var entries := PackedStringArray()
	var companies := DIRECTORY.empresas.duplicate()
	companies.sort_custom(func(a: CompanyData, b: CompanyData) -> bool: return a.andar > b.andar)
	for company: CompanyData in companies:
		match company.andar:
			-1:
				entries.append(company.andar_texto())
			1:
				entries.append(tr("%s — Refeitório") % company.andar_texto())
			_:
				entries.append("%s — %s" % [company.andar_texto(), tr(company.setor)])
	floors.text = "[center][font_size=48][b]%s[/b][/font_size][/center]\n\n" % tr("ANDARES")
	floors.text += "[b]" + "\n[font_size=16]\n[/font_size]".join(entries) + "[/b]"
	floors.scroll_active = false
	clipboard_close = Label.new()
	clipboard_close.text = "X"
	clipboard_close.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clipboard_close.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clipboard_close.add_theme_font_override("font", FONT_BOLD)
	clipboard_close.add_theme_font_size_override("font_size", 34)
	clipboard_close.add_theme_color_override("font_color", Color.BLACK)
	floors.get_parent().add_child(clipboard_close)
	clipboard_close.position = Vector2(564, 22)
	clipboard_close.size = Vector2(56, 56)
	clipboard_close.hide()
	close_mark = Label.new()
	close_mark.text = "X"
	close_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	close_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_mark.add_theme_font_override("font", FONT_BOLD)
	close_mark.add_theme_font_size_override("font_size", 32)
	close_mark.add_theme_color_override("font_color", Color.BLACK)
	right_page.get_parent().add_child(close_mark)
	close_mark.position = Vector2(380, 10)
	close_mark.size = Vector2(50, 50)
	close_mark.hide()
	set_process(false)


func _paper(resolution: Vector2i, font_size: int, top: int, color: Color = PAPER) -> RichTextLabel:
	var page := SubViewport.new()
	page.disable_3d = true
	page.size = resolution
	page.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(page)
	var sheet := ColorRect.new()
	sheet.color = color
	page.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.add_theme_color_override("default_color", INK)
	text.add_theme_font_override("normal_font", Models.FONT)
	text.add_theme_font_override("bold_font", FONT_BOLD)
	text.add_theme_font_size_override("normal_font_size", font_size)
	text.add_theme_font_size_override("bold_font_size", font_size)
	sheet.add_child(text)
	text.position = Vector2(20, top)
	text.size = Vector2(resolution) - Vector2(40, top + 18)
	return text


func update_book(active_rules: Array[MartaRule], visitor: String, day := 1) -> void:
	var permanent := PackedStringArray()
	var temporary := PackedStringArray()
	var names := PackedStringArray()
	for rule in active_rules:
		if rule is PhoneRule:
			if rule.modo == PhoneRule.Modo.CONVIDADO and not names.has(rule.nome):
				names.append(rule.nome)
			elif rule.modo == PhoneRule.Modo.GUARDA and not rule.texto_prancheta.is_empty():
				permanent.append(rule.texto_prancheta)
		elif not rule.texto_prancheta.is_empty():
			temporary.append(rule.texto_prancheta)
	var rules := tr("[b]Regras permanentes[/b]\n%s\n\n[b]Regras temporárias[/b]\n%s")
	var guests := tr("[b]Visitantes[/b]\n%s\n\n[b]Autorizações de Godofredo[/b]\n%s")
	if day == 4:
		guests = tr("[b]Visitantes[/b]\n%s\n\n[b]Autorizações de Marta[/b]\n%s")
	var permanent_text := _list(permanent, tr("Nenhuma instrução registrada."))
	var temporary_text := _list(temporary, tr("Nenhuma regra extra."))
	var visitor_text := (
		_escape(visitor) if not visitor.is_empty() else tr("Nenhum visitante no balcão.")
	)
	var names_text := _list(names, tr("Nenhuma autorização registrada."))
	_write(left_page, rules % [permanent_text, temporary_text])
	_write(right_page, guests % [visitor_text, names_text])


func _list(lines: PackedStringArray, empty: String) -> String:
	var bullets := PackedStringArray()
	for line in lines:
		bullets.append("• " + _escape(tr(line)))
	return "\n\n".join(bullets) if not bullets.is_empty() else empty


func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


func _write(page: RichTextLabel, text: String) -> void:
	if page.text != text:
		page.text = text
		_refresh(page)


func _refresh(page: RichTextLabel) -> void:
	# On scene exit the pages are already outside the tree (no viewport): nothing to redraw.
	var viewport := page.get_viewport() as SubViewport
	if viewport and viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_book_hover(value: bool) -> void:
	_hovered = value
	_set_hinge()


func _set_hinge() -> void:
	if not is_inside_tree() or not is_instance_valid(hinge):
		return
	var angle := 0.0 if _hovered or kind == "book" or _returning == book else -PI
	if _opening:
		_opening.kill()
	_opening = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_opening.tween_property(hinge, "rotation:z", angle, hinge_seconds)


func open(which: String) -> bool:
	if not kind.is_empty() or which not in ["book", "clipboard"]:
		return false
	var model := book if which == "book" else clipboard
	if _returning:
		_motion.kill()
		if _returning != model:
			_reset_pose(_returning)
		_returning = null
	kind = which
	_play(&"A05_ABRIR" if which == "book" else &"A04_PEGAR")
	if which == "book":
		# The rules label reflows and redraws after input. Keep the paper texture live during inspection.
		var rules_view := left_page.get_viewport() as SubViewport
		rules_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		left_page.get_v_scroll_bar().value = 0
	changed.emit(true)
	_set_hinge()
	var camera := picker.camera
	var dimensions := _dimensions()
	var half_height := tan(deg_to_rad(camera.fov * 0.5))
	var half_width := half_height
	var viewport := Vector2(picker.room_viewport.size)
	if camera.keep_aspect == Camera3D.KEEP_HEIGHT:
		half_width *= viewport.aspect()
	else:
		half_height /= viewport.aspect()
	var offset := book_offset if model == book else clipboard_offset
	var width_depth := (dimensions.x * 0.5 + absf(offset.x) + 0.04) / half_width
	var height_depth := (dimensions.y * 0.5 + absf(offset.y) + 0.04) / half_height
	offset.z = minf(offset.z, -maxf(width_depth, height_depth))
	var pose := camera.get_camera_transform() * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), offset)
	var parent := model.get_parent() as Node3D
	_move(model, parent.global_transform.affine_inverse() * pose, travel_seconds)
	_pointer_position = get_viewport().get_mouse_position()
	set_process(true)
	_layout_close()
	return true


func close(immediate: bool = false) -> void:
	if kind.is_empty():
		return
	var model := book if kind == "book" else clipboard
	if kind == "book":
		var rules_view := left_page.get_viewport() as SubViewport
		if rules_view:
			rules_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	kind = ""
	if close_mark.visible:
		close_mark.hide()
		_refresh(right_page)
	if clipboard_close.visible:
		clipboard_close.hide()
		_refresh(floors)
	set_process(false)
	if immediate:
		if _motion:
			_motion.kill()
		_reset_pose(model)
	else:
		# Só o retorno animado soa; o imediato é cancelamento (troca de dia, reinício).
		_play(&"A05_FECHAR" if model == book else &"A04_DEVOLVER")
		_returning = model
		var rest := _clipboard_rest_pose if model == clipboard else Transform3D.IDENTITY
		_move(model, rest, return_seconds)
		_motion.tween_callback(_finish_return)
	_set_hinge()
	changed.emit(false)


## A04 prancheta / A05 livro de regras, quando o modelo começa a se mover.
func _play(id: StringName) -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_id(id)


func _finish_return() -> void:
	_returning = null
	_set_hinge()


func _move(model: Node3D, target: Transform3D, seconds: float) -> void:
	if _motion:
		_motion.kill()
	_motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(model, "transform", target, seconds)


func _reset_pose(model: Node3D) -> void:
	model.transform = _clipboard_rest_pose if model == clipboard else Transform3D.IDENTITY


func _dimensions() -> Vector2:
	return Models.BOOK_SIZE if kind == "book" else Models.BOARD_SIZE


func _layout_close() -> void:
	var label := clipboard_close if kind == "clipboard" else close_mark
	var color := Color("#FFD700") if _close_hit(_pointer_position) else Color.BLACK
	if not label.visible or color != label.get_theme_color("font_color"):
		label.show()
		label.add_theme_color_override("font_color", color)
		_refresh(floors if kind == "clipboard" else right_page)


func _process(_delta: float) -> void:
	_layout_close()


func _close_hit(point: Vector2) -> bool:
	var is_board := kind == "clipboard"
	var model := clipboard if is_board else book
	var center := Models.BOARD_PAPER_CENTER if is_board else Models.BOOK_RIGHT_PAGE_CENTER
	var size := Models.BOARD_PAPER_SIZE if is_board else Models.BOOK_PAGE_SIZE
	var label := clipboard_close if is_board else close_mark
	var hit: Variant = _model_hit(model, point, center.y)
	if hit == null:
		return false
	var local: Vector3 = hit - center
	var uv := Vector2(local.x, local.z) / size + Vector2(0.5, 0.5)
	var page := label.get_viewport() as SubViewport
	return label.get_rect().has_point(uv * Vector2(page.size))


func _paper_hit(point: Vector2) -> Variant:
	var model := book if kind == "book" else clipboard
	var height := 0.04 if kind == "book" else Models.BOARD_PAPER_CENTER.y
	var hit: Variant = _model_hit(model, point, height)
	if hit != null and Rect2(-_dimensions() * 0.5, _dimensions()).has_point(Vector2(hit.x, hit.z)):
		return hit
	return null


func _model_hit(model: Node3D, point: Vector2, height: float) -> Variant:
	var camera := picker.camera
	var local := picker.viewport_position(point)
	var origin := model.to_local(camera.project_ray_origin(local))
	var tip := model.to_local(camera.project_ray_origin(local) + camera.project_ray_normal(local))
	return Plane(Vector3.UP, height).intersects_ray(origin, tip - origin)


func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and not click.pressed and _consume_release:
		_consume_release = false
		get_viewport().set_input_as_handled()
		return
	if kind.is_empty():
		return
	if event is InputEventMouseMotion:
		_pointer_position = event.position
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			close()
	elif event is InputEventJoypadButton and event.is_action_pressed("ui_cancel"):
		# Controle: B fecha como o Esc (o A segue para o clique do ponteiro, em GamepadSupport).
		get_viewport().set_input_as_handled()
		close()
	elif click:
		get_viewport().set_input_as_handled()
		if not click.pressed:
			return
		var hit: Variant = _paper_hit(click.position)
		if click.button_index == MOUSE_BUTTON_LEFT:
			if _close_hit(click.position) or hit == null:
				_consume_release = true
				close()
		elif kind == "book" and hit != null:
			if click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var page := left_page if hit.x < 0.0 else right_page
				var amount := -85 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 85
				page.get_v_scroll_bar().value += amount * (click.factor if click.factor > 0.0 else 1.0)
				_refresh(page)
