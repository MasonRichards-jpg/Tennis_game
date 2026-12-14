class_name SwingAnimations
extends RefCounted
## Placeholder swing animations, keyframed in code (no mocap needed).
##
## Each key pose is described in a body-relative way that doesn't depend on how a particular
## rig's bones are oriented:
##   turn  - how far the shoulders rotate (degrees, + = chest turns to the player's LEFT)
##   lean  - forward (+) / back (-) lean of the upper body (degrees)
##   R/L   - direction of each upper arm and forearm, relative to the chest, in a frame where
##           x = the player's left, y = up, z = forward
## build() turns poses into bone rotations for one skeleton, using its rest pose. Rotations are
## applied as "rotate this joint by Q in body space", which works for any humanoid-profile rig.
##
## To replace these with real animations later: put clips with the same names in a library
## called "swing" on the AnimationPlayer and delete the call to build().

const LIB := "swing"
const TORSO := ["Spine", "Chest", "UpperChest"]
## Every bone the swing overrides. The swing only plays on these (via the OneShot filter), so
## the legs keep running while the upper body swings.
const UPPER_BODY := ["Spine", "Chest", "UpperChest", "Neck", "Head",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]

# --- Key poses ------------------------------------------------------------------------------
# R = [right upper arm dir, right forearm dir], L = same for the left arm. Vectors needn't be
# normalized. Remember +x is the player's LEFT, so the racket side (right) is -x.
const READY := {turn = 0, lean = 8, R = [Vector3(-0.3, -0.85, 0.4), Vector3(-0.15, -0.3, 0.95)], L = [Vector3(0.3, -0.85, 0.4), Vector3(0.1, -0.3, 0.95)]}

const FH_BACK := {turn = -70, lean = 10, R = [Vector3(-0.55, -0.45, -0.7), Vector3(-0.5, -0.2, -0.85)], L = [Vector3(0.2, -0.2, 0.95), Vector3(0.0, -0.1, 1.0)]}
const FH_CONTACT := {turn = -10, lean = 12, R = [Vector3(-0.75, -0.5, 0.45), Vector3(-0.55, -0.3, 0.8)], L = [Vector3(0.6, -0.5, 0.5), Vector3(0.4, -0.6, 0.6)]}
const FH_FOLLOW := {turn = 55, lean = 8, R = [Vector3(0.2, 0.55, 0.8), Vector3(0.75, 0.6, -0.2)], L = [Vector3(0.6, -0.6, 0.3), Vector3(0.2, -0.9, 0.3)]}
const FH_SLICE_BACK := {turn = -65, lean = 5, R = [Vector3(-0.6, 0.1, -0.75), Vector3(-0.3, 0.55, -0.75)], L = [Vector3(0.2, -0.2, 0.95), Vector3(0.0, -0.1, 1.0)]}
const FH_SLICE_CONTACT := {turn = -15, lean = 12, R = [Vector3(-0.75, -0.35, 0.5), Vector3(-0.6, -0.35, 0.7)], L = [Vector3(0.6, -0.5, 0.5), Vector3(0.4, -0.6, 0.6)]}
const FH_SLICE_FOLLOW := {turn = 15, lean = 12, R = [Vector3(-0.3, -0.3, 0.9), Vector3(0.2, -0.2, 0.95)], L = [Vector3(0.6, -0.6, 0.3), Vector3(0.2, -0.9, 0.3)]}

