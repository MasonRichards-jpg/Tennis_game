class_name BallState
extends RefCounted
## Plain data describing the ball. Kept separate from the Ball node so it can be copied,
## sent over the network, or simulated forward (AI prediction) without touching the scene.

var position := Vector3.ZERO
var velocity := Vector3.ZERO
var spin := Vector3.ZERO  ## angular velocity, rad/s, world space


func copy() -> BallState:
	var s := BallState.new()
	s.position = position
	s.velocity = velocity
	s.spin = spin
	return s
