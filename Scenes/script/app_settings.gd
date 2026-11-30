extends Node
## 全局设置（自动加载单例，名字 `AppSettings`）。
## 保存：背景音乐音量、音效音量、窗口模式；设置界面与游戏共用同一份数据。
##
## 音量作用在音频总线的 `Music` / `SFX` 上（总线布局见 res://default_bus_layout.tres）：
## 以后加背景音乐时，把 AudioStreamPlayer 的 Bus 设为 `Music` 就会受这里控制；
## 音效同理设为 `SFX`。

signal changed

const CONFIG_PATH := "user://settings.cfg"
const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"

## 背景音乐音量 0.0 ~ 1.0。
var music_volume: float = 0.7
## 音效音量 0.0 ~ 1.0。
var sfx_volume: float = 0.8
## 是否全屏。
var fullscreen: bool = false


func _ready() -> void:
	load_settings()
	apply_all()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	apply_volume()
	changed.emit()


func set_sfx_volume(value: float) -> void:
	sfx_volume = clampf(value, 0.0, 1.0)
	apply_volume()
	changed.emit()


func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply_window_mode()
	changed.emit()


func apply_all() -> void:
	apply_volume()
	apply_window_mode()


func apply_volume() -> void:
	_apply_bus(MUSIC_BUS, music_volume)
	_apply_bus(SFX_BUS, sfx_volume)


func apply_window_mode() -> void:
	var mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("video", "fullscreen", fullscreen)
	config.save(CONFIG_PATH)   # 保存失败（例如受限环境）也不影响游戏


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	music_volume = float(config.get_value("audio", "music_volume", music_volume))
	sfx_volume = float(config.get_value("audio", "sfx_volume", sfx_volume))
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))


## 把 0~1 的音量写进指定总线（总线不存在时静默跳过）。
func _apply_bus(bus_name: StringName, value: float) -> void:
	var bus: int = AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value, 0.001)))
	AudioServer.set_bus_mute(bus, value <= 0.001)
