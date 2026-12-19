extends SceneTree

const Paper = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const PaperAnimation = preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")
const Movement = preload("res://src/gameplay/reception_25d/scripts/visitor_movement.gd")
const Orientation = preload("res://src/gameplay/reception_25d/scripts/visitor_orientation.gd")
const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const PILOT := preload("res://src/npcs/assets/npc_male_2/paper_animation.tres")
const MARTA := preload("res://src/npcs/assets/marta/paper_animation.tres")
const MARTA_ANGER := preload("res://src/npcs/assets/marta/states/anger_paper_animation.tres")
const VISITOR_TEXTURES := preload("res://src/npcs/resources/Day1/common_npc_male1.tres")
const WOMAN_VISITORS := preload("res://src/npcs/resources/Day1/common_npc_female1.tres")
const ROOT := "res://src/npcs/assets/"
const ACTIVE := {
	"npc_male_2": "npc_male_2 .png",
	"lucas": "lucas_entregrador.png",
	"manfredo": "manfredo_diretor.png",
	"tiao": "tiao_jardineiro.png",
	"marta": "marta_1_frame.png",
	"npc_male_1": "npc_male_1_frame_1.png",
	"npc_woman_1": "npc mulher 1.png",
	"npc_woman_2": "npc_woman_2.png",
	"npc_male_3": "npc_male_3.png",
	"rodolfo": "front/idle.png",
}
## The five random visitor looks: queue, extras, menu and Prologue.
const COMMON := ["npc_male_1", "npc_male_2", "npc_male_3", "npc_woman_1", "npc_woman_2"]
## Placeholder copies of front/idle.png awaiting the artist's frames (same file names).
const PLACEHOLDER_WALKS := {"npc_woman_1": ["front"]}
const PREPARED := ["boris", "geraldo/civilian", "geraldo/police",
	"marta/states/with_bag", "tiao/states/sweeping"]
const SPECIAL := {
	"marta": {&"anger": "marta_anger.png", &"bloody": "marta_bloody.png"},
	"manfredo": {&"bloody_captured": "states/bloody_captured.png"},
	"rodolfo": {&"bloody": "states/bloody.png"},
}
const DELTA := 1.0 / 60.0

