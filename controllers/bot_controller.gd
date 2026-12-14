class_name BotController
extends PlayerController
## A simple AI that uses the same PlayerInput as a human, so it obeys the same movement and
## shot rules. It "reads" the ball by running BallPhysics.predict() (the real simulation)
## after a reaction delay, picks a contact point after the bounce, runs to stand in the
## sweet spot for it, and swings just before the ball arrives.

@export var reaction_time := 0.2
@export var position_error := 0.4        ## m of random error where it stands (-> imperfect contact)
@export var misjudge_chance := 0.3       ## sometimes it reads the ball badly...
@export var misjudge_error := 1.2        ## ...and ends up stretched or jammed
@export var leave_out_chance := 0.75     ## chance to correctly let a ball that's going out go
@export var slice_chance := 0.25
@export var max_charge := 1.0            ## how hard it's willing to hit (0..1)
@export var drop_chance := 0.2           ## when the opponent is camped deep and we're not
@export var lob_chance := 0.6            ## when the opponent is up at the net
@export var aim_margin_min := 0.25       ## riskiest aim: this far inside the lines
@export var aim_margin_max := 1.4        ## safest aim
@export var serve_delay := 0.9          ## pause before tossing
@export var serve_timing_error := 0.25   ## m of random error in strike height (-> serve quality)
@export var first_serve_flat_chance := 0.7
@export var second_serve_flat_chance := 0.15

const SWING_LEAD := 0.17   ## swing this long before planned contact (window is 0.3s)
const CONTACT_MIN_HEIGHT := 0.55
const CONTACT_MAX_HEIGHT := 1.35

var _rng := RandomNumberGenerator.new()
var _planned_serial := -1
var _react_timer := 0.0
var _has_plan := false
var _leaving := false
var _swung := false
var _stand := Vector3.ZERO
var _contact_in := 0.0
var _swing_kind := PlayerInput.Swing.TOPSPIN
var _charge_for := 0.0                   ## seconds to hold the button before releasing
var _aim := Vector3.ZERO
var _serve_timer := 0.0
var _strike_height := 0.0
var _serve_kind := PlayerInput.Swing.TOPSPIN


func setup(p: TennisPlayer, g: TennisMatch) -> void:
	super(p, g)
	_rng.seed = g.rng.randi()


func sample_input(delta: float) -> PlayerInput:
	var input := PlayerInput.new()
	input.aim = _aim

	if game.state == TennisMatch.State.PRE_POINT:
		_serve_timer = 0.0
		return input  # everyone stands still while the server gets ready
	if game.is_serving(player):
		_serve(input, delta)
		return input
	if game.state == TennisMatch.State.SERVE:
		return input  # receiver waits in position

	if game.rules.expects_ball(player.team):
		if _planned_serial != game.hit_serial:   # a new ball is coming our way
			_planned_serial = game.hit_serial
			_react_timer = reaction_time
			_has_plan = false
			_leaving = false
			_swung = false
		if not _has_plan and not _leaving:
			_react_timer -= delta
			if _react_timer <= 0.0:
				_make_plan()
		if _has_plan:
			_contact_in -= delta
			input.move = _steer_to(_stand)
			if not _swung:
				# Hold the button for _charge_for seconds, releasing at SWING_LEAD before
				# contact. Only start charging once roughly in place (charging slows you).
				var in_place := Vector2(_stand.x - player.position.x, _stand.z - player.position.z).length() < 0.6
				if _contact_in <= SWING_LEAD:
					_swung = true
					input.swing = _swing_kind
				elif _contact_in <= SWING_LEAD + _charge_for and (in_place or player.charging != PlayerInput.Swing.NONE):
					input.charging = _swing_kind
			return input

	input.move = _steer_to(_recovery_spot())
	return input


## Toss after a pause, then strike when the ball falls back to a (slightly noisy) ideal height.
func _serve(input: PlayerInput, delta: float) -> void:
	if not game.ball_tossed:
		_serve_timer += delta
		if _serve_timer >= serve_delay:
			_serve_timer = 0.0
			var flat_chance := first_serve_flat_chance if game.rules.serve_number == 1 else second_serve_flat_chance
			_serve_kind = PlayerInput.Swing.TOPSPIN if _rng.randf() < flat_chance else PlayerInput.Swing.SLICE
			_strike_height = ContactQuality.SERVE_IDEAL_HEIGHT + _rng.randfn(0.0, serve_timing_error)
			_choose_serve_aim()
			input.press = _serve_kind  # toss
		input.aim = _aim
		return
	input.aim = _aim
	var ball := game.ball.state
	if ball.velocity.y < 0.0 and ball.position.y <= _strike_height:
		input.press = _serve_kind


func _choose_serve_aim() -> void:
	var opp := 1 - player.team
	var box := game.serve_box_sign
	var margin := _rng.randf_range(aim_margin_min, aim_margin_max * 0.8)
	# Out wide, at the body, or down the T.
	var x: float = [CourtDims.SINGLES_WIDTH * 0.5 - margin, 2.0, margin][_rng.randi() % 3]
	var depth := CourtDims.SERVICE_LINE_FROM_NET - margin
	_aim = Vector3(x * box, 0.0, CourtDims.side_sign(opp) * depth)


