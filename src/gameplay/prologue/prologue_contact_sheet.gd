extends SceneTree
## Ferramenta de conferência visual (não é teste): renderiza vários ângulos do prólogo numa imagem.
## Precisa de janela (sem --headless):
## godot --path . -s res://src/gameplay/prologue/prologue_contact_sheet.gd -- <saida.png>

const Pro = preload("res://src/gameplay/prologue/prologue.gd")
const CELL := Vector2i(480, 270)

var _shots: Array[Dictionary] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://prologue_contact_sheet.png"
	_run(out)


func _run(out: String) -> void:
	var node: Node = (load("res://src/gameplay/prologue/prologue.tscn") as PackedScene).instantiate()
	node.auto_start = false
	root.add_child(node)
	await process_frame
	node.get_node("Overlay/Black").color.a = 0.0
	var walk = node.walk
	var de: float = walk.t_e - walk.t_d
	var plan: Array[Dictionary] = [
		{"t": 14.0, "phone": 1.0, "label": "rua com celular"},
		{"t": walk.t_phone_away + 2.0, "phone": 0.0, "label": "predio aparece"},
		{"t": walk.t_a, "phone": 0.0, "label": "fim de A: fachada"},
		{"t": walk.t_b, "phone": 0.0, "label": "diante da porta"},
		{"t": walk.t_b + 1.4, "phone": 0.0, "label": "porta aberta"},
		{"t": walk.t_b + 2.3, "phone": 0.0, "label": "soleira e escada"},
		{"t": walk.t_c, "phone": 0.0, "label": "pe da escada: saguao vazio"},
		{"t": walk.t_d, "phone": 0.0, "label": "olha o balcao"},
		{"t": walk.t_d + de * 0.55, "phone": 0.0, "label": "olha os elevadores"},
		{"t": walk.t_e, "phone": 0.0, "label": "junto da cadeira"},
		{"t": walk.t_e + walk.PULL_SECONDS + 0.5, "phone": 0.0, "label": "sentando"},
		{"t": walk.t_f, "phone": 0.0, "label": "pose final do tutorial"},
	]
	var sheet := Image.create(CELL.x * 3, CELL.y * 4, false, Image.FORMAT_RGB8)
	var step := 0
	for shot in plan:
		node.walk_time = shot["t"]
		node.phone.raise_amount = shot["phone"]
		node._apply_walk(shot["t"])
		for i in 60:  # deixa pedestres e carros andarem
			await process_frame
		var image: Image = node.get_node("StreetViewport").get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(CELL.x, CELL.y, Image.INTERPOLATE_NEAREST)
		var at := Vector2i((step % 3) * CELL.x, (step / 3) * CELL.y)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), at)
		print("shot ", step, ": ", shot["label"])
		step += 1
	sheet.save_png(out)
	print("saved ", out)
	quit()
