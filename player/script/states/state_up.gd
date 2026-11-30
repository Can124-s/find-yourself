extends GridPlayerState
## 朝上状态（按 ↑ / W）。
##
## 这里只声明“本状态是什么”，具体逻辑全部在 [GridPlayerState] 基类里。
## 想单独调整朝上的手感（例如朝上走得更快、用另一套动画），
## 直接在本节点或本脚本里改，不会影响其他方向。
##
## 动画对应关系：
## - idle_up   → 精灵图第 5 帧（背面，没有眼睛）
## - walk_up   → 第 5 帧 + 每格一次小跳


func _init() -> void:
	direction = Direction.UP
	idle_animation = &"idle_up"
	walk_animation = &"walk_up"
	push_animation = &"push_up"
