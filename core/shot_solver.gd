class_name ShotSolver
extends RefCounted
## Finds a launch velocity that lands the ball on a target point, for a given horizontal
## speed and spin, while clearing the net. No closed form exists with drag + Magnus, so it
## "shoots" with the real integrator: bisect the vertical launch speed until the landing
## distance matches; if the result clips the net, slow the shot down and try again.
## Topspin/backspin act in the vertical plane of travel; sidespin curves it, handled by re-aiming.

const STEP := 1.0 / 120.0   ## coarser than the live sim: plenty accurate, much cheaper
const MAX_FLIGHT := 5.0
const VY_MIN := -10.0
const VY_MAX := 18.0
const BISECT_ITERATIONS := 16
const SLOWDOWN := 0.9
const MAX_ATTEMPTS := 10


class Solution:
	var velocity := Vector3.ZERO
	var spin := Vector3.ZERO
	var landing := Vector3.ZERO
	var net_margin := INF      ## ball bottom above the tape when crossing; INF if it never crosses


static func solve(from: Vector3, target: Vector3, speed: float, topspin: float, clearance: float, sidespin := 0.0) -> Solution:
	# Sidespin bends the ball sideways, so aiming straight at the target misses. Re-aim by the
	# sideways miss and solve again; it converges in a few passes.
	var aim := target
	var best: Solution = null
	var passes := 1 if is_zero_approx(sidespin) else 4
	for i in passes:
		best = _solve_towards(from, aim, speed, topspin, sidespin, clearance)
		var miss := Vector3(target.x - best.landing.x, 0.0, target.z - best.landing.z)
		aim += miss
	return best


static func _solve_towards(from: Vector3, target: Vector3, speed: float, topspin: float, sidespin: float, clearance: float) -> Solution:
	var flat := Vector3(target.x - from.x, 0.0, target.z - from.z)
	var dist := flat.length()
	var dir := Vector3.FORWARD if dist < 0.01 else flat / dist
	var spin := BallPhysics.spin_for(dir, topspin) + Vector3.UP * sidespin
	var h := speed
	var best: Solution = null
	for attempt in MAX_ATTEMPTS:
		var lo := VY_MIN
		var hi := VY_MAX
		for i in BISECT_ITERATIONS:
			var mid := (lo + hi) * 0.5
			var r := _fly(from, dir * h + Vector3.UP * mid, spin)
			if (r.landing - from).dot(dir) < dist:
				lo = mid
			else:
				hi = mid
		best = _fly(from, dir * h + Vector3.UP * ((lo + hi) * 0.5), spin)
		if best.net_margin >= clearance:
			break
		h *= SLOWDOWN
	return best


static func _fly(from: Vector3, velocity: Vector3, spin: Vector3) -> Solution:
	var s := BallState.new()
	s.position = from
	s.velocity = velocity
	s.spin = spin
	var sol := Solution.new()
	sol.velocity = velocity
	sol.spin = spin
	var t := 0.0
	while t < MAX_FLIGHT:
		var prev := s.position
		BallPhysics.integrate(s, STEP)
		t += STEP
		if prev.z * s.position.z < 0.0:
			var c := prev.lerp(s.position, prev.z / (prev.z - s.position.z))
			sol.net_margin = minf(sol.net_margin, c.y - BallPhysics.RADIUS - CourtDims.net_height_at(c.x))
		if s.position.y <= BallPhysics.RADIUS and s.velocity.y < 0.0:
			break
	sol.landing = s.position
	return sol
