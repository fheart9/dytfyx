extends Node
## 数据注册表（Autoload）：读取 scripts/data 下的 JSON 配置并缓存，提供按 id 查询。
## 所有数值表与代码分离，便于后期改表调平衡。

const DATA_DIR := "res://scripts/data/"

var _heroes: Dictionary = {}
var _enemies: Dictionary = {}
var _levels: Array = []
var _items: Dictionary = {}
var _balance: Dictionary = {}
var _hero_cards: Dictionary = {}

func _ready() -> void:
	load_all()

func load_all() -> void:
	_heroes = _index_by_key(_load_file("heroes.json"), "heroes", "id")
	_enemies = _index_by_key(_load_file("enemies.json"), "enemies", "id")
	var lv: Dictionary = _load_file("levels.json")
	_levels = lv.get("levels", [])
	_items = _load_file("items.json")
	_balance = _load_file("balance.json")
	_hero_cards = _load_file("hero_cards.json").get("heroes", {})

## 集中平衡常量表（成长 / 上限 / 能量 / 经济 / 关卡缩放 / 克制系数）。
func balance() -> Dictionary:
	return _balance

## 按点路径取平衡常量，如 balance_at("growth.hero_atk_per_level", 0.12)；缺省回退 default。
func balance_at(path: String, default: Variant = null) -> Variant:
	var node: Variant = _balance
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return default
	return node

func _load_file(file: String) -> Dictionary:
	var path := DATA_DIR + file
	if not FileAccess.file_exists(path):
		push_warning("数据文件缺失: " + path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("数据文件无法打开: " + path)
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_warning("数据文件解析失败: " + path)
		return {}
	return parsed

func _index_by_key(data: Dictionary, array_key: String, id_key: String) -> Dictionary:
	var out: Dictionary = {}
	for entry in data.get(array_key, []):
		if entry is Dictionary and entry.has(id_key):
			out[entry[id_key]] = entry
	return out

# ---- 查询接口 ----

func hero(id: String) -> Dictionary:
	return _heroes.get(id, {})

func all_heroes() -> Array:
	return _heroes.values()

## 英雄专属三选一卡池（hero_cards.json v2）：每人 10 张（普攻增伤3/普攻形态3/流派专精3/主技能解锁1），共 250 张；只按上阵英雄出，每张唯一。
func hero_cards(hero_id: String) -> Array:
	var entry: Dictionary = _hero_cards.get(hero_id, {})
	return entry.get("cards", [])

func enemy(id: String) -> Dictionary:
	return _enemies.get(id, {})

func all_enemies() -> Array:
	return _enemies.values()

## 按类别取怪物：normal=普通小怪，elite=精英，boss=BOSS
func enemies_of_kind(kind: String) -> Array:
	var out: Array = []
	for e in _enemies.values():
		match kind:
			"elite":
				if bool(e.get("elite", false)):
					out.append(e)
			"boss":
				if bool(e.get("boss", false)):
					out.append(e)
			_:
				if not bool(e.get("elite", false)) and not bool(e.get("boss", false)):
					out.append(e)
	return out

func levels() -> Array:
	return _levels

func level_by_stage(stage: int) -> Dictionary:
	for lv in _levels:
		if lv.get("stage", 0) == stage:
			return lv
	return {}

func items() -> Dictionary:
	return _items
