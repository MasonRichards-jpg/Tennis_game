class_name CourtDims
extends RefCounted
## Official (ITF) tennis court dimensions in meters, plus helpers for "which side / is it in".
##
## Coordinate convention used everywhere in the project:
##   - Y is up, the ground is y = 0.
##   - The net lies along the X axis at z = 0.
##   - Team 0 plays on the +Z half (near the default camera), team 1 on the -Z half.
## `class_name` registers this script as a global type, so any script can write CourtDims.LENGTH.

const LENGTH := 23.77
const HALF_LENGTH := LENGTH * 0.5
const SINGLES_WIDTH := 8.23
const DOUBLES_WIDTH := 10.97
const SERVICE_LINE_FROM_NET := 6.40
const LINE_WIDTH := 0.05  # official measurements are to the OUTSIDE of the lines
const NET_HEIGHT_CENTER := 0.914
const NET_HEIGHT_POST := 1.07
const NET_POST_OUTSIDE := 0.914  # posts stand this far outside the doubles sidelines
const RUNOFF_BACK := 6.40
const RUNOFF_SIDE := 3.66


static func net_half_span() -> float:
	return DOUBLES_WIDTH * 0.5 + NET_POST_OUTSIDE


## Height of the net tape at a given x (linear approximation of the sag).
static func net_height_at(x: float) -> float:
	var t := clampf(absf(x) / net_half_span(), 0.0, 1.0)
	return lerpf(NET_HEIGHT_CENTER, NET_HEIGHT_POST, t)


## +1 for team 0's half (+Z), -1 for team 1's half (-Z).
static func side_sign(team: int) -> float:
	return 1.0 if team == 0 else -1.0


static func team_at_z(z: float) -> int:
	return 0 if z >= 0.0 else 1


static func half_width(doubles: bool) -> float:
	return (DOUBLES_WIDTH if doubles else SINGLES_WIDTH) * 0.5


## True if a ball touching the ground at `pos` is inside `team`'s half of the court.
## Lines are part of the court, so the outer line edge counts as in.
static func is_in(pos: Vector3, team: int, doubles: bool, tolerance := 0.0) -> bool:
	if absf(pos.x) > half_width(doubles) + tolerance:
		return false
	var depth := pos.z * side_sign(team)
	return depth >= -tolerance and depth <= HALF_LENGTH + tolerance


## Clamps a point onto `team`'s half of the court, `margin` meters inside the lines.
static func clamp_to_half(p: Vector3, team: int, doubles: bool, margin: float, min_depth := 1.0) -> Vector3:
	var hw := half_width(doubles) - margin
	var sgn := side_sign(team)
	var depth := clampf(p.z * sgn, min_depth, HALF_LENGTH - margin)
	return Vector3(clampf(p.x, -hw, hw), 0.0, depth * sgn)


## True if a bounce at `pos` is inside the service box on `team`'s half whose x has the sign
## `box_sign` (+1 = the +X box, -1 = the -X box). Lines count as in.
static func in_service_box(pos: Vector3, team: int, box_sign: float, tolerance := 0.0) -> bool:
	var depth := pos.z * side_sign(team)
	var x := pos.x * box_sign
	return depth >= -tolerance and depth <= SERVICE_LINE_FROM_NET + tolerance \
		and x >= -tolerance and x <= SINGLES_WIDTH * 0.5 + tolerance


## Clamps an aim point into a service box (see in_service_box), `margin` inside the lines.
static func clamp_to_service_box(p: Vector3, team: int, box_sign: float, margin: float) -> Vector3:
	var sgn := side_sign(team)
	var depth := clampf(p.z * sgn, 1.5, SERVICE_LINE_FROM_NET - margin)
	var x := clampf(p.x * box_sign, margin, SINGLES_WIDTH * 0.5 - margin)
	return Vector3(x * box_sign, 0.0, depth * sgn)
