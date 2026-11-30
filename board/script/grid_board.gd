class_name GridBoard
extends Node2D
## 网格权威（Grid Manager）：整个关卡里"谁能站在哪一格"的唯一裁判。
##
## [b]职责[/b]
## - 维护占用表（箱子 → 格子）、目标点列表、玩家引用；
## - 判定移动：虚空 / 墙 / 箱子 / 推箱（见 request_player_move）；
## - 用[b]同一个 Tween[/b] 同步驱动玩家与箱子的移动动画（时长完全一致，同时开始同时结束）；
## - 结束时按"箱子先落格 → 玩家后落格"的原子顺序提交，并刷新目标点；
## - 维护撤销 / 重做栈，提供关卡重置。
##
## [b]明确不做[/b]：不读输入（GameManager 读）、不播玩家动画（状态节点负责）、不做通关 UI。
##
## [b]自动装配[/b]：启动时在自己所在的场景里自动寻找 TileMapLayer / GridPlayer /
## 所有 GridBox 与 GridGoal，所以往关卡里拖箱子、拖目标点就会自动生效，不需要手工连线。

## 一次移动开始（玩家与箱子已经开始插值）时发出。
signal move_started(record: MoveRecord)
## 一次移动完全提交（格子已更新、目标点已刷新、已记入撤销栈）后发出。
signal move_committed(record: MoveRecord)
## 一次移动被拒绝时发出（reason 见 BlockReason）。
signal move_blocked(direction: Vector2i, reason: int)
## 撤销完成。
signal undo_performed(record: MoveRecord)
## 重做完成。
signal redo_performed(record: MoveRecord)
## 某个目标点的占用状态发生变化。
signal goal_state_changed(goal: GridGoal, occupied: bool)
## 关卡被重置。
signal level_reset()

## 移动结果（Board.last_outcome 会记录最近一次）。
enum MoveOutcome { BLOCKED, WALK, PUSH }
## 移动被拒绝的原因（调试/音效/提示用）。
enum BlockReason { NONE, NOT_CARDINAL, BUSY, VOID, WALL, BOX_BLOCKED, OUTSIDE_PLAYFIELD }

@export_group("网格 Grid")
## 作为网格依据的地图图层。留空则自动寻找场景里的第一个 TileMapLayer。
@export var tile_map: TileMapLayer
## 玩家。留空则自动寻找场景里的 GridPlayer。
@export var player: GridPlayer

@export_group("棋盘范围 Playfield")
## 是否限制"可走区域"（推荐开启）。开启后区域外的格子一律不可走、不可推，
## 角色和箱子就永远不会跑到棋盘边框上（你的棋盘图边框是半格，正好会吃掉最外圈）。
@export var limit_to_playfield: bool = true
## 可走区域（格子坐标，X/Y 是左上角格，W/H 是格数）。
## 当前关卡对应棋盘边框内的 9×5 格：左上角 (5,3)，宽 9，高 5。
@export var playfield_rect: Rect2i = Rect2i(5, 3, 9, 5)

@export_group("阻挡 Blocking")
## 哪些物理层的物体会被当成"墙"。箱子请放在其它层（默认 Layer 2），避免误判。
@export_flags_2d_physics var wall_collision_mask: int = 1
## 墙体检测的圆形半径（占格子边长的比例），推荐 0.35 ~ 0.45。
@export_range(0.1, 0.5, 0.01) var wall_check_radius_ratio: float = 0.42
## 没有 Tile 的格子是否视为不可通行（虚空）。关卡边界靠它兜底。
@export var block_cells_without_tile: bool = true

@export_group("历史 History")
## 是否允许撤销/重做。
@export var undo_enabled: bool = true
## 撤销栈最大长度，超出后丢弃最旧的记录。
@export_range(1, 1000, 1) var max_history: int = 200

@export_group("调试 Debug")
## 打开后打印每一步的判定与落格信息。
@export var debug_log: bool = false

## 最近一次移动的结果（MoveOutcome）。
var last_outcome: int = MoveOutcome.BLOCKED

