class_name TennisMatch
extends Node3D
## The match controller: owns the single fixed-order simulation tick and the point flow.
##
## Everything gameplay-related happens inside _physics_process in this order:
##   1. every controller produces a PlayerInput
##   2. every player simulates (movement, swing window)
##   3. serves (toss/strike) and swings that reach the ball become shots
##   4. the ball simulates; its events (bounce, net) go to the referee (RallyRules)
## One owner + fixed order = deterministic, which is what server-authoritative netcode with
## client prediction needs (the server runs this tick; clients re-run it to predict).

enum State { PRE_POINT, SERVE, PLAY, BETWEEN_SERVES, POINT_OVER }

const PLAYER_SCENE := preload("res://entities/player/player.tscn")
const TEAM_COLORS: Array[Color] = [Color(0.2, 0.55, 1.0), Color(0.95, 0.3, 0.25)]
const TEAM_MODELS: Array[PackedScene] = [
	preload("res://entities/characters/player_male.tscn"),
	preload("res://entities/characters/bot_female.tscn"),
]
const PRE_POINT_TIME := 0.8
const BETWEEN_SERVES_TIME := 1.1
const POINT_OVER_TIME := 1.8
const HIT_NOW_QUALITY := 0.92   ## during a swing, hit immediately once contact is this good
const CATCH_HEIGHT := 1.3       ## an unhit toss falling below this is caught and re-tossed

@export var players_per_team := 1  ## 2 = doubles (spawning, rules and aiming already handle it)
@export var team_controllers: PackedStringArray = ["human", "bot"]
@export var rng_seed := 0          ## 0 = random. Fixed seeds make matches reproducible.
@export var show_landing_marker := true   ## ring where the ball will bounce, closing in as it arrives
@export var show_contact_preview := true  ## sweet-spot discs light up with your predicted contact

var doubles := false
var rules := RallyRules.new()
var score: ScoreKeeper = SimpleScore.new()
var players: Array[TennisPlayer] = []
var state := State.PRE_POINT
var state_time := 0.0
var server: TennisPlayer
var ball_tossed := false           ## the server has tossed the ball and may strike it
var server_x_sign := 1.0           ## which side of the centre mark the server stands (+X / -X)
var serve_box_sign := -1.0         ## x sign of the service box the serve must land in
var _serve_press := PlayerInput.Swing.NONE
var hit_serial := 0                ## increments on every hit; lets AI detect "new ball"
var rng := RandomNumberGenerator.new()
var autoplay := false              ## `-- --autoplay` on the command line: bot vs bot
var _prediction: Array[BallPhysics.Sample] = []  ## trajectory of the ball since the last hit
var _prediction_age := 0.0         ## seconds since that prediction was made
var _landing_eta := 0.0
var _landing_total := 1.0

@onready var ball: Ball = $Ball
@onready var camera: MatchCamera = $Camera
@onready var hud: Hud = $HUD
@onready var players_root: Node3D = $Players
@onready var aim_marker: Node3D = $AimMarker
@onready var bounce_marker: MeshInstance3D = $BounceMarker
@onready var landing_marker: MeshInstance3D = $LandingMarker
var effects: HitEffects


func _ready() -> void:
	autoplay = "--autoplay" in OS.get_cmdline_user_args()
	rng.seed = rng_seed if rng_seed != 0 else Time.get_ticks_usec()
	doubles = players_per_team > 1
	effects = HitEffects.new()
	effects.name = "Effects"
	add_child(effects)
	rules.doubles = doubles
	_spawn_players()
	bounce_marker.visible = false
	landing_marker.visible = false
	hud.set_score(score.display())
	_start_pre_point()
	camera.snap()


