class_name TennisPlayer
extends Node3D
## A player on court. Deliberately NOT a CharacterBody3D: the court is flat and obstacle-free,
## so a few lines of kinematic movement are simpler and fully deterministic (needed later for
## server-authoritative netcode, where the server and client must compute identical results).
## The match calls simulate() once per physics tick; this node has no _physics_process itself.

const MAX_SPEED := 7.0           ## m/s
const ACCELERATION := 38.0       ## m/s^2 while pushing a direction
const BRAKING := 55.0            ## m/s^2 when releasing the keys
const SWING_SPEED_FACTOR := 0.55 ## moving while swinging is slower
const SWING_WINDOW := 0.3        ## seconds the racket can make contact after a click
const SWING_COOLDOWN := 0.5      ## seconds before you can swing again
const CHARGE_TIME := 0.8         ## seconds of holding for a full charge
const CHARGE_MOVE_FACTOR := 0.5  ## moving while charging is slower (the price of power)

const TOPSPIN_COLOR := Color(1.0, 0.55, 0.1)
const SLICE_COLOR := Color(0.3, 0.9, 1.0)

@export var body_color := Color(0.2, 0.55, 1.0)
@export var show_debug_capsule := false  ## the old greybox capsule, handy for checking reach/position

var team := 0
var slot := 0                     ## index within the team (doubles)
var controller: PlayerController
var sweet_spot_guide: SweetSpotGuide  ## only on human players
var model_scene: PackedScene     ## set by the match before adding the player to the tree
var model: CharacterModel        ## the animated character (visual only)
var input := PlayerInput.new()    ## latest input, set by the match each tick
var velocity := Vector3.ZERO

var swing := PlayerInput.Swing.NONE  ## active swing (hit window open) or NONE
var swing_time_left := 0.0
var swing_cooldown := 0.0
var best_quality := -1.0          ## used by the match to hit at the peak of the window
var racket_side := 1.0            ## +1/-1: ball on our right (forehand) / left (backhand)
var swing_started := false        ## set when a swing begins (charge start); the match reports the side
var charging := PlayerInput.Swing.NONE  ## shot being charged (button held) or NONE
var charge_time := 0.0
var charge := 0.0                 ## 0..1 charge of the active swing, fixed at release
var _hit_flash := 0.0

@onready var _body: MeshInstance3D = $Body
@onready var _racket: MeshInstance3D = $Racket
@onready var _racket_mat := StandardMaterial3D.new()


func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_color
	_body.material_override = mat
	_racket.material_override = _racket_mat
	_racket.visible = false
	if model_scene:
		model = model_scene.instantiate() as CharacterModel
		model.name = "Model"
		add_child(model)
		model.set_facing(facing())
	_body.visible = show_debug_capsule or model == null


## -1 if this player faces -Z (team 0), +1 if facing +Z (team 1).
func facing() -> float:
	return -CourtDims.side_sign(team)


func teleport(pos: Vector3) -> void:
	position = pos
	velocity = Vector3.ZERO
	swing = PlayerInput.Swing.NONE
	swing_time_left = 0.0
	charging = PlayerInput.Swing.NONE
	charge_time = 0.0
	reset_physics_interpolation()  # don't visually "slide" to the new spot


func simulate(delta: float) -> void:
	_move(delta)
	_update_swing(delta)
	_update_visuals(delta)


func _move(delta: float) -> void:
	var speed := MAX_SPEED
	if charging != PlayerInput.Swing.NONE:
		speed *= CHARGE_MOVE_FACTOR
	elif swing != PlayerInput.Swing.NONE:
		speed *= SWING_SPEED_FACTOR
	var desired := Vector3(input.move.x, 0.0, input.move.y) * speed
	var rate := ACCELERATION if input.move.length_squared() > 0.01 else BRAKING
	velocity = velocity.move_toward(desired, rate * delta)
	position += velocity * delta

	# Stay on our own half (can't cross the net) and inside the run-off area.
	var sgn := CourtDims.side_sign(team)
	var depth := clampf(position.z * sgn, 0.4, CourtDims.HALF_LENGTH + CourtDims.RUNOFF_BACK - 0.5)
	var max_x := CourtDims.DOUBLES_WIDTH * 0.5 + CourtDims.RUNOFF_SIDE - 0.5
	position = Vector3(clampf(position.x, -max_x, max_x), 0.0, depth * sgn)


func _update_swing(delta: float) -> void:
	swing_cooldown = maxf(0.0, swing_cooldown - delta)
	if swing != PlayerInput.Swing.NONE:
		swing_time_left -= delta
		if swing_time_left <= 0.0:
			swing = PlayerInput.Swing.NONE
	var ready := swing == PlayerInput.Swing.NONE and swing_cooldown <= 0.0
	# Holding a shot button charges it (backswing)...
	if input.charging != PlayerInput.Swing.NONE and ready:
		if charging == PlayerInput.Swing.NONE:
			charging = input.charging
			charge_time = 0.0
			swing_started = true
		charge_time += delta
	elif input.charging == PlayerInput.Swing.NONE and input.swing == PlayerInput.Swing.NONE:
		charging = PlayerInput.Swing.NONE
	# ...and releasing it swings: the hit window opens with the charge built so far.
	if input.swing != PlayerInput.Swing.NONE and ready:
		if charging == PlayerInput.Swing.NONE:
			swing_started = true  # a tap with no charge phase
		swing = input.swing
		charge = clampf(charge_time / CHARGE_TIME, 0.0, 1.0) if charging != PlayerInput.Swing.NONE else 0.0
		charging = PlayerInput.Swing.NONE
		charge_time = 0.0
		swing_time_left = SWING_WINDOW
		swing_cooldown = SWING_COOLDOWN
		best_quality = -1.0


## 0..1 how charged the shot being held is (0 when not charging).
func charge_fraction() -> float:
	if charging == PlayerInput.Swing.NONE:
		return 0.0
	return clampf(charge_time / CHARGE_TIME, 0.0, 1.0)


# --- Animation hooks (called by the match; visual only) ---------------------------------------

## A swing window just opened; `side` = which side of us the ball is.
func on_swing_start(side: float) -> void:
	racket_side = side
	if model:
		model.play_swing_prep(charging if charging != PlayerInput.Swing.NONE else swing, side)


## Called by the match when this player's swing connects.
func on_hit() -> void:
	if model:
		model.play_swing(swing, racket_side)
	_hit_flash = 0.25
	swing = PlayerInput.Swing.NONE  # one swing = at most one hit


func on_serve_toss() -> void:
	if model:
		model.play_serve_toss()


func on_serve_hit(kind: PlayerInput.Swing) -> void:
	if model:
		model.play_serve()
	_hit_flash = 0.25
	_racket_mat.albedo_color = TOPSPIN_COLOR if kind == PlayerInput.Swing.TOPSPIN else SLICE_COLOR


func on_serve_caught() -> void:
	if model:
		model.cancel_swing()


func _update_visuals(delta: float) -> void:
	if model:
		model.update_locomotion(velocity, facing(), delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	var swinging := swing != PlayerInput.Swing.NONE
	# The box "racket" is only for the debug capsule; characters hold a real one.
	_racket.visible = _body.visible and (swinging or _hit_flash > 0.0)
	if swinging:
		_racket_mat.albedo_color = TOPSPIN_COLOR if swing == PlayerInput.Swing.TOPSPIN else SLICE_COLOR
	_racket.position = Vector3(racket_side * 0.6, 1.0, facing() * (0.35 if _hit_flash > 0.0 else 0.0))
