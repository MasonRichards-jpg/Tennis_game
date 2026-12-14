class_name PlayerInput
extends RefCounted
## One physics tick of intent from a controller (human, bot, or later a network peer).
## Players never read the keyboard or mouse themselves; they only consume PlayerInput.
## For online play this is exactly what a client sends to the server each tick, and what
## it replays locally for client-side prediction.

enum Swing { NONE, TOPSPIN, SLICE, LOB, DROP }  ## serves reuse TOPSPIN (flat) / SLICE

var move := Vector2.ZERO    ## desired direction on the ground (world X, world Z), length <= 1
var aim := Vector3.ZERO     ## world-space target point on the opponent's court
var press := Swing.NONE     ## a shot button went down THIS tick (used to toss/strike serves)
var charging := Swing.NONE  ## a shot button is being held: charging that shot
var swing := Swing.NONE     ## a shot button was released THIS tick: swing (opens the hit window)