var _checks := 0
var _failures := 0
var _ground := Node3D.new()
var _paper := Paper.new()
var _movement := Movement.new()
var _orientation := Orientation.new()
var _camera := Camera3D.new()
var _target := Marker3D.new()
var _destination := Marker3D.new()


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_setup_actor()
	_check(VISITOR_TEXTURES.sprites.has(PILOT.base_texture) and _paper.has_paper_animation(),
		"pilot art matches the original visitor texture")
	_check(_paper.texture == PILOT.frame(false, 0).texture, "front idle")
	_camera.position = Vector3(0.0, 2.0, -5.0)
	_step()
	_check(_paper.texture == PILOT.frame(true, 0).texture, "back idle")
	_check_frame_art(PILOT.back_idle, true, "rear idle reads as authored")

	for x in [0.04, -0.04, 0.03]:
		_camera.position = Vector3(5.0, 2.0, x)
		_step()
		_check(_paper.texture == PILOT.frame(true, 0).texture, "rear pose holds near profile")
	_check(absf(_paper.global_basis.z.dot(Vector3.RIGHT)) < 0.01
		and _paper.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "paper remains edge-on at profile")

	_camera.position = Vector3(0.0, 2.0, 5.0)
	_target.position = Vector3(0.0, 0.0, -2.0)
	_step(61)
	_check(_paper.global_basis.z.z < -0.99 and _paper.texture == PILOT.frame(true, 0).texture,
		"rotating the actor can reveal its back without moving the camera")
	_target.position.z = 2.0
	_step(61)
	_check(_paper.global_basis.z.z > 0.99 and _paper.texture == PILOT.frame(false, 0).texture,
		"rotating back restores the front idle")

	_camera.position = Vector3(2.0, 2.0, 5.0)
	_destination.position.z = 20.0
	_movement.follow_route([_destination])
	_orientation._process(DELTA)
	_check(_paper.texture == PILOT.frame(false, 0).texture,
		"an active route without displacement does not animate")
	_check_cycle(false)
	_movement.stop()
	_step(6)
	_check(_paper.texture == PILOT.frame(false, 0).texture, "front walk settles to idle")

	_camera.position = Vector3(-2.0, 2.0, -5.0)
	_paper.walk_animation_fps = 12.0
	_movement.follow_route([_destination])
	_check_cycle(true)
	var special: Texture2D = VISITOR_TEXTURES.sprites[0]
	_check(_paper.set_special_texture(special), "narrative pose applies")
	var override := _paper.texture
	_camera.position = Vector3(0.0, 2.0, 12.0)
	_step(12)
	_check(_paper.texture == override and _paper.source_texture == PILOT.base_texture,
		"narrative pose wins during walking and a side change")
	_paper.clear_special_texture()
	_check(_paper.texture != override and _paper.has_paper_animation(), "normal animation resumes")
	var before_flash := _paper.texture
	_paper.texture = special
	_step(12)
	_check(_paper.texture == special, "legacy narrative texture assignments retain priority")
	_paper.texture = before_flash
	_step(12)
	_check(_paper.texture != special, "directional animation resumes after a legacy effect")
	_movement.stop()
	_step(6)

	_camera.position = Vector3(0.0, 2.0, 12.0)
	_target.position = Vector3(0.0, 0.0, 25.0)
	_step(61)
	_movement.movement_speed = 0.02
	_movement.follow_route([_destination])
	_step(30)
	_check(_paper.texture == PILOT.frame(false, 0).texture, "tiny displacements leave the actor idle")
	_movement.reset_at(_target)
	_movement.follow_route([_destination])
	_orientation._process(DELTA)
	_check(not _paper._walking, "route reset does not treat a teleport as a step")
	_movement.stop()

	_test_missing_frames(special)
	_test_profiles()
	_ground.queue_free()
	_camera.queue_free()
	_target.queue_free()
	_destination.queue_free()
	await process_frame
	await _test_reception()
	print("PAPER_ANIMATION_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _setup_actor() -> void:
	_camera.position = Vector3(0.0, 2.0, 5.0)
	root.add_child(_camera)
	_target.position.z = 2.0
	root.add_child(_target)
	root.add_child(_destination)
	_paper.source_texture = PILOT.base_texture
	_paper.paper_animations = [PILOT]
	_ground.add_child(_paper)
	root.add_child(_ground)
	_movement.visitor = _ground
	_movement.floor_reference = _target
	_ground.add_child(_movement)
	_orientation.sprite = _paper
	_orientation.camera = _camera
	_orientation.movement = _movement
	_orientation.service_point = _target
	_orientation.face_when_idle(_target)
	_ground.add_child(_orientation)
	_orientation.set_process(false)


func _check_cycle(back: bool) -> void:
	_step()
	var direction := "back" if back else "front"
	var stride := roundi(60.0 / _paper.walk_animation_fps)
	var authored := [
		PILOT.back_idle, PILOT.back_walk_01, PILOT.back_idle, PILOT.back_walk_02,
	] if back else [
		PILOT.front_idle, PILOT.front_walk_01, PILOT.front_idle, PILOT.front_walk_02,
	]
	for index in 4:
		var expected := PILOT.frame(back, index)
		_check_frame_art(authored[index], back, "%s walk frame %d" % [direction, index])
		_check(is_equal_approx(_paper.position.y, expected.bottom_offset * _paper.pixel_size),
			"%s frame %d rests on the floor" % [direction, index])
		_step(stride)
	_check(_paper.texture == PILOT.frame(back, 0).texture, "%s cycle loops through idle" % direction)


func _check_frame_art(
	authored: Texture2D, back: bool, message: String, sprite: Paper = null
) -> void:
	var expected := authored.get_image().duplicate() as Image
	if back:
		expected.flip_x()
	var rendered := (sprite if sprite else _paper).texture.get_image().duplicate() as Image
	rendered.convert(Image.FORMAT_RGBA8)
	expected.convert(Image.FORMAT_RGBA8)
	_check(rendered.get_data() == expected.get_data(), message)


func _test_missing_frames(legacy: Texture2D) -> void:
	var partial := PaperAnimation.new()
	partial.base_texture = legacy
	partial.front_walk_01 = PILOT.front_walk_01
	partial.back_idle = PILOT.back_idle
	_paper.paper_animations = [partial]
	_check(_paper.apply_visit_texture(legacy), "partial art applies with missing frontal idle")
	var original_idle := _paper.texture
	_check(original_idle.get_image().get_data() == legacy.get_image().get_data(),
		"missing idle uses the original art")
	_paper.update_paper_animation(DELTA, 1.0, 3.0)
	_paper.update_paper_animation(0.1, 1.0, 3.0)
	_check(_paper.texture == partial.frame(false, 1).texture, "existing walk frame still plays")
	_paper.update_paper_animation(0.17, 1.0, 3.0)
	_check(_paper.texture == original_idle, "missing walk frame holds the original idle pose")
	_paper.update_paper_animation(0.01, -1.0, 3.0)
	_check(_paper.texture == partial.frame(true, 0).texture, "missing back walk holds back idle")
	var other := Paper.new()
	other.paper_animations = [partial]
	other.apply_visit_texture(legacy)
	_check(other.texture == original_idle, "actors share the prepared frame")
	other.free()
	_check(_paper.apply_visit_texture(PILOT.base_texture) and not _paper.has_paper_animation(),
		"changing to an unregistered appearance clears animation state")
	_paper.apply_visit_texture(null)
	_check(_paper.texture == null and _paper.source_texture == null, "missing appearance still clears")


func _test_profiles() -> void:
	_paper.walk_animation_fps = 6.0
	for character in ACTIVE.keys() + PREPARED:
		var folder: String = ROOT.path_join(character)
		var resource_file := "paper_animation.tres"
		if character == "npc_male_1":
			resource_file = "directional_paper_animation.tres"
		var profile := load(folder.path_join(resource_file)) as PaperAnimation
		_check(profile != null, "%s has an animation profile" % character)
		if not profile:
			continue
		_paper.paper_animations = [profile]
		var original: String = ACTIVE.get(character, "front/idle.png")
		_check(
			profile.base_texture.resource_path == folder.path_join(original)
				and _paper.apply_visit_texture(profile.base_texture),
			"%s uses its own base texture" % character
		)
		_test_profile_side(profile, folder, character, false)
		_test_profile_side(profile, folder, character, true)
		var poses: Dictionary = SPECIAL.get(character, {})
		_check(profile.special_poses.size() == poses.size(),
			"%s has the expected special poses" % character)
		for pose in poses:
			var art: Texture2D = profile.special_poses.get(pose)
			_check(art != null and art.resource_path == folder.path_join(poses[pose]),
				"%s maps pose %s to the right art" % [character, pose])
			if not art:
				continue
			_check(_paper.set_special_texture(art), "%s applies pose %s" % [character, pose])
			var fixed_pose := _paper.texture
			_paper.update_paper_animation(0.2, 1.0, 3.0)
			_paper.update_paper_animation(0.2, -1.0, 3.0)
			_check(_paper.texture == fixed_pose, "%s keeps pose %s during motion" % [character, pose])
			_paper.clear_special_texture()
			_check(_paper.texture == profile.frame(true, int(_paper._walk_phase)).texture,
				"%s recovers its normal animation after pose %s" % [character, pose])


func _test_profile_side(
	profile: PaperAnimation, folder: String, character: String, back: bool
) -> void:
	var direction := "back" if back else "front"
	var facing := -1.0 if back else 1.0
	var filenames := ["idle.png", "walk_01.png", "idle.png", "walk_02.png"]
	if character == "tiao/states/sweeping":
		filenames = ["idle.png", "sweep_01.png", "idle.png", "sweep_02.png"]
	_paper.reset_paper_animation()
	for index in filenames.size():
		var art := load(folder.path_join(direction.path_join(filenames[index]))) as Texture2D
		var elapsed := 0.0 if index == 0 else 1.0 / _paper.walk_animation_fps
		_paper.update_paper_animation(elapsed, facing, 3.0)
		_check_frame_art(art, back, "%s %s frame %d" % [character, direction, index])
	_paper.update_paper_animation(0.1, facing, 0.0)
	_check(_paper.texture == profile.frame(back, 0).texture,
		"%s returns to %s idle" % [character, direction])
	if character in COMMON:
		var rest := profile.frame(back, 0)
		var steps := [profile.frame(back, 1), profile.frame(back, 3)]
		_check(steps[0] != rest and steps[1] != rest,
			"%s walks %s with its own frames, not the idle fallback" % [character, direction])
		if direction not in PLACEHOLDER_WALKS.get(character, []):
			var still := rest.texture.get_image().get_data()
			_check(steps[0].texture.get_image().get_data() != still
				and steps[1].texture.get_image().get_data() != still,
				"%s %s steps differ from the idle pose" % [character, direction])


func _test_reception() -> void:
	change_scene_to_file(RECEPTION)
	await scene_changed
	var game := current_scene
	var configured: Array = []
	var by_texture: Dictionary = {}
	for profile in game.visual.paper_animations:
		configured.append(profile.resource_path.get_base_dir().trim_prefix(ROOT))
		_check(not by_texture.has(profile.base_texture), "Each texture selects exactly one PAPER profile")
		by_texture[profile.base_texture] = profile
	_check(configured == ACTIVE.keys(), "Production registers the expected PAPER profiles")
	var ambient_draws: Dictionary = {}
	for draw in 64:
		ambient_draws[game.ambient._choose_texture()] = true
	for data in [VISITOR_TEXTURES, WOMAN_VISITORS]:
		var visitor_draws: Dictionary = {}
		for draw in 64:
			visitor_draws[data.pick_visit().sprite] = true
		for texture in data.sprites:
			_check(visitor_draws.has(texture) and ambient_draws.has(texture),
				"Every existing common texture remains selectable for visits and extras")
		for texture: Texture2D in data.sprites:
			var common := by_texture.get(texture) as PaperAnimation
			_check(common != null and game.visual.apply_visit_texture(texture)
				and game.visual.texture == common.frame(false, 0).texture,
				"%s stands at the counter with its registered front idle" % texture.resource_path)
	var common_looks: Array[String] = []
	for texture: Texture2D in VISITOR_TEXTURES.sprites + WOMAN_VISITORS.sprites:
		common_looks.append(texture.resource_path.trim_prefix(ROOT).get_slice("/", 0))
	common_looks.sort()
	_check(common_looks == COMMON, "The queue draws the five random looks: %s" % [common_looks])
	_check(game.visual.walk_animation_fps == 6.0, "production starts at 6 fps")
	var marta_animated: bool = game.marta.sprite.has_paper_animation()
	var godofredo_animated: bool = game.story.godofredo.sprite.has_paper_animation()
	_check(marta_animated and godofredo_animated,
		"Marta and Godofredo copy the registered PAPER profiles")
	_test_marta_states(game.marta.sprite)
	var lucas = game.story._lucas_actor()
	_check(lucas.sprite.has_paper_animation(), "the returning Lucas actor uses the same profile")
	lucas.queue_free()
	var tiao = load("res://src/npcs/resources/Day3/tiao.tres")
	var rider = game.director._sprite_copy(tiao.sprites[0])
	var profile := load(ROOT.path_join("tiao/paper_animation.tres")) as PaperAnimation
	_check(
		rider.has_paper_animation() and rider.texture == profile.frame(false, 0).texture,
		"Tião's original visit texture selects the idle art on the cabin monitor"
	)
	rider.free()
	game.visual.apply_visit_texture(PILOT.base_texture)
	game.director._animate(game.visual, game.movement, DELTA)
	_check(game.visual.offset.y == 0.0, "pilot uses its own foot placement at the counter")
	game.visual.apply_visit_texture(null)
	game.ambient_opening_min_population = game.ambient_population
	var saw_walk := false
	var saw_idle := false
	for frame in 2400:
		for extra in game.ambient._extras:
			var sprite: Paper = extra.facing.sprite
			if sprite.source_texture != PILOT.base_texture or not sprite.is_visible_in_tree():
				continue
			if sprite.texture in [PILOT.frame(false, 1).texture, PILOT.frame(false, 3).texture,
					PILOT.frame(true, 1).texture, PILOT.frame(true, 3).texture]:
				saw_walk = true
			if not extra.movement.is_processing() and not sprite._walking:
				saw_idle = true
		if saw_walk and saw_idle:
			break
		if frame % 8 == 0:
			_press_space()
		await process_frame
	_check(saw_walk and saw_idle, "pilot walks and settles on real ambient routes")
	game.queue_free()
	await process_frame


func _test_marta_states(sprite: Paper) -> void:
	var rear_art := [MARTA.back_idle, MARTA.back_walk_01, MARTA.back_idle, MARTA.back_walk_02]
	var stride := 1.0 / sprite.walk_animation_fps
	for pose in SPECIAL["marta"]:
		var art: Texture2D = load(ROOT.path_join("marta").path_join(SPECIAL["marta"][pose]))
		_check(sprite.apply_visit_texture(art) and sprite.has_paper_animation(),
			"Marta's %s appearance has a directional profile" % pose)
		# The angry state has its own front idle and 2-frame walk; the bloody pose stays static.
		var front_idle: Texture2D = MARTA_ANGER.front_idle if pose == &"anger" else art
		var front_walk: Texture2D = MARTA_ANGER.front_walk_02 if pose == &"anger" else art
		_check_frame_art(front_idle, false, "Marta's %s front idle" % pose, sprite)
		for index in rear_art.size():
			sprite.update_paper_animation(0.0 if index == 0 else stride, -1.0, 3.0)
			_check_frame_art(rear_art[index], true, "Marta's %s rear frame %d" % [pose, index], sprite)
			var height: float = MARTA.frame(true, index).bottom_offset * sprite.pixel_size * sprite.scale.y
			_check(is_equal_approx(sprite.position.y, height), "Marta's rear frame rests on the floor")
		sprite.update_paper_animation(0.0, 1.0, 3.0)
		_check_frame_art(front_walk, false, "Marta's %s front art holds while walking" % pose, sprite)
		var before_override := sprite.texture
		sprite.texture = PILOT.base_texture
		sprite.update_paper_animation(0.0, -1.0, 3.0)
		_check(sprite.texture == PILOT.base_texture and sprite.source_texture == art,
			"Marta's narrative override retains priority during a turn")
		sprite.texture = before_override
		sprite.update_paper_animation(0.0, -1.0, 3.0)
		_check_frame_art(
			MARTA.back_walk_02, true, "Marta restores her rear walk after the override", sprite
		)
		sprite.update_paper_animation(0.1, -1.0, 0.0)
		_check_frame_art(MARTA.back_idle, true, "Marta restores rear idle when she stops", sprite)
	sprite.apply_visit_texture(MARTA.base_texture)


func _press_space() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = pressed
		root.push_input(key, true)


func _step(frames := 1) -> void:
	for frame in frames:
		if _movement.is_processing():
			_movement._process(DELTA)
		_orientation._process(DELTA)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
