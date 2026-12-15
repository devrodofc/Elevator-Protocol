extends RefCounted
## Mesa do prólogo idêntica à do tutorial, SEM editar a recepção: lê os transforms aprovados de
## `tutorial_3d.tscn` (que herda `reception_3d.tscn`) e chama os mesmos construtores do jogo:
## `desk_models.gd` (livro e prancheta), `desk_modal.gd` (as páginas), `desk_service.gd: _build_panel`,
## `desk_devices.gd: build` (telefone e alarme) e `desk_dressing.gd` (balcão, abajur e monitor).
## Os scripts que usam autoloads (Audio, SceneTransition) entram por load() em tempo de execução:
## em scripts `-s` o parse antes dos autoloads falharia (docs/technical/TESTING.md).

const Models = preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const Dressing = preload("res://src/gameplay/reception_25d/scripts/desk_dressing.gd")
const TUTORIAL_SCENE := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const MODAL_SCRIPT := "res://src/gameplay/reception_25d/scripts/desk_modal.gd"
const SERVICE_SCRIPT := "res://src/gameplay/reception_25d/scripts/desk_service.gd"
const DEVICES_SCRIPT := "res://src/gameplay/reception_25d/scripts/desk_devices.gd"
const ANCHORS_PATH := "RoomViewport/Room/ReceptionDesk/ServiceObjects"
const REST_NAMES: Array[String] = [
	"BookRest", "ClipboardRest", "PanelRest", "MonitorRest", "PhoneRest", "AlarmRest",
]


## Transforms dos suportes da mesa no tutorial, por nome. Só leitura.
static func approved_transforms() -> Dictionary:
	var tutorial: Node = (load(TUTORIAL_SCENE) as PackedScene).instantiate()
	var anchors := tutorial.get_node(ANCHORS_PATH)
	var result := {}
	for rest_name in REST_NAMES:
		result[rest_name] = (anchors.get_node(rest_name) as Node3D).transform
	tutorial.free()
	return result


## Monta a mesa. `owner` precisa estar na árvore (guarda o Modal, que cria as páginas).
## Devolve {book, clipboard, helpers} (helpers: nós a liberar na saída).
static func build(room: Node3D, owner: Node) -> Dictionary:
	var anchors: Node3D = room.get_node("ReceptionDesk/ServiceObjects")
	var transforms := approved_transforms()
	for rest_name in REST_NAMES:
		(anchors.get_node(rest_name) as Node3D).transform = transforms[rest_name]

	var dressing := Dressing.new()
	dressing._dress_counter(room)
	dressing._build_lamp(room)
	dressing._build_monitor(room)
	dressing.set_monitor("08:00")
	dressing.free()

	var modal: Node = (load(MODAL_SCRIPT) as GDScript).new()
	owner.add_child(modal)  # o _ready cria as páginas (SubViewports) e a lista de andares
	var book := Models.book_at(anchors.get_node("BookRest"), modal.left_page, modal.right_page)
	var clipboard := Models.clipboard_at(anchors.get_node("ClipboardRest"), modal.floors)
	# Painel: mesmas teclas, só ilustrativo (Marta presente: teclas indisponíveis).
	var service: Node = (load(SERVICE_SCRIPT) as GDScript).new()
	service._build_panel(anchors.get_node("PanelRest"))
	service._paint_panel()
	service.status.hide()
	var devices: Node = (load(DEVICES_SCRIPT) as GDScript).new()
	devices.build(room)
	return {"book": book, "clipboard": clipboard, "helpers": [service, devices, modal]}
