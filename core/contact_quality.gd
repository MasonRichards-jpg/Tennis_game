class_name ContactQuality
extends RefCounted
## How well is the player positioned to hit the ball? This is the core of the skill ceiling:
## the ideal contact point is beside the body (forehand or backhand side), slightly in front,
## around waist height. Too close = jammed, too far = stretched; both cost power and accuracy.

const IDEAL_SIDE := 0.85        ## m to the side of the body's centre
const IDEAL_FORWARD := 0.3      ## m in front, toward the net
const IDEAL_HEIGHT := 0.95
const HEIGHT_BAND := 0.45       ## no height penalty within +/- this of the ideal
const REACH := 1.9              ## max horizontal distance at which the racket can reach
const MAX_HEIGHT := 2.5
const ZERO_QUALITY_ERROR := 1.2 ## positioning error (m) at which quality bottoms out
const JAM_SIDE := 0.45

const PERFECT := 0.85
const GOOD := 0.55


class Result:
	var in_range := false
	var quality := 0.0   ## 0..1
	var label := ""


# --- Serve -----------------------------------------------------------------------------------
# The serve is a timing skill: the ball is tossed, and quality depends on how high it is when
# you click (strike near the top of the toss). Unlike groundstrokes it hits on the click.
const SERVE_TOSS_APEX := 2.95     ## the toss peaks at this height (m)
const SERVE_IDEAL_HEIGHT := 2.85  ## ideal strike height: just under the peak
const SERVE_HEIGHT_BAND := 0.1    ## no penalty within +/- this
const SERVE_ZERO_QUALITY := 0.55  ## height error (m) at which quality bottoms out
const SERVE_MIN_HEIGHT := 1.9     ## below this you can't serve it (it will be caught/re-tossed)


static func evaluate_serve(ball_height: float, ball_vertical_speed: float) -> Result:
	var r := Result.new()
	r.in_range = ball_height >= SERVE_MIN_HEIGHT
	var err := maxf(0.0, absf(ball_height - SERVE_IDEAL_HEIGHT) - SERVE_HEIGHT_BAND)
	r.quality = clampf(1.0 - err / SERVE_ZERO_QUALITY, 0.0, 1.0)
	if r.quality >= PERFECT:
		r.label = "PERFECT"
	elif ball_vertical_speed > 0.0:
		r.label = "EARLY"
	else:
		r.label = "LATE"
	return r


static func evaluate(player_pos: Vector3, facing: float, ball_pos: Vector3) -> Result:
	var r := Result.new()
	var rel := ball_pos - player_pos
	if Vector2(rel.x, rel.z).length() > REACH or rel.y > MAX_HEIGHT:
		return r
	r.in_range = true
	var side := absf(rel.x)
	var forward := rel.z * facing
	var height_err := maxf(0.0, absf(rel.y - IDEAL_HEIGHT) - HEIGHT_BAND)
	var err := Vector3(side - IDEAL_SIDE, height_err, (forward - IDEAL_FORWARD) * 0.8).length()
	r.quality = clampf(1.0 - err / ZERO_QUALITY_ERROR, 0.0, 1.0)
	if side < JAM_SIDE and r.quality < PERFECT:
		r.label = "JAMMED"
	elif r.quality >= PERFECT:
		r.label = "PERFECT"
	elif r.quality >= GOOD:
		r.label = "GOOD"
	else:
		r.label = "STRETCHED"
	return r
