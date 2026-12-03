class_name GridGoal
extends Node2D
## 目标点：一个[b]完全独立[/b]的对象（不是箱子的属性）。
##
## 只负责"我是不是被占了"以及把自己的标记画出来；
## 谁占了我由 [GridBoard] 每次落格后统一刷新，目标点自己不去查箱子。
##
## 视觉用代码绘制（不需要美术资源）：未占用是虚线圆环，占用后变成实心圆 + 脉冲放大。
## 颜色、半径、线宽、放大倍数都在检查器里可调。

signal occupied_changed(is_occupied: bool)

@export_group("外观 Visual")
## 标记半径占格子的比例。
@export_range(0.05, 0.5, 0.01) var marker_radius_ratio: float = 0.28
## 圆环线宽（像素）。
@export_range(1.0, 10.0, 0.5) var ring_width: float = 3.5
## 未占用时的颜色（半透明，别抢箱子视线）。
@export var inactive_color: Color = Color(0.16, 0.42, 0.38, 0.55)
## 已占用时的颜色。
@export var active_color: Color = Color(0.25, 0.75, 0.55, 1.0)
## 占用时整体放大的倍数。
@export_range(1.0, 1.6, 0.01) var occupied_scale: float = 1.18
## 状态变化时的脉冲时长（秒），0 表示不做动画。
@export_range(0.0, 0.5, 0.01, "suffix:s") var pulse_duration: float = 0.18

## 当前逻辑格（由 Board 写入）。
var cell: Vector2i = Vector2i.ZERO
## 是否被箱子占用（由 Board 刷新）。
var is_occupied: bool = false

## 单格像素尺寸（由 Board 写入，用于计算绘制半径）。
var _cell_size: float = 64.0
## 脉冲动画。
var _pulse_tween: Tween = null
## 目标指引的呼吸动画（新手引导用）。
var _highlight_tween: Tween = null
## 当前是否在"指引高亮"状态。
var _highlighting: bool = false


## 由 Board 在初始化时调用：写入格子、世界坐标与格子尺寸。
func setup(new_cell: Vector2i, world_position: Vector2, cell_size: float) -> void:
	cell = new_cell
	global_position = world_position
	_cell_size = maxf(cell_size, 1.0)
	queue_redraw()


## 设置占用状态（由 Board 调用）。
func set_occupied(value: bool, animated: bool = true) -> void:
	if is_occupied == value:
		return
	is_occupied = value
	if value and _highlighting:
		set_highlight(false)      # 被占用了就不用再指引了
	queue_redraw()
	if animated:
		_play_pulse()
	occupied_changed.emit(value)


## 目标指引：让还没被占用的目标点"呼吸"闪烁，告诉玩家"往这里推"。
## 由 GameEditor 的新手引导控制开启/关闭，不影响箱子落上去时的脉冲。
func set_highlight(enabled: bool) -> void:
	if _highlighting == enabled:
		return
	_highlighting = enabled
	if _highlight_tween != null and _highlight_tween.is_valid():
		_highlight_tween.kill()
	_highlight_tween = null
	scale = Vector2.ONE
	modulate = Color(1, 1, 1, 1)
	if not enabled:
		return
	_highlight_tween = create_tween().set_loops()
	_highlight_tween.tween_property(self, "scale", Vector2.ONE * 1.12, 0.6).set_trans(Tween.TRANS_SINE)
	_highlight_tween.parallel().tween_property(self, "modulate:a", 0.55, 0.6)
	_highlight_tween.tween_property(self, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	_highlight_tween.parallel().tween_property(self, "modulate:a", 1.0, 0.6)


## 当前是否正在被指引高亮。
func is_highlighting() -> bool:
	return _highlighting


func _draw() -> void:
	var radius: float = _cell_size * marker_radius_ratio
	if is_occupied:
		# 已占用：淡色底 + 实心圆环 + 中心点
		draw_circle(Vector2.ZERO, radius * 0.92, Color(active_color, active_color.a * 0.28))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, active_color, ring_width, true)
		draw_circle(Vector2.ZERO, radius * 0.30, active_color)
		return
	# 未占用：8 段虚线圆环
	var segments: int = 8
	for i in segments:
		var start_angle: float = TAU * (float(i) / float(segments)) + 0.14
		var end_angle: float = TAU * (float(i + 1) / float(segments)) - 0.14
		draw_arc(Vector2.ZERO, radius, start_angle, end_angle, 10, inactive_color, ring_width, true)


func _play_pulse() -> void:
	if pulse_duration <= 0.0:
		return
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	var peak: float = occupied_scale if is_occupied else 0.92
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(self, "scale", Vector2.ONE * peak, pulse_duration * 0.5)
	_pulse_tween.tween_property(self, "scale", Vector2.ONE, pulse_duration * 0.5)
