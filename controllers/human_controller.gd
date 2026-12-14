class_name HumanController
extends PlayerController
## Keyboard + mouse. WASD is relative to the camera; the mouse cursor is projected onto the
## ground plane and clamped into the opponent's court to give the aim target.

const AIM_MARGIN := 0.25  ## keep the raw aim this far inside the lines

var camera: Camera3D
var aim_marker: Node3D
var _last_aim := Vector3.ZERO
var _held := PlayerInput.Swing.NONE  ## shot whose button is held down
var _aim_mat: StandardMaterial3D


func setup(p: TennisPlayer, g: TennisMatch) -> void:
	super(p, g)
	_last_aim = Vector3(0, 0, -CourtDims.side_sign(p.team) * CourtDims.HALF_LENGTH * 0.7)
	if aim_marker:
		_aim_mat = (aim_marker.mesh as PrimitiveMesh).material as StandardMaterial3D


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

	# Press = start charging (and toss/strike when serving), hold = charge, release = swing.
	# "just_pressed" is reliable inside _physics_process in Godot 4.
	# Hold Shift while pressing to turn topspin into a lob and slice into a drop shot.
	var touch := Input.is_action_pressed("shot_modifier")
	if Input.is_action_just_pressed("shot_topspin"):
		_held = PlayerInput.Swing.LOB if touch else PlayerInput.Swing.TOPSPIN
		input.press = _held
	elif Input.is_action_just_pressed("shot_slice"):
		_held = PlayerInput.Swing.DROP if touch else PlayerInput.Swing.SLICE
		input.press = _held
	if _held != PlayerInput.Swing.NONE:
		var lmb := _held == PlayerInput.Swing.TOPSPIN or _held == PlayerInput.Swing.LOB
		if Input.is_action_pressed("shot_topspin" if lmb else "shot_slice"):
			input.charging = _held
		else:
			input.swing = _held
			_held = PlayerInput.Swing.NONE
	_update_marker(input.aim)
	return input


## The aim ring grows and heats up (yellow -> red) as the shot charges.
func _update_marker(aim: Vector3) -> void:
	if aim_marker == null:
		return
	aim_marker.global_position = aim + Vector3(0, 0.02, 0)
	var c := player.charge_fraction()
	var s := 1.0 + 0.45 * c
	aim_marker.scale = Vector3(s, 1.0, s)
	if _aim_mat:
		_aim_mat.albedo_color = Color(1.0, 0.9, 0.2).lerp(Color(1.0, 0.25, 0.1), c)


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