## 所有箱子（按注册顺序）。
var _boxes: Array[GridBox] = []
## 所有目标点。
var _goals: Array[GridGoal] = []
## 占用表：格子 → 箱子（O(1) 查询）。
var _box_by_cell: Dictionary = {}
## 撤销栈。
var _undo_stack: Array[MoveRecord] = []
## 重做栈。
var _redo_stack: Array[MoveRecord] = []
## 是否正在播放移动动画。
var _is_moving: bool = false
## 当前移动的 Tween。
var _move_tween: Tween = null
## 箱子初始格（重置用）。
var _initial_cells: Dictionary = {}
## 玩家初始格（重置用）。
var _initial_player_cell: Vector2i = Vector2i.ZERO
## 单格像素尺寸。
var _cell_size_px: Vector2 = Vector2(64.0, 64.0)


func _ready() -> void:
	var level_root: Node = get_parent()
	if level_root == null:
		push_error("[GridBoard] 必须放在关卡场景的根节点下。")
		return

	var all_nodes: Array[Node] = []
	_collect_nodes(level_root, all_nodes)

	if tile_map == null:
		for node in all_nodes:
			if node is TileMapLayer:
				tile_map = node
				break
	if player == null:
		for node in all_nodes:
			if node is GridPlayer:
				player = node
				break
	for node in all_nodes:
		if node is GridBox:
			_boxes.append(node)
		elif node is GridGoal:
			_goals.append(node)

	_cell_size_px = _resolve_cell_size()

	if player == null:
		push_error("[GridBoard] 场景里没有 GridPlayer，玩家将无法移动。")
	else:
		# 在玩家的 _ready 之前注入 Board 与地图，保证两边用同一套格坐标换算。
		player.board = self
		if player.grid_tile_map == null and tile_map != null:
			# 玩家没手动配置地图时，由 Board 补上并让玩家重新吸附。
			player.setup_grid_layer(tile_map)
		_initial_player_cell = world_to_cell(player.global_position)

	for box in _boxes:
		box.board = self
		var box_cell: Vector2i = world_to_cell(box.global_position)
		if _box_by_cell.has(box_cell):
			push_warning("[GridBoard] 有两个箱子初始重叠在 %s，请把其中一个拖到别的格子。" % box_cell)
		box.place_at(box_cell, cell_to_world(box_cell))
		_box_by_cell[box_cell] = box
		_initial_cells[box] = box_cell

	for goal in _goals:
		var goal_cell: Vector2i = world_to_cell(goal.global_position)
		goal.setup(goal_cell, cell_to_world(goal_cell), _cell_size_px.x)

	var seen_ids: Dictionary = {}
	for box in _boxes:
		var id: StringName = box.get_box_id()
		if seen_ids.has(id):
			push_warning("[GridBoard] 箱子 ID 重复：%s（%s）。请给箱子改名或手动填写 Box Id。" % [id, box.name])
		seen_ids[id] = true
	if _goals.is_empty():
		push_warning("[GridBoard] 本关没有任何 GridGoal，永远不会判定通关。")
	if _boxes.size() < _goals.size():
		push_warning(
			"[GridBoard] 箱子数量（%d）少于目标点数量（%d），这关无法通关。"
			% [_boxes.size(), _goals.size()]
		)

	if limit_to_playfield:
		_warn_if_outside_playfield()

	refresh_goals(false)
	_log("初始化：%d 个箱子 / %d 个目标点 / 格子 %s" % [_boxes.size(), _goals.size(), _cell_size_px])


# ---------------------------------------------------------------------------
#  移动入口（Player 与 状态机 只会走这一条路）
# ---------------------------------------------------------------------------

