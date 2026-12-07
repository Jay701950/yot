extends Control

const ConnectionType := preload("res://scripts/net/connection.gd")
const ProtocolType := preload("res://scripts/net/protocol.gd")
const Rules := preload("res://scripts/game/yacht_rules.gd")
const DieButton := preload("res://scripts/ui/yacht_die.gd")

const CATEGORY_LABELS := {
	"ones": "1의 눈", "twos": "2의 눈", "threes": "3의 눈", "fours": "4의 눈", "fives": "5의 눈", "sixes": "6의 눈",
	"three_kind": "같은 눈 3개", "four_kind": "같은 눈 4개", "full_house": "풀하우스",
	"small_straight": "작은 스트레이트", "large_straight": "큰 스트레이트", "yacht": "요트", "chance": "찬스",
}
const CATEGORY_RULES := {
	"ones": "1이 나온 눈의 합", "twos": "2가 나온 눈의 합", "threes": "3이 나온 눈의 합",
	"fours": "4가 나온 눈의 합", "fives": "5가 나온 눈의 합", "sixes": "6이 나온 눈의 합",
	"three_kind": "같은 눈 3개 이상 · 주사위 5개 합", "four_kind": "같은 눈 4개 이상 · 주사위 5개 합",
	"full_house": "같은 눈 3개와 2개 · 25점", "small_straight": "연속된 눈 4개 이상 · 30점",
	"large_straight": "연속된 눈 5개 · 40점", "yacht": "주사위 5개 모두 같은 눈 · 50점",
	"chance": "주사위 5개 눈의 합",
}
const CATEGORY_ORDER := ["ones", "twos", "threes", "fours", "fives", "sixes", "three_kind", "four_kind", "full_house", "small_straight", "large_straight", "yacht", "chance"]
const UPPER_CATEGORIES := ["ones", "twos", "threes", "fours", "fives", "sixes"]
const COLORS := {"ink": Color("10231c"), "felt": Color("17382b"), "cream": Color("fff2d7"), "amber": Color("edb85e"), "mint": Color("8dd4a7"), "muted": Color("c5cbbf"), "red": Color("e17a70")}
const FONT_BODY := "res://assets/template/fonts/ui_medium.tres"
const FONT_BOLD := "res://assets/template/fonts/ui_bold.tres"
const FONT_TITLE := "res://assets/template/fonts/display/pong_title.tres"

var _connection := ConnectionType.new()
var _room_code := ""
var _role := "spectator"
var _resume_token := ""
var _last_seq := 0
var _state: Dictionary = {}
var _rolling := false
var _status := "서버에 연결할 준비가 됐어요."
var _name_input: LineEdit
var _room_input: LineEdit
var _capacity_spin: SpinBox
var _lobby: Control
var _game_view: Control
var _status_label: Label
var _room_label: Label
var _turn_label: Label
var _player_row: HBoxContainer
var _dice_row: HBoxContainer
var _dice: Array[Button] = []
var _roll_button: Button
var _start_button: Button
var _score_grid: GridContainer
var _roll_count_label: Label
var _error_label: Label
var _name := ""

func _ready() -> void:
	add_child(_connection)
	_connection.text_received.connect(_handle_packet)
	_connection.state_changed.connect(_connection_changed)
	_connection.disconnected.connect(_connection_lost)
	_build_scene()
	_show_lobby()

func _process(delta: float) -> void:
	_connection.poll(delta)

func _build_scene() -> void:
	var backdrop := TextureRect.new()
	backdrop.texture = load("res://assets/game/tabletop-bg.png")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.055, 0.035, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_build_lobby()
	_build_game_view()
	if OS.has_feature("web"):
		var invite := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('room') || ''", true))
		_room_input.text = _clean_room(invite)

