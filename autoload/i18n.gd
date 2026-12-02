extends Node

signal locale_changed(locale: String)

const CATALOG := {
	"connecting": "서버에 연결 중…", "reconnecting": "재접속 중…", "waiting": "플레이어를 기다리는 중",
	"playing": "게임 진행 중", "finished": "게임 종료", "spectator": "관전자",
}
var _locale := "ko"

func _ready() -> void:
	_locale = "ko"

static func detect_locale(_os_locale: String) -> String:
	return "ko"

static func resolve_locale(_saved: String, _os_locale: String) -> String:
	return "ko"

func text(key: String, replacements: Dictionary = {}) -> String:
	var result := str(CATALOG.get(key, key))
	for token in replacements:
		result = result.replace("{%s}" % str(token), str(replacements[token]))
	return result

func t(key: String, replacements: Dictionary = {}) -> String:
	return text(key, replacements)

func get_locale() -> String:
	return _locale

func set_locale(locale: String) -> void:
	if locale == "ko":
		_locale = "ko"

func toggle_locale() -> void:
	_locale = "ko"

func catalog_keys(_locale_name: String) -> Array:
	return CATALOG.keys()
