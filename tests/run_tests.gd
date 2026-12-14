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


func test_rally_rules() -> void:
	print("rules:")
	var r := RallyRules.new()
	r.start_point(0)
	check(r.can_hit(0) and not r.can_hit(1), "only the server can start the point")
	r.on_hit(0)
	r.on_bounce(Vector3(1, 0, -5))
	check(r.phase == RallyRules.Phase.IN_PLAY, "in-court bounce keeps the rally going")
	r.on_bounce(Vector3(1, 0, -12))
	check(r.winner == 0 and r.call == "WINNER", "second bounce = point to the hitter")

	r.start_point(0)
	r.on_hit(0)
	r.on_bounce(Vector3(4.3, 0, -5))
	check(r.winner == 1 and r.call == "OUT", "wide of the singles line is OUT")

	r.start_point(1)
	r.on_hit(1)
	r.on_net()
	r.on_bounce(Vector3(0, 0, -0.5))
	check(r.winner == 0 and r.call == "NET", "ball into the net = point to the receiver")

	r.start_point(0)
	r.on_hit(0)
	check(not r.can_hit(0) and r.can_hit(1), "no double hits")
	r.doubles = true
	r.on_bounce(Vector3(5.0, 0, -5))
	check(r.phase == RallyRules.Phase.IN_PLAY, "doubles alley is in for doubles")