func _build_lobby() -> void:
	_lobby = Control.new()
	_lobby.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_lobby)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby.add_child(center)
	var card := _panel(center, Vector2(520, 620))
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var body := VBoxContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 32
	body.offset_top = 28
	body.offset_right = -32
	body.offset_bottom = -28
	body.add_theme_constant_override("separation", 16)
	card.add_child(body)
	var brand := _label("요트 다이스 온라인", 36, COLORS.cream, FONT_TITLE)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(brand)
	var subtitle := _label("주사위를 굴리고, 킵하고, 친구들과 점수를 겨뤄보세요.", 16, COLORS.muted)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(subtitle)
	body.add_child(_label("플레이어 이름", 14, COLORS.amber, FONT_BOLD))
	_name_input = LineEdit.new()
	_name_input.text = _name
	_name_input.max_length = 16
	_name_input.placeholder_text = "이름 (최대 16자)"
	_name_input.custom_minimum_size.y = 48
	_style_input(_name_input)
	body.add_child(_name_input)
	body.add_child(_label("방 코드", 14, COLORS.amber, FONT_BOLD))
	_room_input = LineEdit.new()
	_room_input.max_length = 8
	_room_input.placeholder_text = "새 방은 자동 생성 · 참가하려면 코드 입력"
	_room_input.custom_minimum_size.y = 58
	_room_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_input.add_theme_font_size_override("font_size", 24)
	_style_input(_room_input)
	body.add_child(_room_input)
	var capacity_row := HBoxContainer.new()
	capacity_row.add_theme_constant_override("separation", 8)
	body.add_child(capacity_row)
	var capacity_label := _label("최대 입장 인원", 14, COLORS.amber, FONT_BOLD)
	capacity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	capacity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capacity_row.add_child(capacity_label)
	_capacity_spin = SpinBox.new()
	_capacity_spin.min_value = 2
	_capacity_spin.max_value = 15
	_capacity_spin.step = 1
	_capacity_spin.value = 4
	_capacity_spin.custom_minimum_size = Vector2(112, 44)
	_capacity_spin.add_theme_font_size_override("font_size", 18)
	capacity_row.add_child(_capacity_spin)
	var capacity_unit := _label("명", 14, COLORS.muted)
	capacity_unit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capacity_row.add_child(capacity_unit)
	var create := _button("새 방 만들기", _create_room, true)
	body.add_child(create)
	var join := _button("코드로 참가하기", _join_room, false)
	body.add_child(join)
	_error_label = _label("", 14, COLORS.red)
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_error_label)
	var rules := _label("5개 주사위 · 최대 3번 굴리기 · 클릭해서 킵", 13, COLORS.muted)
	rules.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(rules)

