class_name PlayerStateMachine
extends Node
## 玩家方向状态机：负责[b]输入采集、输入缓冲、状态切换[/b]。
##
## [b]职责边界[/b]：不移动角色（由 [GridPlayer] 负责），不播放动画（由各状态节点负责），
## 也不知道自己挂了哪几个状态——它只是扫描子节点里所有 [GridPlayerState]，
## 因此以后新增 / 删除状态节点（例如推箱子状态）都不需要改这个脚本。
##
## [b]输入手感设计[/b]：
## - 输入缓冲（[member input_buffer_time]）：走到一半提前按下方向键，落地后立刻续走，不吞键；
## - 按住连走（[member hold_to_repeat]）：长走廊不用一格格敲；
## - 后按优先：按“按下事件的顺序”记录缓冲，同时按两个方向时方向可预测；
## - 固定 60 Hz 采样：只在 [method _physics_process] 里推进状态，高刷屏也不会多走格。

## 状态发生变化时发出。
signal state_changed(previous_state: Node, current_state: Node)

@export_group("输入 Input")
## 总开关。关闭后忽略一切方向输入（做暂停菜单 / 过场动画时用）。
@export var input_enabled: bool = true
## “上”对应的输入动作名（必须与 项目设置 → 输入映射 中的名字一致）。
@export var action_up: StringName = &"up"
## “下”对应的输入动作名。
@export var action_down: StringName = &"down"
## “左”对应的输入动作名。
@export var action_left: StringName = &"left"
## “右”对应的输入动作名。
@export var action_right: StringName = &"right"
## 输入缓冲时长（秒）。建议不小于 Player 的 Step Duration，这样“走到一半按下的方向”
## 一定能接上（不会出现按了没反应）；0 表示不缓冲。
@export_range(0.0, 0.6, 0.01, "suffix:s") var input_buffer_time: float = 0.2
## 是否允许按住方向键连续行走。
@export var hold_to_repeat: bool = true

@export_group("状态 States")
## 进入游戏时的初始朝向状态。
@export var initial_direction: GridPlayerState.Direction = GridPlayerState.Direction.DOWN

## 所属玩家（父节点）。
var player: GridPlayer = null
## 当前状态节点。
var current_state: GridPlayerState = null

## 已注册的状态节点（顺序即子节点顺序）。
var _states: Array[GridPlayerState] = []
## 缓冲的方向。
var _buffered_direction: Vector2i = Vector2i.ZERO
## 缓冲剩余时间（秒）。
var _buffer_time_left: float = 0.0

## 遍历顺序固定，保证“没有缓冲时”多个按键同时按下也有确定的方向优先级。
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
]


func _ready() -> void:
	player = get_parent() as GridPlayer
	if player == null:
		push_error(
			"[PlayerStateMachine] 必须作为 GridPlayer 的子节点，当前父节点是 %s。"
			% get_parent()
		)
		set_physics_process(false)
		return

	for child in get_children():
		var state := child as GridPlayerState
		if state == null:
			continue
		state.setup(self)
		_states.append(state)

	if _states.is_empty():
		push_error("[PlayerStateMachine] 没有找到任何 GridPlayerState 子节点，角色无法移动。")
		set_physics_process(false)
		return

	_enter_initial_state()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or _states.is_empty():
		return
	# 用“按下事件”而不是轮询来记录顺序：同一帧按下两个方向时，后按下的那个生效。
	for direction in DIRECTIONS:
		if event.is_action_pressed(_action_for(direction), false, true):
			_buffer_direction(direction)
			return


func _physics_process(delta: float) -> void:
	if not input_enabled or player == null:
		return

	_tick_buffer(delta)

	if current_state == null:
		_enter_initial_state()
		return

	# 走格期间不切状态，避免走到一半换方向导致视觉错位；
	# 想换方向会留在缓冲里，等这一步落地后再切（见 base_state 的 step_finished 处理）。
	if not player.is_stepping():
		var desired: Vector2i = get_desired_direction()
		if desired != Vector2i.ZERO:
			var target_state := _find_state_by_direction(desired)
			if target_state != null and target_state != current_state:
				_change_state(target_state)

	current_state.physics_update(delta)


# ---------------------------------------------------------------------------
#  供状态节点调用的接口
# ---------------------------------------------------------------------------

## 缓冲中是否有该方向的“待执行”步进。
func has_buffered_step(direction: Vector2i) -> bool:
	return _buffer_time_left > 0.0 and _buffered_direction == direction


## 消费（清空）该方向的缓冲；方向不匹配时不做任何事。
func consume_buffered_step(direction: Vector2i) -> void:
	if _buffered_direction != direction:
		return
	_buffered_direction = Vector2i.ZERO
	_buffer_time_left = 0.0


## 该方向的按键当前是否被按住。
func is_direction_held(direction: Vector2i) -> bool:
	var action: StringName = _action_for(direction)
	return action != &"" and InputMap.has_action(action) and Input.is_action_pressed(action)


## 当前“想让角色走”的方向：优先取缓冲，其次取按住的键；没有则返回 [code]Vector2i.ZERO[/code]。
func get_desired_direction() -> Vector2i:
	if _buffer_time_left > 0.0 and _buffered_direction != Vector2i.ZERO:
		return _buffered_direction
	for direction in DIRECTIONS:
		if is_direction_held(direction):
			return direction
	return Vector2i.ZERO


## 运行时开关输入（例如打开暂停菜单时调用）。
func set_input_enabled(value: bool) -> void:
	input_enabled = value
	if not value:
		_buffered_direction = Vector2i.ZERO
		_buffer_time_left = 0.0


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

func _tick_buffer(delta: float) -> void:
	if _buffer_time_left <= 0.0:
		_buffered_direction = Vector2i.ZERO
		return
	_buffer_time_left = maxf(0.0, _buffer_time_left - delta)
	if _buffer_time_left <= 0.0:
		_buffered_direction = Vector2i.ZERO


func _buffer_direction(direction: Vector2i) -> void:
	_buffered_direction = direction
	_buffer_time_left = input_buffer_time


func _enter_initial_state() -> void:
	if _states.is_empty():
		return
	var initial := _find_state_by_direction(
		GridPlayerState.DIRECTION_VECTORS.get(initial_direction, Vector2i.DOWN)
	)
	if initial == null:
		initial = _states[0]
	_change_state(initial)


func _find_state_by_direction(direction: Vector2i) -> GridPlayerState:
	for state in _states:
		if state.get_direction_vector() == direction:
			return state
	return null


func _change_state(next_state: GridPlayerState) -> void:
	if next_state == null or next_state == current_state:
		return
	var previous_state := current_state
	if is_instance_valid(previous_state):
		previous_state.exit()
	current_state = next_state
	current_state.enter()
	state_changed.emit(previous_state, current_state)


func _action_for(direction: Vector2i) -> StringName:
	match direction:
		Vector2i(0, -1):
			return action_up
		Vector2i(0, 1):
			return action_down
		Vector2i(-1, 0):
			return action_left
		Vector2i(1, 0):
			return action_right
		_:
			return &""
