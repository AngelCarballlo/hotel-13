extends Node
## The shipped V2 sandbox remains the default. Select one runtime, never both.
func _ready() -> void:
	var analytic := "--analytic-sea" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var loc = JavaScriptBridge.get_interface("location")
		analytic = loc != null and str(loc.search).trim_prefix("?").split("&").has("sea=analytic")
	var scene := "res://prototype/surf_sandbox.tscn" if analytic else "res://main.tscn"
	get_tree().change_scene_to_file.call_deferred(scene)
