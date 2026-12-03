extends SceneTree
## 字体覆盖检查：确保项目里所有界面文字都能被内置中文字体渲染出来。
##
## 用途：网页版没有"系统中文字体回退"，如果界面出现字体子集里没有的字，
## 就会显示成方块。这个脚本扫描 res:// 下所有 .tscn / .gd 里的字符串，
## 逐字检查 game_text.ttf 是否包含，缺一个就报错退出（退出码 1）。
##
## 用法：
##   godot --headless --path . --script res://tools/check_font_coverage.gd
##
## 加了新文案后如果这里报错，说明需要重新生成字体子集（见 README「字体」一节）。

const FONT_PATH := "res://assets/fonts/game_text.ttf"
const SCAN_EXTENSIONS := ["tscn", "gd"]
const SKIP_DIRS := [".godot", ".design", "build", "docs", "design", "tools"]


func _initialize() -> void:
	var font: Font = load(FONT_PATH)
	if font == null:
		print("[字体检查] 找不到字体：", FONT_PATH)
		quit(1)
		return

	var files: Array[String] = []
	_collect_files("res://", files)
	print("[字体检查] 扫描 %d 个文件…" % files.size())

	var missing: Dictionary = {}      # 字符 -> 首次出现的文件
	var char_count := 0
	for path in files:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty():
			continue
		for raw in _extract_strings(text):
			for i in raw.length():
				var code: int = raw.unicode_at(i)
				if code < 0x20:
					continue
				char_count += 1
				if not font.has_char(code) and not missing.has(raw[i]):
					missing[raw[i]] = path

	if missing.is_empty():
		print("[字体检查] PASS：%d 个字符全部可渲染。" % char_count)
		quit(0)
		return

	print("[字体检查] FAIL：有 %d 个字符字体里没有，网页版会显示成方块：" % missing.size())
	for ch: String in missing.keys():
		print("    「%s」 U+%04X  首次出现于 %s" % [ch, ch.unicode_at(0), missing[ch]])
	print("[字体检查] 处理办法：重新生成 assets/fonts/game_text.ttf 的子集（见 README「字体」一节）。")
	quit(1)


## 递归收集要扫描的文件。
func _collect_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full: String = dir_path.path_join(name)
		if dir.current_is_dir():
			# 跳过隐藏目录、显式排除的目录，以及 _ 开头的临时目录
			if not name.begins_with("_") and not SKIP_DIRS.has(name):
				_collect_files(full, out)
		else:
			var ext := name.get_extension().to_lower()
			if SCAN_EXTENSIONS.has(ext):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


## 粗略提取文件里的字符串字面量（双引号包裹的内容）。
func _extract_strings(text: String) -> Array[String]:
	var result: Array[String] = []
	var regex := RegEx.new()
	regex.compile('"([^"\\n]*)"')
	for m in regex.search_all(text):
		result.append(m.get_string(1))
	return result
