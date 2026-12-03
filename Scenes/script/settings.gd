extends Control
## 设置界面：背景音乐 / 音效 / 窗口模式。
## 外观沿用游戏里的"卡片"风格（popup_card.png 底图 + 墨绿/薄荷配色），和第十关的弹窗一致。
## 改动立即生效，返回时写入 user://settings.cfg。

signal back_requested

## 卡片底图原始尺寸（assets/ui/popup/popup_card.png）。
const CARD_SIZE := Vector2(1156.0, 677.0)
const INK := Color(0.055, 0.212, 0.200, 1.0)        # 深墨绿（文字）
const INK_SOFT := Color(0.169, 0.361, 0.341, 1.0)   # 次要文字

var _card: TextureRect
## 设置里的「重看新手引导」按钮。
var _tutorial_button: Button
var _content: VBoxContainer


func _ready() -> void:
	_build_look()
	resized.connect(_layout)

	var music: HSlider = %MusicSlider
	music.value = AppSettings.music_volume
	music.value_changed.connect(func(value: float) -> void: AppSettings.set_music_volume(value))

	var sfx: HSlider = %SfxSlider
	sfx.value = AppSettings.sfx_volume
	sfx.value_changed.connect(func(value: float) -> void: AppSettings.set_sfx_volume(value))

	var mode: OptionButton = %WindowMode
	mode.selected = 1 if AppSettings.fullscreen else 0
	mode.item_selected.connect(func(index: int) -> void: AppSettings.set_fullscreen(index == 1))

	_tutorial_button = _build_tutorial_button()
	%BackButton.pressed.connect(_on_back)
	_layout()


## 把默认的深色背景换成"棋盘风格的深底 + 薄荷卡片"。
func _build_look() -> void:
	var bg := ColorRect.new()
	bg.name = "Bg"
	bg.color = Color(0.055, 0.082, 0.078, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)

	# 场景里原有的 Background 是不透明底色，会挡住卡片，这里直接隐藏
	var old_bg := get_node_or_null("Background")
	if old_bg is CanvasItem:
		(old_bg as CanvasItem).visible = false

	_card = TextureRect.new()
	_card.name = "Card"
	_card.texture = load("res://assets/ui/popup/popup_card_plain.png")
	_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card.stretch_mode = TextureRect.STRETCH_SCALE
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	move_child(_card, 2)          # 排在 Bg、旧 Background 之后，内容之前

	# 文字与控件配色
	var title: Label = get_node_or_null("Center/Box/@Label@4")
	if title != null:
		title.add_theme_color_override("font_color", INK)
		title.add_theme_font_size_override("font_size", 46)
	for label in find_children("*", "Label", true, false):
		var lab := label as Label
		lab.add_theme_color_override("font_color", INK_SOFT)
		if lab.text != "设置":
			lab.add_theme_font_size_override("font_size", 20)

	for slider: HSlider in [%MusicSlider, %SfxSlider]:
		slider.custom_minimum_size = Vector2(210, 0)
		slider.add_theme_icon_override("grabber", _round_icon(Color(0.36, 0.62, 0.58), 22))
		slider.add_theme_icon_override("grabber_highlight", _round_icon(Color(0.45, 0.74, 0.69), 22))
		slider.add_theme_stylebox_override("slider", _track(Color(0.68, 0.82, 0.78, 0.9), 8))
		slider.add_theme_stylebox_override("grabber_area", _track(Color(0.36, 0.62, 0.58), 8))
		slider.add_theme_stylebox_override("grabber_area_highlight", _track(Color(0.45, 0.74, 0.69), 8))

	var mode: OptionButton = %WindowMode
	mode.add_theme_color_override("font_color", INK)
	mode.add_theme_font_size_override("font_size", 18)
	mode.add_theme_stylebox_override("normal", _chip(Color(0.92, 0.97, 0.95), Color(0.36, 0.62, 0.58), 3, 14))
	mode.add_theme_stylebox_override("hover", _chip(Color(0.96, 1.0, 0.98), Color(0.30, 0.55, 0.51), 3, 14))
	mode.add_theme_stylebox_override("pressed", _chip(Color(0.86, 0.94, 0.91), Color(0.30, 0.55, 0.51), 3, 14))

	var back: Button = %BackButton
	back.add_theme_color_override("font_color", INK)
	back.add_theme_color_override("font_hover_color", INK)
	back.add_theme_color_override("font_pressed_color", INK)
	back.add_theme_font_size_override("font_size", 22)
	for state in ["normal", "hover", "pressed"]:
		var fill := Color(0.86, 0.95, 0.92) if state == "normal" else (
			Color(0.93, 0.99, 0.96) if state == "hover" else Color(0.80, 0.91, 0.87))
		back.add_theme_stylebox_override(state, _chip(fill, Color(0.30, 0.55, 0.51), 4, 20))
	back.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 卡片按内容大小居中摆放。
