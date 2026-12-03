extends Control
## 游戏界面：上面是关卡容器（负责关卡本身），这层只做 HUD 与按钮。
##
## 顶部 HUD 是设计稿里的"仪表条"（图片 + 三段文字），
## 底部是设计稿里的"键帽按钮栏"（胶囊底板 + Z/X/R/Esc 键帽 + 文字）。
## 所有位置按窗口宽度等比缩放，1152×648 / 1600×900 都和设计稿比例一致。

signal back_to_menu

## 顶部条原始尺寸（assets/ui/hud/hud_bar.png）。
const BAR_SIZE := Vector2(685.0, 129.0)
## 底部栏设计尺寸。
const BOTTOM_SIZE := Vector2(660.0, 118.0)
## 设计稿参考宽度。
const REF_WIDTH := 1651.0
## 过关弹窗底图原始尺寸（assets/ui/popup/popup_card.png）。
const POPUP_CARD := Vector2(534.0, 337.0)

@onready var _container: Node2D = %LevelContainer
@onready var _bar: TextureRect = %Bar
@onready var _bottom_bar: Control = %BottomBar
@onready var _plate: TextureRect = %Plate
@onready var _level_label: Label = %LevelLabel
@onready var _moves_label: Label = %MovesLabel
@onready var _pushes_label: Label = %PushesLabel
@onready var _complete_label: Label = %CompleteLabel

## 过关弹窗（代码生成）。
var _popup: Control
var _popup_card: TextureRect
var _popup_title: Label
var _popup_message: Label
var _popup_close: Button
var _fade_rect: ColorRect

## 新手引导提示条（代码创建）。
var _hint: TutorialHint
## 引导进度（0 未开始 / 1 会移动 / 2 会推箱 / 3 会撤销 / 4 完成）。
var _tutorial_stage: int = 0
## 引导是否正在本关进行（只有第一关会进行）。
var _tutorial_active: bool = false
## 是否正在高亮目标点。
var _goals_highlighted: bool = false


func _ready() -> void:
	_container.level_loaded.connect(_on_level_loaded)
	_container.stats_changed.connect(_on_stats_changed)
	_container.level_completed.connect(_on_level_completed)
	_container.all_completed.connect(_on_all_completed)

	%UndoButton.pressed.connect(func() -> void: _container.undo())
	%RestartButton.pressed.connect(func() -> void: _container.restart())
	%MenuButton.pressed.connect(func() -> void: back_to_menu.emit())

	_complete_label.visible = false
	_build_popup()
	_build_hint()
	_container.advance_delay = 2.2
	_build_fade()
	resized.connect(_layout_hud)
	_style_bottom_buttons()
	_layout_hud()


## 由 Main 调用：从第 [param level_index] 关开始玩。
func start(level_index: int) -> void:
	_container.start_level(level_index)


# ---------------------------------------------------------------------------
#  HUD 布局
# ---------------------------------------------------------------------------

## Esc（menu 动作）：收起弹窗 → 返回主菜单。
func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel")):
		return
	if _popup != null and _popup.visible:
		_skip_popup()
	else:
		back_to_menu.emit()
	get_viewport().set_input_as_handled()


## 掉帧探测：单帧超过 40ms 就打一行日志（定位卡顿用）。
func _process(_delta: float) -> void:
	var ms: float = _delta * 1000.0
	if ms > 40.0:
		print("[PERF] 长帧 %.0f ms（弹窗=%s）" % [ms, _popup != null and _popup.visible])


func _layout_hud() -> void:
	var k: float = clampf(size.x / REF_WIDTH, 0.5, 1.8)
	_layout_top_bar(k)
	_layout_bottom_bar(k)
	_layout_popup(k)
	_layout_hint(k)


# ---------------------------------------------------------------------------
#  新手引导
# ---------------------------------------------------------------------------

func _build_hint() -> void:
	_hint = TutorialHint.new()
	_hint.name = "TutorialHint"
	$UI.add_child(_hint)


