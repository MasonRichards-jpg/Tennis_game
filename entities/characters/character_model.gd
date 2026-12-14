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
##     At runtime a OneShot "swing" is added after "speed": it plays the code-keyframed
##     placeholder swings (SwingAnimations) on the upper body only, so the legs keep running.
##   - Racket: entities/racket/racket.tscn, held in the RightHand bone via a BoneAttachment3D.

const RACKET_SCENE := preload("res://entities/racket/racket.tscn")
const TRACK_PREFIX := "%GeneralSkeleton"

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
	_setup_swings()
	_attach_racket()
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


# --- Swings ---------------------------------------------------------------------------------

## Adds the swing clips and wires   speed -> [swing OneShot] -> output,   where the OneShot's
## "shot" input is a Transition "swing_phase" with one input per clip. A swing plays in two
## parts: "*_prep" (backswing, holds) when the click opens the hit window, then "*_strike"
## (contact + follow-through) when the ball is actually hit. Both start from the same backswing
## pose, so switching between them is seamless.
func _setup_swings() -> void:
	_anim_player.add_animation_library(SwingAnimations.LIB, SwingAnimations.build(skeleton(), TRACK_PREFIX))
	# The tree resource is shared by every instance of this scene: give this one its own copy.
	var tree := (_anim_tree.tree_root as AnimationNodeBlendTree).duplicate(true) as AnimationNodeBlendTree
	var phase := AnimationNodeTransition.new()
	phase.xfade_time = 0.05
	var names := SwingAnimations.clip_names()
	phase.input_count = names.size()
	for i in names.size():
		phase.set_input_name(i, names[i])
		var node := AnimationNodeAnimation.new()
		node.animation = StringName(SwingAnimations.LIB + "/" + names[i])
		tree.add_node("clip_" + names[i], node)
	tree.add_node("swing_phase", phase)
	for i in names.size():
		tree.connect_node("swing_phase", i, "clip_" + names[i])
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.08
	shot.fadeout_time = 0.15
	shot.filter_enabled = true
	for bone: String in SwingAnimations.UPPER_BODY:
		shot.set_filter_path(NodePath("%s:%s" % [TRACK_PREFIX, bone]), true)
	tree.add_node("swing", shot)
	tree.disconnect_node("output", 0)
	tree.connect_node("swing", 0, "speed")
	tree.connect_node("swing", 1, "swing_phase")
	tree.connect_node("output", 0, "swing")
	_anim_tree.tree_root = tree


func _play(clip: String, restart: bool) -> void:
	_anim_tree.set("parameters/swing_phase/transition_request", clip)
	if restart or not _anim_tree.get("parameters/swing/active"):
		_anim_tree.set("parameters/swing/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


static func _clip(kind: int, side: float, phase: String) -> String:
	var name := "fh" if side >= 0.0 else "bh"
	if kind == PlayerInput.Swing.SLICE or kind == PlayerInput.Swing.DROP:
		name += "_slice"
	return name + phase


## The swing window opened: backswing on the side the ball is (side +1 = forehand).
func play_swing_prep(kind: int, side: float) -> void:
	_play(_clip(kind, side, "_prep"), true)


## The ball was hit: contact + follow-through. Continues smoothly from the backswing.
func play_swing(kind: int, side: float) -> void:
	_play(_clip(kind, side, "_strike"), false)


func play_serve_toss() -> void:
	_play("serve_prep", true)


func play_serve() -> void:
	_play("serve_strike", false)


func cancel_swing() -> void:
	_anim_tree.set("parameters/swing/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


# --- Racket ---------------------------------------------------------------------------------

## Puts the racket in the right hand. The racket scene's convention: handle butt at its origin,
## racket along +Y, string face along +Z. Here it's lined up with the forearm at rest, so it
## points the way the arm points, with the face toward the front.
func _attach_racket() -> void:
	var skel := skeleton()
	var hand := skel.find_bone("RightHand")
	if hand < 0:
		return
	var socket := BoneAttachment3D.new()
	socket.name = "RacketSocket"
	socket.bone_name = "RightHand"
	skel.add_child(socket)
	var hand_rest := skel.get_bone_global_rest(hand)
	var forearm := (hand_rest.origin - skel.get_bone_global_rest(skel.find_bone("RightLowerArm")).origin).normalized()
	var left := (skel.get_bone_global_rest(skel.find_bone("LeftUpperArm")).origin - skel.get_bone_global_rest(skel.find_bone("RightUpperArm")).origin).normalized()
	var up := (skel.get_bone_global_rest(skel.find_bone("Head")).origin - skel.get_bone_global_rest(skel.find_bone("Hips")).origin).normalized()
	var front := left.cross(up).normalized()
	# Racket axis: along the forearm, tilted 25 degrees up (a laid-back wrist).
	var y := forearm.rotated(front, deg_to_rad(25.0) * signf(forearm.dot(-left))).normalized()
	var z := (front - y * front.dot(y)).normalized()
	var racket_in_skel := Transform3D(Basis(y.cross(z), y, z), hand_rest.origin - y * 0.06)
	# The skeleton may be in different units than meters (e.g. a scaled armature): undo that.
	var skel_scale := (global_transform.affine_inverse() * skel.global_transform).basis.get_scale().x
	var racket := RACKET_SCENE.instantiate() as Node3D
	racket.name = "Racket"
	socket.add_child(racket)
	racket.transform = hand_rest.affine_inverse() * racket_in_skel.scaled_local(Vector3.ONE / skel_scale)
