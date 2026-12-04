extends Node
## 存档管理（Autoload）：本地 JSON 持久化 GameState。
## 阶段 D 可在 save/load 后挂接 PlatformBridge 云存档同步。

const SAVE_PATH := "user://save.json"
## 调试面板使用的独立存档，与正式 save.json 物理隔离，避免测试数据污染正式进度。
const SAVE_PATH_DEBUG := "user://save_debug.json"

func _ready() -> void:
	load_game()

func save_game() -> void:
	var data := GameState.to_dict()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("存档写入失败")
		return
	f.store_string(JSON.stringify(data))
	f.close()

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		GameState.from_dict(parsed)

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func reset_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)

# ---- 调试存档（仅调试面板调用）----

func save_debug() -> void:
	var data := GameState.to_dict()
	var f := FileAccess.open(SAVE_PATH_DEBUG, FileAccess.WRITE)
	if f == null:
		push_warning("调试存档写入失败")
		return
	f.store_string(JSON.stringify(data))
	f.close()

## 载入调试存档到内存。返回是否成功。
func load_debug() -> bool:
	if not FileAccess.file_exists(SAVE_PATH_DEBUG):
		return false
	var f := FileAccess.open(SAVE_PATH_DEBUG, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		GameState.from_dict(parsed)
		return true
	return false

func has_debug() -> bool:
	return FileAccess.file_exists(SAVE_PATH_DEBUG)

func reset_debug() -> void:
	if FileAccess.file_exists(SAVE_PATH_DEBUG):
		DirAccess.remove_absolute(SAVE_PATH_DEBUG)
