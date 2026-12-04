extends Node
## 全局游戏状态（Autoload）：货币、进度、队伍、局外养成等级。
## 纯本地内存态，持久化由 SaveManager 负责。

signal resources_changed
signal team_changed

var coin: int = 200
var jade: int = 60
var stamina: int = 10
var max_stamina: int = 10
var ticket: int = 3
var essence: int = 0
var ore: int = 0

var stage_progress: int = 1
var team: Array[String] = ["sunwukong"]
var hero_levels: Dictionary = {}
var wall_level: int = 1
var weapon_level: int = 1

func _ready() -> void:
	for h in team:
		hero_levels[h] = hero_levels.get(h, 1)

func resource_amount(id: String) -> int:
	match id:
		"coin": return coin
		"jade": return jade
		"stamina": return stamina
		"ticket": return ticket
		"essence": return essence
		"ore": return ore
	return 0

func add_resource(id: String, amount: int) -> void:
	match id:
		"coin": coin += amount
		"jade": jade += amount
		"stamina": stamina = mini(max_stamina, stamina + amount)
		"ticket": ticket += amount
		"essence": essence += amount
		"ore": ore += amount
		_: return
	resources_changed.emit()

func spend_resource(id: String, amount: int) -> bool:
	if resource_amount(id) < amount:
		return false
	match id:
		"coin": coin -= amount
		"jade": jade -= amount
		"stamina": stamina -= amount
		"ticket": ticket -= amount
		"essence": essence -= amount
		"ore": ore -= amount
	resources_changed.emit()
	return true

func set_team(new_team: Array[String]) -> void:
	team = new_team.duplicate()
	for h in team:
		hero_levels[h] = hero_levels.get(h, 1)
	team_changed.emit()

func to_dict() -> Dictionary:
	return {
		"coin": coin, "jade": jade, "stamina": stamina, "ticket": ticket,
		"essence": essence, "ore": ore, "stage_progress": stage_progress,
		"team": team, "hero_levels": hero_levels,
		"wall_level": wall_level, "weapon_level": weapon_level
	}

func from_dict(d: Dictionary) -> void:
	coin = int(d.get("coin", coin))
	jade = int(d.get("jade", jade))
	stamina = int(d.get("stamina", stamina))
	ticket = int(d.get("ticket", ticket))
	essence = int(d.get("essence", essence))
	ore = int(d.get("ore", ore))
	stage_progress = int(d.get("stage_progress", stage_progress))
	team = d.get("team", team)
	hero_levels = d.get("hero_levels", hero_levels)
	wall_level = int(d.get("wall_level", wall_level))
	weapon_level = int(d.get("weapon_level", weapon_level))
	resources_changed.emit()
	team_changed.emit()

# ---- 派生数值（占位成长公式，后期调平衡）----

func hero_level(id: String) -> int:
	return int(hero_levels.get(id, 1))

func hero_atk(id: String) -> float:
	var base: float = float(DataRegistry.hero(id).get("base_atk", 10))
	var lvl := hero_level(id)
	return base * (1.0 + 0.12 * (lvl - 1)) * (1.0 + 0.08 * (weapon_level - 1))

func hero_hp(id: String) -> float:
	var base: float = float(DataRegistry.hero(id).get("base_hp", 100))
	var lvl := hero_level(id)
	return base * (1.0 + 0.10 * (lvl - 1))

func wall_max_hp() -> int:
	return int(100 * (1.0 + 0.15 * (wall_level - 1)))

func upgrade_hero_level(id: String) -> void:
	hero_levels[id] = hero_level(id) + 1
	resources_changed.emit()