const BH_BACK := {turn = 75, lean = 10, R = [Vector3(0.75, -0.45, -0.45), Vector3(0.55, -0.4, -0.7)], L = [Vector3(0.3, -0.7, 0.6), Vector3(-0.1, -0.3, 0.95)]}
const BH_CONTACT := {turn = 15, lean = 12, R = [Vector3(0.7, -0.4, 0.6), Vector3(0.75, -0.05, 0.65)], L = [Vector3(0.5, -0.5, -0.7), Vector3(0.4, -0.6, -0.7)]}
const BH_FOLLOW := {turn = -30, lean = 6, R = [Vector3(-0.3, 0.35, 0.85), Vector3(-0.5, 0.55, 0.6)], L = [Vector3(0.7, -0.3, -0.6), Vector3(0.6, -0.4, -0.6)]}
const BH_SLICE_BACK := {turn = 70, lean = 5, R = [Vector3(0.7, 0.1, -0.7), Vector3(0.4, 0.6, -0.7)], L = [Vector3(0.3, -0.7, 0.6), Vector3(-0.1, -0.3, 0.95)]}
const BH_SLICE_CONTACT := {turn = 15, lean = 12, R = [Vector3(0.7, -0.45, 0.55), Vector3(0.6, -0.4, 0.65)], L = [Vector3(0.5, -0.5, -0.7), Vector3(0.4, -0.6, -0.7)]}
const BH_SLICE_FOLLOW := {turn = -10, lean = 10, R = [Vector3(-0.3, -0.1, 0.95), Vector3(-0.5, -0.2, 0.85)], L = [Vector3(0.7, -0.3, -0.6), Vector3(0.6, -0.4, -0.6)]}

const SERVE_READY := {turn = -40, lean = 5, R = [Vector3(-0.3, -0.9, 0.3), Vector3(-0.2, -0.5, 0.85)], L = [Vector3(0.1, -0.7, 0.7), Vector3(0.0, -0.3, 0.95)]}
const SERVE_TROPHY := {turn = -70, lean = -15, R = [Vector3(-0.95, 0.15, -0.2), Vector3(-0.1, 0.95, -0.2)], L = [Vector3(0.1, 0.95, 0.3), Vector3(0.05, 0.98, 0.2)]}
const SERVE_CONTACT := {turn = 0, lean = 10, R = [Vector3(-0.25, 0.95, 0.2), Vector3(-0.15, 0.95, 0.3)], L = [Vector3(0.4, -0.7, 0.5), Vector3(-0.2, -0.4, 0.9)]}
const SERVE_FOLLOW := {turn = 45, lean = 30, R = [Vector3(0.4, -0.6, 0.7), Vector3(0.8, -0.5, 0.3)], L = [Vector3(0.4, -0.8, 0.2), Vector3(0.3, -0.9, 0.2)]}

## Hit timing: "prep" plays when the swing window opens and holds the backswing; "strike" plays
## when the ball is actually hit and has the contact pose at STRIKE_CONTACT_TIME.
const STRIKE_CONTACT_TIME := 0.07


## [animation name, [[time, pose], ...]]
static func clips() -> Array:
	var clips := []
	for side: String in ["fh", "bh"]:
		for spin: String in ["", "_slice"]:
			var back: Dictionary = _pose(side, spin, "BACK")
			var contact: Dictionary = _pose(side, spin, "CONTACT")
			var follow: Dictionary = _pose(side, spin, "FOLLOW")
			clips.append([side + spin + "_prep", [[0.0, READY], [0.16, back], [1.3, back], [1.5, READY]]])
			clips.append([side + spin + "_strike", [[0.0, back], [STRIKE_CONTACT_TIME, contact], [0.22, follow], [0.45, follow], [0.6, READY]]])
	clips.append(["serve_prep", [[0.0, SERVE_READY], [0.35, SERVE_TROPHY], [1.4, SERVE_TROPHY], [1.6, SERVE_READY]]])
	clips.append(["serve_strike", [[0.0, SERVE_TROPHY], [0.08, SERVE_CONTACT], [0.25, SERVE_FOLLOW], [0.5, SERVE_FOLLOW], [0.7, READY]]])
	return clips


static func _pose(side: String, spin: String, phase: String) -> Dictionary:
	return {
		"fh": {"": {"BACK": FH_BACK, "CONTACT": FH_CONTACT, "FOLLOW": FH_FOLLOW},
			"_slice": {"BACK": FH_SLICE_BACK, "CONTACT": FH_SLICE_CONTACT, "FOLLOW": FH_SLICE_FOLLOW}},
		"bh": {"": {"BACK": BH_BACK, "CONTACT": BH_CONTACT, "FOLLOW": BH_FOLLOW},
			"_slice": {"BACK": BH_SLICE_BACK, "CONTACT": BH_SLICE_CONTACT, "FOLLOW": BH_SLICE_FOLLOW}},
	}[side][spin][phase]


static func clip_names() -> PackedStringArray:
	var names := PackedStringArray()
	for c: Array in clips():
		names.append(c[0])
	return names


