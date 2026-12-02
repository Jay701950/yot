extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	_check(ProjectSettings.get_setting("application/config/name") == "요트 다이스 온라인", "exported identity")
	for path: String in [
		"res://scenes/main.tscn",
		"res://scripts/main.gd",
		"res://scripts/game/yacht_rules.gd",
		"res://scripts/net/protocol.gd",
		"res://scripts/ui/yacht_die.gd",
		"res://assets/fonts/NotoSansKR-Hangul.woff2",
	]:
		_check(ResourceLoader.exists(path), "pack resource: " + path)
	for path: String in [
		"res://test/test_suite.tscn",
		"res://tools/verify.sh",
		"res://server/authoritative_server.mjs",
	]:
		_check(not ResourceLoader.exists(path), "excluded resource: " + path)
	var packed := load("res://scenes/main.tscn") as PackedScene
	_check(packed != null, "exported main scene")
	if not _failures.is_empty():
		for failure: String in _failures:
			push_error("[exported-pack] " + failure)
		quit(1)
		return
	print("[exported-pack] PASS: Yacht Dice identity, game resources, Korean font, exclusions")
	quit(0)


func _check(condition: bool, context: String) -> void:
	if not condition and context not in _failures:
		_failures.append(context)
