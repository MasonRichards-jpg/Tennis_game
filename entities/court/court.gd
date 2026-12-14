extends Node3D
## Greybox court generated from CourtDims, so the visuals can never drift from the rules.
## Purely visual: the ball runs its own physics (BallPhysics), so there are no colliders here.
## When real art arrives, replace this scene's contents with a modelled court; nothing else
## in the project references these meshes.

const FAR_GROUND_COLOR := Color(0.1, 0.2, 0.12)
const RUNOFF_COLOR := Color(0.2, 0.42, 0.3)
const SURFACE_COLOR := Color(0.16, 0.34, 0.6)
const LINE_COLOR := Color(0.96, 0.96, 0.96)
const NET_COLOR := Color(0.08, 0.08, 0.08, 0.75)
const WINDSCREEN_COLOR := Color(0.06, 0.2, 0.15)
const WINDSCREEN_HEIGHT := 2.4

# Small vertical offsets stop the stacked flat layers from z-fighting.
const RUNOFF_Y := 0.0
const SURFACE_Y := 0.005
const LINE_TOP_Y := 0.012


func _ready() -> void:
	_build_ground()
	_build_windscreens()
	_build_lines()
	_build_net()


func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


func _add_plane(size: Vector2, y: float, color: Color) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(color)
	mi.position.y = y
	add_child(mi)


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


## Dark green screens around the run-off: gives the scene depth and something to cast light on.
## Only the far end (-Z) gets a back screen: one behind the near baseline would block the
## camera's view of a player standing deep.
func _build_windscreens() -> void:
	var half_x := CourtDims.DOUBLES_WIDTH * 0.5 + CourtDims.RUNOFF_SIDE + 0.2
	var half_z := CourtDims.HALF_LENGTH + CourtDims.RUNOFF_BACK + 0.2
	var mat := _material(WINDSCREEN_COLOR)
	var h := WINDSCREEN_HEIGHT
	for sx: float in [-1.0, 1.0]:
		_add_box(Vector3(0.1, h, half_z * 2.0), Vector3(sx * half_x, h * 0.5, 0.0), mat)
	_add_box(Vector3(half_x * 2.0, h, 0.1), Vector3(0.0, h * 0.5, -half_z), mat)


func _build_ground() -> void:
	var runoff := Vector2(
		CourtDims.DOUBLES_WIDTH + 2.0 * CourtDims.RUNOFF_SIDE,
		CourtDims.LENGTH + 2.0 * CourtDims.RUNOFF_BACK)
	_add_plane(runoff + Vector2(40, 40), RUNOFF_Y - 0.01, FAR_GROUND_COLOR)
	_add_plane(runoff, RUNOFF_Y, RUNOFF_COLOR)
	_add_plane(Vector2(CourtDims.DOUBLES_WIDTH, CourtDims.LENGTH), SURFACE_Y, SURFACE_COLOR)


func _build_lines() -> void:
	var mat := _material(LINE_COLOR)
	var lw := CourtDims.LINE_WIDTH
	var h := LINE_TOP_Y - SURFACE_Y
	var y := SURFACE_Y + h * 0.5
	var hl := CourtDims.HALF_LENGTH
	var dw := CourtDims.DOUBLES_WIDTH
	var sw := CourtDims.SINGLES_WIDTH
	var svc := CourtDims.SERVICE_LINE_FROM_NET
	for s in [-1.0, 1.0]:
		_add_box(Vector3(dw, h, lw), Vector3(0, y, s * (hl - lw * 0.5)), mat)          # baseline
		_add_box(Vector3(lw, h, CourtDims.LENGTH), Vector3(s * (dw - lw) * 0.5, y, 0), mat)  # doubles sideline
		_add_box(Vector3(lw, h, CourtDims.LENGTH), Vector3(s * (sw - lw) * 0.5, y, 0), mat)  # singles sideline
		_add_box(Vector3(sw, h, lw), Vector3(0, y, s * (svc - lw * 0.5)), mat)          # service line
		_add_box(Vector3(lw, h, 0.1), Vector3(0, y, s * (hl - 0.05)), mat)              # centre mark
	_add_box(Vector3(lw, h, svc * 2.0), Vector3(0, y, 0), mat)                          # centre service line


func _build_net() -> void:
	var span := CourtDims.net_half_span()
	var net_mat := _material(NET_COLOR)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tape_mat := _material(LINE_COLOR)
	tape_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_add_net_strip(span, -1.0, 0.05, net_mat)  # mesh: from the ground to 5 cm under the tape
	_add_net_strip(span, 0.05, 0.0, tape_mat)  # tape: the top 5 cm

	var post_mat := _material(Color(0.85, 0.85, 0.85))
	for s in [-1.0, 1.0]:
		var post := CylinderMesh.new()
		post.top_radius = 0.04
		post.bottom_radius = 0.04
		post.height = CourtDims.NET_HEIGHT_POST
		var mi := MeshInstance3D.new()
		mi.mesh = post
		mi.material_override = post_mat
		mi.position = Vector3(s * span, CourtDims.NET_HEIGHT_POST * 0.5, 0)
		add_child(mi)


## A vertical strip along the net line, following the sag. Both edges are given as
## "meters below the tape"; a negative bottom means "start at the ground".
func _add_net_strip(span: float, bottom_below_tape: float, top_below_tape: float, mat: Material) -> void:
	var segments := 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var x0 := lerpf(-span, span, float(i) / segments)
		var x1 := lerpf(-span, span, float(i + 1) / segments)
		var t0 := CourtDims.net_height_at(x0)
		var t1 := CourtDims.net_height_at(x1)
		var b0 := 0.0 if bottom_below_tape < 0.0 else t0 - bottom_below_tape
		var b1 := 0.0 if bottom_below_tape < 0.0 else t1 - bottom_below_tape
		var a := Vector3(x0, b0, 0)
		var b := Vector3(x1, b1, 0)
		var c := Vector3(x1, t1 - top_below_tape, 0)
		var d := Vector3(x0, t0 - top_below_tape, 0)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
