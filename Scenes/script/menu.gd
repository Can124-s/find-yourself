extends Control
## 主菜单（按 design/ 里的 1672×941 设计稿实现）。
##
## 布局思路：所有元素都按"设计画布"坐标摆放，整体乘一个缩放系数 s 再居中，
## s = max(窗口宽/1672, 窗口高/941) —— 效果和背景图一样"铺满窗口"，任何比例都不变形、不留黑边。
##
## 界面只 emit 信号，切到哪个界面由 Main 决定。

signal continue_requested
signal start_requested
signal level_requested(level_index: int)
signal settings_requested
signal quit_requested

const LEVEL_COUNT := 10

## 设计稿画布尺寸（design/0.png 的实际像素）。
const DESIGN := Vector2(1672.0, 941.0)
## 按钮底板在设计稿里的位置（第 1 个），后面每个下移 PLATE_STEP。
const PLATE_RECT := Rect2(36.0, 327.0, 278.0, 111.0)
const PLATE_STEP := 112.0
## 按钮列整体缩放（文字和底板一起缩）。
const COLUMN_SCALE := 0.86
## 左上角名牌 logo（机器人头像 + 找自己 + Find yourself，由 design 图层合成）。
const LOGO_RECT := Rect2(18.0, 8.0, 602.0, 271.0)
## 按钮里的图标（宽度占比 / 左边距占比）。
const ICON_WIDTH_RATIO := 0.56
const ICON_LEFT_RATIO := 0.06
const TEXT_LEFT_RATIO := 0.44

const ICON_PATHS := {
	"play": "res://assets/ui/main_menu/icon_play.png",
	"gear": "res://assets/ui/main_menu/icon_gear.png",
	"star": "res://assets/ui/main_menu/icon_star.png",
	"tools": "res://assets/ui/main_menu/icon_tools.png",
	"exit": "res://assets/ui/main_menu/icon_exit.png",
}
## 机器人 + 圆环。
const MASCOT_RECT := Rect2(791.0, 62.0, 767.0, 834.0)
## 齿轮。
const GEAR_RECT := Rect2(462.0, 164.0, 387.0, 339.0)

const INK := Color("#123B39")
const INK_DIM := Color("#5C8B85")

@onready var _bg: TextureRect = $Bg
@onready var _logo: TextureRect = $Logo
@onready var _mascot: TextureRect = $Mascot
@onready var _gear: TextureRect = $Gear
@onready var _menu: Control = $Menu
@onready var _btn_start: Button = $Menu/BtnStart
@onready var _btn_continue: Button = $Menu/BtnContinue
@onready var _btn_levels: Button = $Menu/BtnLevels
@onready var _btn_settings: Button = $Menu/BtnSettings
@onready var _btn_quit: Button = $Menu/BtnQuit

@onready var _sheet: Control = $LevelSheet
@onready var _sheet_card: Panel = $LevelSheet/Card
@onready var _sheet_title: Label = $LevelSheet/Card/Title
@onready var _sheet_hint: Label = $LevelSheet/Card/Hint
@onready var _sheet_grid: GridContainer = $LevelSheet/Card/Grid
@onready var _sheet_back: Button = $LevelSheet/Card/Back

var _buttons: Array[Button] = []
var _level_buttons: Array[Button] = []
var _scale := 1.0
## 机器人待机动画的基准位置 + 计时（都是 _process 里用）。
var _mascot_origin := Vector2.ZERO
var _idle_time := 0.0


