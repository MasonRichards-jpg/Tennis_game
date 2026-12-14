class_name RallyRules
extends RefCounted
## The referee for a single point. Pure logic fed with events (hit, bounce, net), so it can
## be unit-tested and run only on the server in online play. It decides WHO wins the point;
## ScoreKeeper decides what that means for the score.

enum Phase { IDLE, FEED, IN_PLAY, DEAD }

const LINE_TOLERANCE := 0.02

var doubles := false
var phase := Phase.IDLE
var server_team := 0
var last_hitter := -1
var bounces := 0         ## bounces since the last hit
var touched_net := false
var shots := 0           ## hits this point
var winner := -1
var call := ""


## FEED = the server holds the ball and must hit it. A real serve (toss, service box, faults,
## lets) replaces this later: add a SERVE phase and a serve-specific on_bounce check.
func start_point(server: int) -> void:
	phase = Phase.FEED
	server_team = server
	last_hitter = -1
	bounces = 0
	touched_net = false
	shots = 0
	winner = -1
	call = ""


func can_hit(team: int) -> bool:
	match phase:
		Phase.FEED:
			return team == server_team
		Phase.IN_PLAY:
			return team != last_hitter  # volleys are allowed, double hits aren't
	return false


func on_hit(team: int) -> void:
	last_hitter = team
	bounces = 0
	touched_net = false
	shots += 1
	phase = Phase.IN_PLAY


func on_net() -> void:
	if phase == Phase.IN_PLAY:
		touched_net = true


func on_bounce(pos: Vector3) -> void:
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
		_end(last_hitter, "WINNER")


func _end(team: int, reason: String) -> void:
	winner = team
	call = reason
	phase = Phase.DEAD
