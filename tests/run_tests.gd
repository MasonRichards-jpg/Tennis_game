extends SceneTree
## Headless tests for the pure simulation code. Run from the project folder:
##   godot --headless --path . --script res://tests/run_tests.gd
## (A script extending SceneTree can be run directly as the "main loop".)

var failures := 0


func _initialize() -> void:
	test_spin_shapes_trajectory()
	test_solver_lands_on_target()
	test_contact_quality()
	test_rally_rules()
	test_serve_solver()
	test_touch_shots()
	test_charge()
	print("\n%s (%d failures)" % ["ALL PASSED" if failures == 0 else "FAILED", failures])
	quit(1 if failures > 0 else 0)


func check(ok: bool, msg: String) -> void:
	if ok:
		print("  ok   ", msg)
	else:
		failures += 1
		printerr("  FAIL ", msg)


## Runs the live sim until the first bounce; returns [landing, apex_height, hit_net].
func fly(from: Vector3, vel: Vector3, spin: Vector3) -> Array:
	var s := BallState.new()
	s.position = from
	s.velocity = vel
	s.spin = spin
	var apex := from.y
	var net := false
	for i in 600:
		for e in BallPhysics.advance(s, 1.0 / 60.0):
			if e.type == BallPhysics.Event.NET:
				net = true
			if e.type == BallPhysics.Event.BOUNCE:
				return [e.position, apex, net]
		apex = maxf(apex, s.position.y)
	return [s.position, apex, net]


func test_spin_shapes_trajectory() -> void:
	print("spin:")
	var from := Vector3(0, 1.0, 11.5)
	var v := Vector3(0, 4.5, -24)
	var flat: Array = fly(from, v, Vector3.ZERO)
	var top: Array = fly(from, v, BallPhysics.spin_for(v, 380))
	var slc: Array = fly(from, v, BallPhysics.spin_for(v, -220))
	print("    landing z  topspin %.2f  flat %.2f  slice %.2f" % [top[0].z, flat[0].z, slc[0].z])
	print("    apex       topspin %.2f  flat %.2f  slice %.2f" % [top[1], flat[1], slc[1]])
	check(top[0].z > flat[0].z, "topspin dips: lands shorter than a flat ball")
	check(slc[0].z < flat[0].z, "slice floats: lands longer than a flat ball")
	check(slc[1] > top[1], "slice flies higher than topspin")


func test_solver_lands_on_target() -> void:
	print("solver:")
	var cases := [
		[Vector3(0, 1.0, 11.5), Vector3(3, 0, -9), ShotProfile.topspin()],
		[Vector3(-3, 0.8, 12.5), Vector3(-3.5, 0, -10.5), ShotProfile.topspin()],
		[Vector3(2, 0.5, 9), Vector3(-2, 0, -4), ShotProfile.topspin()],
		[Vector3(0, 1.2, 11), Vector3(1, 0, -10), ShotProfile.slice()],
		[Vector3(0, 0.4, 12), Vector3(0, 0, -11), ShotProfile.slice()],
		[Vector3(3, 1.0, -11), Vector3(-2, 0, 9), ShotProfile.topspin()],
	]
	for c: Array in cases:
		var p: ShotProfile = c[2]
		var t0 := Time.get_ticks_usec()
		var sol := ShotSolver.solve(c[0], c[1], p.speed, p.spin, p.net_clearance)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		var res: Array = fly(c[0], sol.velocity, sol.spin)
		var err: float = Vector2(res[0].x - c[1].x, res[0].z - c[1].z).length()
		check(err < 0.35 and not res[2],
			"%s %s -> %s: miss %.2fm, net margin %.2f, speed %.1f, %.1fms" %
			[p.display_name, c[0], c[1], err, sol.net_margin, sol.velocity.length(), ms])


