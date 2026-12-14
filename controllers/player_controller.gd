class_name PlayerController
extends Node
## Base class for anything that drives a TennisPlayer: HumanController, BotController and,
## later, a RemoteController that replays inputs received over the network.
## A controller is a child node of its player, so it can use the scene tree (viewport, etc.).

var player: TennisPlayer
var game: TennisMatch  # `match` is a GDScript keyword, hence "game"


func setup(p: TennisPlayer, g: TennisMatch) -> void:
	player = p
	game = g


## Called once per physics tick by the match, before the player simulates.
func sample_input(_delta: float) -> PlayerInput:
	return PlayerInput.new()