func _build_game_view() -> void:
	_game_view = Control.new()
	_game_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_game_view.visible = false
	add_child(_game_view)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 30
	layout.offset_top = 18
	layout.offset_right = -30
	layout.offset_bottom = -18
	layout.add_theme_constant_override("separation", 10)
	_game_view.add_child(layout)
	var top := HBoxContainer.new()
	layout.add_child(top)
	var title := _label("요트 다이스", 27, COLORS.cream, FONT_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_room_label = _label("방 코드 · —", 16, COLORS.amber, FONT_BOLD)
	top.add_child(_room_label)
	top.add_child(_button("초대 링크 복사", _copy_invite, false))
	top.add_child(_button("나가기", _leave_room, false))
	_turn_label = _label("연결 중…", 16, COLORS.muted)
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(_turn_label)
	var game_row := HBoxContainer.new()
	game_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	game_row.add_theme_constant_override("separation", 16)
	layout.add_child(game_row)
	var score_panel := _panel(game_row, Vector2(440, 0))
	score_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var score_body := VBoxContainer.new()
	score_body.add_theme_constant_override("separation", 8)
	score_panel.add_child(score_body)
	var score_header := HBoxContainer.new()
	score_body.add_child(score_header)
	score_header.add_child(_label("족보", 18, COLORS.cream, FONT_TITLE))
	var hint := _label("점수 칸을 눌러 기록", 11, COLORS.muted)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	score_header.add_child(hint)
	var score_scroll := ScrollContainer.new()
	score_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	score_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	score_body.add_child(score_scroll)
	_score_grid = GridContainer.new()
	_score_grid.columns = 5
	_score_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_grid.add_theme_constant_override("h_separation", 4)
	_score_grid.add_theme_constant_override("v_separation", 4)
	score_scroll.add_child(_score_grid)
	var play_area := VBoxContainer.new()
	play_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	play_area.add_theme_constant_override("separation", 8)
	game_row.add_child(play_area)
	var player_scroll := ScrollContainer.new()
	player_scroll.custom_minimum_size.y = 76
	player_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	player_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	play_area.add_child(player_scroll)
	_player_row = HBoxContainer.new()
	_player_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_player_row.add_theme_constant_override("separation", 10)
	player_scroll.add_child(_player_row)
	var dice_panel := _panel(play_area, Vector2.ZERO)
	dice_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dice_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var dice_body := VBoxContainer.new()
	dice_body.add_theme_constant_override("separation", 8)
	dice_panel.add_child(dice_body)
	_dice_row = HBoxContainer.new()
	_dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_dice_row.add_theme_constant_override("separation", 14)
	dice_body.add_child(_dice_row)
		for index in 5:
			var die: Button = DieButton.new()
			die.set_face(0)
		die.pressed.connect(_toggle_hold.bind(index))
		_dice.append(die)
		_dice_row.add_child(die)
	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	controls.add_theme_constant_override("separation", 12)
	dice_body.add_child(controls)
	_roll_button = _button("주사위 굴리기", _roll, true)
	_roll_button.custom_minimum_size = Vector2(210, 50)
	controls.add_child(_roll_button)
	_start_button = _button("게임 시작", _start_game, true)
	_start_button.custom_minimum_size = Vector2(170, 50)
	controls.add_child(_start_button)
	_roll_count_label = _label("굴림 0 / 3", 15, COLORS.amber, FONT_BOLD)
	_roll_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	controls.add_child(_roll_count_label)
	_status_label = _label("", 13, COLORS.muted)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_area.add_child(_status_label)

func _panel(parent: Node, minimum: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.10, 0.07, 0.94)
	style.border_color = Color(0.75, 0.55, 0.25, 0.78)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 14
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	return panel

func _label(value: String, size: int, color: Color, font_path: String = FONT_BODY) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", load(font_path))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(value: String, callback: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 44
	button.add_theme_font_override("font", load(FONT_BOLD))
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color("18271d") if primary else COLORS.cream)
	button.add_theme_color_override("font_hover_color", Color("18271d") if primary else COLORS.cream)
	button.add_theme_color_override("font_pressed_color", COLORS.cream)
	button.add_theme_color_override("font_disabled_color", Color(COLORS.muted, 0.55))
	button.add_theme_stylebox_override("normal", _button_style(primary, false))
	button.add_theme_stylebox_override("hover", _button_style(primary, true))
	button.add_theme_stylebox_override("pressed", _button_style(false, true))
	button.add_theme_stylebox_override("disabled", _button_style(false, false))
	button.pressed.connect(callback)
	return button

func _button_style(primary: bool, hover: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("edb85e") if primary else Color("234534")
	if hover:
		style.bg_color = Color("f3cb7b") if primary else Color("315b43")
	style.border_color = Color("ffe3a4") if primary else Color("6f9672")
	style.set_border_width_all(1)
	style.set_corner_radius_all(11)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

func _style_input(field: LineEdit) -> void:
	field.add_theme_font_override("font", load(FONT_BODY))
	field.add_theme_font_size_override("font_size", 17)
	field.add_theme_color_override("font_color", COLORS.cream)
	field.add_theme_color_override("font_placeholder_color", Color(COLORS.muted, 0.7))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.075, 0.055, 0.92)
	style.border_color = Color("a7864e")
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 12
	style.content_margin_right = 12
	field.add_theme_stylebox_override("normal", style)
	field.add_theme_stylebox_override("focus", _button_style(false, true))

