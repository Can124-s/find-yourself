class_name GridPlayer
extends CharacterBody2D
## 网格步进移动角色（推箱子项目的“唯一移动权威”）。
##
## [b]职责[/b]：维护角色所在的格子、按格步进、阻挡判定、动画播放接口。
## [b]边界[/b]：不读取任何输入（交给 PlayerStateMachine），不认识“状态”这个概念，
## 也不负责具体该播哪个动画（交给各状态节点）。
##
## [b]为什么坐标不会偏移[/b]：
## - 逻辑位置只由 [member _cell]（整数格）维护，像素坐标永远由格子推导；
## - 每一步结束都会把 [member global_position] 硬吸附到目标格中心；
## - 绝不做 [code]position += direction * cell_size[/code] 这类浮点累加。
##
## [b]为什么不会斜走 / 跳格[/b]：只接受上下左右四个单位方向，且步进期间
## [method try_step] 一律返回 [code]false[/code]（单步锁）。
##
## [b]对外扩展点[/b]：信号 [signal step_started]、[signal step_finished]、
## [signal step_blocked]、[signal cell_changed]，后续推箱子（推动、音效、撤销）直接监听即可。

## 一次合法步进开始时发出。
signal step_started(direction: Vector2i)
## 一次步进完成、角色已吸附到目标格中心时发出。
signal step_finished(direction: Vector2i)
## 一次步进被阻挡（墙 / 箱子 / 任何带碰撞体的物体）时发出。
signal step_blocked(direction: Vector2i)
## 角色所在格发生变化时发出。
signal cell_changed(cell: Vector2i)

@export_group("网格 Grid")
## 没有指定 grid_tile_map 时使用的格子尺寸（像素）。默认 64×64，与场景里的 Tile 一致。
@export var grid_cell_size: Vector2i = Vector2i(64, 64)
## 可选：地图图层。指定后会自动读取它的 TileSet 格子尺寸与原点，让角色永远站在 Tile 正中心。
## 留空则以角色初始位置作为网格原点（适合没有 Tile 的测试场景）。
@export var grid_tile_map: TileMapLayer

@export_group("移动 Movement")
## 每走一格所需时间（秒）。数值越小移动越快，推荐 0.10 ~ 0.22。
@export_range(0.04, 0.6, 0.005, "suffix:s") var step_duration: float = 0.16
## 动画制作时假定的“每格时长”。行走动画会自动换算播放速度，
## 所以修改 step_duration 之后动画会同步变快 / 变慢，不需要重做动画。
@export_range(0.04, 0.6, 0.005, "suffix:s") var animation_reference_step_time: float = 0.16

@export_group("阻挡 Blocking")
## 哪些物理层上的物体算作障碍。0 表示不做阻挡检测（可以自由穿墙）。
@export_flags_2d_physics var blocking_collision_mask: int = 1
## 阻挡检测的圆形半径（占格子边长的比例）。0.5 会贴满整格，推荐 0.35 ~ 0.45。
@export_range(0.1, 0.5, 0.01) var blocking_check_radius_ratio: float = 0.42

@export_group("调试 Debug")
## 打开后会在输出面板打印每次步进 / 阻挡的详细信息。
@export var debug_log: bool = false

## 显示用精灵（可选，缺失时只警告不崩溃）。
var sprite: Sprite2D = null
## 动画播放器（可选，缺失时只警告不崩溃）。
var animation_player: AnimationPlayer = null
## 移动尾气粒子（可选，缺失时只是没有尾气，不影响移动）。
var exhaust: CPUParticles2D = null
## 脚步声播放器（代码创建，走一步响一下）。
var _step_audio: AudioStreamPlayer = null

## 当前所在格（逻辑位置，永远是整数）。
var _cell: Vector2i = Vector2i.ZERO
## 单格像素尺寸。
var _cell_size_px: Vector2 = Vector2(64.0, 64.0)
## 未指定 TileMapLayer 时的网格原点（世界坐标，对应格 (0,0) 的中心）。
var _grid_origin: Vector2 = Vector2.ZERO
## 是否使用 TileMapLayer 的坐标系。
var _follow_tile_map: bool = false
## 步进锁：为 true 时拒绝新的步进请求。
var _is_stepping: bool = false
## 当前正在播放的步进 Tween。
var _move_tween: Tween = null
## 本次步进的目标格。
var _step_target_cell: Vector2i = Vector2i.ZERO
## 本次步进的方向。
var _step_direction: Vector2i = Vector2i.ZERO
## 本次步进是否在推箱子（状态节点据此选动画）。
var _is_pushing: bool = false
## 所属网格板（类型为 GridBoard）。有 Board 时移动判定与动画驱动都交给 Board；
## 为避免 GridPlayer ↔ GridBoard 循环引用，这里使用动态类型（用途见 try_step）。
var board: Variant = null
## 已经提示过的缺失动画名，避免每帧刷屏。
var _missing_animations_reported: Dictionary = {}


