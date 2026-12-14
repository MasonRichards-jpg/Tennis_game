class_name BallPhysics
extends RefCounted
## Deterministic ball simulation as pure static functions over BallState.
##
## Why not Godot's RigidBody3D? The built-in physics engine isn't deterministic across
## machines and can't easily be rewound/re-simulated. Owning the integrator means the same
## code runs on a server, on clients for prediction, in the bot (to predict where the ball
## goes) and in the shot solver (to find a launch velocity) - and they all agree.
##
## Forces: gravity, quadratic air drag, and the Magnus effect (spin x velocity), which is
## what makes topspin dip and backspin (slice) float.

const RADIUS := 0.0335            ## real tennis ball radius (the mesh is drawn bigger)
const SUBSTEP := 1.0 / 240.0      ## integration step; a 60 Hz tick runs 4 substeps
const GRAVITY := 9.81
const DRAG := 0.015               ## accel = -DRAG*|v|*v  (real ball ~0.02, lowered for arcade feel)
const MAGNUS := 0.0006            ## accel = MAGNUS * (spin x v)
const SPIN_DECAY := 0.1           ## fraction of spin lost per second in the air
const RESTITUTION := 0.75         ## vertical bounciness of the court
const GROUND_GRIP := 0.62         ## horizontal speed kept on a spin-less bounce
const SPIN_KICK := 0.0003         ## topspin keeps more speed ("kicks"), slice skids and slows
const SPIN_KEEP_ON_BOUNCE := 0.5
const ROLL_SPEED := 0.6           ## below this vertical speed at ground contact the ball rolls
const ROLL_FRICTION := 1.5

enum Event { BOUNCE, NET }


## One sample of a predicted trajectory.
class Sample:
	var time := 0.0
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var bounces := 0           ## bounces so far, including one that happened at this sample
	var bounced_here := false


## Advances `s` by `dt` seconds. Returns events as [{type: Event, position: Vector3}].
static func advance(s: BallState, dt: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var steps := maxi(1, roundi(dt / SUBSTEP))
	var h := dt / steps
	for i in steps:
		var e := substep(s, h)
		if e != -1:
			events.append({"type": e, "position": s.position})
	return events


## Free flight only (no collisions). Shared by the solver so it matches the real sim.
static func integrate(s: BallState, h: float) -> void:
	var v := s.velocity
	var acc := Vector3(0.0, -GRAVITY, 0.0) - DRAG * v.length() * v + MAGNUS * s.spin.cross(v)
	s.velocity = v + acc * h       # semi-implicit Euler: update v first, then x with new v
	s.position += s.velocity * h
	s.spin *= 1.0 - SPIN_DECAY * h


## One substep including net and ground collisions. Returns an Event or -1.
static func substep(s: BallState, h: float) -> int:
	var prev := s.position
	integrate(s, h)

	if prev.z * s.position.z < 0.0:  # crossed the net plane this substep
		var t := prev.z / (prev.z - s.position.z)
		var c := prev.lerp(s.position, t)
		if absf(c.x) <= CourtDims.net_half_span() and c.y - RADIUS < CourtDims.net_height_at(c.x):
			_hit_net(s, prev, c)
			return Event.NET

	if s.position.y < RADIUS:
		if s.velocity.y < -ROLL_SPEED:
			_bounce(s)
			return Event.BOUNCE
		_roll(s, h)
	return -1


## Signed topspin amount (rad/s): + = topspin, - = backspin/slice, relative to travel direction.
static func topspin_of(s: BallState) -> float:
	var flat := Vector3(s.velocity.x, 0.0, s.velocity.z)
	if flat.length_squared() < 1e-6:
		return 0.0
	return s.spin.dot(Vector3.UP.cross(flat.normalized()))


## Spin vector producing `amount` of topspin for a ball travelling along `dir` (+ = topspin).
static func spin_for(dir: Vector3, amount: float) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	return Vector3.UP.cross(flat) * amount


static func _bounce(s: BallState) -> void:
	var ts := topspin_of(s)
	var grip := clampf(GROUND_GRIP + ts * SPIN_KICK, 0.4, 0.8)
	var lift := clampf(1.0 + ts * 0.0003, 0.7, 1.1)  # slice stays low
	var v := s.velocity
	s.velocity = Vector3(v.x * grip, -v.y * RESTITUTION * lift, v.z * grip)
	s.position.y = RADIUS
	s.spin *= SPIN_KEEP_ON_BOUNCE


static func _roll(s: BallState, h: float) -> void:
	s.position.y = RADIUS
	var flat := Vector3(s.velocity.x, 0.0, s.velocity.z)
	var speed := flat.length()
	s.velocity = Vector3.ZERO
	if speed > 0.0:
		s.velocity = flat * (maxf(0.0, speed - ROLL_FRICTION * h) / speed)
	s.spin = Vector3.ZERO


static func _hit_net(s: BallState, prev: Vector3, contact: Vector3) -> void:
	var side := signf(prev.z)
	s.position = Vector3(contact.x, maxf(contact.y, RADIUS), side * (RADIUS + 0.02))
	s.velocity = Vector3(s.velocity.x * 0.3, minf(s.velocity.y, 0.0) * 0.3, -s.velocity.z * 0.12)
	s.spin *= 0.2


## Simulates a copy of `s` forward and returns one Sample per `sample_every` seconds
## (plus one at every bounce). Used by the AI to read the ball.
static func predict(s: BallState, duration: float, sample_every := SUBSTEP * 2.0) -> Array[Sample]:
	var out: Array[Sample] = []
	var sim := s.copy()
	var t := 0.0
	var bounces := 0
	var since_sample := 0.0
	while t < duration:
		var e := substep(sim, SUBSTEP)
		t += SUBSTEP
		since_sample += SUBSTEP
		var bounced := e == Event.BOUNCE
		if bounced:
			bounces += 1
		if bounced or since_sample >= sample_every:
			since_sample = 0.0
			var smp := Sample.new()
			smp.time = t
			smp.position = sim.position
			smp.velocity = sim.velocity
			smp.bounces = bounces
			smp.bounced_here = bounced
			out.append(smp)
	return out
