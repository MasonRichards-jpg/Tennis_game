class_name SweetSpotGuide
extends Node3D
## Two discs on the ground marking a player's forehand and backhand sweet spots.
## While a ball is coming, the disc on the side the ball will pass lights up with the
## contact quality you'd get if you stayed where you are: red = stretched/jammed,
## yellow = OK, green = sweet spot. It's a teaching aid; turn it off with
## TennisMatch.show_contact_preview once players know the feel.

const DISC_RADIUS := 0.24
const IDLE_COLOR := Color(1, 1, 1, 0.12)

var _discs: Array[MeshInstance3D] = []   # [0] = +X side, [1] = -X side
var _mats: Array[StandardMaterial3D] = []


func setup(facing: float) -> void:
	for side: float in [1.0, -1.0]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = DISC_RADIUS
		mesh.bottom_radius = DISC_RADIUS
		mesh.height = 0.004
		mesh.radial_segments = 24
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = IDLE_COLOR
		var disc := MeshInstance3D.new()
		disc.mesh = mesh
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = Vector3(side * ContactQuality.IDEAL_SIDE, 0.02, facing * ContactQuality.IDEAL_FORWARD)
		add_child(disc)
		_discs.append(disc)
		_mats.append(mat)


func show_idle() -> void:
	for i in 2:
		_mats[i].albedo_color = IDLE_COLOR
		_discs[i].scale = Vector3.ONE


## quality < 0 means "out of reach from here".
func show_preview(quality: float, side: float) -> void:
	var active := 0 if side >= 0.0 else 1
	for i in 2:
		if i != active:
			_mats[i].albedo_color = IDLE_COLOR
			_discs[i].scale = Vector3.ONE
	var color := Color(1.0, 0.15, 0.1, 0.35)  # out of reach
	if quality >= 0.0:
		color = quality_color(quality)
		color.a = lerpf(0.45, 0.85, quality)
	_mats[active].albedo_color = color
	var s := lerpf(1.0, 1.35, maxf(quality, 0.0))
	_discs[active].scale = Vector3(s, 1.0, s)


static func quality_color(q: float) -> Color:
	if q >= ContactQuality.PERFECT:
		return Color(0.25, 1.0, 0.35)
	if q >= ContactQuality.GOOD:
		return Color(1.0, 0.85, 0.2).lerp(Color(0.25, 1.0, 0.35), (q - ContactQuality.GOOD) / (ContactQuality.PERFECT - ContactQuality.GOOD))
	return Color(1.0, 0.2, 0.1).lerp(Color(1.0, 0.85, 0.2), q / ContactQuality.GOOD)