func _enter_tree() -> void:
	# 在 _enter_tree 里缓存子节点：Godot 的 _ready 顺序是“子节点先、父节点后”，
	# 状态机的 _ready 会比本节点的 _ready 更早执行，若把引用放到 _ready 里缓存，
	# 状态机初始化时拿到的是 null（会导致动画信号漏接、出生时没有待机动画）。
	_cache_child_nodes()


func _ready() -> void:
	_resolve_grid()
	snap_to_cell()


# ---------------------------------------------------------------------------
#  公开查询接口
# ---------------------------------------------------------------------------

## 当前所在格。
func get_cell() -> Vector2i:
	return _cell


## 单格像素尺寸（Vector2）。
func get_cell_size_px() -> Vector2:
	return _cell_size_px


## 是否正在走格（走格期间拒绝一切新步进）。
func is_stepping() -> bool:
	return _is_stepping


## 单步时长，做了下限保护，避免除零 / Tween 时长为 0。
func get_step_duration() -> float:
	return maxf(step_duration, 0.01)


## 动画播放速度倍率：把“动画标称步长”换算成“实际步长”。
func animation_speed_scale_for_step() -> float:
	return clampf(animation_reference_step_time / get_step_duration(), 0.25, 4.0)


## 取动画播放器（可能为 null，调用方必须判空）。
func get_animation_player() -> AnimationPlayer:
	return animation_player


## 格子 → 世界坐标（格子中心）。
func cell_to_world(cell: Vector2i) -> Vector2:
	if _follow_tile_map and is_instance_valid(grid_tile_map):
		return grid_tile_map.to_global(grid_tile_map.map_to_local(cell))
	return _grid_origin + Vector2(cell) * _cell_size_px


## 世界坐标 → 最近的格子（用于“拖到哪里就吸附到哪一格”这类场景）。
func world_to_cell(world_position: Vector2) -> Vector2i:
	if _follow_tile_map and is_instance_valid(grid_tile_map):
		return grid_tile_map.local_to_map(grid_tile_map.to_local(world_position))
	var offset: Vector2 = (world_position - _grid_origin) / _cell_size_px
	return Vector2i(roundi(offset.x), roundi(offset.y))


# ---------------------------------------------------------------------------
#  移动接口
# ---------------------------------------------------------------------------

## 目标方向能不能动（走路或推箱都算；纯查询，不移动）。
## 有 Board 时问 Board（含推箱判定）；没有 Board 时只做本地的物理阻挡查询。
func can_step(direction: Vector2i) -> bool:
	if not _is_cardinal(direction):
		return false
	if board != null:
		return bool(board.can_player_move(direction))
	return not _is_cell_blocked(cell_to_world(_cell + direction))


## 请求向 [param direction] 走一格。
## 返回 [code]true[/code] 表示已经开始了本次步进；返回 [code]false[/code] 表示被拒绝
## （正在走格 / 方向非法 / 被墙或箱子挡住）。
##
## [b]有 Board 时[/b]：判定与动画驱动全部交给 Board（推动箱子也在 Board 里统一处理），
## 玩家只负责“被驱动”；[b]没有 Board 时[/b]退化为单人模式，只按物理阻挡走（便于单独调试）。
func try_step(direction: Vector2i) -> bool:
	if not _is_cardinal(direction):
		push_warning("[GridPlayer] try_step 只接受上下左右四方向，收到 %s。" % direction)
		return false
	if _is_stepping or not is_inside_tree():
		return false

	if board != null:
		if bool(board.request_player_move(direction)):
			return true
		# Board 已经 emit 过 move_blocked，这里补发玩家自己的信号给状态节点播撞墙反馈。
		step_blocked.emit(direction)
		return false

	if not can_step(direction):
		_log("步进被阻挡：%s" % _direction_name(direction))
		step_blocked.emit(direction)
		return false
	return _start_local_step(direction)


