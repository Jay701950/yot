class_name YachtProtocol
extends RefCounted

const BUILD := "yacht-dice-online-v1"
const MAX_MESSAGE_BYTES := 16384
const CATEGORIES := ["ones", "twos", "threes", "fours", "fives", "sixes", "three_kind", "four_kind", "full_house", "small_straight", "large_straight", "yacht", "chance"]

static func valid_room(value: String) -> bool:
	if value.length() < 4 or value.length() > 8:
		return false
	for character in value:
		if not character in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			return false
	return true

static func parse_packet(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_MESSAGE_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return {}
	return parser.data

static func decode(text: String, room: String, last_seq: int) -> Dictionary:
	var raw := parse_packet(text)
	if raw.is_empty() or raw.get("build") != BUILD or raw.get("room") != room:
		return {}
	if raw.get("type") == "error":
		return raw if raw.get("code") is String else {}
	if raw.get("type") == "welcome":
		if raw.get("role") not in ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9", "p10", "p11", "p12", "p13", "p14", "p15", "spectator"]:
			return {}
		if not raw.get("resume_token") is String or str(raw.resume_token).length() > 128:
			return {}
		return raw
	if raw.get("type") != "state" or not _is_integer(raw.get("seq")) or int(raw.seq) <= last_seq:
		return {}
	if raw.get("phase") not in ["waiting", "playing", "finished"]:
		return {}
	if not raw.get("players") is Array or raw.players.size() > 15:
		return {}
	if not raw.get("dice") is Array or raw.dice.size() != 5 or not raw.get("held") is Array or raw.held.size() != 5:
		return {}
	for index in 5:
		if not _is_integer(raw.dice[index]) or int(raw.dice[index]) < 0 or int(raw.dice[index]) > 6 or not raw.held[index] is bool:
			return {}
	if not _is_integer(raw.get("rolls_used")) or int(raw.rolls_used) < 0 or int(raw.rolls_used) > 3:
		return {}
	if raw.get("current_turn") is not String or raw.current_turn.length() > 8:
		return {}
	for player in raw.players:
		if not player is Dictionary or not _is_player_id(player.get("id")) or not player.get("scores") is Dictionary:
			return {}
		for category in player.scores:
			var score: Variant = player.scores[category]
			if category not in CATEGORIES or not _is_integer(score) or int(score) < 0 or int(score) > 300:
				return {}
	return raw

static func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	return typeof(value) == TYPE_FLOAT and is_finite(float(value)) and float(value) == floor(float(value))

static func _is_player_id(value: Variant) -> bool:
	if not value is String or not value.begins_with("p"):
		return false
	var seat_text := str(value).substr(1)
	var seat := seat_text.to_int()
	return seat >= 1 and seat <= 15 and str(seat) == seat_text