func _spawn_players() -> void:
	var has_human := false
	for team in 2:
		for slot in players_per_team:
			var p: TennisPlayer = PLAYER_SCENE.instantiate()
			p.team = team
			p.slot = slot
			p.body_color = TEAM_COLORS[team]
			p.model_scene = TEAM_MODELS[team]
			p.name = "Team%d_Player%d" % [team, slot]
			players_root.add_child(p)
			# The "human" slot is the local player: camera + readability aids follow them.
			# With --autoplay a bot drives that player instead of the keyboard/mouse.
			var is_local := team_controllers[team] == "human" and slot == 0
			var c: PlayerController
			if is_local and not autoplay:
				var h := HumanController.new()
				h.camera = camera
				h.aim_marker = aim_marker
				c = h
				has_human = true
			else:
				c = BotController.new()
			if is_local:
				camera.follow = p
				camera.side_team = team
				if show_contact_preview:
					var guide := SweetSpotGuide.new()
					guide.name = "SweetSpotGuide"
					p.add_child(guide)
					guide.setup(p.facing())
					p.sweet_spot_guide = guide
			c.name = "Controller"
			p.add_child(c)
			c.setup(p, self)
			p.controller = c
			players.append(p)
	aim_marker.visible = has_human
	if camera.follow == null:
		camera.follow = players[0]


func first_player_of(team: int) -> TennisPlayer:
	for p in players:
		if p.team == team:
			return p
	return null


func is_serving(p: TennisPlayer) -> bool:
	return state == State.SERVE and p == server


func _physics_process(delta: float) -> void:
	state_time += delta
	for p in players:
		p.input = p.controller.sample_input(delta)
	var serving := state == State.PRE_POINT or state == State.SERVE
	if serving:
		_take_server_input()
	for p in players:
		p.simulate(delta)
	if serving:
		_clamp_server_position()
	_report_swing_starts()

	match state:
		State.PRE_POINT:
			_hold_ball_for_serve()
			if state_time >= PRE_POINT_TIME:
				_begin_serve(true)
		State.SERVE:
			_update_serve(delta)
		State.PLAY:
			_process_swings(delta)
			_step_ball(delta)
			if rules.phase == RallyRules.Phase.DEAD:
				_on_point_over()
			elif rules.phase == RallyRules.Phase.REPLAY:
				_on_serve_replay()
		State.BETWEEN_SERVES:
			_step_ball(delta)
			if state_time >= BETWEEN_SERVES_TIME:
				_place_players_for_serve()
				_begin_serve(false)
		State.POINT_OVER:
			_step_ball(delta)
			if state_time >= POINT_OVER_TIME:
				_start_pre_point()
	_update_readability(delta)


func _set_state(s: State) -> void:
	state = s
	state_time = 0.0


func _start_pre_point() -> void:
	server = first_player_of(score.server())
	# Deuce side = the server's right. A player facing -Z has their right at +X.
	server_x_sign = score.serve_side() * -server.facing()
	serve_box_sign = -server_x_sign  # serves go cross-court
	_place_players_for_serve()
	_set_state(State.PRE_POINT)
	rules.phase = RallyRules.Phase.IDLE
	ball_tossed = false
	_hold_ball_for_serve()
	_prediction.clear()
	landing_marker.visible = false
	bounce_marker.visible = false
	ball.reset_physics_interpolation()
	hud.show_prompt("")


func _place_players_for_serve() -> void:
	var receiver_placed := false
	for p in players:
		var sgn := CourtDims.side_sign(p.team)
		var pos: Vector3
		if p == server:
			pos = Vector3(server_x_sign * 0.8, 0.0, sgn * (CourtDims.HALF_LENGTH + 0.3))
		elif p.team == server.team:  # doubles partner waits at the net
			pos = Vector3(-server_x_sign * 2.5, 0.0, sgn * (CourtDims.SERVICE_LINE_FROM_NET * 0.5 + 0.5))
		elif not receiver_placed:    # receiver lines up behind the target box
			receiver_placed = true
			pos = Vector3(serve_box_sign * 2.2, 0.0, sgn * (CourtDims.HALF_LENGTH + 0.8))
		else:                        # receiver's partner
			pos = Vector3(-serve_box_sign * 2.5, 0.0, sgn * (CourtDims.SERVICE_LINE_FROM_NET + 0.5))
		p.teleport(pos)


func _begin_serve(first_serve: bool) -> void:
	ball_tossed = false
	if first_serve:
		rules.start_point(server.team, serve_box_sign)
	else:
		rules.start_serve()
	_set_state(State.SERVE)
	if server.controller is HumanController:
		hud.show_prompt("%s serve: click to toss, click again near the top  (LMB flat  /  RMB slice)" %
			("1st" if rules.serve_number == 1 else "2nd"))