## 由 Board 调用：开始一次“外部驱动”的步进（Tween 由 Board 创建）。
## [param is_push] 决定状态节点播走路动画还是推箱动画。
func begin_visual_step(direction: Vector2i, is_push: bool = false) -> bool:
	if _is_stepping or not _is_cardinal(direction):
		return false
	_is_stepping = true
	_is_pushing = is_push
	_step_direction = direction
	_step_target_cell = _cell + direction
	_start_exhaust(direction)
	_play_step_sound()
	step_started.emit(direction)
	return true


## 由 Board 调用：提交本次步进（更新格子 + 硬吸附 + 发信号）。
func finish_visual_step() -> void:
	if not _is_stepping:
		return
	_is_stepping = false
	_is_pushing = false
	# 先收尾气：如果状态机在这一帧接着迈下一步，begin_visual_step 会再把它打开；
	# 否则尾气就停在"不再冒新烟"，已喷出的粒子自然淡出。
	_stop_exhaust()
	_cell = _step_target_cell
	# 硬吸附：无论 Tween 因卡顿、暂停还是调试而提前/延迟结束，坐标都拉回格心。
	global_position = cell_to_world(_cell)
	_log("步进完成：格 %s" % _cell)
	step_finished.emit(_step_direction)
	cell_changed.emit(_cell)


## 本次步进是否在推箱子（状态节点据此选择 push_* 动画）。
func is_pushing() -> bool:
	return _is_pushing


## 立即停止步进并吸附回当前格中心（关卡片 / 切场景 / 传送前调用）。
func stop_moving() -> void:
	cancel_step()


## 取消当前步进（不提交目标格），并把角色吸附回当前格中心。
func cancel_step() -> void:
	_kill_move_tween()
	_is_stepping = false
	_is_pushing = false
	_step_target_cell = _cell
	_step_direction = Vector2i.ZERO
	_stop_exhaust()
	global_position = cell_to_world(_cell)


# ---------------------------------------------------------------------------
#  移动尾气（纯视觉，不影响任何判定）
# ---------------------------------------------------------------------------

## 开始冒尾气：喷口移到身体"后方"，喷射方向与移动方向相反。
## 播放一次脚步声（音高随机一点，避免机械重复）。
func _play_step_sound() -> void:
	if _step_audio == null or _step_audio.stream == null:
		return
	_step_audio.pitch_scale = randf_range(0.92, 1.08)
	_step_audio.play()


func _start_exhaust(direction: Vector2i) -> void:
	if exhaust == null:
		return
	var behind: Vector2 = Vector2(-direction) * 10.0
	exhaust.position = behind + Vector2(0.0, 12.0)
	exhaust.direction = Vector2(-direction)
	exhaust.emitting = true


## 停止喷新烟（已喷出的粒子会按 lifetime 自然淡出）。
func _stop_exhaust() -> void:
	if exhaust != null:
		exhaust.emitting = false


## 把角色直接放到某一格（关卡重置、传送用）。
func teleport_to_cell(cell: Vector2i) -> void:
	stop_moving()
	_cell = cell
	global_position = cell_to_world(_cell)
	cell_changed.emit(_cell)


## 由 Board 调用：指定/替换网格依据的地图图层，并按当前位置重新解析格子。
## 用于"玩家没有手动配置 Grid Tile Map"的场景（例如新关卡里直接拖入玩家）。
func setup_grid_layer(layer: TileMapLayer) -> void:
	grid_tile_map = layer
	_resolve_grid()
	snap_to_cell()


## 把角色吸附到当前格中心（不改格子，只修像素）。
func snap_to_cell() -> void:
	global_position = cell_to_world(_cell)


# ---------------------------------------------------------------------------
#  动画接口（真正的动画内容在 AnimationPlayer 里，由状态节点决定播哪一个）
# ---------------------------------------------------------------------------

## 播放动画。[param restart] 为 [code]true[/code] 时强制从头播放。
## 返回 [code]false[/code] 表示动画不存在（已做一次警告）或播放器缺失。
func play_animation(animation_name: StringName, speed_scale: float = 1.0, restart: bool = false) -> bool:
	if animation_player == null or animation_name == &"":
		return false
	if not animation_player.has_animation(animation_name):
		_report_missing_animation(animation_name)
		return false
	animation_player.speed_scale = clampf(speed_scale, 0.1, 10.0)
	# 同名且在播时不重播，避免切换状态把走路动画拉回第一帧（视觉闪动）。
	if restart or animation_player.current_animation != animation_name or not animation_player.is_playing():
		animation_player.play(animation_name)
	return true


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

