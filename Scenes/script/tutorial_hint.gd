class_name TutorialHint
extends Control
## 新手引导的提示条：一条居中的药丸形底框 + 一行说明文字。
##
## 由 [GameScreen]（`Scenes/script/game.gd`）创建和控制：
## `show_hint("把齿轮箱推到虚线圆圈上")` 淡入显示，
## `show_hint("…", 3.5)` 显示若干秒后自动淡出，`hide_hint()` 立刻收起。
##
## 位置与大小由外部调用 [method set_frame] 指定（跟随窗口缩放），本身不做布局。

const INK := Color(0.86, 0.97, 0.93, 1.0)
const BACK := Color(0.035, 0.115, 0.108, 0.92)
const EDGE := Color(0.45, 0.75, 0.69, 0.85)

var _panel: Panel
var _label: Label
var _tween: Tween
var _auto_hide_timer: SceneTreeTimer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false

	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _make_style())
	add_child(_panel)

	_label = Label.new()
	_label.name = "Label"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", INK)
	add_child(_label)


## 当前显示的提示文字（没有则返回空串）。
func get_text() -> String:
	return _label.text if _label != null else ""


## 由外部设置提示条的位置与大小（像素）。
func set_frame(rect: Rect2, font_size: int) -> void:
	if _panel == null:
		return
	position = rect.position
	size = rect.size
	_panel.position = Vector2.ZERO
	_panel.size = rect.size
	var pad: float = rect.size.y * 0.30
	_label.position = Vector2(pad, 0.0)
	_label.size = Vector2(maxf(rect.size.x - pad * 2.0, 10.0), rect.size.y)
	_label.add_theme_font_size_override("font_size", font_size)


## 显示一句提示。[param seconds] 大于 0 时到点自动淡出。
func show_hint(text: String, seconds: float = 0.0) -> void:
	if _label == null:
		return
	_label.text = text
	visible = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.22)
	if seconds > 0.0:
		_auto_hide_timer = get_tree().create_timer(seconds)
		_auto_hide_timer.timeout.connect(_on_auto_hide_timeout)


## 立刻收起提示条。
func hide_hint() -> void:
	_auto_hide_timer = null
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.18)
	_tween.tween_callback(func() -> void: visible = false)


## 当前是否可见（有文字且没淡出完）。
func is_showing() -> bool:
	return visible and modulate.a > 0.05


func _on_auto_hide_timeout() -> void:
	_auto_hide_timer = null
	hide_hint()


func _make_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = BACK
	box.border_color = EDGE
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	return box
