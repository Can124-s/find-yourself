extends GridPlayerState
## 朝下状态（按 ↓ / S）。
##
## 这里只声明“本状态是什么”，具体逻辑全部在 [GridPlayerState] 基类里。
##
## 动画对应关系：
## - idle_down → 精灵图第 0 帧，并在 1.4 秒处眨眼（第 1 帧）
## - walk_down → 第 0 帧 + 每格一次小跳


func _init() -> void:
	direction = Direction.DOWN
	idle_animation = &"idle_down"
	walk_animation = &"walk_down"
	push_animation = &"push_down"
