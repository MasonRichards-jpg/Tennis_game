class_name Ball
extends Node3D
## The visible ball. Owns a BallState and steps it with BallPhysics when the match asks.
## Everything else here is readability: the mesh is drawn bigger than a real ball
## (standard in tennis games), a blob shadow + a thin height line show how high it is,
## and a fading trail shows speed and the shape of the arc (topspin dip vs slice float).

const TRAIL_LENGTH := 16
const TRAIL_COLOR := Color(0.9, 1.0, 0.3)

var state := BallState.new()
var held := false   ## true while a server holds it before the point starts

var _trail: Array[Vector3] = []

@onready var _shadow: Node3D = $Shadow
@onready var _height_line: Node3D = $HeightLine
@onready var _trail_mm: MultiMeshInstance3D = $Trail


func _ready() -> void:
	# A MultiMesh draws many copies of one mesh in a single draw call: ideal for a trail.
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	sphere.radial_segments = 8
	sphere.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	sphere.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = sphere
	mm.instance_count = TRAIL_LENGTH
	_trail_mm.multimesh = mm
	_update_trail()


func hold_at(pos: Vector3) -> void:
	held = true
	state.position = pos
	state.velocity = Vector3.ZERO
	state.spin = Vector3.ZERO
	_trail.clear()
	_sync()


func launch(velocity: Vector3, spin: Vector3) -> void:
	held = false
	state.velocity = velocity
	state.spin = spin


func simulate(delta: float) -> Array[Dictionary]:
	if held:
		return []
	var events := BallPhysics.advance(state, delta)
	_trail.push_front(state.position)
	if _trail.size() > TRAIL_LENGTH:
		_trail.pop_back()
	_sync()
	return events


func _sync() -> void:
	position = state.position
	var p := state.position
	# Shadow and height line are top_level (they ignore this node's transform), so we place
	# them in world space.
	_shadow.global_position = Vector3(p.x, 0.015, p.z)
	var k := clampf(1.0 - p.y / 8.0, 0.45, 1.0)
	_shadow.scale = Vector3(k, 1.0, k)
	_height_line.visible = p.y > 0.25
	_height_line.global_position = Vector3(p.x, p.y * 0.5, p.z)
	_height_line.scale = Vector3(1.0, maxf(p.y, 0.01), 1.0)
	_update_trail()


func _update_trail() -> void:
	var mm := _trail_mm.multimesh
	for i in TRAIL_LENGTH:
		var t := Transform3D()
		var color := TRAIL_COLOR
		if i < _trail.size() and i > 0:
			var f := float(i) / TRAIL_LENGTH
			t = Transform3D(Basis().scaled(Vector3.ONE * lerpf(1.0, 0.3, f)), _trail[i])
			color.a = lerpf(0.45, 0.0, f)
		else:
			t = Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)  # hidden
		mm.set_instance_transform(i, t)
		mm.set_instance_color(i, color)