func _layout() -> void:
	if _card == null:
		return
	var k: float = clampf(size.x / 1152.0, 0.6, 2.0)
	var box := _content_box()
	var need: Vector2 = box.size if box.size.x > 10.0 else box.get_combined_minimum_size()
	# 卡片按内容大小 + 留白，并限制不超过屏幕的 80%/84%
	var card_w: float = clampf(need.x + 200.0 * k, 480.0 * k, size.x * 0.60)
	var card_h: float = clampf(need.y + 210.0 * k, 330.0 * k, size.y * 0.70)
	_card.size = Vector2(card_w, card_h)
	_card.position = (size - _card.size) * 0.5


func _content_box() -> Control:
	var center: Control = $Center
	for child in center.get_children():
		if child is VBoxContainer:
			return child
	return center


func _round_icon(color: Color, size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r: float = size * 0.5 - 2.0
	for y in size:
		for x in size:
			var d := Vector2(x - size * 0.5 + 0.5, y - size * 0.5 + 0.5).length()
			if d <= r:
				img.set_pixel(x, y, color)
			elif d <= r + 2.0:
				img.set_pixel(x, y, Color(0.20, 0.40, 0.37, 0.9))
	return ImageTexture.create_from_image(img)


func _track(color: Color, h: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(h / 2)
	box.content_margin_top = h * 0.5
	box.content_margin_bottom = h * 0.5
	return box


func _chip(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


## 在「窗口模式」和「返回」之间插入一个次要按钮：重看新手引导。
func _build_tutorial_button() -> Button:
	var box: VBoxContainer = _content_box() as VBoxContainer
	if box == null:
		return null
	var button := Button.new()
	button.name = "TutorialButton"
	button.text = "重看新手引导"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_color_override("font_color", INK_SOFT)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed"]:
		var fill := Color(0.0, 0.0, 0.0, 0.0) if state == "normal" else (
			Color(0.36, 0.62, 0.58, 0.22) if state == "hover" else Color(0.36, 0.62, 0.58, 0.35))
		button.add_theme_stylebox_override(state, _chip(fill, Color(0.36, 0.62, 0.58, 0.75), 2, 14))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_on_tutorial_pressed)

	# 插到 Spacer 之前（也就是"返回"按钮上方）
	box.add_child(button)
	var spacer_index: int = box.get_child_count() - 1
	for i in box.get_child_count():
		var child := box.get_child(i)
		if child.name == "Spacer":
			spacer_index = i
			break
	box.move_child(button, spacer_index)
	return button


func _on_tutorial_pressed() -> void:
	GameProgress.reset_tutorial()
	if _tutorial_button != null:
		_tutorial_button.text = "已重置，下次进关会重新播放"
		var tw := create_tween()
		tw.tween_interval(2.2)
		tw.tween_callback(func() -> void:
			if _tutorial_button != null:
				_tutorial_button.text = "重看新手引导")


## Esc / menu 动作：等同于点「返回」。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back()


func _on_back() -> void:
	AppSettings.save_settings()
	back_requested.emit()
