extends RefCounted
## Provisional native meshes only. No authoring assets or room geometry are modified.
const Interactable = preload("res://src/gameplay/reception_25d/scripts/desk_interactable.gd")
const FONT = preload("res://assets/fonts/pixeloid_sans.ttf")
const FONT_BOLD = preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const PANEL_KEY_HEIGHT := 0.043

const BOOK_SIZE := Vector2(0.94, 0.72)
const BOOK_PAGE_SIZE := Vector2(BOOK_SIZE.x * 0.5 - 0.032, BOOK_SIZE.y - 0.035)
const BOOK_RIGHT_PAGE_CENTER := Vector3(BOOK_SIZE.x * 0.25, 0.038, 0)
const BOARD_REST_SCALE := Vector3(0.80, 0.70, 0.873) * 0.75
const BOARD_SIZE := Vector2(0.54, 0.70)
const BOARD_PAPER_SIZE := BOARD_SIZE - Vector2(0.032, 0.04)
const BOARD_PAPER_CENTER := Vector3(0, 0.022, 0.008)
const BINDING := Color("492d25")
const PAPER_EDGE := Color("ceb990")


static func box(parent: Node3D, dimensions: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	node.mesh = mesh
	node.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	node.material_override = material
	parent.add_child(node)
	return node


static func book_at(parent: Node3D, left: RichTextLabel, right: RichTextLabel) -> Interactable:
	var body := _object(parent, "Book")
	var model := body.get_node("Model") as Node3D
	var half := BOOK_SIZE.x * 0.5
	var cover := Vector3(half, 0.012, BOOK_SIZE.y)
	box(model, cover, Vector3(half * 0.5, 0.006, 0), BINDING)
	box(model, Vector3(0.035, 0.037, BOOK_SIZE.y), Vector3(0, 0.0185, 0), BINDING)
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position.y = 0.039
	model.add_child(hinge)
	box(hinge, cover, Vector3(-half * 0.5, -0.033, 0), BINDING)
	var leaf := Vector3(BOOK_PAGE_SIZE.x, 0.025, BOOK_PAGE_SIZE.y)
	box(model, leaf, Vector3(half * 0.5, 0.0245, 0), PAPER_EDGE)
	box(hinge, leaf, Vector3(-half * 0.5, -0.0145, 0), PAPER_EDGE)
	_page(model, right, BOOK_PAGE_SIZE, BOOK_RIGHT_PAGE_CENTER)
	_page(hinge, left, Vector2(leaf.x, leaf.z), Vector3(-half * 0.5, -0.001, 0))

	var title := Label3D.new()
	title.text = "LIVRO DE REGRAS"
	title.font = FONT
	title.font_size = 56
	title.pixel_size = 0.00062
	title.outline_size = 0
	title.modulate = Color("dfba78")
	title.position = Vector3(-half * 0.5, -0.040, -0.07)
	title.rotation = Vector3(PI * 0.5, 0, PI)
	hinge.add_child(title)
	hinge.rotation.z = -PI
	body.configure(model, Vector3(BOOK_SIZE.x, 0.16, BOOK_SIZE.y))
	return body


static func clipboard_at(parent: Node3D, text: RichTextLabel) -> Interactable:
	var body := _object(parent, "Clipboard")
	var model := body.get_node("Model") as Node3D
	box(model, Vector3(BOARD_SIZE.x, 0.018, BOARD_SIZE.y), Vector3(0, 0.009, 0),
		Color("654633"))
	var sheet := BOARD_PAPER_SIZE
	box(model, Vector3(sheet.x, 0.003, sheet.y), Vector3(0, 0.0195, 0.008), Color("79563f"))
	_page(model, text, sheet, BOARD_PAPER_CENTER)
	box(model, Vector3(0.23, 0.019, 0.054), Vector3(0, 0.028, -0.314), Color("79563f"))
	box(model, Vector3(0.16, 0.027, 0.024), Vector3(0, 0.034, -0.327), Color("9a7255"))
	model.scale = BOARD_REST_SCALE
	body.configure(model, Vector3(BOARD_SIZE.x, 0.10, BOARD_SIZE.y) * BOARD_REST_SCALE)
	return body


static func _object(parent: Node3D, kind: String) -> Interactable:
	var body := Interactable.new()
	body.name = kind
	parent.add_child(body)
	var model := Node3D.new()
	model.name = "Model"
	body.add_child(model)
	return body


static func _page(parent: Node3D, text: RichTextLabel, size: Vector2, at: Vector3) -> void:
	var page_view := text.get_viewport() as SubViewport
	var face := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	face.mesh = mesh
	face.position = at
	face.rotation.x = -PI * 0.5
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = page_view.get_texture()
	mesh.material = material
	parent.add_child(face)


static func panel_case(anchor: Node3D) -> void:
	var shell := box(anchor, Vector3(0.46, 0.082, 0.596), Vector3(0, -0.031, 0), Color("#353638"))
	var shell_mat := shell.material_override as StandardMaterial3D
	shell_mat.metallic = 0.55
	shell_mat.roughness = 0.56
	var plate := box(anchor, Vector3(0.424, 0.018, 0.564), Vector3(0, 0.010, 0), Color("#4B4D50"))
	var plate_mat := plate.material_override as StandardMaterial3D
	plate_mat.metallic = 0.35
	plate_mat.emission_enabled = true
	plate_mat.emission = plate_mat.albedo_color
	plate_mat.emission_energy_multiplier = 0.16
	# A shallow foot supports the raised back of the sloped enclosure.
	var mount := Node3D.new()
	mount.rotation.x = -anchor.rotation.x
	anchor.add_child(mount)
	box(mount, Vector3(0.34, 0.17, 0.14), Vector3(0, -0.102, -0.13), Color("#353638"))


static func button(parent: Node3D, title: String, at: Vector2, size: Vector2, color: Color) -> Interactable:
	var body := Interactable.new()
	parent.add_child(body)
	body.position = Vector3(at.x, PANEL_KEY_HEIGHT, at.y)
	var visual := Node3D.new()
	body.add_child(visual)
	box(parent, Vector3(size.x + 0.014, 0.006, size.y + 0.014),
		Vector3(at.x, 0.021, at.y), Color("#242526"))
	var dimensions := Vector3(size.x, 0.024, size.y)
	var cap := box(visual, dimensions, Vector3.ZERO, color)
	# The cap's state is painted by DeskService. Keep the generic hover material tween off it.
	var cap_material := cap.material_override as StandardMaterial3D
	(cap.mesh as BoxMesh).material = cap_material
	cap.material_override = null
	_panel_legend(visual, title, Vector3(0, 0.013, 0),
		0.0012 if title.length() == 1 else 0.00089, Color.BLACK)
	body.configure(visual, dimensions)
	return body


static func _panel_legend(
	parent: Node3D, title: String, at: Vector3, pixel_size: float, color: Color
) -> void:
	var label := Label3D.new()
	label.text = title
	label.font = FONT_BOLD
	label.font_size = 44
	label.pixel_size = pixel_size
	label.position = at
	label.rotation.x = -PI * 0.5
	label.modulate = color
	label.outline_size = 0
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	parent.add_child(label)
