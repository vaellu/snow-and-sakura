## Minimal diegetic-feeling HUD: title card, crosshair dot, interaction
## prompt, controls overlay (F1) and photo-mode indicator.
extends CanvasLayer

var player: Node
var _title: Label
var _sub: Label
var _prompt: Label
var _help: Label
var _photo: Label
var _dot: ColorRect
var _t := 0.0
var _jp_font: SystemFont
var _help_pinned := false

func _ready() -> void:
	layer = 10
	_jp_font = SystemFont.new()
	_jp_font.font_names = PackedStringArray(["Yu Mincho", "YuMincho", "MS Mincho", "Noto Serif CJK JP", "Noto Serif JP", "serif"])
	_jp_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_title = _label(root, "雪と桜", 64, Color(1, 0.94, 0.96))
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_title.position.y -= 60
	_sub = _label(root, "Snow & Sakura", 22, Color(0.85, 0.88, 1.0))
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_sub.position.y += 10

	_dot = ColorRect.new()
	_dot.color = Color(1, 1, 1, 0.55)
	_dot.size = Vector2(4, 4)
	_dot.set_anchors_preset(Control.PRESET_CENTER)
	_dot.position -= Vector2(2, 2)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dot)

	_prompt = _label(root, "", 18, Color(1, 0.95, 0.85))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.position.y -= 140

	_help = _label(root, "WASD 歩く  ·  Shift 走る  ·  E 戸を開ける  ·  Tab 写真モード  ·  F1 操作  ·  F11 全画面  ·  F12 撮影  ·  M 音  ·  Esc マウス", 14, Color(0.85, 0.88, 1.0, 0.75))
	_help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_help.position.y -= 34

	_photo = _label(root, "写真モード  PHOTO MODE   WASD / Space / Ctrl fly · Shift fast · Wheel zoom · Tab exit", 14, Color(1, 0.85, 0.9, 0.85))
	_photo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_photo.position.y += 18
	_photo.visible = false

func _label(parent: Control, text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _jp_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	parent.add_child(l)
	return l

var _mute_label: Label
var _mute_t := 0.0

## Small speaker indicator; visible while muted, flashes briefly on change.
func set_muted(muted: bool) -> void:
	if _mute_label == null:
		_mute_label = _label(get_child(0) as Control, "", 14, Color(0.85, 0.88, 1.0, 0.8))
		_mute_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_mute_label.position += Vector2(-150, 14)
	_mute_label.text = "♪ 消音 MUTED  [M]" if muted else "♪ 音 ON  [M]"
	_mute_label.modulate.a = 1.0
	_mute_t = 0.0 if muted else 2.5

func set_photo_mode(active: bool) -> void:
	_photo.visible = active
	_dot.visible = not active
	_help.visible = not active and _help.visible
	_prompt.visible = not active

func hide_all() -> void:
	visible = false

func _process(delta: float) -> void:
	_t += delta
	var a := clampf((_t - 0.8) / 2.0, 0.0, 1.0) * (1.0 - clampf((_t - 6.0) / 2.5, 0.0, 1.0))
	_title.modulate.a = a
	_sub.modulate.a = a
	if _t > 14.0 and _help.modulate.a > 0.0 and not _help_pinned:
		_help.modulate.a = maxf(_help.modulate.a - delta * 0.5, 0.0)
	if _mute_label and _mute_t > 0.0:
		_mute_t -= delta
		_mute_label.modulate.a = clampf(_mute_t, 0.0, 1.0)
	if player and player.has_method("get_prompt"):
		_prompt.text = str(player.call("get_prompt"))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help_pinned = _help.modulate.a <= 0.5
		_help.modulate.a = 1.0 if _help_pinned else 0.0
		_help.visible = true