## 请求玩家向 [param direction] 走一格；成功开始移动返回 [code]true[/code]。
## 这是整个工程里[b]唯一[/b]被允许发起移动的接口，判定顺序见文档 §3.1。
func request_player_move(direction: Vector2i) -> bool:
	if not is_cardinal(direction):
		_reject(direction, BlockReason.NOT_CARDINAL)
		return false
	if _is_moving or not is_instance_valid(player) or player.is_stepping():
		_reject(direction, BlockReason.BUSY)
		return false

	var from_cell: Vector2i = player.get_cell()
	var target_cell: Vector2i = from_cell + direction

	var target_block: int = _cell_block_reason(target_cell)
	if target_block != BlockReason.NONE:
		_reject(direction, target_block)
		return false

	var box: GridBox = get_box_at(target_cell)
	var box_target_cell: Vector2i = target_cell + direction
	if box != null:
		# 推箱：箱子前方必须是空地，且不能再有箱子（禁止连推）。
		if _cell_block_reason(box_target_cell) != BlockReason.NONE or get_box_at(box_target_cell) != null:
			_reject(direction, BlockReason.BOX_BLOCKED)
			return false

	_start_move(from_cell, target_cell, box, box_target_cell, direction)
	return true


## 这个方向"能不能动"（走路或推箱都算），用于状态的动画预判，不产生任何副作用。
func can_player_move(direction: Vector2i) -> bool:
	if not is_cardinal(direction) or not is_instance_valid(player):
		return false
	var target_cell: Vector2i = player.get_cell() + direction
	if _cell_block_reason(target_cell) != BlockReason.NONE:
		return false
	var box: GridBox = get_box_at(target_cell)
	if box == null:
		return true
	var box_target_cell: Vector2i = target_cell + direction
	return _cell_block_reason(box_target_cell) == BlockReason.NONE and get_box_at(box_target_cell) == null


## 是否正在播放移动动画。
func is_moving() -> bool:
	return _is_moving


# ---------------------------------------------------------------------------
#  查询接口
# ---------------------------------------------------------------------------

## 某格上的箱子（没有则返回 null）。
func get_box_at(cell: Vector2i) -> GridBox:
	return _box_by_cell.get(cell) as GridBox


## 格子 → 世界坐标（格子中心）。
func cell_to_world(cell: Vector2i) -> Vector2:
	if tile_map != null:
		return tile_map.to_global(tile_map.map_to_local(cell))
	return Vector2(cell) * _cell_size_px


## 世界坐标 → 格子。
func world_to_cell(world_position: Vector2) -> Vector2i:
	if tile_map != null:
		return tile_map.local_to_map(tile_map.to_local(world_position))
	return Vector2i((world_position / _cell_size_px).floor())


## 该格是否铺了 Tile。
func has_tile(cell: Vector2i) -> bool:
	return tile_map != null and tile_map.get_cell_source_id(cell) != -1


## 该格是否是墙/虚空（不考虑箱子）。
func is_blocked_cell(cell: Vector2i) -> bool:
	return _cell_block_reason(cell) != BlockReason.NONE


## 所有箱子（副本，可安全遍历）。
func get_boxes() -> Array[GridBox]:
	return _boxes.duplicate()


## 所有目标点（副本，可安全遍历）。
func get_goals() -> Array[GridGoal]:
	return _goals.duplicate()


## 已占用的目标点数量。
func count_occupied_goals() -> int:
	var count: int = 0
	for goal in _goals:
		if is_instance_valid(goal) and get_box_at(goal.cell) != null:
			count += 1
	return count


## 是否通关（目标点数量必须 > 0，且全部被占）。
func is_solved() -> bool:
	if _goals.is_empty():
		return false
	for goal in _goals:
		if not is_instance_valid(goal) or get_box_at(goal.cell) == null:
			return false
	return true


## 通关统计。
func get_stats() -> Dictionary:
	return {
		"goals": _goals.size(),
		"covered": count_occupied_goals(),
		"boxes": _boxes.size(),
		"undo_steps": _undo_stack.size(),
		"redo_steps": _redo_stack.size(),
	}


# ---------------------------------------------------------------------------
#  撤销 / 重做 / 重置
# ---------------------------------------------------------------------------

## 是否可以撤销。
func can_undo() -> bool:
	return undo_enabled and not _is_moving and not _undo_stack.is_empty()


## 是否可以重做。
func can_redo() -> bool:
	return undo_enabled and not _is_moving and not _redo_stack.is_empty()


## 撤销一步。动画期间/没有历史时返回 false。
func undo() -> bool:
	if not can_undo():
		return false
	var record: MoveRecord = _undo_stack.pop_back()
	_apply_record(record, true)
	_redo_stack.append(record)
	_log("撤销：%s" % record)
	undo_performed.emit(record)
	return true