func _show_lobby() -> void:
	_lobby.visible = true
	_game_view.visible = false

func _show_game() -> void:
	_lobby.visible = false
	_game_view.visible = true
	_render_state()

func _create_room() -> void:
	var alphabet := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code := ""
	for _index in 6:
		code += alphabet.substr(rng.randi_range(0, alphabet.length() - 1), 1)
	_connect_room(code)

func _join_room() -> void:
	var code := _clean_room(_room_input.text)
	if not ProtocolType.valid_room(code):
		_error_label.text = "4~8자리 방 코드를 입력해 주세요."
		return
	_connect_room(code)

func _connect_room(code: String) -> void:
	_room_code = code
	_name = _clean_name(_name_input.text)
	_resume_token = ""
	_state = {}
	_last_seq = 0
	_status = "게임 서버에 연결 중…"
	_show_game()
	_connection.start(ProtocolType.BUILD, "YACHT_WS_URL", Callable(self, "_websocket_url"))

func _websocket_url(endpoint: String) -> String:
	_resume_token = _load_resume_token(endpoint)
	var url := endpoint + "?room=" + _room_code.uri_encode() + "&max_players=" + str(int(_capacity_spin.value))
	if not _resume_token.is_empty():
		url += "&resume=" + _resume_token.uri_encode()
	return url

func _handle_packet(text: String) -> void:
	var header := ProtocolType.parse_packet(text)
	if header.get("room") != _room_code or header.get("build") != ProtocolType.BUILD:
		return
	var message := ProtocolType.decode(text, _room_code, _last_seq)
	if message.is_empty():
		return
	if message.type == "welcome":
		_role = str(message.role)
		_resume_token = str(message.resume_token)
		_store_resume_token()
		_connection.confirm_activity()
		_connection.send_text(JSON.stringify({"type": "name", "name": _name}))
		_status = "연결됨 · 친구에게 방 코드를 공유하세요."
		return
	if message.type == "error":
		_status = _error_text(str(message.code))
		_render_state()
		return
	if message.type == "state":
		var previous_roll_count: int = int(_state.get("rolls_used", 0))
		_state = message
		_last_seq = int(message.seq)
		_connection.confirm_activity()
		if int(_state.rolls_used) > previous_roll_count and str(_state.phase) == "playing":
			_animate_roll(_state.held, _state.dice)
		else:
			_render_state()

func _connection_changed() -> void:
	match _connection.state:
		ConnectionType.State.DISCOVERING, ConnectionType.State.CONNECTING:
			_status = "게임 서버에 연결 중…"
		ConnectionType.State.OPEN:
			_status = "서버에 연결됐어요."
		ConnectionType.State.UNAVAILABLE:
			_status = "서버 설정을 찾지 못했어요. Render 주소와 배포 상태를 확인해 주세요."
		ConnectionType.State.RETRY_WAIT, ConnectionType.State.CLOSING:
			_status = "연결이 끊겼어요. 다시 연결하는 중…"
	if is_instance_valid(_status_label):
		_status_label.text = _status

func _connection_lost(_code: int, _was_open: bool) -> void:
	_status = "연결이 끊겼어요. 재접속을 시도합니다."
	if is_instance_valid(_status_label):
		_status_label.text = _status

func _start_game() -> void:
	_connection.send_text(JSON.stringify({"type": "start"}))

func _roll() -> void:
	if _rolling:
		return
	_connection.send_text(JSON.stringify({"type": "roll"}))

func _toggle_hold(index: int) -> void:
	if _rolling or _state.is_empty() or str(_state.phase) != "playing" or str(_state.current_turn) != _role or int(_state.rolls_used) < 1 or int(_state.rolls_used) >= 3:
		return
	_connection.send_text(JSON.stringify({"type": "hold", "index": index}))

func _score(category: String) -> void:
	if _state.is_empty() or _rolling:
		return
	_connection.send_text(JSON.stringify({"type": "score", "category": category}))