## 提示条放在左下角（棋盘下方、底部操作栏左边），不会挡住棋盘。
func _layout_hint(k: float) -> void:
	if _hint == null:
		return
	var hint_h: float = 54.0 * k
	var hint_w: float = minf(size.x * 0.44, 620.0 * k)
	var rect := Rect2(
		Vector2(16.0 * k, size.y - hint_h - 22.0 * k),
		Vector2(hint_w, hint_h))
	_hint.set_frame(rect, maxi(12, int(round(24.0 * k))))


## 进入某一关时决定要不要播引导。
## 三步操作教学**全部在第 1 关完成**（第 1 关是两箱小关，够长）：
##   1) 教移动 → 2) 教目标（带高亮）→ 3) 教撤销/重开 + 讲过关条件。
## 之后不再打扰；跳过第 1 关（继续游戏）时只给一句通用提示。
func _tutorial_on_level_loaded(index: int) -> void:
	_tutorial_stage = GameProgress.tutorial_stage
	_tutorial_active = false
	_set_goals_highlight(false)
	if _hint != null:
		_hint.hide_hint()

	# 已经教完：只在第一次遇到障碍块（第 4 关）补一句
	if _tutorial_stage >= 4:
		if index == 3 and not GameProgress.obstacle_hint_shown:
			GameProgress.mark_obstacle_hint_shown()
			_hint.show_hint("石块会挡住去路，绕开它再推箱子", 4.0)
		return

	# 没从第 1 关开始（继续游戏）：给一句通用提示，不改变教学进度
	if index != 0:
		_hint.show_hint("把齿轮箱推到虚线圆圈上　·　Z 撤销　R 重开", 4.5)
		return

	# 第 1 关：继续没做完的教学
	_tutorial_active = true
	_show_tutorial_stage(_tutorial_stage)


## 显示第 [param stage] 步引导。
func _show_tutorial_stage(stage: int) -> void:
	match stage:
		0:
			_hint.show_hint("用 WASD 或方向键移动机器人")
		1:
			_hint.show_hint("把齿轮箱推到虚线圆圈上")
			_set_goals_highlight(true)
		2:
			_hint.show_hint("按 Z 撤销、R 重开；把两个箱子都推上圆圈就过关", 6.0)
			_set_goals_highlight(true)
		_:
			_hint.hide_hint()
			_set_goals_highlight(false)


## 记录引导进度（写进存档，只增不减）。
func _set_tutorial_stage(stage: int) -> void:
	_tutorial_stage = clampi(stage, 0, 4)
	GameProgress.set_tutorial_stage(_tutorial_stage)


## 打开/关闭目标点呼吸高亮。
func _set_goals_highlight(enabled: bool) -> void:
	if _goals_highlighted == enabled:
		return
	_goals_highlighted = enabled
	var board: GridBoard = _container.get_board()
	if board == null:
		return
	for goal: GridGoal in board.get_goals():
		if is_instance_valid(goal):
			goal.set_highlight(enabled)


## 玩家走了一步：从"教移动"进到"教目标"。
func _on_board_move(_record: MoveRecord) -> void:
	if not _tutorial_active:
		return
	if _tutorial_stage == 0:
		_set_tutorial_stage(1)
		_show_tutorial_stage(1)
		return
	# 下一步由"箱子落位"驱动


## 有箱子落位到目标点：第 1 个 → 教撤销；第 2 个 → 教学结束。
func _on_goal_state_changed(_goal: GridGoal, occupied: bool) -> void:
	if not occupied:
		return
	if _tutorial_stage == 1:
		_set_tutorial_stage(2)
		_show_tutorial_stage(2)
	elif _tutorial_stage == 2:
		_set_tutorial_stage(4)
		_tutorial_active = false
		_set_goals_highlight(false)


# ---------------------------------------------------------------------------
#  过关弹窗
# ---------------------------------------------------------------------------

func _build_popup() -> void:
	_popup = Control.new()
	_popup.name = "CompletePopup"
	_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.visible = false
	$UI.add_child(_popup)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(dim)

	_popup_card = TextureRect.new()
	_popup_card.texture = load("res://assets/ui/popup/popup_card.png")
	_popup_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_popup_card.stretch_mode = TextureRect.STRETCH_SCALE
	_popup_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(_popup_card)

	_popup_title = _popup_label(Color(0.055, 0.212, 0.200, 1.0))
	_popup.add_child(_popup_title)

	_popup_message = _popup_label(Color(0.169, 0.361, 0.341, 1.0))
	_popup_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_popup.add_child(_popup_message)

	# 右上角的 X：点一下提前跳过弹窗
	_popup_close = Button.new()
	_popup_close.name = "CloseButton"
	_popup_close.flat = true
	_popup_close.focus_mode = Control.FOCUS_NONE
	_popup_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_popup_close.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_popup_close.pressed.connect(_skip_popup)
	_popup.add_child(_popup_close)


