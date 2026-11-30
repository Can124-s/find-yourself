class_name GridBox
extends CharacterBody2D
## 箱子对象：只负责[b]自身状态与外观[/b]，不判断"能不能推"。
##
## [b]状态[/b]：[member cell]（逻辑格，唯一真相）、[member is_moving]、[member is_on_goal]、
## [member box_id]（唯一标识）。
## [b]边界[/b]：能不能推由 [GridBoard] 判定；箱子位置由 [GridBoard] 统一摆放与驱动，
## 箱子自己绝不查询别的箱子、也绝不修改玩家。
##
## [b]为什么 board 是动态类型[/b]：GridBoard 与本类互相引用，静态类型会触发
## GDScript 循环引用报错，因此这里保留动态类型（用途只有 `board.cell_to_world()`）。

signal cell_changed(cell: Vector2i)
signal on_goal_changed(is_on_goal: bool)

@export_group("标识 Identity")
## 唯一标识。留空则自动使用节点名（Box / Box2 …）。
@export var box_id: StringName = &""

@export_group("外观 Visual")
## 位于目标点上时使用的贴图。
@export var goal_texture: Texture2D = preload("res://assets/img/box_done.png")
## 位于目标点上时精灵放大的倍数（1.0 表示不放大）。
@export_range(1.0, 1.5, 0.01) var on_goal_scale: float = 1.12
## 进入/离开目标点时"弹一下"的时长（秒），0 表示不弹。
@export_range(0.0, 0.6, 0.01, "suffix:s") var pop_duration: float = 0.16

@export_group("调试 Debug")
## 打开后打印落格信息。
@export var debug_log: bool = false

## 当前逻辑格（整数，角色/箱子位置的唯一真相）。
var cell: Vector2i = Vector2i.ZERO
## 是否正在播放移动动画（动画期间 Board 会拒绝新的移动）。
var is_moving: bool = false
## 当前是否站在目标点上（由 Board 每次落格后刷新）。
var is_on_goal: bool = false

## 所属网格板（类型为 GridBoard，见文件头的循环引用说明）。
var board: Variant = null

## 显示用精灵。
var sprite: Sprite2D = null

## 普通状态贴图（启动时从 Sprite2D 记录）。
var _base_texture: Texture2D = null
## 精灵的基础缩放（从场景里记录的，弹跳动画以它为基准，避免弹完把箱子改回原大小）。
var _base_scale: Vector2 = Vector2.ONE
## 目标点弹跳动画。
var _pop_tween: Tween = null


func _ready() -> void:
	sprite = get_node_or_null(^"Sprite2D") as Sprite2D
	if sprite == null:
		push_warning("[GridBox] 没有找到 Sprite2D 子节点，箱子将不可见。")
		return
	_base_texture = sprite.texture
	_base_scale = sprite.scale
	if goal_texture == null:
		goal_texture = _base_texture
	_apply_texture()


## 唯一标识（没有手动填写时用节点名）。
func get_box_id() -> StringName:
	return box_id if box_id != &"" else StringName(name)


## 直接把箱子放到某一格（初始化 / 撤销 / 重做 / 重置用，不播动画）。
func place_at(new_cell: Vector2i, world_position: Vector2) -> void:
	cell = new_cell
	global_position = world_position
	if debug_log:
		print("[GridBox] %s 落格 %s" % [get_box_id(), cell])
	cell_changed.emit(cell)


## 由 Board 在移动开始时调用：锁住箱子，防止重复播放/重复落格。
func begin_visual_step(direction: Vector2i) -> bool:
	if is_moving:
		return false
	is_moving = true
	if debug_log:
		print("[GridBox] %s 开始移动 %s" % [get_box_id(), direction])
	return true


## 由 Board 在动画结束时调用：提交逻辑格并吸附到格心。
func finish_visual_step(new_cell: Vector2i, world_position: Vector2) -> void:
	is_moving = false
	place_at(new_cell, world_position)


## 移动被打断（重置关卡 / 场景切换）时调用。
func cancel_step(world_position: Vector2) -> void:
	is_moving = false
	global_position = world_position


## 设置"是否在目标点上"。会切换贴图并播一次弹跳。
func set_on_goal(value: bool, animated: bool = true) -> void:
	if is_on_goal == value:
		return
	is_on_goal = value
	_apply_texture()
	if animated:
		_play_pop()
	else:
		# 撤销 / 重做 / 重置 / 关卡初始化时不做动画，但缩放必须复位，
		# 否则会停留在上一次"弹到 1.12 倍"的大小上。
		_reset_scale()
	on_goal_changed.emit(value)


## 把精灵缩放恢复到"当前状态应有的基础大小"。
func _reset_scale() -> void:
	if sprite == null:
		return
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	var base: Vector2 = _base_scale if _base_scale != Vector2.ZERO else sprite.scale
	sprite.scale = base * (on_goal_scale if is_on_goal else 1.0)


func _apply_texture() -> void:
	if sprite == null:
		return
	sprite.texture = goal_texture if is_on_goal else _base_texture


func _play_pop() -> void:
	if sprite == null or pop_duration <= 0.0:
		return
	if _pop_tween != null and _pop_tween.is_valid():
		_pop_tween.kill()
	var base: Vector2 = _base_scale if _base_scale != Vector2.ZERO else sprite.scale
	var target_scale: float = on_goal_scale if is_on_goal else 1.0
	_pop_tween = create_tween()
	_pop_tween.set_trans(Tween.TRANS_BACK)
	_pop_tween.set_ease(Tween.EASE_OUT)
	_pop_tween.tween_property(sprite, "scale", base * target_scale, maxf(pop_duration, 0.01))
