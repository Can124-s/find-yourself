extends Node2D
## 关卡容器：管理"当前关卡实例"与关卡列表，并负责**通关后自动进入下一关**。
##
## 关卡本身都是独立场景（`Scenes/levels/Level_001.tscn` …），
## 这个容器只做三件事：实例化关、把信号转发给 UI、推进关卡进度。
## 关卡里的 GameManager 的 next_level 会在装载时清空，避免它自己去换整个场景。

## 一关装载完成。
signal level_loaded(index: int, total: int)
## 当前关通关（参数：关卡下标、统计）。
signal level_completed(index: int, stats: Dictionary)
## 统计变化（步数 / 推动次数）。
signal stats_changed(stats: Dictionary)
## 最后一关也通关了。
signal all_completed()

## 关卡列表，按顺序排列（在检查器里按顺序拖进来即可）。
@export var levels: Array[PackedScene] = []
## 通关后是否自动进入下一关。
@export var auto_advance: bool = true
## 通关后等待多少秒再切下一关。
@export_range(0.0, 3.0, 0.05, "suffix:s") var advance_delay: float = 1.2

## 预建好的下一关（避免切关时现场实例化造成卡顿）。
var _prefetched_index: int = -1
var _prefetched_level: Node = null

## 是否已经推进过（防止"点 X 跳过"和计时器重复触发）。
var _advanced := false

## 当前关卡下标（-1 表示还没装载）。
var current_index: int = -1
## 当前关卡实例。
var current_level: Node = null


## 装载第 [param index] 关（0 起算）。
func start_level(index: int) -> void:
	if levels.is_empty():
		push_error("[LevelContainer] 关卡列表是空的，请在检查器里把关卡场景拖进 Levels。")
		return
	current_index = clampi(index, 0, levels.size() - 1)
	_advanced = false
	_clear_level()

	# 优先用后台预建好的关卡；没有才现场建
	var t0: int = Time.get_ticks_usec()
	if _prefetched_index == current_index and is_instance_valid(_prefetched_level):
		current_level = _prefetched_level
		print("[PERF] 用预建关卡 (0 ms)")
	elif levels[current_index] != null:
		current_level = levels[current_index].instantiate()
		print("[PERF] 现场实例化关卡 %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	else:
		push_error("[LevelContainer] 第 %d 关的场景是空的。" % (current_index + 1))
		return
	_prefetched_index = -1
	_prefetched_level = null
	var t1: int = Time.get_ticks_usec()
	add_child(current_level)
	print("[PERF] add_child %.1f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))

	var manager: GameManager = get_manager()
	if manager != null:
		manager.next_level = null          # 进度由容器负责，别让它切整个场景
		manager.level_completed.connect(_on_level_completed)
		manager.stats_changed.connect(_on_stats_changed)
	level_loaded.emit(current_index, levels.size())
	_prefetch_next()


## 在后台把"下一关"先实例化好（不挂到场景树），这样通关切关时几乎是瞬切。
func _prefetch_next() -> void:
	var next: int = current_index + 1
	if next >= levels.size() or levels[next] == null:
		return
	if _prefetched_index == next and is_instance_valid(_prefetched_level):
		return
	# 等半秒再建，避开进关第一帧
	await get_tree().create_timer(0.5).timeout
	if current_index != next - 1:
		return                      # 期间又切关了，放弃
	if _prefetched_index == next and is_instance_valid(_prefetched_level):
		return
	var t0: int = Time.get_ticks_usec()
	_prefetched_level = levels[next].instantiate()
	_prefetched_index = next
	print("[PERF] 预建下一关实例化 %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))


## 关卡总数。
func get_level_count() -> int:
	return levels.size()


## 当前是否是最后一关。
func is_last_level() -> bool:
	return current_index >= levels.size() - 1


## 当前关卡的网格板。
func get_board() -> GridBoard:
	if current_level == null:
		return null
	return current_level.get_node_or_null("GridBoard") as GridBoard


## 当前关卡的游戏管理器。
func get_manager() -> GameManager:
	if current_level == null:
		return null
	return current_level.get_node_or_null("GameManager") as GameManager


## 当前关卡的玩家。
func get_player() -> GridPlayer:
	if current_level == null:
		return null
	return current_level.get_node_or_null("Player") as GridPlayer


## 交给 UI 用的：撤销 / 重做 / 重开。
func undo() -> void:
	var board: GridBoard = get_board()
	if board != null:
		board.undo()


func redo() -> void:
	var board: GridBoard = get_board()
	if board != null:
		board.redo()


func restart() -> void:
	var board: GridBoard = get_board()
	if board != null:
		board.reset_level()


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

func _clear_level() -> void:
	if is_instance_valid(current_level):
		current_level.queue_free()
	current_level = null


func _on_stats_changed(stats: Dictionary) -> void:
	stats_changed.emit(stats)


func _on_level_completed(stats: Dictionary) -> void:
	GameProgress.record_cleared(current_index)
	level_completed.emit(current_index, stats)
	if not auto_advance:
		return
	await get_tree().create_timer(maxf(advance_delay, 0.0)).timeout
	if _advanced:      # 玩家已经点过"跳过"
		return
	# 等待期间玩家可能撤销回未通关状态；切关前再确认一次
	var board: GridBoard = get_board()
	if board == null or not board.is_solved():
		return
	_advanced = true
	if is_last_level():
		all_completed.emit()
	else:
		start_level(current_index + 1)


## 不等计时器，立刻进入下一关（弹窗上点 X 提前跳过时用）。
func skip_delay() -> void:
	if _advanced:
		return
	_advanced = true
	if is_last_level():
		all_completed.emit()
	else:
		start_level(current_index + 1)
