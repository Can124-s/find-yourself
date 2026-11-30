extends GridPlayerState
## 朝右状态（按 → / D）。
##
## 这里只声明“本状态是什么”，具体逻辑全部在 [GridPlayerState] 基类里。
##
## 动画对应关系：
## - idle_right → 精灵图第 4 帧（双眼偏右）
## - walk_right → 第 4 帧 + 每格一次小跳


func _init() -> void:
	direction = Direction.RIGHT
	idle_animation = &"idle_right"
	walk_animation = &"walk_right"
	push_animation = &"push_right"
