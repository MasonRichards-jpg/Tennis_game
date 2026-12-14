class_name SimpleScore
extends ScoreKeeper
## Placeholder: counts points, serve alternates every two points (like a tiebreak).

var points := PackedInt32Array([0, 0])


func point_won(team: int) -> void:
	points[team] += 1


func server() -> int:
	var played := points[0] + points[1]
	return ((played + 1) >> 1) & 1


func serve_side() -> int:
	return 1 if (points[0] + points[1]) % 2 == 0 else -1


func display() -> String:
	return "%s  %d  -  %d  %s" % [team_names[0], points[0], points[1], team_names[1]]
