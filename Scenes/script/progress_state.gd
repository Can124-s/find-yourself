extends Node
## 关卡进度（自动加载单例，名字 `GameProgress`）。
##
## 只记一件事：**已经通关了几关**（0 ~ 10）。
## "继续游戏"就从 `cleared` 这一关接着玩；还没通关过任何一关时，继续按钮是灰的。

signal changed

const CONFIG_PATH := "user://progress.cfg"

## 已通关的关卡数量（0 表示还没通关过任何一关）。
var cleared: int = 0


func _ready() -> void:
	load_progress()


## 是否有可继续的进度。
func has_progress() -> bool:
	return cleared > 0


## "继续游戏"应该从哪一关开始（0 起算；超出范围由 LevelContainer 自动夹取）。
func continue_index() -> int:
	return maxi(cleared, 0)


## 记录"第 [param level_index] 关通关了"（0 起算），只在刷新纪录时保存。
func record_cleared(level_index: int) -> void:
	var next: int = level_index + 1
	if next <= cleared:
		return
	cleared = next
	save_progress.call_deferred()      # 写盘挪到下一帧，避免卡一下
	changed.emit()


## 清空进度（以后做"重新开始"可以用）。
func reset_progress() -> void:
	cleared = 0
	save_progress()
	changed.emit()


func save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "cleared", cleared)
	config.save(CONFIG_PATH)


func load_progress() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	cleared = maxi(0, int(config.get_value("progress", "cleared", 0)))