func _make_plan() -> void:
	var samples := BallPhysics.predict(game.ball.state, 4.0)
	var serve := game.rules.phase == RallyRules.Phase.SERVE_FLIGHT
	# Will the first bounce be out? Then (usually) let it go.
	for smp in samples:
		if smp.bounced_here:
			var on_my_side := CourtDims.team_at_z(smp.position.z) == player.team
			var good := CourtDims.in_service_box(smp.position, player.team, game.rules.box_sign) if serve \
				else CourtDims.is_in(smp.position, player.team, game.doubles)
			if on_my_side and not good and _rng.randf() < leave_out_chance:
				_leaving = true
				return
			break

	# Pick the earliest moment after the bounce where the ball is at a comfortable height
	# and we can get there in time. Otherwise the best-effort latest playable moment.
	var chosen: BallPhysics.Sample = null
	var fallback: BallPhysics.Sample = null
	var bounce_time := -1.0
	for smp in samples:
		if smp.bounces == 0:
			continue
		if smp.bounces >= 2:
			break
		if bounce_time < 0.0:
			bounce_time = smp.time
		if smp.position.y > 0.25 and smp.position.y < 2.0:
			fallback = smp
		var comfy := smp.position.y >= CONTACT_MIN_HEIGHT and smp.position.y <= CONTACT_MAX_HEIGHT
		if comfy and smp.time - bounce_time >= 0.12:
			var stand := _stand_for(smp.position)
			var travel := Vector2(stand.x - player.position.x, stand.z - player.position.z).length()
			if travel / TennisPlayer.MAX_SPEED + 0.25 <= smp.time:
				chosen = smp
				break
	if chosen == null:
		chosen = fallback  # can't get there in time: go for it anyway, contact will be poor
	if chosen == null:
		_leaving = true
		return

	_has_plan = true
	_contact_in = chosen.time
	var err := misjudge_error if _rng.randf() < misjudge_chance else position_error
	_stand = _stand_for(chosen.position) + Vector3(_rng.randf_range(-err, err), 0, _rng.randf_range(-err, err) * 0.5)
	_swing_kind = PlayerInput.Swing.SLICE if _rng.randf() < slice_chance else PlayerInput.Swing.TOPSPIN
	_choose_aim()
	_maybe_touch_shot(chosen.position)
	# More time = more charge. Comfortable balls get hit harder.
	var spare := _contact_in - SWING_LEAD - 0.25
	_charge_for = clampf(spare, 0.0, TennisPlayer.CHARGE_TIME) * _rng.randf_range(0.3, max_charge)


## Tactics: drop shot a deep opponent when we're close enough to disguise it, lob a net-rusher.
func _maybe_touch_shot(contact: Vector3) -> void:
	var opponent := game.first_player_of(1 - player.team)
	if opponent == null:
		return
	var their_depth := absf(opponent.position.z)
	var my_depth := absf(contact.z)
	if their_depth < CourtDims.SERVICE_LINE_FROM_NET + 1.0 and _rng.randf() < lob_chance:
		_swing_kind = PlayerInput.Swing.LOB
		_aim.z = signf(_aim.z) * _rng.randf_range(CourtDims.HALF_LENGTH - 3.0, CourtDims.HALF_LENGTH - 1.0)
	elif their_depth > CourtDims.HALF_LENGTH and my_depth < CourtDims.HALF_LENGTH + 0.5 \
			and _rng.randf() < drop_chance:
		_swing_kind = PlayerInput.Swing.DROP
		_aim.x = -signf(opponent.position.x + 0.01) * _rng.randf_range(0.5, 3.0)  # away from them


## Where to stand so the ball passes through our sweet spot (forehand or backhand side).
func _stand_for(ball_pos: Vector3) -> Vector3:
	var side := 1.0 if ball_pos.x >= player.position.x else -1.0
	var f := player.facing()
	return Vector3(ball_pos.x - side * ContactQuality.IDEAL_SIDE, 0.0, ball_pos.z - f * ContactQuality.IDEAL_FORWARD)


func _choose_aim() -> void:
	var opp := 1 - player.team
	var aim_margin := _rng.randf_range(aim_margin_min, aim_margin_max)
	var hw := CourtDims.half_width(game.doubles) - aim_margin
	var x := _rng.randf_range(-hw, hw)
	var opponent := game.first_player_of(opp)
	if opponent and _rng.randf() < 0.6:  # usually aim away from the opponent
		x = -signf(opponent.position.x + 0.01) * _rng.randf_range(hw * 0.3, hw)
	var depth := _rng.randf_range(CourtDims.HALF_LENGTH - 5.5, CourtDims.HALF_LENGTH - aim_margin)
	_aim = Vector3(x, 0.0, CourtDims.side_sign(opp) * depth)


func _recovery_spot() -> Vector3:
	return Vector3(0.0, 0.0, CourtDims.side_sign(player.team) * (CourtDims.HALF_LENGTH + 0.8))


func _steer_to(target: Vector3) -> Vector2:
	var d := Vector2(target.x - player.position.x, target.z - player.position.z)
	var dist := d.length()
	if dist < 0.05:
		return Vector2.ZERO
	return d / dist * clampf(dist / 0.6, 0.0, 1.0)  # ease in on arrival