func _animate_roll(held: Array, result: Array) -> void:
	_rolling = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var start_positions: Array[Vector2] = []
	var final_tween: Tween
	for index in 5:
		var die := _dice[index] as DieButton
		die.pivot_offset = die.size / 2.0
		start_positions.append(die.position)
		if bool(held[index]):
			continue
		die.rotation = 0.0
		die.scale = Vector2.ONE
		die.z_index = 1
		var direction := -1.0 if rng.randf() < 0.5 else 1.0
		var lift_position := die.position + Vector2(rng.randf_range(-5.0, 5.0), -20.0)
		var landing_position := die.position + Vector2(rng.randf_range(-3.0, 3.0), 4.0)
		var roll_tween := create_tween()
		roll_tween.tween_interval(float(index) * 0.035)
		roll_tween.tween_property(die, "position", lift_position, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "rotation", TAU * direction * 3.2, 0.54).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "scale", Vector2(1.12, 0.86), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for tumble in 5:
			roll_tween.parallel().tween_callback(Callable(die, "set_face").bind(rng.randi_range(1, 6))).set_delay(0.09 * float(tumble + 1))
		roll_tween.chain().tween_property(die, "position", landing_position, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "rotation", TAU * direction * 3.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "scale", Vector2(0.95, 1.07), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		roll_tween.chain().tween_property(die, "position", start_positions[index], 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "rotation", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		roll_tween.parallel().tween_property(die, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		final_tween = roll_tween
	if final_tween != null:
		await final_tween.finished
	for index in 5:
		var die := _dice[index] as DieButton
		die.position = start_positions[index]
		die.rotation = 0.0
		die.scale = Vector2.ONE
		die.z_index = 0
		die.set_face(maxi(1, int(result[index])))
	_rolling = false
	_render_state()

func _render_state() -> void:
	if not is_instance_valid(_status_label):
		return
	_status_label.text = _status
	_room_label.text = "방 코드 · %s" % _room_code
	if _state.is_empty():
		_turn_label.text = "서버 연결을 기다리는 중…"
		_roll_count_label.text = "굴림 0 / 3"
		return
	var players: Array = _state.get("players", [])
	var phase := str(_state.get("phase", "waiting"))
	var current := str(_state.get("current_turn", ""))
	var rolls := int(_state.get("rolls_used", 0))
	var turn_player := _player_by_id(players, current)
	if phase == "waiting":
		_turn_label.text = "방에 모였어요 · 2명 이상 모이면 방장이 게임을 시작할 수 있어요."
	elif phase == "finished":
		var winner := _player_by_id(players, str(_state.get("winner", "")))
		_turn_label.text = "게임 종료 · %s 승리!" % str(winner.get("name", "—"))
	else:
		_turn_label.text = "현재 차례 · %s%s" % [str(turn_player.get("name", "—")), " (나)" if current == _role else ""]
	_roll_count_label.text = "굴림 %d / 3" % rolls
	_roll_button.disabled = phase != "playing" or current != _role or rolls >= 3 or _rolling
	_start_button.visible = phase == "waiting" and _role == "p1"
	_start_button.disabled = players.size() < 2 or players.any(func(player): return not bool(player.get("connected", false)))
	_rebuild_player_row(players)
	_update_dice()
	_rebuild_scorecard(players, phase, current, rolls)

func _rebuild_player_row(players: Array) -> void:
	for child in _player_row.get_children():
		_player_row.remove_child(child)
		child.queue_free()
	for player in players:
		var active := str(player.get("id", "")) == str(_state.get("current_turn", "")) and str(_state.get("phase", "")) == "playing"
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(160, 62)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.07, 0.14, 0.1, 0.92)
		style.border_color = COLORS.amber if active else Color("657963")
		style.set_border_width_all(2 if active else 1)
		style.set_corner_radius_all(10)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		panel.add_theme_stylebox_override("panel", style)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		panel.add_child(column)
		var name := str(player.get("name", "플레이어"))
		if str(player.get("id", "")) == _role:
			name += " · 나"
		if not bool(player.get("connected", false)):
			name += " · 재접속 대기"
		var name_label := _label(name, 13, COLORS.cream, FONT_BOLD)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(name_label)
		var total := _label("%s점" % str(player.get("total", 0)), 17, COLORS.amber)
		total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(total)
		_player_row.add_child(panel)

func _update_dice() -> void:
	if _rolling:
		return
	var values: Array = _state.get("dice", [0, 0, 0, 0, 0])
	var held: Array = _state.get("held", [false, false, false, false, false])
	var rolled := str(_state.get("phase", "")) == "playing" and int(_state.get("rolls_used", 0)) > 0
	var active := rolled and str(_state.get("current_turn", "")) == _role and int(_state.get("rolls_used", 0)) < 3
	for index in 5:
		(_dice[index] as DieButton).set_face(maxi(0, int(values[index])) if rolled else 0)
		(_dice[index] as DieButton).set_held(bool(held[index]))
		_dice[index].disabled = not active or _rolling

func _rebuild_scorecard(players: Array, phase: String, current: String, rolls: int) -> void:
	_score_grid.columns = maxi(2, players.size() + 1)
	for child in _score_grid.get_children():
		_score_grid.remove_child(child)
		child.queue_free()
	_add_cell("족보 · 점수 방법", true)
	for player in players:
		_add_cell(str(player.get("name", "플레이어")), true)
	for category in CATEGORY_ORDER:
		_add_category_cell(category)
		for player in players:
			var scores: Dictionary = player.get("scores", {})
			if scores.has(category):
				_add_cell("%d점" % int(scores[category]), false, str(player.get("id", "")) == _role)
			elif str(player.get("id", "")) == _role and phase == "playing" and current == _role and rolls > 0:
				var value: int = int(Rules.score_category(_state.get("dice", []), category))
				var button := _button("%d점 기록" % value, _score.bind(category), false)
				button.custom_minimum_size = Vector2(86, 28)
				button.add_theme_font_size_override("font_size", 12)
				button.disabled = _rolling
				_score_grid.add_child(button)
			else:
				_add_cell("—", false)
		if category == "sixes":
			_add_rule_cell("상단 보너스", "상단 6개 합이 63점 이상이면 +35점")
			for player in players:
				var bonus := 35 if _upper_section_sum(player.get("scores", {})) >= 63 else 0
				_add_cell("+%d점" % bonus if bonus > 0 else "—", false, str(player.get("id", "")) == _role and bonus > 0)
	_add_cell("합계", true)
	for player in players:
		_add_cell("%d점" % int(player.get("total", 0)), true)

func _add_category_cell(category: String) -> void:
	_add_rule_cell(str(CATEGORY_LABELS[category]), str(CATEGORY_RULES[category]))

func _add_rule_cell(title: String, description: String) -> void:
	var cell := VBoxContainer.new()
	cell.custom_minimum_size = Vector2(112, 46)
	cell.add_theme_constant_override("separation", 0)
	cell.tooltip_text = "%s: %s" % [title, description]
	var title_label := _label(title, 12, COLORS.amber, FONT_BOLD)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cell.add_child(title_label)
	var rule_label := _label(description, 9, COLORS.muted)
	rule_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cell.add_child(rule_label)
	_score_grid.add_child(cell)

func _upper_section_sum(scores: Dictionary) -> int:
	var total := 0
	for category in UPPER_CATEGORIES:
		total += int(scores.get(category, 0))
	return total

func _add_cell(value: String, header: bool, highlight: bool = false) -> void:
	var label := _label(value, 12 if not header else 12, COLORS.amber if header or highlight else COLORS.cream, FONT_BOLD if header else FONT_BODY)
	label.custom_minimum_size = Vector2(86, 32)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.tooltip_text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_grid.add_child(label)

func _copy_invite() -> void:
	if not OS.has_feature("web"):
		_status = "방 코드: %s" % _room_code
		_render_state()
		return
	var script := """
(() => {
	const invite = new URL(location.href);
	invite.search = "";
	invite.hash = "";
	invite.searchParams.set("room", %s);
	const text = invite.toString();
	const fallback = () => {
		const field = document.createElement("textarea");
		field.value = text;
		field.setAttribute("readonly", "");
		field.style.cssText = "position:fixed;left:-9999px;top:0;opacity:0;";
		document.body.appendChild(field);
		field.focus();
		field.select();
		let copied = false;
		try { copied = document.execCommand("copy"); } catch (_) {}
		field.remove();
		return copied;
	};
	window.__yachtInviteCopyStatus = "pending";
	if (navigator.clipboard && navigator.clipboard.writeText) {
		navigator.clipboard.writeText(text).then(() => {
			window.__yachtInviteCopyStatus = "success";
		}).catch(() => {
			window.__yachtInviteCopyStatus = fallback() ? "success" : "failure";
		});
	} else {
		window.__yachtInviteCopyStatus = fallback() ? "success" : "failure";
	}
	return window.__yachtInviteCopyStatus;
})()
""" % JSON.stringify(_room_code)
	var copy_status := str(JavaScriptBridge.eval(script, true))
	_status = "초대 링크 복사를 확인하는 중…"
	_render_state()
	for _attempt in 20:
		if copy_status != "pending":
			break
		await get_tree().create_timer(0.1).timeout
		copy_status = str(JavaScriptBridge.eval("window.__yachtInviteCopyStatus || 'failure'", true))
	_status = "초대 링크를 복사했어요." if copy_status == "success" else "복사하지 못했어요. 방 코드 %s를 직접 공유해 주세요." % _room_code
	_render_state()

func _leave_room() -> void:
	_connection.stop()
	_state = {}
	_role = "spectator"
	_show_lobby()

func _clean_room(value: String) -> String:
	var result := ""
	for index in mini(value.length(), 8):
		var character := value.substr(index, 1).to_upper()
		if character in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			result += character
	return result

func _clean_name(value: String) -> String:
	var result := value.strip_edges().replace("\n", " ").replace("\r", " ")
	return result.left(16) if not result.is_empty() else "플레이어"

func _load_resume_token(endpoint: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var raw := str(JavaScriptBridge.eval("(() => { try { return sessionStorage.getItem('yacht_resume_%s') || ''; } catch { return ''; } })()" % _room_code, true))
	var parser := JSON.new()
	if parser.parse(raw) == OK and parser.data is Dictionary and parser.data.get("endpoint") == endpoint:
		return str(parser.data.get("token", ""))
	return ""

func _store_resume_token() -> void:
	if OS.has_feature("web") and not _resume_token.is_empty():
		var key := JSON.stringify("yacht_resume_" + _room_code)
		var value := JSON.stringify(JSON.stringify({"endpoint": _connection.endpoint, "token": _resume_token}))
		JavaScriptBridge.eval("(() => { try { sessionStorage.setItem(%s, %s); } catch {} })()" % [key, value], true)

func _player_by_id(players: Array, id: String) -> Dictionary:
	for player in players:
		if str(player.get("id", "")) == id:
			return player
	return {}

func _error_text(code: String) -> String:
	var messages := {
		"cannot_start": "두 명 이상이 접속해야 방장이 시작할 수 있어요.", "not_your_turn": "지금은 내 차례가 아니에요.",
		"invalid_hold": "굴림 후 주사위만 고정할 수 있어요.", "no_rolls_left": "이번 차례의 굴림을 모두 사용했어요.",
		"invalid_score": "이미 채운 칸이거나 기록할 수 없는 점수예요.", "not_a_player": "관전자 상태에서는 플레이할 수 없어요.",
	}
	return str(messages.get(code, "게임 서버에서 요청을 처리하지 못했어요."))
