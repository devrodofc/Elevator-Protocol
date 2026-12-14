extends RefCounted
## Provisional native meshes only. No authoring assets or room geometry are modified.
const Interactable = preload("res://src/gameplay/reception_25d/scripts/desk_interactable.gd")
const FONT = preload("res://assets/fonts/pixeloid_sans.ttf")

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


static func button(parent: Node3D, title: String, at: Vector3, dimensions: Vector3) -> Interactable:
	var body := Interactable.new()
	parent.add_child(body)
	body.position = at
	var visual := Node3D.new()
	body.add_child(visual)
	box(visual, dimensions, Vector3.ZERO, Color("606d70"))
	var label := Label3D.new()
	label.text = title
	label.font = FONT
	label.font_size = 24
	label.pixel_size = 0.0045
	label.position.z = dimensions.z * 0.5 + 0.003
	label.modulate = Color("fff4d2")
	label.outline_size = 0
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	visual.add_child(label)
	body.configure(visual, dimensions)
	return body