## While serving, the swing buttons mean "toss" / "strike" instead of opening a groundstroke
## window, and the server may only shuffle along the baseline (and not at all once tossed).
func _take_server_input() -> void:
	_serve_press = server.input.press if state == State.SERVE else PlayerInput.Swing.NONE
	if _serve_press == PlayerInput.Swing.LOB:
		_serve_press = PlayerInput.Swing.TOPSPIN
	elif _serve_press == PlayerInput.Swing.DROP:
		_serve_press = PlayerInput.Swing.SLICE
	server.input.swing = PlayerInput.Swing.NONE
	server.input.charging = PlayerInput.Swing.NONE
	server.input.move = Vector2.ZERO if ball_tossed else Vector2(server.input.move.x, 0.0)


func _clamp_server_position() -> void:
	var sgn := CourtDims.side_sign(server.team)
	var x := clampf(server.position.x * server_x_sign, 0.15, CourtDims.SINGLES_WIDTH * 0.5 - 0.3)
	server.position = Vector3(x * server_x_sign, 0.0, sgn * (CourtDims.HALF_LENGTH + 0.3))


## The ball sits in the server's left hand until the toss.
func _hold_ball_for_serve() -> void:
	var f := server.facing()  # a player's left is +X * facing, their forward is +Z * facing
	ball.hold_at(server.position + Vector3(f * 0.3, 1.05, f * 0.3))


func _update_serve(delta: float) -> void:
	if not ball_tossed:
		_hold_ball_for_serve()
		if _serve_press != PlayerInput.Swing.NONE:
			_toss()
		return
	_step_ball(delta)  # the referee ignores bounces until the serve is struck
	if _serve_press != PlayerInput.Swing.NONE:
		var c := ContactQuality.evaluate_serve(ball.state.position.y, ball.state.velocity.y)
		if c.in_range:
			_serve_hit(_serve_press, c)
			return
	if ball.state.velocity.y < 0.0 and ball.state.position.y < CATCH_HEIGHT:
		ball_tossed = false  # let it drop: caught, toss again (no penalty)
		server.on_serve_caught()


## Toss so the ball peaks at SERVE_TOSS_APEX slightly in front of the hitting shoulder.
func _toss() -> void:
	ball_tossed = true
	var f := server.facing()
	var start := ball.state.position
	var peak := server.position + Vector3(-f * 0.2, 0.0, f * 0.5)
	var vy := sqrt(2.0 * BallPhysics.GRAVITY * (ContactQuality.SERVE_TOSS_APEX - start.y)) * 1.015
	var rise_time := vy / BallPhysics.GRAVITY
	ball.launch(Vector3(peak.x - start.x, 0.0, peak.z - start.z) / rise_time + Vector3.UP * vy, Vector3.ZERO)
	server.on_serve_toss()


func _serve_hit(kind: PlayerInput.Swing, c: ContactQuality.Result) -> void:
	var profile := ShotProfile.serve_for(kind)
	var receiver := 1 - server.team
	var target := CourtDims.clamp_to_service_box(server.input.aim, receiver, serve_box_sign, 0.05)
	var sol := _launch_shot(server, profile, c.quality, target, receiver)
	ball_tossed = false
	server.on_serve_hit(kind)
	_set_state(State.PLAY)
	if server.controller is HumanController:
		hud.show_prompt("")
		hud.show_contact(c.label, c.quality, "%s  %d km/h" % [profile.display_name, roundi(sol.velocity.length() * 3.6)])


## A swing opened a short hit window. While it's open, we hit as soon as contact is great,
## or at the moment contact stops improving (the ball passed its best point), or at the
## very end of the window. So clicking slightly early is right; positioning decides quality.
func _process_swings(delta: float) -> void:
	for p in players:
		if p.swing == PlayerInput.Swing.NONE or not rules.can_hit(p.team):
			continue
		var c := ContactQuality.evaluate(p.position, p.facing(), ball.state.position)
		if not c.in_range:
			continue
		p.racket_side = 1.0 if ball.state.position.x >= p.position.x else -1.0
		var last_chance := p.swing_time_left <= delta * 1.01
		if c.quality < HIT_NOW_QUALITY and c.quality >= p.best_quality and not last_chance:
			p.best_quality = c.quality
			continue
		_hit(p, c)
		return  # at most one hit per tick