func _ready() -> void:
	_buttons = [_btn_start, _btn_continue, _btn_levels, _btn_settings, _btn_quit]
	resized.connect(_layout)
	_style_buttons()
	_wire()
	_build_level_grid()
	_refresh_progress()
	_layout()
	_btn_start.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _sheet.visible and (event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel")):
		close_levels()
		get_viewport().set_input_as_handled()


# ----------------------------------------------------------------- 自适应布局 --
func _layout() -> void:
	_bg.position = Vector2.ZERO
	_bg.size = size

	_scale = maxf(size.x / DESIGN.x, size.y / DESIGN.y)
	var offset := (size - DESIGN * _scale) * 0.5

	_place(_mascot, MASCOT_RECT, offset)
	_place(_gear, GEAR_RECT, offset)
	_place(_logo, LOGO_RECT, offset)
	# 待机动效的基准位置（每帧用 sin 计算，避免 tween 被打断而卡顿）
	_mascot_origin = _mascot.position
	_gear.pivot_offset = _gear.size * 0.5

	# 左侧按钮列（整体缩到 86%，带图标）
	var plate_size := PLATE_RECT.size * COLUMN_SCALE
	var font_size: int = maxi(10, int(round(46.0 * COLUMN_SCALE * _scale)))
	for i in _buttons.size():
		var plate_pos := PLATE_RECT.position + Vector2(0.0, PLATE_STEP * COLUMN_SCALE * i)
		_place(_buttons[i], Rect2(plate_pos, plate_size), offset)
		var button: Button = _buttons[i]
		button.add_theme_font_size_override("font_size", font_size)
		button.pivot_offset = button.size * 0.5
		_update_text_margin(button)
		var icon: TextureRect = button.get_node_or_null("Icon")
		if icon != null:
			var icon_side: float = button.size.y * ICON_WIDTH_RATIO
			icon.size = Vector2(icon_side, icon_side)
			icon.position = Vector2(button.size.x * ICON_LEFT_RATIO, (button.size.y - icon_side) * 0.5)

	_layout_sheet(offset)


func _place(node: Control, rect: Rect2, offset: Vector2) -> void:
	node.position = offset + rect.position * _scale
	node.size = rect.size * _scale


func _layout_sheet(offset: Vector2) -> void:
	var card_w: float = size.x * 0.62
	var card_h: float = card_w * 0.60
	_sheet_card.size = Vector2(card_w, card_h)
	_sheet_card.position = (size - _sheet_card.size) * 0.5

	var k: float = card_h / 560.0
	_sheet_title.position = Vector2(70, 36) * k
	_sheet_title.add_theme_font_size_override("font_size", int(round(62 * k)))
	_sheet_hint.position = Vector2(70, 112) * k
	_sheet_hint.add_theme_font_size_override("font_size", int(round(30 * k)))
	_sheet_grid.position = Vector2(70, 164) * k
	_sheet_grid.size = Vector2(card_w - 140 * k, card_h - 260 * k)
	_sheet_grid.add_theme_constant_override("h_separation", int(round(18 * k)))
	_sheet_grid.add_theme_constant_override("v_separation", int(round(18 * k)))
	for b in _level_buttons:
		b.custom_minimum_size = Vector2(112, 88) * k
		b.add_theme_font_size_override("font_size", int(round(44 * k)))
	_sheet_back.position = Vector2(70, card_h - 136 * k)
	_sheet_back.size = Vector2(240, 76) * k
	_sheet_back.add_theme_font_size_override("font_size", int(round(32 * k)))


# ----------------------------------------------------------------- 按钮样式 --
func _style_buttons() -> void:
	var plate: Texture2D = load("res://assets/ui/main_menu/btn_plate.png")
	var icon_names: Array[String] = ["play", "gear", "star", "tools", "exit"]
	for i in _buttons.size():
		var b := _buttons[i]
		b.add_theme_stylebox_override("normal", _plate_style(plate, Color.WHITE))
		b.add_theme_stylebox_override("hover", _plate_style(plate, Color(1.10, 1.10, 1.06)))
		b.add_theme_stylebox_override("pressed", _plate_style(plate, Color(0.86, 0.94, 0.92)))
		b.add_theme_stylebox_override("disabled", _plate_style(plate, Color(0.72, 0.80, 0.79)))
		b.add_theme_stylebox_override("focus", _focus_style())
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, INK)
		b.add_theme_color_override("font_disabled_color", INK_DIM)
		_add_icon(b, ICON_PATHS[icon_names[i]])


## 给按钮加一个左侧图标（大小/位置在 _layout() 里跟着缩放）。
func _add_icon(button: Button, path: String) -> void:
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.texture = load(path)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	button.add_child(icon)


## 文字往右偏，给图标留位置。
func _update_text_margin(button: Button) -> void:
	var pad: float = button.size.x * TEXT_LEFT_RATIO
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state)
		if style is StyleBoxTexture:
			(style as StyleBoxTexture).content_margin_left = pad


