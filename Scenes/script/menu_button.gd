extends Button
class_name GameMenuButton
## 主菜单按钮：两套立体样式 + hover / press / focus 动效 + 图标帧动画。
##
## 自适应：父级会调用 set_ui_scale(k)，按钮的尺寸、字号、图标、圆角、描边
## 全部按 k 等比缩放，所以窗口大小变了也不会出现"大框小字"。

@export var label_text := "继续游戏":
	set(value):
		label_text = value
		text = value
		if is_inside_tree():
			_refresh()

@export var icon_texture: Texture2D:
	set(value):
		icon_texture = value
		if is_inside_tree():
			_apply_icon()

@export var icon_frames := 1
@export var primary := false:
	set(value):
		primary = value
		if is_inside_tree():
			_apply_styles()

const INK := Color("#3D5B58")
const INK_DIM := Color("#8AA49C")
const BASE_W := 519.0
const BASE_H := 107.0
const BASE_H_PRIMARY := 118.0
const BASE_FONT := 58.0
const BASE_ICON := 48.0
const BASE_INSET := 63.0
const BASE_TEXT_X := 190.0

var ui_scale := 1.0

var _icon: TextureRect
var _atlas: AtlasTexture
var _tw: Tween
var _hovered := false


func _ready() -> void:
	text = label_text
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_constant_override("h_separation", 0)
	_apply_style_colors()
	set_ui_scale(ui_scale)
	_apply_icon()
	_wire()
	resized.connect(_on_resized)


## 由主菜单在每次布局时调用。
func set_ui_scale(s: float) -> void:
	ui_scale = clampf(s, 0.4, 2.4)
	var h: float = (BASE_H_PRIMARY if primary else BASE_H) * ui_scale
	custom_minimum_size = Vector2(BASE_W * ui_scale, h)
	add_theme_font_size_override("font_size", maxi(12, int(round(BASE_FONT * ui_scale))))
	_apply_styles()
	if _icon:
		_icon.size = Vector2(BASE_ICON, BASE_ICON) * ui_scale
		_icon.pivot_offset = _icon.size * 0.5
	_on_resized()


func _refresh() -> void:
	text = label_text


func _on_resized() -> void:
	pivot_offset = size * 0.5
	if _icon:
		_icon.position = Vector2(BASE_INSET * ui_scale,
				(size.y - _icon.size.y) * 0.5)


func _wire() -> void:
	mouse_entered.connect(func() -> void:
		_hovered = true
		_animate(1.035, Color(1.07, 1.07, 1.04), 0.10))
	mouse_exited.connect(func() -> void:
		_hovered = false
		if not has_focus():
			_animate(1.0, Color.WHITE, 0.12))
	button_down.connect(func() -> void: _animate(0.98, Color(0.92, 0.95, 0.92), 0.06))
	button_up.connect(func() -> void: _animate(1.035, Color(1.07, 1.07, 1.04), 0.10))
	focus_entered.connect(func() -> void: _animate(1.02, Color(1.04, 1.04, 1.02), 0.12))
	focus_exited.connect(func() -> void:
		if not _hovered:
			_animate(1.0, Color.WHITE, 0.12))


## 供外部（演示 / 截图）手动触发悬停状态。
func animate_hover(on: bool) -> void:
	if on:
		_animate(1.035, Color(1.07, 1.07, 1.04), 0.18)
	else:
		_animate(1.0, Color.WHITE, 0.18)


func _animate(target_scale: float, tint: Color, dur: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "scale", Vector2(target_scale, target_scale), dur) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate", tint, dur)


func _apply_icon() -> void:
	if icon_texture == null:
		return
	if _icon == null:
		_icon = TextureRect.new()
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.size = Vector2(BASE_ICON, BASE_ICON) * ui_scale
		_icon.pivot_offset = _icon.size * 0.5
		add_child(_icon)
	if icon_frames > 1:
		var fw := icon_texture.get_width() / icon_frames
		_atlas = AtlasTexture.new()
		_atlas.atlas = icon_texture
		_atlas.region = Rect2(0, 0, fw, icon_texture.get_height())
		_icon.texture = _atlas
		_cycle_frames(fw)
	else:
		_icon.texture = icon_texture
	_on_resized()


func _cycle_frames(fw: float) -> void:
	var i := 0
	while is_inside_tree() and _atlas != null:
		_atlas.region = Rect2(i * fw, 0, fw, _atlas.atlas.get_height())
		i = (i + 1) % icon_frames
		await get_tree().create_timer(0.14).timeout


func _apply_style_colors() -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color",
			"font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, INK)


func _apply_styles() -> void:
	var k := ui_scale
	var accent := Color("#5A907C") if primary else Color("#8FAF9F")
	var fill_top := Color("#DAF2E1") if primary else Color("#F8FCF7")
	var fill_mid := Color("#C1E6CE") if primary else Color("#EAF2EA")
	var fill_low := Color("#A4CFB6") if primary else Color("#D9E6DB")
	var dim := Color("#5E8478") if primary else INK_DIM

	add_theme_stylebox_override("normal", _box(fill_mid, accent, 5, 3))
	var hover := _box(fill_top, accent.lightened(0.08), 5, 5)
	hover.shadow_color = Color(0.05, 0.10, 0.08, 0.28)
	hover.shadow_size = int(10 * k)
	hover.shadow_offset = Vector2(0, 6 * k)
	hover.shadow_color = Color(0.05, 0.10, 0.08, 0.28)
	add_theme_stylebox_override("hover", hover)
	var pressed := _box(fill_low, accent.darkened(0.10), 5, 1)
	pressed.content_margin_top = 4 * k
	add_theme_stylebox_override("pressed", pressed)
	add_theme_stylebox_override("focus", _focus_style())
	add_theme_stylebox_override("disabled", _box(fill_mid, dim, 5, 2))
	add_theme_color_override("font_disabled_color", dim)


func _box(color: Color, border: Color, border_w: int, shadow: int) -> StyleBoxFlat:
	var k := ui_scale
	var b := StyleBoxFlat.new()
	b.bg_color = color
	var r: int = maxi(2, int(round(24 * k)))
	_set_radius(b, r)
	var bw: int = maxi(1, int(round(border_w * k)))
	_set_border(b, bw)
	b.border_color = border
	b.content_margin_left = BASE_TEXT_X * k
	b.content_margin_right = 30.0 * k
	b.anti_aliasing = true
	if shadow > 0:
		b.shadow_color = Color(0.06, 0.12, 0.10, 0.18)
		b.shadow_size = maxi(1, int(round(shadow * k)))
		b.shadow_offset = Vector2(0, shadow * 1.4 * k)
	return b


func _focus_style() -> StyleBoxFlat:
	var k := ui_scale
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0, 0, 0, 0)
	_set_radius(b, maxi(3, int(round(26 * k))))
	_set_border(b, maxi(1, int(round(3 * k))))
	b.border_color = Color(0.98, 1.0, 0.96, 0.85)
	b.expand_margin_left = 4 * k
	b.expand_margin_top = 4 * k
	b.expand_margin_right = 4 * k
	b.expand_margin_bottom = 4 * k
	return b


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