func _hit(p: TennisPlayer, c: ContactQuality.Result) -> void:
	var profile := ShotProfile.for_swing(p.swing)
	var opp := 1 - p.team
	var target := CourtDims.clamp_to_half(p.input.aim, opp, doubles, 0.0)
	if p.swing == PlayerInput.Swing.DROP:
		var sgn := CourtDims.side_sign(opp)
		target.z = clampf(target.z * sgn, ShotProfile.DROP_MIN_DEPTH, ShotProfile.DROP_MAX_DEPTH) * sgn
	var sol := _launch_shot(p, profile, c.quality, target, opp, p.charge)
	p.on_hit()
	if p.controller is HumanController:
		var power := ("  %d%% charge" % roundi(p.charge * 100.0)) if profile.chargeable and p.charge > 0.05 else ""
		hud.show_contact(c.label, c.quality, "%s  %d km/h%s" % [profile.display_name, roundi(sol.velocity.length() * 3.6), power])


## Shared by groundstrokes and serves: degrade the aimed target by contact quality (shorter,
## random scatter, lower over the net), solve the launch, and hand the ball to the referee.
## `charge` 0..1 scales pace and mishit penalties (ignored for shots that aren't chargeable).
func _launch_shot(p: TennisPlayer, profile: ShotProfile, q: float, target: Vector3, opp: int, charge := 0.0) -> ShotSolver.Solution:
	var power := 1.0
	var risk := 1.0
	if profile.chargeable:
		power = lerpf(ShotProfile.CHARGE_MIN_POWER, ShotProfile.CHARGE_MAX_POWER, charge)
		risk = 1.0 + ShotProfile.CHARGE_EXTRA_ERROR * charge
	var sgn := CourtDims.side_sign(opp)
	target.z = maxf(1.0, target.z * sgn - profile.max_depth_loss * (1.0 - q)) * sgn
	var r := profile.max_scatter * (1.0 - q) * risk * sqrt(rng.randf())
	var a := rng.randf() * TAU
	target += Vector3(cos(a) * r, 0.0, sin(a) * r)
	if target.z * sgn < 0.5:
		target.z = 0.5 * sgn

	var speed := profile.speed * lerpf(profile.weak_speed, 1.0, q) * power
	var spin := profile.spin * lerpf(0.6, 1.0, q)
	var sidespin := profile.sidespin * lerpf(0.6, 1.0, q)
	var clearance := profile.net_clearance - profile.max_clearance_loss * (1.0 - q) * risk
	var sol := ShotSolver.solve(ball.state.position, target, speed, spin, clearance, sidespin)
	_hit_effects(p, profile, q, sol, charge)

	ball.launch(sol.velocity, sol.spin)
	_predict_flight()
	rules.on_hit(p.team)
	hit_serial += 1
	bounce_marker.visible = false
	return sol


## Animation hook: tell players whose swing window just opened which side the ball is on,
## so their model can start the backswing.
func _hit_effects(p: TennisPlayer, profile: ShotProfile, q: float, sol: ShotSolver.Solution, charge: float) -> void:
	var strength := clampf(sol.velocity.length() / 34.0, 0.2, 1.3) * lerpf(0.7, 1.0, q)
	var perfect := q >= ContactQuality.PERFECT
	effects.impact(ball.state.position, profile.color, strength, perfect)
	if p == camera.follow:
		camera.kick(0.12 + 0.3 * charge * q + (0.12 if perfect else 0.0))
	else:
		camera.kick(0.04 * strength)


func _report_swing_starts() -> void:
	for p in players:
		if p.swing_started:
			p.swing_started = false
			var right := Vector3(-p.facing(), 0.0, 0.0)
			p.on_swing_start(1.0 if (ball.state.position - p.position).dot(right) >= 0.0 else -1.0)