func test_contact_quality() -> void:
	print("contact quality:")
	var p := Vector3(0, 0, 10)
	var facing := -1.0
	var perfect := ContactQuality.evaluate(p, facing, p + Vector3(0.85, 0.95, -0.3))
	var jammed := ContactQuality.evaluate(p, facing, p + Vector3(0.1, 0.9, -0.2))
	var stretched := ContactQuality.evaluate(p, facing, p + Vector3(1.8, 0.6, 0.0))
	var miss := ContactQuality.evaluate(p, facing, p + Vector3(2.5, 1.0, 0.0))
	check(perfect.label == "PERFECT" and perfect.quality > 0.95, "sweet spot is PERFECT (%.2f)" % perfect.quality)
	check(jammed.label == "JAMMED", "ball at the body is JAMMED (%.2f)" % jammed.quality)
	check(stretched.label == "STRETCHED", "ball at full reach is STRETCHED (%.2f)" % stretched.quality)
	check(not miss.in_range, "ball beyond reach can't be hit")


## A legal first serve by team 0 into the -X box on team 1's half.
func serve_in(r: RallyRules) -> void:
	r.start_point(0, -1.0)
	r.on_hit(0)
	r.on_bounce(Vector3(-2, 0, -5))


func test_rally_rules() -> void:
	print("rules:")
	var r := RallyRules.new()
	r.start_point(0, -1.0)
	check(r.can_hit(0) and not r.can_hit(1), "only the server can start the point")
	r.on_hit(0)
	check(not r.can_hit(1) and r.expects_ball(1), "the serve can't be volleyed, but the receiver should get ready")
	r.on_bounce(Vector3(-2, 0, -5))
	check(r.phase == RallyRules.Phase.IN_PLAY and r.can_hit(1), "serve in the diagonal box is good")
	r.on_bounce(Vector3(-2, 0, -12))
	check(r.winner == 0 and r.call == "ACE", "unreturned serve = ACE")

	serve_in(r)
	r.on_hit(1)
	r.on_bounce(Vector3(1, 0, 5))
	check(r.phase == RallyRules.Phase.IN_PLAY, "in-court return keeps the rally going")
	r.on_bounce(Vector3(1, 0, 12))
	check(r.winner == 1 and r.call == "WINNER", "second bounce = point to the hitter")

	serve_in(r)
	r.on_hit(1)
	r.on_bounce(Vector3(4.3, 0, 5))
	check(r.winner == 0 and r.call == "OUT", "wide of the singles line is OUT")

	serve_in(r)
	r.on_hit(1)
	r.on_net()
	r.on_bounce(Vector3(0, 0, -0.5))
	check(r.winner == 0 and r.call == "NET", "ball into the net = point to the opponent")

	serve_in(r)
	r.on_hit(1)
	check(not r.can_hit(1) and r.can_hit(0), "no double hits")
	r.doubles = true
	r.on_bounce(Vector3(5.0, 0, 5))
	check(r.phase == RallyRules.Phase.IN_PLAY, "doubles alley is in for doubles")
	r.doubles = false

	print("serve rules:")
	r.start_point(0, -1.0)
	r.on_hit(0)
	r.on_bounce(Vector3(2, 0, -5))
	check(r.phase == RallyRules.Phase.REPLAY and r.call == "FAULT" and r.serve_number == 2, "wrong box = FAULT, 2nd serve")
	r.start_serve()
	r.on_hit(0)
	r.on_bounce(Vector3(-2, 0, -8))
	check(r.phase == RallyRules.Phase.DEAD and r.winner == 1 and r.call == "DOUBLE FAULT", "long 2nd serve = DOUBLE FAULT")

	r.start_point(1, 1.0)
	r.on_hit(1)
	r.on_net()
	r.on_bounce(Vector3(2, 0, 4))
	check(r.call == "LET" and r.serve_number == 1, "net cord into the box = LET, same serve again")
	r.start_serve()
	r.on_hit(1)
	r.on_net()
	r.on_bounce(Vector3(2, 0, -1))
	check(r.call == "FAULT", "serve into the net = FAULT")


