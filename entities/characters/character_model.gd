class_name CharacterModel
extends Node3D
## The visible, animated body of a player. Purely cosmetic: gameplay (movement, reach, hitting)
## never reads anything from here, so swapping models can't change how the game plays.
##
## Setup in this scene:
##   - Body: a Quaternius character, instanced at runtime from `body_scene`. Its skeleton was
##     retargeted at import to Godot's humanoid profile (see assets/retarget/), so it's called
##     %GeneralSkeleton and its bones have standard names (Hips, Spine, LeftUpperArm...).
##   - Hair: the "Rigged to Head Bone" hair mesh is moved onto the body's skeleton. Its skin
##     binds to the Head bone by name, so it follows the head.
##   - AnimationPlayer: holds the clip libraries. Quaternius (UAL) and Mixamo clips were both
##     retargeted to the same humanoid profile, so their tracks all target %GeneralSkeleton:<Bone>.
##   - AnimationTree: BlendTree -> BlendSpace2D "locomotion" -> TimeScale "speed" -> output.
##     Blend position x = strafe (-1 left .. +1 right), y = forward (+1 toward net .. -1 backpedal),
##     both relative to the direction the player faces (always the net).

const SWING_HOOK_DOC := "add a OneShot node named 'swing' between 'speed' and 'output'"

@export var body_scene: PackedScene
@export var hair_scene: PackedScene
@export var run_speed := 7.0          ## gameplay speed that maps to blend position length 1
@export var clip_speed := 4.5         ## ground speed the run/strafe clips were authored at
@export var blend_smoothing := 12.0

var _blend := Vector2.ZERO

@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _anim_tree: AnimationTree = $AnimationTree


func _ready() -> void:
	var body := body_scene.instantiate() as Node3D
	body.name = "Body"
	add_child(body)
	move_child(body, 0)
	if hair_scene:
		_attach_hair(body)
	# The AnimationPlayer resolves track paths like "%GeneralSkeleton:Hips" from its root node.
	# "%" names are looked up in the scene that owns them, so the root must be the Body instance.
	_anim_player.root_node = _anim_player.get_path_to(body)
	_anim_tree.active = true


func skeleton() -> Skeleton3D:
	return get_node("Body").get_node("%GeneralSkeleton") as Skeleton3D


func _attach_hair(body: Node3D) -> void:
	var skel := body.get_node("%GeneralSkeleton") as Skeleton3D
	var hair := hair_scene.instantiate()
	for node in hair.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		skel.add_child(mesh)
		mesh.skeleton = NodePath("..")
	hair.free()


## Turn the model to face along +Z (facing = 1) or -Z (facing = -1). The retargeted humanoid
## rig faces +Z by default.
func set_facing(facing: float) -> void:
	rotation.y = 0.0 if facing > 0.0 else PI


## Called every tick with the player's world velocity.
func update_locomotion(velocity: Vector3, facing: float, delta: float) -> void:
	var forward := Vector3(0.0, 0.0, facing)
	var right := forward.cross(Vector3.UP)
	var target := Vector2(velocity.dot(right), velocity.dot(forward)) / run_speed
	_blend = _blend.lerp(target.limit_length(1.0), 1.0 - exp(-blend_smoothing * delta))
	_anim_tree.set("parameters/locomotion/blend_position", _blend)
	# Play the clips faster when running faster, so feet slide less.
	var speed := velocity.length()
	var time_scale := 1.0 if speed < 0.5 else clampf(speed / clip_speed, 0.8, 1.7)
	_anim_tree.set("parameters/speed/scale", time_scale)


## HOOK for swing animations (not implemented yet).
## To add one: put the swing clips in an AnimationLibrary on $AnimationPlayer, then in the
## AnimationTree add a OneShot node named "swing" between "speed" and "output" (its "shot"
## input is the swing animation, e.g. a BlendSpace1D forehand<->backhand driven by `side`).
## Then here:
##   _anim_tree.set("parameters/swing_side/blend_position", side)
##   _anim_tree.set("parameters/swing/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
## kind: PlayerInput.Swing (topspin/slice), side: +1 ball on the player's right, -1 on the left.
func play_swing(_kind: int, _side: float) -> void:
	pass
