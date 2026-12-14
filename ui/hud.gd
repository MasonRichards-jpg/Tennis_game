class_name Hud
extends CanvasLayer
## Screen overlay. A CanvasLayer draws 2D Controls on top of the 3D view.

@onready var _score: Label = $Score
@onready var _call: Label = $Call
@onready var _contact: Label = $Contact
@onready var _prompt: Label = $Prompt

var _call_timer := 0.0
var _contact_timer := 0.0


func set_score(text: String) -> void:
	_score.text = text


func show_call(text: String, color := Color.WHITE) -> void:
	_call.text = text
	_call.modulate = color
	_call_timer = 1.6


## A persistent instruction line (e.g. how to serve); "" hides it.
func show_prompt(text: String) -> void:
	_prompt.text = text


func show_contact(label: String, quality: float, shot: String) -> void:
	_contact.text = "%s %s  (%d%%)" % [label, shot, roundi(quality * 100.0)]
	_contact.modulate = Color(1.0 - quality, 0.4 + 0.6 * quality, 0.3)
	_contact_timer = 1.2


func _process(delta: float) -> void:
	_call_timer -= delta
	_contact_timer -= delta
	_call.modulate.a = clampf(_call_timer / 0.4, 0.0, 1.0)
	_contact.modulate.a = clampf(_contact_timer / 0.4, 0.0, 1.0)