func _step_ball(delta: float) -> void:
	for e in ball.simulate(delta):
		if e.type == BallPhysics.Event.NET:
			rules.on_net()
			effects.net(e.position)
		elif e.type == BallPhysics.Event.BOUNCE:
			var pos: Vector3 = e.position
			if not (state == State.SERVE):  # the toss falling back to the hand isn't a bounce
				effects.bounce(pos, ball.state.velocity.length())
			var serve_bounce := rules.phase == RallyRules.Phase.SERVE_FLIGHT
			var first_bounce := serve_bounce or (rules.phase == RallyRules.Phase.IN_PLAY and rules.bounces == 0)
			var good := false
			if serve_bounce:
				good = not rules.touched_net and CourtDims.in_service_box(pos, 1 - rules.server_team, rules.box_sign, RallyRules.LINE_TOLERANCE)
			else:
				var side := CourtDims.team_at_z(pos.z)
				good = side != rules.last_hitter and CourtDims.is_in(pos, side, doubles, RallyRules.LINE_TOLERANCE)
			rules.on_bounce(pos)
			if first_bounce:
				_mark_bounce(pos, good)
				landing_marker.visible = false


func _mark_bounce(pos: Vector3, good: bool) -> void:
	bounce_marker.global_position = Vector3(pos.x, 0.016, pos.z)
	(bounce_marker.material_override as StandardMaterial3D).albedo_color = \
		Color(0.3, 1.0, 0.4, 0.8) if good else Color(1.0, 0.25, 0.2, 0.9)
	bounce_marker.visible = true
	bounce_marker.reset_physics_interpolation()


func _on_serve_replay() -> void:
	hud.show_call(rules.call, Color(1.0, 0.85, 0.4))
	if autoplay:
		print("  %s by %s" % [rules.call, score.team_names[rules.server_team]])
	_set_state(State.BETWEEN_SERVES)


func _on_point_over() -> void:
	score.point_won(rules.winner)
	hud.set_score(score.display())
	var human_won := not autoplay and rules.winner == camera.side_team
	hud.show_call(rules.call, Color(0.5, 1.0, 0.5) if human_won else Color(1.0, 0.85, 0.4))
	if autoplay:
		print("point -> %s  [%s, %d shots]   %s" % [score.team_names[rules.winner], rules.call, rules.shots, score.display()])
	_set_state(State.POINT_OVER)


# --- Readability aids (visual only; they never change the simulation) -----------------------

## Called right after every hit: simulate the new flight once with the real physics and
## reuse it every tick for the landing ring and the sweet-spot preview.
func _predict_flight() -> void:
	_prediction = BallPhysics.predict(ball.state, 4.0, 1.0 / 30.0)
	_prediction_age = 0.0
	landing_marker.visible = false
	for smp in _prediction:
		if smp.bounced_here:
			_landing_total = maxf(smp.time, 0.1)
			_landing_eta = smp.time
			if show_landing_marker:
				landing_marker.global_position = Vector3(smp.position.x, 0.02, smp.position.z)
				landing_marker.visible = true
				landing_marker.reset_physics_interpolation()
			break


func _update_readability(delta: float) -> void:
	_prediction_age += delta
	if landing_marker.visible:
		# The ring starts wide and closes onto the bounce spot as the ball arrives.
		_landing_eta -= delta
		var s := 1.0 + 1.2 * clampf(_landing_eta / _landing_total, 0.0, 1.0)
		landing_marker.scale = Vector3(s, 1.0, s)
	for p in players:
		if p.sweet_spot_guide:
			_update_guide(p)


func _update_guide(p: TennisPlayer) -> void:
	var g := p.sweet_spot_guide
	if state != State.PLAY or not rules.expects_ball(p.team):
		g.show_idle()
		return
	# Best contact you'd get if you stayed exactly where you are now.
	var best := -1.0
	var side := 1.0
	var nearest := INF
	for smp in _prediction:
		if smp.time < _prediction_age:
			continue
		if smp.bounces >= 2:
			break
		if rules.phase == RallyRules.Phase.SERVE_FLIGHT and smp.bounces == 0:
			continue  # a serve can't be volleyed
		if CourtDims.team_at_z(smp.position.z) != p.team:
			continue
		var c := ContactQuality.evaluate(p.position, p.facing(), smp.position)
		if c.in_range and c.quality > best:
			best = c.quality
			side = signf(smp.position.x - p.position.x)
		elif best < 0.0:
			# Not reachable yet: point the red disc toward the side the ball passes closest.
			var d := absf(smp.position.z - p.position.z)
			if d < nearest:
				nearest = d
				side = signf(smp.position.x - p.position.x)
	g.show_preview(best, side)
