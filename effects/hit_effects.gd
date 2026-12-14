class_name HitEffects
extends Node3D
## Juice: sparks, flashes, dust puffs and sounds for hits, bounces and the net.
## Purely cosmetic and fire-and-forget: the match calls impact()/bounce()/net() and nothing
## in the simulation ever reads back from here. The sounds are synthesized in code (no audio
## files needed yet); swap in recorded samples later by replacing the streams in _ready().

const POOL_SIZE := 8

var _hit_sound: AudioStreamWAV
var _bounce_sound: AudioStreamWAV
var _net_sound: AudioStreamWAV
var _players: Array[AudioStreamPlayer3D] = []
var _next_player := 0
var _rng := RandomNumberGenerator.new()  # cosmetic randomness only, not the match RNG
var _soft_dot: GradientTexture2D         ## round, soft-edged sprite for sparks and dust


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	_soft_dot = GradientTexture2D.new()
	_soft_dot.gradient = g
	_soft_dot.fill = GradientTexture2D.FILL_RADIAL
	_soft_dot.fill_from = Vector2(0.5, 0.5)
	_soft_dot.fill_to = Vector2(1.0, 0.5)
	_soft_dot.width = 64
	_soft_dot.height = 64
	# [frequency Hz, amplitude, decay seconds] partials + a noise burst = a convincing "pock".
	_hit_sound = _synth([[1050.0, 0.5, 0.012], [1700.0, 0.25, 0.008], [260.0, 0.35, 0.03]], 0.5, 0.004, 0.14)
	_bounce_sound = _synth([[520.0, 0.45, 0.014], [190.0, 0.4, 0.03]], 0.25, 0.003, 0.12)
	_net_sound = _synth([[110.0, 0.5, 0.06], [72.0, 0.4, 0.08]], 0.45, 0.05, 0.3)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 12.0
		p.max_polyphony = 1
		add_child(p)
		_players.append(p)


# --- Public API -------------------------------------------------------------------------------

## A racket hit. `strength` ~0.2 (soft) .. 1.3 (huge), `perfect` adds a shockwave ring.
func impact(pos: Vector3, color: Color, strength: float, perfect: bool) -> void:
	_sparks(pos, color, strength)
	_flash(pos, color, 0.25 + 0.45 * strength)
	if perfect:
		_ring(pos, color, 0.25, 1.1, 0.25, false)
	_play(_hit_sound, pos, lerpf(-8.0, 2.0, clampf(strength, 0.0, 1.0)), 0.85 + 0.3 * strength)


## The ball hit the court. `speed` = ball speed in m/s.
func bounce(pos: Vector3, speed: float) -> void:
	var s := clampf(speed / 25.0, 0.1, 1.0)
	_dust(pos, s)
	_ring(Vector3(pos.x, 0.02, pos.z), Color(1, 1, 1, 0.5), 0.08, 0.35 + 0.4 * s, 0.35, true)
	_play(_bounce_sound, pos, lerpf(-14.0, -3.0, s), 0.9 + 0.2 * s)


func net(pos: Vector3) -> void:
	_play(_net_sound, pos, -4.0, 1.0)


# --- Visual pieces ----------------------------------------------------------------------------

func _sparks(pos: Vector3, color: Color, strength: float) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false  # start only once it's been moved to the right spot
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14 + int(22.0 * clampf(strength, 0.0, 1.3))
	p.lifetime = 0.35
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.5 + 1.5 * strength
	p.initial_velocity_max = 3.0 + 3.0 * strength
	p.gravity = Vector3(0, -9.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	quad.material = _glow_material(color, 4.0, true, true)
	p.mesh = quad
	_spawn(p, pos, 0.6)
	p.restart()


func _dust(pos: Vector3, s: float) -> void:
	var p := CPUParticles3D.new()
	p.emitting = false  # start only once it's been moved to the right spot
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 6 + int(10.0 * s)
	p.lifetime = 0.55
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.6 + 1.4 * s
	p.gravity = Vector3(0, -1.0, 0)
	p.damping_min = 1.5
	p.damping_max = 3.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.45))
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3) * (0.7 + s)
	quad.material = _glow_material(Color(0.85, 0.9, 1.0), 1.0, false, true)
	p.mesh = quad
	_spawn(p, pos + Vector3(0, 0.03, 0), 0.8)
	p.restart()


## A quick bright ball of light at the contact point (blooms with the glow in the environment).
func _flash(pos: Vector3, color: Color, size: float) -> void:
	var m := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12
	sphere.rings = 6
	m.mesh = sphere
	var mat := _glow_material(color.lerp(Color.WHITE, 0.5), 3.0, true)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spawn(m, pos, 0.2)
	m.scale = Vector3.ONE * size * 0.3
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", Vector3.ONE * size, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color", Color(0, 0, 0, 0), 0.14)  # additive: fade to black


## An expanding ring: flat on the ground (bounces) or facing the camera-ish (perfect hits).
func _ring(pos: Vector3, color: Color, from_r: float, to_r: float, time: float, flat: bool) -> void:
	var m := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	m.mesh = torus
	var mat := _glow_material(color, 1.0 if flat else 2.5, true)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spawn(m, pos, time + 0.05)
	if not flat:
		m.rotation.x = PI * 0.5  # stand it up, facing along the court
	m.scale = Vector3(from_r, 1.0 if flat else from_r, from_r)
	var end := Vector3(to_r, 1.0 if flat else to_r, to_r)
	var tw := m.create_tween().set_parallel()
	tw.tween_property(m, "scale", end, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color", Color(0, 0, 0, 0) if mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD else Color(mat.albedo_color, 0.0), time)


## Unshaded, alpha-blended (or additive) material. `energy` > 1 pushes the color into HDR so
## the environment's glow makes it bloom.
func _glow_material(color: Color, energy: float, additive: bool, billboard := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	if billboard:
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_texture = _soft_dot
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = false
	var c := Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	mat.albedo_color = c
	return mat


func _spawn(node: Node3D, pos: Vector3, lifetime: float) -> void:
	add_child(node)
	node.global_position = pos
	get_tree().create_timer(lifetime, false).timeout.connect(node.queue_free)


# --- Sound ------------------------------------------------------------------------------------

func _play(stream: AudioStream, pos: Vector3, volume_db: float, pitch: float) -> void:
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * _rng.randf_range(0.96, 1.04)
	p.play()


## Builds a short mono 16-bit sound from decaying sine partials plus a noise burst.
func _synth(partials: Array, noise_amp: float, noise_decay: float, length: float) -> AudioStreamWAV:
	var rate := 44100
	var n := int(length * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var noise_rng := RandomNumberGenerator.new()
	noise_rng.seed = 1234
	for i in n:
		var t := float(i) / rate
		var v := noise_rng.randf_range(-1.0, 1.0) * noise_amp * exp(-t / noise_decay)
		for part: Array in partials:
			v += part[1] * sin(TAU * part[0] * t) * exp(-t / part[2])
		v *= minf(1.0, t / 0.0015)  # 1.5 ms attack to avoid a click
		data.encode_s16(i * 2, int(clampf(v * 0.6, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
