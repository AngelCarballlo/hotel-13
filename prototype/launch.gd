extends Node
## The analytic sandbox is the default. V2 remains available for comparison.
func _ready() -> void:
	var legacy := "--legacy-sea" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var loc = JavaScriptBridge.get_interface("location")
		legacy = loc != null and str(loc.search).trim_prefix("?").split("&").has("sea=legacy")
	var scene := "res://main.tscn" if legacy else "res://prototype/surf_sandbox.tscn"
	get_tree().change_scene_to_file.call_deferred(scene)