func _cache_child_nodes() -> void:
	sprite = get_node_or_null(^"Sprite2D") as Sprite2D
	if sprite == null:
		push_warning("[GridPlayer] 未找到 Sprite2D 子节点，角色将不可见。")
	animation_player = get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if animation_player == null:
		push_warning("[GridPlayer] 未找到 AnimationPlayer 子节点，角色不会有动画。")
	exhaust = get_node_or_null(^"Exhaust") as CPUParticles2D
	_step_audio = get_node_or_null(^"StepAudio") as AudioStreamPlayer
	if _step_audio == null:
		_step_audio = AudioStreamPlayer.new()
		_step_audio.name = "StepAudio"
		_step_audio.stream = load("res://assets/audio/step.wav")
		_step_audio.bus = &"SFX"
		_step_audio.volume_db = -8.0
		add_child(_step_audio)
	if exhaust != null:
		exhaust.emitting = false


func _resolve_grid() -> void:
	_follow_tile_map = is_instance_valid(grid_tile_map) and grid_tile_map.tile_set != null
	if _follow_tile_map:
		var tile_size: Vector2i = grid_tile_map.tile_set.tile_size
		_cell_size_px = Vector2(maxi(tile_size.x, 1), maxi(tile_size.y, 1))
		_cell = grid_tile_map.local_to_map(grid_tile_map.to_local(global_position))
		return

	# 没有地图图层：以角色初始位置为网格原点，并把原点对齐到整数像素。
	_cell_size_px = Vector2(maxi(grid_cell_size.x, 1), maxi(grid_cell_size.y, 1))
	_grid_origin = global_position.round()
	_cell = Vector2i.ZERO


## 没有 Board 时的本地步进（兼容模式）：自己建 Tween 驱动自己。
func _start_local_step(direction: Vector2i) -> bool:
	if not begin_visual_step(direction, false):
		return false
	_kill_move_tween()
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_LINEAR)
	_move_tween.tween_property(
		self, "global_position", cell_to_world(_step_target_cell), get_step_duration()
	)
	_move_tween.finished.connect(_on_local_step_finished, CONNECT_ONE_SHOT)
	_log("开始步进：%s → 格 %s" % [_direction_name(direction), _step_target_cell])
	return true


func _on_local_step_finished() -> void:
	_move_tween = null
	finish_visual_step()


func _kill_move_tween() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null


## 用一次性形状查询判断某个世界坐标是否被阻挡。
## 不移动角色、不依赖物理帧，因此可以在任意时刻安全询问。
func _is_cell_blocked(world_position: Vector2) -> bool:
	if blocking_collision_mask == 0 or not is_inside_tree():
		return false
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space == null:
		return false

	var probe := CircleShape2D.new()
	probe.radius = minf(_cell_size_px.x, _cell_size_px.y) * clampf(blocking_check_radius_ratio, 0.1, 0.5)

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.transform = Transform2D(0.0, world_position)
	query.collision_mask = blocking_collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var excluded: Array[RID] = [get_rid()]
	query.exclude = excluded

	return not space.intersect_shape(query, 1).is_empty()


func _report_missing_animation(animation_name: StringName) -> void:
	if _missing_animations_reported.has(animation_name):
		return
	_missing_animations_reported[animation_name] = true
	push_warning(
		"[GridPlayer] AnimationPlayer 中没有动画 \"%s\"，将回退到待机动画。"
		% animation_name
		+ "请检查 player.tscn → AnimationPlayer 面板。"
	)


static func _is_cardinal(direction: Vector2i) -> bool:
	return absi(direction.x) + absi(direction.y) == 1


static func _direction_name(direction: Vector2i) -> String:
	match direction:
		Vector2i(0, -1):
			return "上"
		Vector2i(0, 1):
			return "下"
		Vector2i(-1, 0):
			return "左"
		Vector2i(1, 0):
			return "右"
		_:
			return str(direction)


func _log(message: String) -> void:
	if debug_log:
		print("[GridPlayer] ", message)
