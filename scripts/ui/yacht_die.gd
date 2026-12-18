extends Button

var face := 0
var held := false

const PIPS := {
	1: [Vector2(0.5, 0.5)],
	2: [Vector2(0.27, 0.27), Vector2(0.73, 0.73)],
	3: [Vector2(0.27, 0.27), Vector2(0.5, 0.5), Vector2(0.73, 0.73)],
	4: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
	5: [Vector2(0.27, 0.27), Vector2(0.73, 0.27), Vector2(0.5, 0.5), Vector2(0.27, 0.73), Vector2(0.73, 0.73)],
	6: [Vector2(0.27, 0.24), Vector2(0.73, 0.24), Vector2(0.27, 0.5), Vector2(0.73, 0.5), Vector2(0.27, 0.76), Vector2(0.73, 0.76)],
}

func _ready() -> void:
	custom_minimum_size = Vector2(82.0, 82.0)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	text = ""
	queue_redraw()

func set_face(value: int) -> void:
	face = clampi(value, 0, 6)
	tooltip_text = "주사위 %s%s" % ["?" if face == 0 else str(face), " · 고정" if held else ""]
	queue_redraw()

func set_held(value: bool) -> void:
	held = value
	tooltip_text = "주사위 %s%s" % ["?" if face == 0 else str(face), " · 고정" if held else ""]
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var card := StyleBoxFlat.new()
	card.bg_color = Color("fff4dc") if held else Color("f8f3e7")
	card.border_color = Color("90c8a0") if held else Color("dac9a6")
	card.set_border_width_all(3 if held else 1)
	card.set_corner_radius_all(14)
	card.shadow_color = Color(0.02, 0.04, 0.025, 0.38)
	card.shadow_size = 12 if held else 8
	card.shadow_offset = Vector2(0, 8 if held else 4)
	var lift := Vector2(0, -6 if held else 0)
	card.draw(get_canvas_item(), Rect2(rect.position + lift, rect.size).grow(-2.0))
	if face == 0:
		var font := get_theme_default_font()
		var font_size := 40
		var question_width := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, Vector2((size.x - question_width) * 0.5, size.y * 0.68) + lift, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("718071"))
		return
	var pip_color := Color("263b2d")
	var pip_radius := minf(size.x, size.y) * 0.055
	for position: Vector2 in PIPS[face]:
		draw_circle(Vector2(size.x * position.x, size.y * position.y) + lift, pip_radius, pip_color)
	if held:
		draw_circle(Vector2(size.x * 0.5, size.y - 6.0) + lift, 4.0, Color("71c99b"))
