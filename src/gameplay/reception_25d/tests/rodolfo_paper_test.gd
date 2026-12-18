extends SceneTree

const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const Paper = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const PROFILE = preload("res://src/npcs/assets/rodolfo/paper_animation.tres")
const BLOODY = preload("res://src/npcs/assets/rodolfo/states/bloody.png")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.get_node("CampaignState").reset()
	seed(4203)
	var presenter := load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	presenter.dia_em_andamento = load("res://src/gameplay/schedules/day3.tres")
	change_scene_to_file("res://src/gameplay/reception_25d/scenes/reception_3d.tscn")
	await scene_changed
	if await _play(current_scene) != true:
		_check(false, "The state test completed")
	presenter.dia_em_andamento = null
	print("RODOLFO_PAPER_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _play(scene: Node) -> bool:
	var front_steps := [PROFILE.frame(false, 1).texture, PROFILE.frame(false, 3).texture]
	var back_steps := [PROFILE.frame(true, 1).texture, PROFILE.frame(true, 3).texture]
	var front_seen := false
	var back_seen := {}
	var answered := ""
	var rider_checked := false
	var confrontation_seen := false
	scene.story._rng.seed = 4203
	for frame in 60 * 240:
		await process_frame
		if scene.devices.ringing:
			scene.devices.phone_clicked.emit()
		if frame % 8 == 0:
			_advance_dialogue()
		var entry: Dictionary = scene.visit_entry
		var sprite: Paper = scene.visual
		if entry.get("visitor") and entry.visitor.id == "rodolfo":
			if scene.actor.visible and scene.stage == scene.Stage.WALKING:
				if sprite.texture in front_steps:
					front_seen = true
			if scene.actor.visible and scene.stage == scene.Stage.MARTA:
				if sprite.texture in back_steps:
					back_seen[sprite.texture] = true
			if scene.stage == scene.Stage.MARTA and scene.story._outcomes.has("rodolfo"):
				confrontation_seen = confrontation_seen or scene.story.godofredo.ground.visible
				if confrontation_seen:
					_check(not scene.actor.visible, "Rodolfo stays absent during the confrontation")
					break
		if (
			not rider_checked
			and scene.watch.riding
			and scene.watch.active_ride.get("event") == "rodolfo_d3"
		):
			var holder: Node3D = scene.watch._rider_holder
			var rider := holder.get_child(-1) as Paper if holder.get_child_count() else null
			_check(
				rider != null and rider._animation == PROFILE,
				"The accompanied descent uses the same civilian PAPER profile"
			)
			rider_checked = true
		if (
			scene.stage != scene.Stage.AT_SERVICE
			or answered == scene.visit_id
			or not scene.desk._can_choose()
			or scene.desk._waiting_closing_line
		):
			continue
		if entry.visitor.id == "rodolfo":
			_check(scene.session.served_count == 3, "Rodolfo is the fourth visitor")
			_check(
				(
					sprite._animation == PROFILE
					and PROFILE.front_idle
					and PROFILE.back_idle
					and PROFILE.front_walk_01
					and PROFILE.front_walk_02
					and PROFILE.back_walk_01
					and PROFILE.back_walk_02
				),
				"Rodolfo selects his profile with both directions"
			)
			_check(
				(
					PROFILE.special_poses.get(&"bloody") == BLOODY
					and sprite.set_special_texture(BLOODY)
				),
				"The bloody pose is available and can be applied"
			)
			sprite.clear_special_texture()
		answered = scene.visit_id
		var floor_code := Validator.andar_esperado(
			entry.visitor, entry.dialogue, 3, scene.session.active_rules, entry
		)
		scene.desk.select_floor(floor_code)
		scene.desk.confirm_selection()
	# The final queue-to-desk route can end before the second step of the cycle.
	_check(front_seen, "A front step appears on the way to the counter")
	_check(back_seen.size() == 2, "Both back steps appear on the way to the elevator")
	_check(rider_checked, "The accompanied descent was reached")
	_check(confrontation_seen, "The confrontation was reached")
	return true


func _advance_dialogue() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.physical_keycode = KEY_SPACE
		event.pressed = pressed
		root.push_input(event, true)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