func _plate_style(plate: Texture2D, tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = plate
	style.modulate_color = tint
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.content_margin_left = 24
	style.content_margin_right = 24
	return style


## 键盘聚焦时不再画白框（按需求去掉），保留焦点本身以便键盘/手柄操作。
func _focus_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


# ----------------------------------------------------------------- 按钮接线 --
func _wire() -> void:
	_btn_start.pressed.connect(func() -> void: start_requested.emit())
	_btn_continue.pressed.connect(func() -> void: continue_requested.emit())
	_btn_levels.pressed.connect(open_levels)
	_btn_settings.pressed.connect(func() -> void: settings_requested.emit())
	_btn_quit.pressed.connect(func() -> void: quit_requested.emit())
	_sheet_back.pressed.connect(close_levels)
	for b in _buttons:
		b.mouse_entered.connect(_animate_button.bind(b, true))
		b.mouse_exited.connect(_animate_button.bind(b, false))
	_sheet_back.add_theme_color_override("font_color", INK)


func _animate_button(button: Button, hovered: bool) -> void:
	if button.disabled:
		return
	var target: float = 1.03 if hovered else 1.0
	create_tween().tween_property(button, "scale", Vector2(target, target), 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 没有进度时"继续游戏"置灰。
func _refresh_progress() -> void:
	var has_progress: bool = GameProgress.has_progress()
	_btn_continue.disabled = not has_progress
	if _sheet.visible:
		_refresh_level_states()


# ----------------------------------------------------------------- 关卡弹层 --
func _build_level_grid() -> void:
	if not _level_buttons.is_empty():
		return
	for i in LEVEL_COUNT:
		var b := Button.new()
		b.text = str(i + 1)
		b.custom_minimum_size = Vector2(112, 88)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 44)
		_style_level_button(b)
		b.pressed.connect(_on_level_pressed.bind(i))
		_sheet_grid.add_child(b)
		_level_buttons.append(b)


func _style_level_button(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#EAF6F2")
	normal.border_color = Color("#4E9C93")
	_set_border(normal, 4)
	_set_radius(normal, 18)
	b.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate()
	hover.bg_color = Color("#D6F1EA")
	hover.border_color = Color("#2F7B73")
	b.add_theme_stylebox_override("hover", hover)

	var pressed := normal.duplicate()
	pressed.bg_color = Color("#BFE6DD")
	b.add_theme_stylebox_override("pressed", pressed)

	var disabled := normal.duplicate()
	disabled.bg_color = Color("#E3ECE9")
	disabled.border_color = Color("#B9CCC7")
	b.add_theme_stylebox_override("disabled", disabled)

	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, INK)
	b.add_theme_color_override("font_disabled_color", INK_DIM)


func _refresh_level_states() -> void:
	for i in _level_buttons.size():
		var unlocked: bool = i <= GameProgress.cleared
		var b := _level_buttons[i]
		b.disabled = not unlocked
	var cleared: int = mini(GameProgress.cleared, LEVEL_COUNT)
	_sheet_hint.text = ("已通关 %d / %d 关" % [cleared, LEVEL_COUNT]) if cleared > 0 else "选一关开始"


func open_levels() -> void:
	_refresh_level_states()
	_sheet.visible = true
	_sheet.modulate.a = 0.0
	create_tween().tween_property(_sheet, "modulate:a", 1.0, 0.16)
	for b in _level_buttons:
		if not b.disabled:
			b.grab_focus()
			break


func close_levels() -> void:
	_sheet.visible = false
	_btn_levels.grab_focus()


func _on_level_pressed(index: int) -> void:
	_sheet.visible = false
	level_requested.emit(index)


# ----------------------------------------------------------------- 待机动效 --
## 用 _process + sin 做待机动画：不受 tween 打断影响，窗口缩放后也不会跳。
func _process(delta: float) -> void:
	_idle_time += delta
	if _mascot_origin == Vector2.ZERO:
		return
	var bob: float = sin(_idle_time * TAU / 3.4) * 9.0 * _scale
	_mascot.position.y = _mascot_origin.y + bob
	_gear.rotation = sin(_idle_time * TAU / 7.0) * deg_to_rad(8.0)


func _set_border(box: StyleBoxFlat, w: int) -> void:
	box.border_width_left = w
	box.border_width_top = w
	box.border_width_right = w
	box.border_width_bottom = w


func _set_radius(box: StyleBoxFlat, r: int) -> void:
	box.corner_radius_top_left = r
	box.corner_radius_top_right = r
	box.corner_radius_bottom_left = r
	box.corner_radius_bottom_right = r
