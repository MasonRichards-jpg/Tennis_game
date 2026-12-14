@tool
extends EditorScenePostImport
## Import script for Mixamo clips (set as "Import Script" in their import settings).
## Removes the hips' horizontal travel over the clip so it plays in place, while keeping the
## up/down bob and the side-to-side sway. Our players are moved by gameplay code, so any travel
## baked into a clip would make the model slide away from its real position and snap back.
## It runs at import time, so the fix is baked into the imported AnimationLibrary.

func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for lib_name in player.get_animation_library_list():
			var lib := player.get_animation_library(lib_name)
			for anim_name in lib.get_animation_list():
				_remove_root_travel(lib.get_animation(anim_name))
	return scene


func _remove_root_travel(anim: Animation) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var path := str(anim.track_get_path(t))
		if not (path.ends_with(":Hips") or path.ends_with(":mixamorig_Hips")):
			continue
		var count := anim.track_get_key_count(t)
		if count < 2:
			return
		var first: Vector3 = anim.track_get_key_value(t, 0)
		var last: Vector3 = anim.track_get_key_value(t, count - 1)
		var travel := Vector3(last.x - first.x, 0.0, last.z - first.z)
		var duration := anim.track_get_key_time(t, count - 1)
		for k in count:
			var f := anim.track_get_key_time(t, k) / duration if duration > 0.0 else 0.0
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, v - travel * f)
