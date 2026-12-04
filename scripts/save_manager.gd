extends Node
## 存档管理（Autoload 占位）
## 阶段2 接入本地 ConfigFile；阶段3 再按抖音平台存储/云存档 API 适配。

var save_data: Dictionary = {}

func _ready() -> void:
	load_save()

func load_save() -> void:
	# TODO(阶段2): 读取本地存档；阶段3 替换/补充平台存储接口
	pass

func write_save() -> void:
	# TODO(阶段2): 持久化当前 save_data
	pass
