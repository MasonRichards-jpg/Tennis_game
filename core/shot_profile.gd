class_name ShotProfile
extends Resource
## Data describing one kind of shot. Because it's a Resource with @export fields you can
## later save tuned versions as .tres files and edit them in the Inspector.
## New shot types (lob, drop shot, serve) are just new profiles: the solver handles any
## speed / spin / clearance combination.

@export var display_name := ""
@export var color := Color(1.0, 0.55, 0.1)  ## hit effects tint
@export var chargeable := true       ## does holding the button add pace?
@export var speed := 25.0            ## horizontal launch speed (m/s) at perfect contact
@export var spin := 300.0            ## rad/s; + = topspin, - = backspin (slice)
@export var sidespin := 0.0          ## rad/s around the vertical axis; + curves to the hitter's left
@export var net_clearance := 0.5     ## how far above the tape the solver aims (perfect contact)
@export_range(0.0, 1.0) var weak_speed := 0.7  ## speed multiplier at the worst contact
@export var max_scatter := 3.0       ## aim error radius (m) at the worst contact
@export var max_depth_loss := 4.0    ## how much shorter (m) the worst contact lands
@export var max_clearance_loss := 1.3  ## bad contact can aim lower than the tape -> net errors


static func topspin() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(1.0, 0.55, 0.1)
	p.display_name = "Topspin"
	p.speed = 25.0
	p.spin = 380.0
	p.net_clearance = 0.7
	p.weak_speed = 0.7
	p.max_scatter = 4.2
	p.max_depth_loss = 4.5
	return p


static func slice() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(0.3, 0.9, 1.0)
	p.display_name = "Slice"
	p.speed = 19.0
	p.spin = -220.0
	p.net_clearance = 0.3
	p.weak_speed = 0.75
	p.max_scatter = 3.2   # slice is the safer, more forgiving shot
	p.max_depth_loss = 3.0
	return p


## Fast and flat: little spin, skims the net. High reward, high fault rate on bad contact.
static func flat_serve() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(1.0, 0.95, 0.6)
	p.chargeable = false
	p.display_name = "Flat serve"
	p.speed = 38.0
	p.spin = 60.0
	p.net_clearance = 0.15
	p.weak_speed = 0.65
	p.max_scatter = 2.4
	p.max_depth_loss = 1.0
	p.max_clearance_loss = 0.5
	return p


## Slower, with sidespin that curves it away (to the server's left) - safer, good 2nd serve.
static func slice_serve() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(0.6, 0.95, 1.0)
	p.chargeable = false
	p.display_name = "Slice serve"
	p.speed = 29.0
	p.spin = 80.0
	p.sidespin = 260.0
	p.net_clearance = 0.35
	p.weak_speed = 0.75
	p.max_scatter = 1.6
	p.max_depth_loss = 1.0
	p.max_clearance_loss = 0.5
	return p


static func serve_for(kind: PlayerInput.Swing) -> ShotProfile:
	if kind == PlayerInput.Swing.SLICE:
		return slice_serve()
	return flat_serve()


## High, slow, with a little topspin: buys time, or goes over a player at the net.
## A bad lob lands short (smash bait) rather than long.
static func lob() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(0.5, 1.0, 0.4)
	p.display_name = "Lob"
	p.speed = 13.5
	p.spin = 160.0
	p.net_clearance = 2.5
	p.weak_speed = 0.85
	p.max_scatter = 3.0
	p.max_depth_loss = 5.0
	p.max_clearance_loss = 0.0
	return p


## Soft with heavy backspin: lands short and dies. Always aimed near the net.
## A bad one floats deeper and sits up (negative depth loss), or clips the net.
static func drop_shot() -> ShotProfile:
	var p := ShotProfile.new()
	p.color = Color(0.8, 0.5, 1.0)
	p.chargeable = false
	p.display_name = "Drop shot"
	p.speed = 13.0   # the net clearance limits it; it ends up a soft, flat-ish arc
	p.spin = -450.0
	p.net_clearance = 0.3
	p.weak_speed = 1.2
	p.max_scatter = 1.8
	p.max_depth_loss = -3.5
	p.max_clearance_loss = 0.5
	return p


# --- Charge ----------------------------------------------------------------------------------
# Holding the shot button builds charge 0..1. It scales pace (same target, faster ball) and
# makes mishits worse: more scatter and a lower net margin.
const CHARGE_MIN_POWER := 0.85   ## a quick tap
const CHARGE_MAX_POWER := 1.3    ## a full charge
const CHARGE_EXTRA_ERROR := 0.8  ## at full charge, mishit penalties are this much bigger (+80%)


const DROP_MIN_DEPTH := 1.2   ## drop shots aim this far from the net...
const DROP_MAX_DEPTH := 3.5   ## ...up to this far, whatever the cursor depth


static func for_swing(kind: PlayerInput.Swing) -> ShotProfile:
	match kind:
		PlayerInput.Swing.SLICE:
			return slice()
		PlayerInput.Swing.LOB:
			return lob()
		PlayerInput.Swing.DROP:
			return drop_shot()
	return topspin()
