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
@export var aim_margin_min := 0.25       ## riskiest aim: this far inside the lines
@export var aim_margin_max := 1.4        ## safest aim
@export var feed_delay := 0.9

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
var _aim := Vector3.ZERO
var _feed_timer := 0.0


func setup(p: TennisPlayer, g: TennisMatch) -> void:
	super(p, g)
	_rng.seed = g.rng.randi()


func sample_input(delta: float) -> PlayerInput:
	var input := PlayerInput.new()
	input.aim = _aim

	if game.is_holding_ball(player):
		_feed_timer += delta
		if _feed_timer >= feed_delay:
			_feed_timer = 0.0
			_choose_aim()
			input.aim = _aim
			input.swing = PlayerInput.Swing.TOPSPIN
		return input
	_feed_timer = 0.0

	if game.rules.phase == RallyRules.Phase.IN_PLAY and game.rules.can_hit(player.team):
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
			if not _swung and _contact_in <= SWING_LEAD:
				_swung = true
				input.swing = _swing_kind
			return input

	input.move = _steer_to(_recovery_spot())
	return input


func _make_plan() -> void:
	var samples := BallPhysics.predict(game.ball.state, 4.0)
	# Will the first bounce be out? Then (usually) let it go.
	for smp in samples:
		if smp.bounced_here:
			var on_my_side := CourtDims.team_at_z(smp.position.z) == player.team
			if on_my_side and not CourtDims.is_in(smp.position, player.team, game.doubles) \
					and _rng.randf() < leave_out_chance:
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
