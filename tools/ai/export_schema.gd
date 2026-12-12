extends SceneTree
## Writes the AI bridge command schema (LlmBridge.get_schema()) to
## deploy/ai-proxy/schema.json so the proxy's system prompt is built from the
## exact schema the app executes. tests/run_tests.gd fails if the two drift.
##   godot --headless --path . -s tools/ai/export_schema.gd

const OUT := "res://deploy/ai-proxy/schema.json"


func _initialize() -> void:
	var bridge := LlmBridge.new()
	var text := JSON.stringify(bridge.get_schema(), "  ", false) + "\n"
	bridge.free()
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f == null:
		push_error("cannot write %s" % OUT)
		quit(1)
		return
	f.store_string(text)
	f.close()
	print("wrote ", ProjectSettings.globalize_path(OUT), " (", text.length(), " bytes)")
	quit(0)