## 重做一步。动画期间/没有可重做的记录时返回 false。
func redo() -> bool:
	if not can_redo():
		return false
	var record: MoveRecord = _redo_stack.pop_back()
	_apply_record(record, false)
	_undo_stack.append(record)
	_log("重做：%s" % record)
	redo_performed.emit(record)
	return true


## 重置关卡：所有箱子与玩家回到初始格，清空历史，目标点全部熄灭。
func reset_level() -> void:
	_abort_move()
	for box in _boxes:
		if is_instance_valid(box) and _initial_cells.has(box):
			_relocate_box(box, _initial_cells[box])
	if is_instance_valid(player):
		player.teleport_to_cell(_initial_player_cell)
	_undo_stack.clear()
	_redo_stack.clear()
	refresh_goals(false)
	_log("关卡已重置")
	level_reset.emit()


## 刷新所有目标点与箱子的"是否在目标点"状态。
func refresh_goals(animated: bool = true) -> void:
	for goal in _goals:
		if not is_instance_valid(goal):
			continue
		var occupied: bool = get_box_at(goal.cell) != null
		if goal.is_occupied != occupied:
			goal.set_occupied(occupied, animated)
			goal_state_changed.emit(goal, occupied)
	for box in _boxes:
		if not is_instance_valid(box):
			continue
		box.set_on_goal(_has_goal_at(box.cell), animated)


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

## 真正开始一次移动：同时启动玩家与箱子的插值（同一个 Tween，时长相同）。
func _start_move(
	from_cell: Vector2i,
	target_cell: Vector2i,
	box: GridBox,
	box_target_cell: Vector2i,
	direction: Vector2i
) -> void:
	var duration: float = player.get_step_duration()
	var record := MoveRecord.new(from_cell, target_cell, box, target_cell, box_target_cell)

	_is_moving = true
	last_outcome = MoveOutcome.PUSH if box != null else MoveOutcome.WALK

	player.begin_visual_step(direction, box != null)
	if box != null:
		box.begin_visual_step(direction)

	_kill_move_tween()
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_LINEAR)
	_move_tween.tween_property(player, "global_position", cell_to_world(target_cell), duration)
	if box != null:
		_move_tween.parallel().tween_property(box, "global_position", cell_to_world(box_target_cell), duration)
	_move_tween.finished.connect(_on_move_finished.bind(record), CONNECT_ONE_SHOT)

	var box_note: String = ""
	if box != null:
		box_note = "（推箱 %s）" % box.get_box_id()
	_log("开始移动 %s：%s → %s%s" % [direction, from_cell, target_cell, box_note])
	move_started.emit(record)


## 动画结束：箱子先落格 → 玩家再落格 → 刷新目标点 → 记历史 → 广播。
## 中间不做任何占用查询，因此不会出现"玩家与箱子重叠"的中间态。
func _on_move_finished(record: MoveRecord) -> void:
	_move_tween = null
	_is_moving = false

	if is_instance_valid(record.box):
		_box_by_cell.erase(record.box.cell)
		record.box.finish_visual_step(record.box_to, cell_to_world(record.box_to))
		_box_by_cell[record.box_to] = record.box
	if is_instance_valid(player):
		player.finish_visual_step()

	refresh_goals()
	_undo_stack.append(record)
	while _undo_stack.size() > max_history:
		_undo_stack.pop_front()
	_redo_stack.clear()

	move_committed.emit(record)


func _apply_record(record: MoveRecord, reverse: bool) -> void:
	if is_instance_valid(record.box):
		_relocate_box(record.box, record.box_from if reverse else record.box_to)
	if is_instance_valid(player):
		player.teleport_to_cell(record.player_from if reverse else record.player_to)
	refresh_goals(false)


func _relocate_box(box: GridBox, target_cell: Vector2i) -> void:
	_box_by_cell.erase(box.cell)
	box.place_at(target_cell, cell_to_world(target_cell))
	_box_by_cell[target_cell] = box


func _has_goal_at(cell: Vector2i) -> bool:
	for goal in _goals:
		if is_instance_valid(goal) and goal.cell == cell:
			return true
	return false


