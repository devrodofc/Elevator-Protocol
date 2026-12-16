extends SceneTree
## Configurações do menu: escala de Geral/SFX (36J), dicas (36K) e limite fixo de FPS (36L).

const PANELS := "res://src/ui/menus/scenes/menu_urban_panels.tscn"
const THEME := "res://src/ui/menus/assets/menu_urban_interface.tres"

var _prefs: RefCounted
var _audio: Node
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path() or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	_prefs = load("res://src/ui/menus/scripts/menu_urban_preferences.gd").new()
	if FileAccess.file_exists(_prefs.PATH) or FileAccess.file_exists(_prefs.BACKUP):
		printerr("Use um diretório de QA vazio.")
		quit(2)
		return
	_audio = root.get_node("Audio")
	_test_scale()
	_check(await _test_migration(), "cenário de migração completou")
	_check(await _test_fps(), "cenário de FPS completou")
	_check(await _test_panel(), "cenário do painel completou")
	print("MENU_SETTINGS_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _gain(bus: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


func _test_scale() -> void:
	for bus: StringName in [&"Master", &"SFX"]:
		var index := AudioServer.get_bus_index(bus)
		_check(is_equal_approx(_gain(bus), 1.0), "%s: instalação nova tem ganho 1,0" % bus)
		_check(is_equal_approx(_prefs.read_audio()[bus], 50.0), "%s: instalação nova = 50%%" % bus)
		for case: Vector2 in [Vector2(50, 1.0), Vector2(100, 2.0), Vector2(25, 0.5)]:
			_prefs.apply_bus_volume(bus, case.x)
			_check(is_equal_approx(_gain(bus), case.y), "%s: %d%% => %.1f" % [bus, case.x, case.y])
			_check(not AudioServer.is_bus_mute(index), "%s: audível em %d%%" % [bus, case.x])
			_check(is_equal_approx(_prefs.read_audio()[bus], case.x), "%s: leitura inversa" % bus)
		_prefs.apply_bus_volume(bus, 0.0)
		_check(AudioServer.is_bus_mute(index), "%s: 0%% é mudo" % bus)
		_check(_prefs.read_audio()[bus] == 0.0, "%s: mudo lê 0%%" % bus)
	_prefs.apply_bus_volume(&"Music", 100.0)
	_check(is_equal_approx(_gain(&"Music"), 1.0), "Música: 100% continua em ganho 1,0")
	_prefs.apply_bus_volume(&"Music", 50.0)
	_check(is_equal_approx(_gain(&"Music"), 0.5), "Música: 50% continua em ganho 0,5")

	var limiter := AudioServer.get_bus_effect(0, 0) as AudioEffectHardLimiter
	_check(limiter != null and AudioServer.is_bus_effect_enabled(0, 0), "limitador no Master")
	if limiter:
		for percent: float in [50.0, 75.0, 100.0]:
			_prefs.apply_bus_volume(&"Master", percent)
			_check(absf(limiter.ceiling_db + linear_to_db(_gain(&"Master")) + 0.5) < 0.01,
				"teto de saída -0,5 dB com Geral em %d%%" % percent)

	for path in ["options", "options_pause"]:
		var screen: Node = load("res://src/ui/menus/scenes/%s.tscn" % path).instantiate()
		_prefs.apply_audio(_prefs.defaults_audio())
		root.add_child(screen)
		_check(screen.master_slider.value == 50 and screen.sfx_slider.value == 50,
			path + ": sliders mostram 50%")
		screen.master_slider.value = 100
		screen.sfx_slider.value = 100
		_check(is_equal_approx(_gain(&"Master"), 2.0) and is_equal_approx(_gain(&"SFX"), 2.0),
			path + ": sliders usam a mesma escala")
		screen.free()


func _write_old(master: float, sfx: float) -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", 1)
	config.set_value("audio", "Master", master)
	config.set_value("audio", "Music", 80.0)
	config.set_value("audio", "SFX", sfx)
	_check(config.save(_prefs.PATH) == OK, "prepara arquivo antigo")


func _test_migration() -> bool:
	# No arquivo os valores são percentuais: antigo 1.0 = 100, antigo 0.5 = 50.
	for case: Array in [[100.0, 50.0, 1.0, 0.5], [50.0, 100.0, 0.5, 1.0]]:
		_write_old(case[0], case[1])
		var before := FileAccess.get_file_as_bytes(_prefs.PATH)
		for pass_number in 2:
			await _prefs.restore(self)
			_check(is_equal_approx(_gain(&"Master"), case[2]), "Geral antigo soa igual")
			_check(is_equal_approx(_gain(&"SFX"), case[3]), "SFX antigo soa igual")
			_check(is_equal_approx(_gain(&"Music"), 0.8), "Música antiga não é migrada")
		_check(FileAccess.get_file_as_bytes(_prefs.PATH) == before, "restaurar é uma leitura")
		for pass_number in 2:
			_check(_prefs.save() == OK, "salva migrado")
			var saved := ConfigFile.new()
			saved.load(_prefs.PATH)
			_check(saved.get_value("audio", "gain_version", 0) == 2, "grava a chave de versão")
			_check(is_equal_approx(saved.get_value("audio", "Master"), case[0] / 2.0),
				"Geral salvo = antigo / 2 (idempotente)")
			_check(is_equal_approx(saved.get_value("audio", "SFX"), case[1] / 2.0),
				"SFX salvo = antigo / 2 (idempotente)")
			await _prefs.restore(self)
			_check(is_equal_approx(_gain(&"Master"), case[2]), "reler o migrado não divide de novo")

	var partial := ConfigFile.new()
	partial.set_value("meta", "version", 1)
	partial.set_value("audio", "Music", 30.0)
	partial.save(_prefs.PATH)
	await _prefs.restore(self)
	_check(is_equal_approx(_gain(&"Master"), 1.0) and is_equal_approx(_gain(&"SFX"), 1.0),
		"chave ausente usa o padrão novo sem dividir")
	return true


func _test_fps() -> bool:
	_check(ProjectSettings.get_setting("application/run/max_fps") == 0, "padrão do projeto é 0")
	_check(_prefs.MAX_FPS == 0, "valor fixo = padrão anterior")
	_check(not _prefs.defaults_video().has("fps") and not _prefs.read_video().has("fps"),
		"fps saiu do estado de vídeo")
	var config := ConfigFile.new()
	config.set_value("meta", "version", 1)
	config.set_value("video", "fps", 30)
	config.save(_prefs.PATH)
	Engine.max_fps = 144
	await _prefs.restore(self)
	_check(Engine.max_fps == 0, "valor salvo antigo não é aplicado")
	Engine.max_fps = 144
	_check(await _prefs.apply_video(self, _prefs.read_video()), "Aplicar vídeo funciona")
	_check(Engine.max_fps == 0, "Aplicar mantém o limite fixo")
	_check(_prefs.save(_prefs.read_video()) == OK, "salva vídeo")
	config.clear()
	config.load(_prefs.PATH)
	_check(not config.has_section_key("video", "fps"), "a gravação remove a chave antiga")
	return true


func _test_panel() -> bool:
	var panel: Control = load(PANELS).instantiate()
	panel.theme = load(THEME)
	root.add_child(panel)
	await process_frame
	panel.open_settings()
	_check(not panel._video_rows.has_node("FPS"), "Vídeo não tem o controle de FPS")
	for label: Label in panel.find_children("*", "Label", true, false):
		_check(not label.text.contains("FPS"), "nenhum rótulo cita FPS")

	var tooltips: Control = panel.get_node("Tooltips")
	var screen: Rect2 = panel.get_viewport_rect()
	var tabs: TabContainer = panel._tabs
	var counted := 0
	var titles: Array[String] = []
	for tab in tabs.get_tab_count():
		tabs.current_tab = tab
		titles.append(str(tabs.get_tab_control(tab).name))
		var effect_pages := [false, true] if titles[-1] == "Gráficos" else [false]
		for effects: bool in effect_pages:
			panel._show_effects_page(effects, false)
			for frame in 20:
				await process_frame
			for control: Control in tabs.get_tab_control(tab).find_children("*", "Control", true, false):
				_check(control.tooltip_text.is_empty(), "sem dica nativa: " + str(control.get_path()))
				if not control.has_meta(tooltips.META) or not control.is_visible_in_tree():
					continue
				counted += 1
				tooltips.show_for(control)
				var hint: Rect2 = tooltips.box.get_global_rect()
				var target := control.get_global_rect()
				var id := "%s/%s/%s %s %s" % [titles[-1], control.get_parent().name, control.name, target, hint]
				_check(tooltips.box.visible, "visível: " + id)
				_check(hint.size.x <= screen.size.x * 0.3, "largura máxima: " + id)
				_check(not hint.intersects(target), "não cobre o controle: " + id)
				_check(screen.encloses(hint), "dentro da tela: " + id)
				_check(is_equal_approx(hint.position.y, floorf(target.end.y + 3.0)), "abaixo: " + id)
				var label: Label = tooltips.box.get_child(0)
				_check(label.autowrap_mode != TextServer.AUTOWRAP_OFF, "quebra de linha: " + id)
				_check(label.get_theme_font_size("font_size") <= 8, "fonte 8, rótulos 11: " + id)
				_check(label.get_line_count() == label.get_visible_line_count()
					and hint.encloses(label.get_global_rect()), "texto inteiro na caixa: " + id)
				tooltips.dismiss()
	_check(titles == ["Áudio", "Vídeo", "Gráficos", "Teclado", "Controles"], "cinco abas percorridas")
	_check(counted == 11, "as 11 dicas autoradas foram medidas (%d)" % counted)

	# Sem espaço abaixo, a dica sobe.
	var low := Rect2(600, 335, 38, 20)
	var size := Vector2(190, 40)
	var placed := Rect2(tooltips.place(low, size, screen), size)
	_check(placed.end.y <= low.position.y and screen.encloses(placed), "acima quando não cabe abaixo")
	panel.free()
	return true


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
