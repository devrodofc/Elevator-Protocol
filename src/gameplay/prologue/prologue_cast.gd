extends RefCounted
## Pedestres PROVISÓRIOS da rua do prólogo: personagens da história com PAPER direcional.
## TROCAR depois por NPCs aleatórios sem importância para a história (só esta lista muda).
## Marta fica de fora de propósito: sua aparição é o susto da cena P-03.

const Look = preload("res://src/ui/menus/scripts/urban_pedestrian_look.gd")

## Alturas: o menu usa ~1,73 m por figura (pixel_size 0,0077 sobre 224 px).
const FIGURE_HEIGHT := 1.73
const FALLBACK_PIXEL_SIZE := 0.0075

## Perfis de pedestre já existentes no menu (Lucas e Godofredo).
const MENU_LOOKS: Array[String] = [
	"res://src/ui/menus/assets/pedestrians/lucas.tres",
	"res://src/ui/menus/assets/pedestrians/manfredo.tres",
]

## Perfis PAPER montados aqui (Boris, Rodolfo, Tião e Geraldo civil).
const PAPER_PROFILES: Array[String] = [
	"res://src/npcs/assets/boris/paper_animation.tres",
	"res://src/npcs/assets/rodolfo/paper_animation.tres",
	"res://src/npcs/assets/tiao/paper_animation.tres",
	"res://src/npcs/assets/geraldo/civilian/paper_animation.tres",
]


static func looks() -> Array:
	var result: Array = []
	for path in MENU_LOOKS:
		result.append(load(path))
	for path in PAPER_PROFILES:
		var look := Look.new()
		look.paper_animation = load(path)
		look.pixel_size = _pixel_size(look.paper_animation.front_idle)
		result.append(look)
	return result


static func _pixel_size(texture: Texture2D) -> float:
	if not texture:
		return FALLBACK_PIXEL_SIZE
	var image := texture.get_image()
	if not image:
		return FALLBACK_PIXEL_SIZE
	var height := image.get_used_rect().size.y
	return FIGURE_HEIGHT / float(height) if height > 0 else FALLBACK_PIXEL_SIZE