func test_serve_solver() -> void:
	print("serve:")
	var from := Vector3(1.0, 2.85, 12.2)
	for p: ShotProfile in [ShotProfile.flat_serve(), ShotProfile.slice_serve()]:
		for target: Vector3 in [Vector3(-3.6, 0, -5.8), Vector3(-0.3, 0, -5.8)]:
			var sol := ShotSolver.solve(from, target, p.speed, p.spin, p.net_clearance, p.sidespin)
			var res: Array = fly(from, sol.velocity, sol.spin)
			var err: float = Vector2(res[0].x - target.x, res[0].z - target.z).length()
			check(err < 0.4 and not res[2] and CourtDims.in_service_box(res[0], 1, -1.0),
				"%s -> %s: miss %.2fm, %d km/h, net margin %.2f" % [p.display_name, target, err, roundi(sol.velocity.length() * 3.6), sol.net_margin])
	# The slice serve really curves: launch direction differs from the straight line to target.
	var t := Vector3(-2.0, 0, -5.5)
	var sl := ShotProfile.slice_serve()
	var s := ShotSolver.solve(from, t, sl.speed, sl.spin, sl.net_clearance, sl.sidespin)
	var straight := Vector3(t.x - from.x, 0, t.z - from.z).normalized()
	var launched := Vector3(s.velocity.x, 0, s.velocity.z).normalized()
	var bend := rad_to_deg(straight.signed_angle_to(launched, Vector3.UP))
	check(absf(bend) > 1.5, "slice serve is aimed off-line to curve in (%.1f deg)" % bend)


func test_touch_shots() -> void:
	print("lob / drop shot:")
	var from := Vector3(1.0, 0.95, 12.5)
	var lob := ShotProfile.lob()
	var t := Vector3(-1.0, 0, -9.5)
	var sol := ShotSolver.solve(from, t, lob.speed, lob.spin, lob.net_clearance)
	var samples := BallPhysics.predict(_state(from, sol.velocity, sol.spin), 6.0, 1.0 / 120.0)
	var apex := 0.0
	var first: BallPhysics.Sample = null
	for smp in samples:
		apex = maxf(apex, smp.position.y)
		if smp.bounced_here and first == null:
			first = smp
	var miss := Vector2(first.position.x - t.x, first.position.z - t.z).length()
	check(apex > 4.5 and miss < 0.4, "lob: apex %.1fm, lands %.2fm from target, hang time %.1fs" % [apex, miss, first.time])

	var drop := ShotProfile.drop_shot()
	t = Vector3(1.5, 0, -2.5)
	sol = ShotSolver.solve(from, t, drop.speed, drop.spin, drop.net_clearance)
	samples = BallPhysics.predict(_state(from, sol.velocity, sol.spin), 6.0, 1.0 / 120.0)
	var bounces: Array[Vector3] = []
	var peak_after := 0.0
	for smp in samples:
		if smp.bounced_here:
			bounces.append(smp.position)
		if bounces.size() == 1:
			peak_after = maxf(peak_after, smp.position.y)
	miss = Vector2(bounces[0].x - t.x, bounces[0].z - t.z).length()
	var gap := absf(bounces[1].z - bounces[0].z) if bounces.size() > 1 else 99.0
	check(miss < 0.4 and gap < 4.0 and peak_after < 1.0,
		"drop shot: lands %.2fm from target, bounces up %.2fm, 2nd bounce %.1fm later, net margin %.2f" % [miss, peak_after, gap, sol.net_margin])


func _state(pos: Vector3, vel: Vector3, spin: Vector3) -> BallState:
	var s := BallState.new()
	s.position = pos
	s.velocity = vel
	s.spin = spin
	return s


func test_charge() -> void:
	print("charge:")
	var from := Vector3(-2.0, 0.95, 12.0)
	var t := Vector3(2.5, 0, -10.0)
	var p := ShotProfile.topspin()
	var times := []
	for power: float in [ShotProfile.CHARGE_MIN_POWER, ShotProfile.CHARGE_MAX_POWER]:
		var sol := ShotSolver.solve(from, t, p.speed * power, p.spin, p.net_clearance)
		var land: BallPhysics.Sample = null
		for smp in BallPhysics.predict(_state(from, sol.velocity, sol.spin), 4.0, 1.0 / 240.0):
			if smp.bounced_here:
				land = smp
				break
		var err := Vector2(land.position.x - t.x, land.position.z - t.z).length()
		times.append(land.time)
		check(err < 0.3 and sol.net_margin > 0.0, "power x%.2f: %d km/h, lands %.2fm from target in %.2fs" % [power, roundi(sol.velocity.length() * 3.6), err, land.time])
	check(times[1] < times[0] * 0.85, "full charge gets there noticeably sooner")
