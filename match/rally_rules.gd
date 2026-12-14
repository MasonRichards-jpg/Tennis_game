class_name RallyRules
extends RefCounted
## The referee for a single point. Pure logic fed with events (hit, bounce, net), so it can
## be unit-tested and run only on the server in online play. It decides WHO wins the point;
## ScoreKeeper decides what that means for the score.
##
## Point flow:  SERVE (server may toss/hit) -> SERVE_FLIGHT (must bounce in the diagonal box)
##   -> IN_PLAY (normal rally) -> DEAD (point decided)
## A fault or let goes to REPLAY instead: the match re-serves without changing the score.

enum Phase { IDLE, SERVE, SERVE_FLIGHT, IN_PLAY, REPLAY, DEAD }

const LINE_TOLERANCE := 0.02

var doubles := false
var phase := Phase.IDLE
var server_team := 0
var box_sign := 1.0      ## x sign of the service box the serve must land in (receiver's half)
var serve_number := 1    ## 1st or 2nd serve
var last_hitter := -1
var bounces := 0         ## bounces since the last hit
var touched_net := false
var shots := 0           ## hits this point (the serve is shot 1)
var winner := -1
var call := ""


## New point: first serve.
func start_point(server: int, target_box_sign: float) -> void:
	server_team = server
	box_sign = target_box_sign
	serve_number = 1
	start_serve()


## (Re)start a serve attempt, keeping serve_number (after a fault it's already 2).
func start_serve() -> void:
	phase = Phase.SERVE
	last_hitter = -1
	bounces = 0
	touched_net = false
	shots = 0
	winner = -1
	call = ""


func can_hit(team: int) -> bool:
	match phase:
		Phase.SERVE:
			return team == server_team
		Phase.IN_PLAY:
			return team != last_hitter  # volleys are allowed, double hits aren't
	return false  # nobody may touch a serve before it bounces


## Is the ball on its way to `team`, i.e. should they be getting ready to hit it?
func expects_ball(team: int) -> bool:
	if phase == Phase.SERVE_FLIGHT:
		return team != server_team
	return phase == Phase.IN_PLAY and can_hit(team)


func on_hit(team: int) -> void:
	last_hitter = team
	bounces = 0
	touched_net = false
	shots += 1
	phase = Phase.SERVE_FLIGHT if phase == Phase.SERVE else Phase.IN_PLAY


func on_net() -> void:
	if phase == Phase.IN_PLAY or phase == Phase.SERVE_FLIGHT:
		touched_net = true


func on_bounce(pos: Vector3) -> void:
	if phase == Phase.SERVE_FLIGHT:
		_judge_serve(pos)
		return
	if phase != Phase.IN_PLAY:
		return
	bounces += 1
	var side := CourtDims.team_at_z(pos.z)
	var receiver := 1 - last_hitter
	if bounces == 1:
		if side == last_hitter:
			_end(receiver, "NET" if touched_net else "SHORT")
		elif not CourtDims.is_in(pos, side, doubles, LINE_TOLERANCE):
			_end(receiver, "OUT")
	else:
		_end(last_hitter, "ACE" if shots == 1 else "WINNER")


func _judge_serve(pos: Vector3) -> void:
	var receiver := 1 - server_team
	if CourtDims.in_service_box(pos, receiver, box_sign, LINE_TOLERANCE):
		if touched_net:
			_replay("LET")
		else:
			phase = Phase.IN_PLAY  # good serve: the receiver must play it before a 2nd bounce
			bounces = 1
	elif serve_number == 1:
		serve_number = 2
		_replay("FAULT")
	else:
		_end(receiver, "DOUBLE FAULT")


func _replay(reason: String) -> void:
	call = reason
	phase = Phase.REPLAY


func _end(team: int, reason: String) -> void:
	winner = team
	call = reason
	phase = Phase.DEAD
