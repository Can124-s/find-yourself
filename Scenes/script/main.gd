extends Control
## 游戏入口（主场景）：只干一件事 —— 在「菜单 / 游戏 / 设置」三个界面之间切换。
##
## 三个界面都是独立场景，切换时只替换 ScreenHost 下的一个子节点，
## 所以 Main 本身不会被销毁，界面切换不会丢状态、也不会闪一下黑屏。

## 主菜单场景（检查器里可以换）。
@export var menu_scene: PackedScene
## 设置界面场景。
@export var settings_scene: PackedScene
## 游戏界面场景。
@export var game_scene: PackedScene

@onready var _screen_host: Control = %ScreenHost

## 当前挂在屏幕上的界面。
var _current_screen: Node = null


## 背景音乐播放器（挂在 Main 下，切界面不会断）。
var _music: AudioStreamPlayer
## 背景音乐是否已经开始（网页版要等第一次输入）。
var _music_started := false


func _ready() -> void:
	_start_music()
	show_menu()


func _start_music() -> void:
	var stream: AudioStreamWAV = load("res://assets/audio/bgm_loop.wav")
	if stream != null:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(round(stream.get_length() * stream.mix_rate))
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.stream = stream
	_music.bus = &"Music"
	_music.volume_db = -6.0
	add_child(_music)
	# 浏览器不允许"页面一打开就出声"：网页版等玩家第一次点击/按键后再播
	if OS.has_feature("web"):
		set_process_unhandled_input(true)
	else:
		_music.play()
		_music_started = true


func _unhandled_input(event: InputEvent) -> void:
	if _music_started or _music == null:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		_music.play()
		_music_started = true
		set_process_unhandled_input(false)


## 显示主菜单。
func show_menu() -> void:
	var menu: Variant = _mount(menu_scene)
	if menu == null:
		return
	menu.continue_requested.connect(func() -> void: start_game(GameProgress.continue_index()))
	menu.start_requested.connect(func() -> void: start_game(0))
	menu.level_requested.connect(func(index: int) -> void: start_game(index))
	menu.settings_requested.connect(show_settings)
	menu.quit_requested.connect(func() -> void: get_tree().quit())


## 显示设置界面（返回时回到主菜单）。
func show_settings() -> void:
	var settings: Variant = _mount(settings_scene)
	if settings == null:
		return
	settings.back_requested.connect(show_menu)


## 进入游戏界面，并从第 [param level_index] 关开始（0 起算）。
func start_game(level_index: int) -> void:
	var game: Variant = _mount(game_scene)
	if game == null:
		return
	game.back_to_menu.connect(show_menu)
	game.start(maxi(level_index, 0))


## 把某个界面挂到 ScreenHost 下，同时卸载上一个。
func _mount(scene: PackedScene) -> Variant:
	if scene == null:
		push_error("[Main] 没有配置界面场景，请在 Main 的检查器里指定。")
		return null
	if is_instance_valid(_current_screen):
		_current_screen.queue_free()
		_current_screen = null
	var node: Node = scene.instantiate()
	_screen_host.add_child(node)
	_current_screen = node
	return node
