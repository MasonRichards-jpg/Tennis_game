class_name HumanController
extends PlayerController
## Keyboard + mouse. WASD is relative to the camera; the mouse cursor is projected onto the
## ground plane and clamped into the opponent's court to give the aim target.

const AIM_MARGIN := 0.25  ## keep the raw aim this far inside the lines

var camera: Camera3D
var aim_marker: Node3D
var _last_aim := Vector3.ZERO


func setup(p: TennisPlayer, g: TennisMatch) -> void:
	super(p, g)
	_last_aim = Vector3(0, 0, -CourtDims.side_sign(p.team) * CourtDims.HALF_LENGTH * 0.7)


func sample_input(_delta: float) -> PlayerInput:
	var input := PlayerInput.new()

	# Input.get_vector maps 4 actions to a Vector2 (x: left/right, y: forward(-)/back(+)).
	var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var basis := camera.global_transform.basis
	var forward := Vector3(-basis.z.x, 0, -basis.z.z).normalized()
	var right := Vector3(basis.x.x, 0, basis.x.z).normalized()
	var world := right * raw.x - forward * raw.y
	input.move = Vector2(world.x, world.z).limit_length(1.0)

	input.aim = _mouse_aim()
	if aim_marker:
		aim_marker.global_position = input.aim + Vector3(0, 0.02, 0)

	# "just_pressed" is reliable inside _physics_process in Godot 4.
	# Hold Shift to turn topspin into a lob and slice into a drop shot.
	var touch := Input.is_action_pressed("shot_modifier")
	if Input.is_action_just_pressed("shot_topspin"):
		input.swing = PlayerInput.Swing.LOB if touch else PlayerInput.Swing.TOPSPIN
	elif Input.is_action_just_pressed("shot_slice"):
		input.swing = PlayerInput.Swing.DROP if touch else PlayerInput.Swing.SLICE
	return input


func _mouse_aim() -> Vector3:
	var mouse := player.get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if dir.y < -0.0001:  # ray points downward: intersect the ground plane y = 0
		var hit := origin + dir * (-origin.y / dir.y)
		_last_aim = hit
	var opp := 1 - player.team
	if game.server == player and game.state in [TennisMatch.State.PRE_POINT, TennisMatch.State.SERVE]:
		return CourtDims.clamp_to_service_box(_last_aim, opp, game.serve_box_sign, AIM_MARGIN)
	return CourtDims.clamp_to_half(_last_aim, opp, game.doubles, AIM_MARGIN)
