extends Button

var face := 1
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
	face = clampi(value, 1, 6)
	tooltip_text = "주사위 %d%s" % [face, " · 고정" if held else ""]
	queue_redraw()

func set_held(value: bool) -> void:
	held = value
	tooltip_text = "주사위 %d%s" % [face, " · 고정" if held else ""]
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var card := StyleBoxFlat.new()
	card.bg_color = Color("fff4dc") if held else Color("f8f3e7")
	card.border_color = Color("90c8a0") if held else Color("dac9a6")
	card.set_border_width_all(3 if held else 1)
	card.set_corner_radius_all(14)
	card.shadow_color = Color(0.02, 0.04, 0.025, 0.38)
	card.shadow_size = 8
	card.shadow_offset = Vector2(0, 4)
	card.draw(get_canvas_item(), rect.grow(-2.0))
	var pip_color := Color("263b2d")
	var pip_radius := minf(size.x, size.y) * 0.055
	for position: Vector2 in PIPS[face]:
		draw_circle(Vector2(size.x * position.x, size.y * position.y), pip_radius, pip_color)
	if held:
		draw_circle(Vector2(size.x * 0.5, size.y - 6.0), 4.0, Color("71c99b"))
