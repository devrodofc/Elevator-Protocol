extends SceneTree
## State test: Marta's angry PAPER profile (idle + 2-frame walk) and the other Marta states untouched.

const Paper = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const MARTA = preload("res://src/npcs/assets/marta/paper_animation.tres")
const WITH_BAG = preload("res://src/npcs/assets/marta/states/with_bag/paper_animation.tres")
const ANGER = preload("res://src/npcs/assets/marta/states/anger_paper_animation.tres")
const BLOODY = preload("res://src/npcs/assets/marta/states/bloody_paper_animation.tres")
const ANGER_STATIC = preload("res://src/npcs/assets/marta/marta_anger.png")
const BLOODY_STATIC = preload("res://src/npcs/assets/marta/marta_bloody.png")
const DIR := "res://src/npcs/assets/marta/states/anger/front/"
const DELTA := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	var idle := load(DIR + "idle.png") as Texture2D
	var walk_01 := load(DIR + "walk_01.png") as Texture2D
	var walk_02 := load(DIR + "walk_02.png") as Texture2D
	_check(idle != null and walk_01 != null and walk_02 != null, "angry art loads")
	_check(ANGER.base_texture == ANGER_STATIC, "selector texture stays the static angry sprite")
	_check(ANGER.front_idle == idle and ANGER.front_walk_01 == walk_01 and ANGER.front_walk_02 == walk_02,
		"angry state wires idle + 2 walk frames")
	var cycle: Array[Texture2D] = []
	for step in 4:
		cycle.append(ANGER.frame(false, step).texture)
	_check(cycle[0] == cycle[2] and cycle[0] != cycle[1] and cycle[1] != cycle[3] and cycle[0] != cycle[3],
		"front cycle is idle, walk_01, idle, walk_02")
	_check(ANGER.frame(true, 0).texture != null and ANGER.back_idle == MARTA.back_idle,
		"back side keeps Marta's normal art")

	var sprite := Paper.new()
	sprite.paper_animations = [MARTA, WITH_BAG, ANGER, BLOODY]
	root.add_child(sprite)
	_check(sprite.apply_visit_texture(ANGER_STATIC) and sprite.has_paper_animation(),
		"angry visit texture selects the angry animation")
	var idle_frame := sprite.texture
	_check(idle_frame == ANGER.frame(false, 0).texture, "angry Marta idles on the angry idle frame")
	var seen := {}
	for i in 90:
		sprite.update_paper_animation(DELTA, 1.0, 1.0)
		seen[sprite.texture] = true
	_check(seen.has(ANGER.frame(false, 1).texture) and seen.has(ANGER.frame(false, 3).texture),
		"walking angry shows both angry walk frames")
	_check(not seen.has(MARTA.frame(false, 1).texture) and not seen.has(MARTA.frame(false, 3).texture),
		"no normal walk frame appears while angry")
	for i in 20:
		sprite.update_paper_animation(DELTA, 1.0, 0.0)
	_check(sprite.texture == idle_frame, "stopping returns to the angry idle")

	# Other states are unchanged.
	sprite.apply_visit_texture(MARTA.base_texture)
	_check(sprite._animation == MARTA, "normal Marta still uses her own profile")
	sprite.apply_visit_texture(WITH_BAG.base_texture)
	_check(sprite._animation == WITH_BAG, "bag Marta still uses her own profile")
	sprite.apply_visit_texture(BLOODY_STATIC)
	_check(sprite._animation == BLOODY and BLOODY.front_walk_01 == null and BLOODY.front_idle == BLOODY_STATIC,
		"bloody Marta stays static")
	_check(MARTA.special_poses[&"anger"] == ANGER_STATIC and MARTA.special_poses[&"bloody"] == BLOODY_STATIC,
		"narrative poses unchanged")
	_check(MARTA.front_walk_01 != ANGER.front_walk_01 and MARTA.front_idle != ANGER.front_idle,
		"normal front art is distinct from the angry art")
	sprite.queue_free()
	await process_frame
	print("MARTA_ANGER_ANIM_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", message)
