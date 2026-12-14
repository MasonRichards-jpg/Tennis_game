class_name ScoreKeeper
extends RefCounted
## Scoring interface. The match only uses these methods, so full tennis scoring
## (15/30/40, deuce, games, sets, tiebreaks, serve rotation, change of ends) can be a new
## subclass without touching match.gd.

var team_names: PackedStringArray = ["You", "Bot"]


func point_won(_team: int) -> void:
	pass


## Which team serves the next point.
func server() -> int:
	return 0


## +1 = serve from the deuce side (the server's right), -1 = the ad side (their left).
func serve_side() -> int:
	return 1


func is_over() -> bool:
	return false


func display() -> String:
	return ""
