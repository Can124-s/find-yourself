class_name GameManager
extends Node
## 游戏状态管理：撤销/重做/重开输入、步数统计、关卡完成检测。
##
## [b]职责[/b]：只读 Board 发出的信号，维护"当前是进行中还是已通关"，并把统计广播出去。
## [b]明确不做[/b]：不移动任何节点、不判断能不能推（那是 GridBoard 的事）。
##
## [b]不做 UI[/b]：通关时发 [signal level_completed] 并打印日志，接 UI 时连这个信号即可。

## 关卡完成（此刻刚从不完整变成完整）。
signal level_completed(stats: Dictionary)
## 关卡状态变化（State.PLAYING / State.COMPLETED）。
signal state_changed(new_state: int)
## 统计变化（步数、推动次数、目标点占用）。每次移动/撤销/重做/重置都会发。
signal stats_changed(stats: Dictionary)

## 关卡状态。
enum State { PLAYING, COMPLETED }

@export_group("引用 References")
## 关卡网格板。留空则自动寻找同级的 GridBoard。
@export var board: GridBoard

@export_group("输入 Input")
## 是否接管撤销/重做/重开的按键。关掉后本节点不读任何输入。
@export var handle_input: bool = true
## 撤销动作名（项目设置 → 输入映射）。
@export var undo_action: StringName = &"undo"
## 重做动作名。
@export var redo_action: StringName = &"redo"
## 重开本关的动作名（沿用已有映射）。
@export var restart_action: StringName = &"restart"

@export_group("过关提示 Complete")
## 弹窗里标题下面那句话；留空就用默认的"干得漂亮！"。
@export var complete_message: String = ""

@export_group("关卡流程 Flow")
## 通关后自动进入的下一关。留空表示停在当前关（最后一关就这样）。
## 在检查器里把下一个关卡场景拖进来即可。
@export var next_level: PackedScene
## 通关后等待多少秒再切到下一关（留一点时间看结算/动画）。
@export_range(0.0, 3.0, 0.05, "suffix:s") var next_level_delay: float = 0.9

@export_group("调试 Debug")
## 打开后打印步数与通关信息。
@export var debug_log: bool = true

## 当前关卡状态。
var state: int = State.PLAYING
## 已走步数。
var moves: int = 0
## 推动箱子的次数。
var pushes: int = 0


func _ready() -> void:
	if board == null:
		for sibling in get_parent().get_children():
			if sibling is GridBoard:
				board = sibling
				break
	if board == null:
		push_error("[GameManager] 找不到 GridBoard，撤销/重做/通关检测都不会工作。")
		return

	board.move_committed.connect(_on_move_committed)
	board.undo_performed.connect(_on_undo_performed)
	board.redo_performed.connect(_on_redo_performed)
	board.level_reset.connect(_on_level_reset)
	board.goal_state_changed.connect(_on_goal_state_changed)
	_emit_stats()


func _unhandled_input(event: InputEvent) -> void:
	if not handle_input or board == null:
		return
	if restart_action != &"" and event.is_action_pressed(restart_action):
		board.reset_level()
		return
	if undo_action != &"" and event.is_action_pressed(undo_action):
		board.undo()
		return
	if redo_action != &"" and event.is_action_pressed(redo_action):
		board.redo()


## 当前统计（给 UI 用）。
func get_stats() -> Dictionary:
	var stats: Dictionary = board.get_stats() if board != null else {}
	stats["moves"] = moves
	stats["pushes"] = pushes
	stats["solved"] = board != null and board.is_solved()
	stats["state"] = state
	return stats


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

func _on_move_committed(record: MoveRecord) -> void:
	moves += 1
	if record.pushed:
		pushes += 1
	_refresh_state()


func _on_undo_performed(record: MoveRecord) -> void:
	moves = maxi(0, moves - 1)
	if record.pushed:
		pushes = maxi(0, pushes - 1)
	_refresh_state()


func _on_redo_performed(record: MoveRecord) -> void:
	moves += 1
	if record.pushed:
		pushes += 1
	_refresh_state()


func _on_level_reset() -> void:
	moves = 0
	pushes = 0
	_refresh_state()


func _on_goal_state_changed(_goal: GridGoal, _occupied: bool) -> void:
	_emit_stats()


func _refresh_state() -> void:
	_emit_stats()
	var solved: bool = board != null and board.is_solved()
	if solved and state != State.COMPLETED:
		state = State.COMPLETED
		state_changed.emit(state)
		if debug_log:
			print("[GameManager] 关卡完成！步数 %d，推动 %d" % [moves, pushes])
		level_completed.emit(get_stats())
		_advance_to_next_level()
	elif not solved and state == State.COMPLETED:
		state = State.PLAYING
		state_changed.emit(state)


## 通关后按设置切到下一关（没配置 next_level 就停在当前关）。
func _advance_to_next_level() -> void:
	if next_level == null or not is_inside_tree():
		return
	await get_tree().create_timer(maxf(next_level_delay, 0.0)).timeout
	# 等待期间玩家可能又撤销回未通关状态，这里再确认一次
	if state == State.COMPLETED and board != null and board.is_solved():
		get_tree().change_scene_to_packed(next_level)


func _emit_stats() -> void:
	stats_changed.emit(get_stats())