## Builds the "swing" AnimationLibrary for this skeleton. `track_prefix` is how the
## AnimationPlayer addresses the skeleton, e.g. "%GeneralSkeleton".
static func build(skel: Skeleton3D, track_prefix: String) -> AnimationLibrary:
	var rig := _Rig.new(skel)
	var lib := AnimationLibrary.new()
	for c: Array in clips():
		var keys: Array = c[1]
		var anim := Animation.new()
		anim.length = keys[-1][0]
		var tracks := {}
		for bone: String in UPPER_BODY:
			if skel.find_bone(bone) < 0:
				continue
			var t := anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(t, NodePath("%s:%s" % [track_prefix, bone]))
			anim.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
			tracks[bone] = t
		for k: Array in keys:
			var rotations := rig.pose_rotations(k[1])
			for bone: String in tracks:
				anim.rotation_track_insert_key(tracks[bone], k[0], rotations[bone])
		lib.add_animation(c[0], anim)
	return lib


## Rest-pose measurements of one skeleton, and the math to turn a pose into bone rotations.
class _Rig:
	var skel: Skeleton3D
	var body: Quaternion        ## body frame (left, up, forward) -> skeleton space
	var dirs := {}              ## bone -> rest direction toward its child joint, in body frame

	func _init(s: Skeleton3D) -> void:
		skel = s
		var left := (_pos("LeftUpperArm") - _pos("RightUpperArm")).normalized()
		var up := (_pos("Head") - _pos("Hips")).normalized()
		var fwd := left.cross(up).normalized()
		up = fwd.cross(left).normalized()
		body = Basis(left, up, fwd).get_rotation_quaternion()
		for arm: String in ["Right", "Left"]:
			dirs[arm + "UpperArm"] = body.inverse() * (_pos(arm + "LowerArm") - _pos(arm + "UpperArm")).normalized()
			dirs[arm + "LowerArm"] = body.inverse() * (_pos(arm + "Hand") - _pos(arm + "LowerArm")).normalized()

	func _pos(bone: String) -> Vector3:
		return skel.get_bone_global_rest(skel.find_bone(bone)).origin

	## Local rotation for `bone` so it ends up rotated by `q` (body frame) relative to its parent.
	func _local(bone: String, q: Quaternion) -> Quaternion:
		var i := skel.find_bone(bone)
		var rest_local := skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var rest_global := skel.get_bone_global_rest(i).basis.get_rotation_quaternion()
		var q_skel := body * q * body.inverse()
		return (rest_local * (rest_global.inverse() * q_skel * rest_global)).normalized()

	func pose_rotations(pose: Dictionary) -> Dictionary:
		var out := {}
		var torso := Quaternion(Vector3.UP, deg_to_rad(pose.turn)) * Quaternion(Vector3.RIGHT, deg_to_rad(pose.lean))
		var torso_bones := TORSO.filter(func(b): return skel.find_bone(b) >= 0)
		var part := Quaternion.IDENTITY.slerp(torso, 1.0 / maxf(1.0, torso_bones.size()))
		for b: String in torso_bones:
			out[b] = _local(b, part)
		# Keep the eyes roughly on the ball: the head turns back most of the shoulder turn.
		out["Head"] = _local("Head", Quaternion(Vector3.UP, deg_to_rad(-pose.turn * 0.7)) * Quaternion(Vector3.RIGHT, deg_to_rad(-pose.lean * 0.5)))
		for b: String in ["Neck", "RightShoulder", "LeftShoulder", "RightHand", "LeftHand"]:
			out[b] = _local(b, Quaternion.IDENTITY)
		for arm: Array in [["Right", pose.R], ["Left", pose.L]]:
			var upper_dir: Vector3 = arm[1][0].normalized()
			var fore_dir: Vector3 = arm[1][1].normalized()
			var q_upper := Quaternion(dirs[arm[0] + "UpperArm"], upper_dir)
			var q_fore := Quaternion(dirs[arm[0] + "LowerArm"], q_upper.inverse() * fore_dir)
			out[arm[0] + "UpperArm"] = _local(arm[0] + "UpperArm", q_upper)
			out[arm[0] + "LowerArm"] = _local(arm[0] + "LowerArm", q_fore)
		return out
