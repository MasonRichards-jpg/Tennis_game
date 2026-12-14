class_name PlayerInput
extends RefCounted
## One physics tick of intent from a controller (human, bot, or later a network peer).
## Players never read the keyboard or mouse themselves; they only consume PlayerInput.
## For online play this is exactly what a client sends to the server each tick, and what
## it replays locally for client-side prediction.

enum Swing { NONE, TOPSPIN, SLICE, LOB, DROP }  ## serves reuse TOPSPIN (flat) / SLICE

var move := Vector2.ZERO    ## desired direction on the ground (world X, world Z), length <= 1
var aim := Vector3.ZERO     ## world-space target point on the opponent's court
var swing := Swing.NONE     ## a swing button pressed THIS tick (edge, not held)