func _popup_label(color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", color)
	return label


func _layout_popup(k: float) -> void:
	if _popup == null:
		return
	var card_w: float = size.x * 0.42
	var card_h: float = card_w * POPUP_CARD.y / POPUP_CARD.x
	_popup_card.size = Vector2(card_w, card_h)
	_popup_card.position = (size - _popup_card.size) * 0.5

	_popup_title.add_theme_font_size_override("font_size", maxi(16, int(round(card_h * 0.20))))
	_popup_title.position = _popup_card.position + Vector2(card_w * 0.10, card_h * 0.16)
	_popup_title.size = Vector2(card_w * 0.80, card_h * 0.28)

	_popup_message.add_theme_font_size_override("font_size", maxi(10, int(round(card_h * 0.085))))
	_popup_message.position = _popup_card.position + Vector2(card_w * 0.12, card_h * 0.50)
	_popup_message.size = Vector2(card_w * 0.76, card_h * 0.30)

	# X 的可点区域（对着卡片右上角那个叉）
	var x_side: float = card_w * 0.16
	_popup_close.size = Vector2(x_side, x_side * 1.1)
	_popup_close.position = _popup_card.position + Vector2(card_w * 0.855, -card_h * 0.045)


## 点 X：立刻关掉弹窗并进入下一关。
## 关卡切换用的黑场遮罩（铺在最上层）。
func _build_fade() -> void:
	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(0.02, 0.05, 0.05, 0.0)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(_fade_rect)


func _fade_to(alpha: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", alpha, time)
	await tw.finished


## 普通关卡通关：短暂停留 → 黑场 → 切下一关 → 淡出，视觉更顺滑。
func _advance_with_fade() -> void:
	await get_tree().create_timer(0.45).timeout
	await _fade_to(1.0, 0.16)
	_container.skip_delay()
	await get_tree().process_frame
	await _fade_to(0.0, 0.16)


func _skip_popup() -> void:
	_popup.visible = false
	if _container == null:
		return
	if _container.is_last_level():
		return
	_container.skip_delay()


func _layout_top_bar(k: float) -> void:
	var bar_size: Vector2 = BAR_SIZE * k
	_bar.size = bar_size
	_bar.position = Vector2(16.0, 6.0) * maxf(k, 0.7)

	var font_size: int = maxi(11, int(round(26.0 * k)))
	var label_h: float = bar_size.y * 0.52
	# 图标在图片里的竖直中心约 0.556，再补一点字体视觉偏移，让文字和图标同一条水平线
	var label_y: float = bar_size.y * 0.28
	# 三段文字各自居中在"图标 ~ 竖线"之间，不会压到图标
	_place_segment(_level_label, bar_size, 0.236, 0.462, label_y, label_h, font_size)
	_place_segment(_moves_label, bar_size, 0.536, 0.701, label_y, label_h, font_size)
	_place_segment(_pushes_label, bar_size, 0.766, 0.908, label_y, label_h, font_size)


## 把一段文字居中放在条带上 [param a]~[param b] 的归一化区间里。
func _place_segment(label: Label, bar_size: Vector2, a: float, b: float,
		y: float, h: float, font_size: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(bar_size.x * a, y)
	label.size = Vector2(bar_size.x * (b - a), h)


func _layout_bottom_bar(k: float) -> void:
	var bar_size: Vector2 = BOTTOM_SIZE * k
	var margin_right: float = 10.0 * k
	var margin_bottom: float = 10.0 * k
	_bottom_bar.size = bar_size
	_bottom_bar.position = Vector2(size.x - bar_size.x - margin_right,
			size.y - bar_size.y - margin_bottom)
	_plate.size = bar_size

	var items: Array[Button] = _bottom_buttons()
	var item_w: float = bar_size.x * 0.748 / float(maxi(items.size(), 1))
	var badge_h: float = bar_size.y * 0.36
	var font_size: int = maxi(10, int(round(30.0 * k)))
	# 内容整体往上抬一点，避免键帽/文字压到胶囊下边框
	var lift: float = bar_size.y * 0.07

	for i in items.size():
		var button: Button = items[i]
		button.position = Vector2(bar_size.x * 0.052 + item_w * i, 0.0)
		button.size = Vector2(item_w, bar_size.y)

		var key: TextureRect = button.get_node("Key")
		var label: Label = button.get_node("Label")
		var ratio: float = 1.0
		if key.texture != null and key.texture.get_height() > 0:
			ratio = float(key.texture.get_width()) / float(key.texture.get_height())
		var badge_w: float = badge_h * ratio
		var key_x: float = item_w * 0.06
		key.size = Vector2(badge_w, badge_h)
		key.position = Vector2(key_x, (bar_size.y - badge_h) * 0.5 - lift)

		label.add_theme_font_size_override("font_size", font_size)
		label.position = Vector2(key_x + badge_w + item_w * 0.06, -lift)
		label.size = Vector2(button.size.x - label.position.x, bar_size.y)




func _style_bottom_buttons() -> void:
	for button: Button in _bottom_buttons():
		button.add_theme_stylebox_override("normal", _chip_style(Color(1, 1, 1, 0.0)))
		button.add_theme_stylebox_override("hover", _chip_style(Color(1, 1, 1, 0.10)))
		button.add_theme_stylebox_override("pressed", _chip_style(Color(1, 1, 1, 0.20)))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 底部栏里现有的按钮（按场景树顺序），删掉某个按钮不需要改代码。
func _bottom_buttons() -> Array[Button]:
	var items: Array[Button] = []
	for child in _bottom_bar.get_children():
		if child is Button:
			items.append(child)
	return items


func _chip_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(16)
	return style


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

func _on_level_loaded(index: int, total: int) -> void:
	_level_label.text = "关卡 %d / %d" % [index + 1, total]
	_complete_label.visible = false

	# 接上新关卡的棋盘信号（每关棋盘是新实例，所以要重新连）
	var board: GridBoard = _container.get_board()
	if board != null:
		if not board.move_committed.is_connected(_on_board_move):
			board.move_committed.connect(_on_board_move)
		if not board.goal_state_changed.is_connected(_on_goal_state_changed):
			board.goal_state_changed.connect(_on_goal_state_changed)

	_tutorial_on_level_loaded(index)


func _on_stats_changed(stats: Dictionary) -> void:
	_moves_label.text = "步数 %d" % int(stats.get("moves", 0))
	_pushes_label.text = "推动 %d" % int(stats.get("pushes", 0))


func _on_level_completed(index: int, _stats: Dictionary) -> void:
	# 通关时收起引导提示；如果第一关是"一推就过"，引导也直接推进到下一步
	if _tutorial_stage < 4:
		_set_tutorial_stage(4)
		_tutorial_active = false
	if _hint != null:
		_hint.hide_hint()
	_tutorial_active = false
	_set_goals_highlight(false)

	# 只有最后一关才弹窗；其它关卡只负责自动进入下一关
	var is_last: bool = index >= _container.get_level_count() - 1
	if not is_last:
		_popup.visible = false
		_advance_with_fade()
		return
	var manager: GameManager = _container.get_manager()
	var message: String = "齿轮好好，我快找回自己了"
	if manager != null and manager.complete_message.strip_edges() != "":
		message = manager.complete_message
	_popup_title.text = "全部通关！"
	_popup_message.text = message
	_popup.visible = true
	_popup.modulate.a = 0.0
	create_tween().tween_property(_popup, "modulate:a", 1.0, 0.25)


func _on_all_completed() -> void:
	# 最后一关：弹窗停留一会儿再自动收起（点 X 可以提前关闭）
	_complete_label.visible = false
	await get_tree().create_timer(maxf(_container.advance_delay, 4.0)).timeout
	if is_instance_valid(_popup):
		_popup.visible = false
