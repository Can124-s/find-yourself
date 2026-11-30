class_name GridPlayerState
extends Node
## 玩家“方向状态”的基类，四个方向各有一个子类（StateUp / StateDown / StateLeft / StateRight）。
##
## [b]职责[/b]：决定本方向该播哪个动画、什么时候请求走一格、走不动时给什么反馈。
## [b]边界[/b]：不直接改坐标（调用 [method GridPlayer.try_step]），不读输入事件
## （向状态机询问“有没有缓冲 / 按键是否按住”），因此逻辑只有一份，不会四个方向各写一遍。
##
## [b]如何新增状态[/b]：新建一个 Node 作为 StateMachine 的子节点，挂一个
## [code]extends GridPlayerState[/code] 的脚本，在 [code]_init()[/code] 里设置
## [member direction] 与动画名即可；状态机会自动发现它，不需要改任何现有代码。
##
## [b]为什么 state_machine 是动态类型[/b]：状态机与本基类互相引用，
## 使用静态类型会造成 GDScript 循环引用报错，因此这里保留动态类型（已在本注释说明用途）。

## 四方向枚举。在检查器里会显示为下拉框。
enum Direction { UP, DOWN, LEFT, RIGHT }

## 枚举 → 单位方向向量。
const DIRECTION_VECTORS: Dictionary = {
	Direction.UP: Vector2i(0, -1),
	Direction.DOWN: Vector2i(0, 1),
	Direction.LEFT: Vector2i(-1, 0),
	Direction.RIGHT: Vector2i(1, 0),
}

@export_group("状态 State")
## 本状态对应的行进方向。
@export var direction: Direction = Direction.DOWN

@export_group("动画 Animation")
## 待机动画名（必须是 AnimationPlayer 里存在的动画）。
@export var idle_animation: StringName = &"idle_down"
## 行走动画名。
@export var walk_animation: StringName = &"walk_down"
## 推箱子时使用的动画名。留空表示推箱子也用 walk_animation。
@export var push_animation: StringName = &""
## 走不动（撞墙 / 撞箱子）时的反馈动画名。留空表示不播放反馈。
@export var blocked_animation: StringName = &"bump"

@export_group("手感 Feel")
## 撞墙反馈动画的最短重播间隔（秒），避免按住方向键时反馈动画疯狂抽搐。
@export_range(0.05, 1.0, 0.01, "suffix:s") var blocked_animation_cooldown: float = 0.35

## 所属状态机（类型为 PlayerStateMachine，因循环引用原因此处为动态类型）。
var state_machine: Variant = null
## 所属玩家。
var player: GridPlayer = null

## 是否正处于“行走”动画状态。
var _is_walking: bool = false
## 当前行走动画是不是推箱动画（用于“推箱↔走路”切换时重播）。
var _is_push_animation: bool = false
## 撞墙反馈动画的冷却剩余时间。
var _blocked_time_left: float = 0.0
## 上一帧是否处于“被阻挡”的持续状态，用于避免每帧重复播放反馈动画。
var _is_blocked_now: bool = false


func _ready() -> void:
	# 状态由状态机逐个驱动，自己绝不参与逐帧回调（否则四个状态会各自空跑，且逻辑重复）。
	set_process(false)
	set_physics_process(false)


## 由状态机在注册时调用，注入上下文并接入动画信号。
func setup(machine: Node) -> void:
	state_machine = machine
	player = machine.player as GridPlayer
	if player == null:
		push_error("[GridPlayerState] 状态机没有可用的 player，请检查 StateMachine 的父节点。")
		return
	# 步骤完成信号用于“无停顿连续行走”（见 _on_player_step_finished）。
	if not player.step_finished.is_connected(_on_player_step_finished):
		player.step_finished.connect(_on_player_step_finished)
	_connect_animation_player()


## 接入动画播放器的 finished 信号。若此时播放器还没就绪，等玩家节点 _ready 后再接一次。
func _connect_animation_player() -> void:
	if player == null:
		return
	var anim: AnimationPlayer = player.get_animation_player()
	if anim == null:
		if not player.is_node_ready():
			player.ready.connect(_connect_animation_player, CONNECT_ONE_SHOT)
		return
	if not anim.animation_finished.is_connected(_on_animation_finished):
		anim.animation_finished.connect(_on_animation_finished)


## 进入本状态：清空临时状态，并按“是否正在走格”选择动画。
func enter() -> void:
	_blocked_time_left = 0.0
	_is_blocked_now = false
	_is_walking = false
	_is_push_animation = false
	if player == null:
		return
	if player.is_stepping() or (_wants_to_step() and player.can_step(get_direction_vector())):
		# 走格途中改变朝向，或刚落地就要继续走：直接进行走动画，
		# 避免“人还在滑/马上就要滑，动画却在待机”造成的 1 帧闪动。
		_start_walking()
	else:
		_play_idle_animation()


## 离开本状态：只清理自己的标记，动画由下一个状态接管。
func exit() -> void:
	_is_walking = false
	_is_push_animation = false
	_is_blocked_now = false
	_blocked_time_left = 0.0


