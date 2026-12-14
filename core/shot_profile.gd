class_name ShotProfile
extends Resource
## Data describing one kind of shot. Because it's a Resource with @export fields you can
## later save tuned versions as .tres files and edit them in the Inspector.
## New shot types (lob, drop shot, serve) are just new profiles: the solver handles any
## speed / spin / clearance combination.

@export var display_name := ""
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


static func for_swing(kind: PlayerInput.Swing) -> ShotProfile:
	if kind == PlayerInput.Swing.SLICE:
		return slice()
	return topspin()
