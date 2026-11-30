class_name MoveRecord
extends RefCounted
## 一次[b]成功执行[/b]的移动记录，是撤销/重做的最小单元（不可变）。
##
## 只记录"发生了什么"，不包含任何判定或动画逻辑；被墙挡住的尝试不会生成记录，
## 所以撤销栈里永远只有真实发生过的移动。

## 移动前玩家所在格。
var player_from: Vector2i
## 移动后玩家所在格。
var player_to: Vector2i
## 被推动的箱子（没推箱子时为 null）。
var box: GridBox = null
## 箱子移动前所在格（没推箱子时无意义）。
var box_from: Vector2i = Vector2i.ZERO
## 箱子移动后所在格（没推箱子时无意义）。
var box_to: Vector2i = Vector2i.ZERO
## 本次移动是否推动了箱子。
var pushed: bool = false


func _init(
	p_player_from: Vector2i,
	p_player_to: Vector2i,
	p_box: GridBox,
	p_box_from: Vector2i,
	p_box_to: Vector2i
) -> void:
	player_from = p_player_from
	player_to = p_player_to
	box = p_box
	box_from = p_box_from
	box_to = p_box_to
	pushed = p_box != null


## 是否是一次"真实有效"的推动（箱子可能已经被释放）。
func is_push() -> bool:
	return pushed and is_instance_valid(box)


func _to_string() -> String:
	if pushed:
		return "Move[玩家 %s→%s, 推箱 %s→%s]" % [player_from, player_to, box_from, box_to]
	return "Move[玩家 %s→%s, 走路]" % [player_from, player_to]