## 状态机每物理帧调用（约 60 次/秒）。
func physics_update(delta: float) -> void:
	if player == null:
		return

	if _blocked_time_left > 0.0:
		_blocked_time_left = maxf(0.0, _blocked_time_left - delta)

	# 正在走格：本帧不发起新步进（单步锁在 GridPlayer 内部再兜一层）。
	if player.is_stepping():
		return

	if not _wants_to_step():
		_is_blocked_now = false
		_stop_walking()
		return

	var move_direction: Vector2i = get_direction_vector()
	if move_direction == Vector2i.ZERO:
		return

	if player.try_step(move_direction):
		_is_blocked_now = false
		_start_walking()
	else:
		_stop_walking()
		_play_blocked_animation_once()
		_is_blocked_now = true
	state_machine.consume_buffered_step(move_direction)


# ---------------------------------------------------------------------------
#  公开查询
# ---------------------------------------------------------------------------

## 本状态对应的单位方向向量。
func get_direction_vector() -> Vector2i:
	return DIRECTION_VECTORS.get(direction, Vector2i.ZERO)


## 状态的调试名（例如 "StateDown(下)"）。
func get_debug_name() -> String:
	return "%s(%s)" % [name, get_direction_vector()]


# ---------------------------------------------------------------------------
#  内部实现
# ---------------------------------------------------------------------------

## “现在是否想让角色继续走”：输入缓冲命中，或该方向键仍按住（且允许连走）。
func _wants_to_step() -> bool:
	var move_direction: Vector2i = get_direction_vector()
	if move_direction == Vector2i.ZERO or state_machine == null:
		return false
	if state_machine.has_buffered_step(move_direction):
		return true
	return bool(state_machine.hold_to_repeat) and state_machine.is_direction_held(move_direction)


## 收到“一步走完”的通知：如果按键还按着，立刻衔接下一步，消除 1 帧停顿。
func _on_player_step_finished(step_direction: Vector2i) -> void:
	if state_machine == null or state_machine.current_state != self:
		return
	if step_direction != get_direction_vector():
		return
	# 玩家已经按下了别的方向：让状态机在下一帧切到新状态（新状态会接着走），
	# 这里必须先返回，否则会“多走一格旧方向”才转向。
	var desired_direction: Vector2i = state_machine.get_desired_direction()
	if desired_direction != Vector2i.ZERO and desired_direction != get_direction_vector():
		return
	if not _wants_to_step():
		# 如果玩家已经按下了别的方向，就把动画交给即将接管的状态去播，
		# 否则会先闪一帧“本方向待机”再变成新方向待机。
		if state_machine.get_desired_direction() == Vector2i.ZERO:
			_stop_walking()
		return
	if player.try_step(get_direction_vector()):
		_start_walking()
	else:
		_stop_walking()
		_play_blocked_animation_once()
		_is_blocked_now = true
	state_machine.consume_buffered_step(get_direction_vector())


## 反馈动画播完：回到待机（除非已经在行走）。
## 注意：AnimationPlayer 在发出 animation_finished 之后还会执行自己的收尾（把当前动画清空），
## 如果在这里直接 play()，新动画会被它随后清掉，表现为“撞墙后角色一直定格”。
## 因此延迟到下一帧再恢复待机。
func _on_animation_finished(animation_name: StringName) -> void:
	if state_machine == null or state_machine.current_state != self:
		return
	if blocked_animation == &"" or animation_name != blocked_animation:
		return
	if _is_walking:
		return
	_restore_idle_animation.call_deferred()


func _restore_idle_animation() -> void:
	# 延迟执行期间状态可能已经变化，必须重新校验。
	if player == null or _is_walking:
		return
	if state_machine != null and state_machine.current_state != self:
		return
	_play_idle_animation()


func _play_idle_animation() -> void:
	# 待机动画里有 position 轨道会把偏移归零，这里再手动归零一次，
	# 保证切换当帧精灵就在格心（不依赖动画是否已开始播放）。
	if player.sprite != null:
		player.sprite.position = Vector2.ZERO
	player.play_animation(idle_animation, 1.0)


func _start_walking() -> void:
	# 推箱时用 push_animation，走路时用 walk_animation；
	# 两者在连续按住方向键的过程中可能来回切换（推完箱子继续走），所以这里要检测变化并重播。
	var pushing: bool = bool(player.is_pushing())
	if _is_walking and _is_push_animation == pushing:
		return
	_is_walking = true
	_is_push_animation = pushing
	var animation_name: StringName = push_animation if pushing and push_animation != &"" else walk_animation
	var speed_scale: float = player.animation_speed_scale_for_step()
	# 动画从头播放，保证“第一步”永远从抬起的那一帧开始，手感统一。
	if not player.play_animation(animation_name, speed_scale, true):
		player.play_animation(walk_animation, speed_scale, true)


func _stop_walking() -> void:
	if not _is_walking:
		return
	_is_walking = false
	_is_push_animation = false
	_play_idle_animation()


## 撞墙反馈：按住方向键顶墙时只播一次，避免抽搐；松手再顶才会再播。
func _play_blocked_animation_once() -> void:
	if _is_blocked_now or _blocked_time_left > 0.0:
		return
	if blocked_animation == &"":
		return
	_blocked_time_left = blocked_animation_cooldown
	if player.play_animation(blocked_animation, 1.0, true):
		return
	_play_idle_animation()
