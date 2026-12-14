class_name MatchCamera
extends Camera3D
## Third-person camera behind the followed player's baseline. It slides sideways with the
## player and backs up if they retreat deep, while always keeping the opponent's court in view.
## It moves in _physics_process like everything else; with physics interpolation turned on
## (project.godot) Godot smooths it between physics ticks for high-refresh displays.

@export var height := 8.0
@export var distance_behind_baseline := 9.0
@export var follow_x := 0.55          ## 0 = camera stays centred, 1 = tracks the player's x exactly
@export var look_at_z := -1.0         ## where it aims, in "toward the opponent" meters from the net
@export var smoothing := 5.0

var follow: Node3D                    ## usually the local human player
var side_team := 0                    ## which half the camera sits behind
var _trauma := 0.0                    ## 0..1 screen-shake amount, decays over time
var _fov_kick := 0.0
var _base_fov := 0.0
var _shake_rng := RandomNumberGenerator.new()


func _ready() -> void:
	_base_fov = fov


## Screen shake + a quick zoom punch for big hits. Purely visual: uses h/v_offset and fov, so
## the camera's real position (and its smoothing) is untouched.
func kick(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)
	_fov_kick = maxf(_fov_kick, 2.5 * amount)


func _process(delta: float) -> void:
	_trauma = maxf(0.0, _trauma - 2.2 * delta)
	_fov_kick = move_toward(_fov_kick, 0.0, 14.0 * delta)
	var shake := _trauma * _trauma * 0.18
	h_offset = _shake_rng.randf_range(-shake, shake)
	v_offset = _shake_rng.randf_range(-shake, shake)
	fov = _base_fov - _fov_kick


func _physics_process(delta: float) -> void:
	var t := 1.0 - exp(-smoothing * delta)  # frame-rate independent lerp factor
	global_position = global_position.lerp(_desired_position(), t)
	_aim()


## Jump straight to the desired spot (used at start and when teleporting).
func snap() -> void:
	global_position = _desired_position()
	_aim()
	reset_physics_interpolation()


func _desired_position() -> Vector3:
	var sgn := CourtDims.side_sign(side_team)
	var x := 0.0
	var depth := CourtDims.HALF_LENGTH + distance_behind_baseline
	if follow:
		x = follow.global_position.x * follow_x
		depth = maxf(depth, follow.global_position.z * sgn + 8.0)
	return Vector3(x, height, depth * sgn)


func _aim() -> void:
	var sgn := CourtDims.side_sign(side_team)
	look_at(Vector3(global_position.x * 0.5, 0.0, look_at_z * sgn), Vector3.UP)
