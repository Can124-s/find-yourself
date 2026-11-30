extends GridPlayerState
## 朝左状态（按 ← / A）。
##
## 这里只声明“本状态是什么”，具体逻辑全部在 [GridPlayerState] 基类里。
##
## 动画对应关系：
## - idle_left → 精灵图第 3 帧（双眼偏左）
## - walk_left → 第 3 帧 + 每格一次小跳


func _init() -> void:
	direction = Direction.LEFT
	idle_animation = &"idle_left"
	walk_animation = &"walk_left"
	push_animation = &"push_left"
