extends Node

const Rules := preload("res://scripts/game/yacht_rules.gd")
const ProtocolType := preload("res://scripts/net/protocol.gd")
var _failures := PackedStringArray()
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_identity_and_language()
	_test_score_rules()
	_test_protocol()
	await get_tree().process_frame
	if _failures.is_empty():
		print("[yacht-tests] PASS: %d checks" % _checks)
		get_tree().quit(0)
		return
	for failure: String in _failures:
		push_error("[yacht-tests] " + failure)
	print("[yacht-tests] FAIL: %d failures across %d checks" % [_failures.size(), _checks])
	get_tree().quit(1)

func _test_identity_and_language() -> void:
	_check(ProjectSettings.get_setting("application/config/name") == "요트 다이스 온라인", "project identity")
	_check(I18n.get_locale() == "ko", "game language is pinned to Korean")
	_check(I18n.resolve_locale("en", "en_US") == "ko", "saved and OS locales do not switch the game language")
	_check(ProtocolType.valid_room("ABC234") and not ProtocolType.valid_room("ABC"), "room-code validation")

func _test_score_rules() -> void:
	_check(Rules.score_category([1, 1, 3, 5, 6], "ones") == 2, "upper section count")
	_check(Rules.score_category([2, 2, 2, 5, 6], "three_kind") == 17, "three of a kind")
	_check(Rules.score_category([2, 2, 2, 5, 6], "four_kind") == 0, "four of a kind fails without four matching dice")
	_check(Rules.score_category([2, 2, 5, 5, 5], "full_house") == 25, "full house")
	_check(Rules.score_category([1, 2, 3, 4, 6], "small_straight") == 30, "small straight")
	_check(Rules.score_category([2, 3, 4, 5, 6], "large_straight") == 40, "large straight")
	_check(Rules.score_category([4, 4, 4, 4, 4], "yacht") == 50, "yacht")
	_check(Rules.score_category([4, 4, 4, 4, 4], "chance") == 20, "chance")
	_check(Rules.score_category([1, 2, 3], "chance") == 0, "invalid dice rejected")

func _test_protocol() -> void:
	_check(ProtocolType.parse_packet("not json").is_empty(), "malformed JSON rejected")
	var packet := {"type": "state", "build": ProtocolType.BUILD, "room": "ABC234", "seq": 1, "phase": "waiting", "players": [], "current_turn": "", "dice": [0, 0, 0, 0, 0], "held": [false, false, false, false, false], "rolls_used": 0}
	_check(not ProtocolType.decode(JSON.stringify(packet), "ABC234", 0).is_empty(), "valid room snapshot accepted")
	_check(ProtocolType.decode(JSON.stringify(packet), "OTHER1", 0).is_empty(), "cross-room snapshot rejected")
	_check(ProtocolType.decode(JSON.stringify(packet), "ABC234", 1).is_empty(), "stale snapshot rejected")

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(description)
