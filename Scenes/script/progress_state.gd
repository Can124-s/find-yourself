extends Node
## 关卡进度（自动加载单例，名字 `GameProgress`）。
##
## 记两件事：
## 1. **已经通关了几关**（0 ~ 10）—— "继续游戏"从 `cleared` 这一关接着玩；
## 2. **新手引导进行到第几步**（0 ~ 4）以及"障碍块提示是否看过"——
##    引导只在第一次玩的时候出现，看过就不再打扰。

signal changed

const CONFIG_PATH := "user://progress.cfg"

## 已通关的关卡数量（0 表示还没通关过任何一关）。
var cleared: int = 0

## 新手引导进度：0 未开始 / 1 已会移动 / 2 已会推箱 / 3 已会撤销 / 4 全部完成。
## 会写进存档：教过一次就不再打扰；想重看用设置里的「重看新手引导」。
var tutorial_stage: int = 0

## 是否已经看过"障碍块挡路"的提示。
var obstacle_hint_shown: bool = false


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


## 记录新手引导进度（只增不减）。
func set_tutorial_stage(stage: int) -> void:
	var next: int = clampi(stage, 0, 4)
	if next <= tutorial_stage:
		return
	tutorial_stage = next
	save_progress.call_deferred()


## 标记"障碍块提示已看过"。
func mark_obstacle_hint_shown() -> void:
	if obstacle_hint_shown:
		return
	obstacle_hint_shown = true
	save_progress.call_deferred()


## 把新手引导重置为"没看过"：下次进入关卡会重新播放。
func reset_tutorial() -> void:
	tutorial_stage = 0
	obstacle_hint_shown = false
	save_progress.call_deferred()
	changed.emit()


## 清空进度（以后做"重新开始"可以用）。
func reset_progress() -> void:
	cleared = 0
	tutorial_stage = 0
	obstacle_hint_shown = false
	save_progress()
	changed.emit()


func save_progress() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "cleared", cleared)
	config.set_value("tutorial", "stage", tutorial_stage)
	config.set_value("tutorial", "obstacle_hint", obstacle_hint_shown)
	config.save(CONFIG_PATH)


func load_progress() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	cleared = maxi(0, int(config.get_value("progress", "cleared", 0)))
	tutorial_stage = clampi(int(config.get_value("tutorial", "stage", 0)), 0, 4)
	obstacle_hint_shown = bool(config.get_value("tutorial", "obstacle_hint", false))