## 检查玩家 / 箱子 / 目标点是否落在了可走区域之外（例如棋盘边框上），给出修复提示。
## 这些对象本身不会被强制移动，所以只需要提醒，避免"看起来推到棋盘外面了"。
func _warn_if_outside_playfield() -> void:
	if is_instance_valid(player):
		var player_cell: Vector2i = world_to_cell(player.global_position)
		if not playfield_rect.has_point(player_cell):
			push_warning(
				"[GridBoard] 玩家初始格 %s 在可走区域 %s 之外，请移动 Player 或修改 Playfield Rect。"
				% [player_cell, playfield_rect]
			)
	for box in _boxes:
		if not playfield_rect.has_point(box.cell):
			push_warning(
				"[GridBoard] 箱子 %s 在可走区域之外（格 %s），请把它拖进棋盘边框内。"
				% [box.get_box_id(), box.cell]
			)
	for goal in _goals:
		if not playfield_rect.has_point(goal.cell):
			push_warning(
				"[GridBoard] 目标点 %s 在可走区域之外（格 %s），玩家永远推不上去。"
				% [goal.name, goal.cell]
			)


## 判定某格对"移动"来说是否被阻挡（不含箱子，箱子由调用方单独处理）。
func _cell_block_reason(cell: Vector2i) -> int:
	# 先判"可走区域"：区域外的格子（= 棋盘图的边框）一律不可走，角色和箱子不会跑到棋盘外面。
	if limit_to_playfield and not playfield_rect.has_point(cell):
		return BlockReason.OUTSIDE_PLAYFIELD
	if tile_map != null and block_cells_without_tile and not has_tile(cell):
		return BlockReason.VOID
	if wall_collision_mask == 0 or not is_inside_tree():
		return BlockReason.NONE
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space == null:
		return BlockReason.NONE

	var probe := CircleShape2D.new()
	probe.radius = minf(_cell_size_px.x, _cell_size_px.y) * clampf(wall_check_radius_ratio, 0.1, 0.5)

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.transform = Transform2D(0.0, cell_to_world(cell))
	query.collision_mask = wall_collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	if is_instance_valid(player):
		var excluded: Array[RID] = [player.get_rid()]
		query.exclude = excluded

	return BlockReason.WALL if not space.intersect_shape(query, 1).is_empty() else BlockReason.NONE


func _abort_move() -> void:
	_kill_move_tween()
	_is_moving = false
	if is_instance_valid(player):
		player.cancel_step()
	for box in _boxes:
		if is_instance_valid(box) and box.is_moving:
			box.cancel_step(cell_to_world(box.cell))


func _kill_move_tween() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null


func _resolve_cell_size() -> Vector2:
	if tile_map != null and tile_map.tile_set != null:
		var size: Vector2i = tile_map.tile_set.tile_size
		return Vector2(maxi(size.x, 1), maxi(size.y, 1))
	if is_instance_valid(player):
		return player.get_cell_size_px()
	return Vector2(64.0, 64.0)


func _collect_nodes(node: Node, out: Array[Node]) -> void:
	for child in node.get_children():
		out.append(child)
		_collect_nodes(child, out)


func _reject(direction: Vector2i, reason: int) -> void:
	last_outcome = MoveOutcome.BLOCKED
	_log("移动被拒绝：%s（%s）" % [_reason_text(reason), direction])
	move_blocked.emit(direction, reason)


static func is_cardinal(direction: Vector2i) -> bool:
	return absi(direction.x) + absi(direction.y) == 1


static func _reason_text(reason: int) -> String:
	match reason:
		BlockReason.NOT_CARDINAL:
			return "方向非法"
		BlockReason.BUSY:
			return "正在移动"
		BlockReason.VOID:
			return "虚空（没有格子）"
		BlockReason.WALL:
			return "墙"
		BlockReason.BOX_BLOCKED:
			return "箱子后方不可通行"
		BlockReason.OUTSIDE_PLAYFIELD:
			return "超出了可走区域（棋盘边框）"
		_:
			return "无"


func _log(message: String) -> void:
	if debug_log:
		print("[GridBoard] ", message)
