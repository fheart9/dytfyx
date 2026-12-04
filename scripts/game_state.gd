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
var owned_heroes: Array[String] = ["sunwukong"]
var hero_levels: Dictionary = {}
var wall_level: int = 1
var weapon_level: int = 1

func _ready() -> void:
	for h in team:
		hero_levels[h] = hero_levels.get(h, 1)
	for h in owned_heroes:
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
		"team": team, "owned_heroes": owned_heroes, "hero_levels": hero_levels,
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
	owned_heroes = d.get("owned_heroes", owned_heroes)
	hero_levels = d.get("hero_levels", hero_levels)
	wall_level = int(d.get("wall_level", wall_level))
	weapon_level = int(d.get("weapon_level", weapon_level))
	resources_changed.emit()
	team_changed.emit()

# ---- 派生数值（占位成长公式，后期调平衡）----

func hero_level(id: String) -> int:
	return int(hero_levels.get(id, 1))

func hero_atk(id: String) -> float:
	return hero_atk_at(id, hero_level(id))

func hero_hp(id: String) -> float:
	return hero_hp_at(id, hero_level(id))

func hero_atk_at(id: String, lvl: int) -> float:
	var base: float = float(DataRegistry.hero(id).get("base_atk", 10))
	return base * (1.0 + 0.12 * (lvl - 1)) * (1.0 + 0.08 * (weapon_level - 1))

func hero_hp_at(id: String, lvl: int) -> float:
	var base: float = float(DataRegistry.hero(id).get("base_hp", 100))
	return base * (1.0 + 0.10 * (lvl - 1))

func wall_max_hp() -> int:
	return int(100 * (1.0 + 0.15 * (wall_level - 1)))

func upgrade_hero_level(id: String) -> void:
	hero_levels[id] = hero_level(id) + 1
	resources_changed.emit()

# ---- 队伍编队 ----

const MAX_TEAM_SIZE: int = 3

## 依据解锁条件与当前进度判断英雄是否可上阵。
## 规则（占位，后续接入抽卡系统后扩展）：
##   "初始"       -> 直接解锁
##   "关卡 N"     -> stage_progress >= N
##   "抽卡"       -> MVP 阶段锁定
func is_hero_unlocked(hero_data: Dictionary) -> bool:
	var hero_id := str(hero_data.get("id", ""))
	if owned_heroes.has(hero_id):
		return true
	var unlock: String = str(hero_data.get("unlock", "初始"))
	if unlock == "初始":
		return true
	if unlock.begins_with("关卡"):
		var num_text := unlock.trim_prefix("关卡").strip_edges()
		var need := 0
		if num_text.is_valid_int():
			need = int(num_text)
		return stage_progress >= need
	# "抽卡" 及其他未开放条件，暂视为未解锁
	return false

## 切换上阵/下阵。返回 { "ok": bool, "reason": String } 供界面提示。
func toggle_team_member(id: String) -> Dictionary:
	if team.has(id):
		team.erase(id)
		team_changed.emit()
		return { "ok": true, "reason": "已下阵" }
	if not is_hero_unlocked(DataRegistry.hero(id)):
		return { "ok": false, "reason": "尚未解锁" }
	if team.size() >= MAX_TEAM_SIZE:
		return { "ok": false, "reason": "上阵位已满" }
	team.append(id)
	hero_levels[id] = hero_levels.get(id, 1)
	team_changed.emit()
	return { "ok": true, "reason": "已上阵" }

## 汇总当前上阵队伍的攻击 / 生命 / 人数。
func team_total_power() -> Dictionary:
	var total_atk := 0.0
	var total_hp := 0.0
	for h in team:
		total_atk += hero_atk(h)
		total_hp += hero_hp(h)
	return { "atk": int(round(total_atk)), "hp": int(round(total_hp)), "count": team.size() }

## 图鉴持有判断与入册（抽卡获得英雄时调用）。返回是否为新获得。
func has_hero(id: String) -> bool:
	return owned_heroes.has(id)

func own_hero(id: String) -> bool:
	if owned_heroes.has(id):
		return false
	owned_heroes.append(id)
	hero_levels[id] = hero_levels.get(id, 1)
	team_changed.emit()
	return true

# ---- 局外养成（占位成长公式，后期调平衡）----

const HERO_LEVEL_CAP: int = 10
const WALL_LEVEL_CAP: int = 10
const WEAPON_LEVEL_CAP: int = 10

## 英雄升级费用：金币随等级增长，3 级起消耗仙魄。
func hero_upgrade_cost(id: String) -> Dictionary:
	var lvl := hero_level(id)
	var coin := 12 * lvl
	var essence := maxi(0, lvl - 2)
	return { "coin": coin, "essence": essence }

func try_upgrade_hero(id: String) -> Dictionary:
	if hero_level(id) >= HERO_LEVEL_CAP:
		return { "ok": false, "reason": "已达等级上限" }
	var cost := hero_upgrade_cost(id)
	if not spend_resource("coin", int(cost["coin"])):
		return { "ok": false, "reason": "金币不足" }
	if int(cost["essence"]) > 0 and not spend_resource("essence", int(cost["essence"])):
		add_resource("coin", int(cost["coin"])) # 回滚金币
		return { "ok": false, "reason": "仙魄不足" }
	upgrade_hero_level(id)
	return { "ok": true, "reason": "升级成功" }

## 城墙升级费用：金币 + 陨铁，提升防线血量。
func wall_upgrade_cost() -> Dictionary:
	var coin := 18 * wall_level
	var ore := wall_level
	return { "coin": coin, "ore": ore }

func try_upgrade_wall() -> Dictionary:
	if wall_level >= WALL_LEVEL_CAP:
		return { "ok": false, "reason": "已达等级上限" }
	var cost := wall_upgrade_cost()
	if not spend_resource("coin", int(cost["coin"])):
		return { "ok": false, "reason": "金币不足" }
	if int(cost["ore"]) > 0 and not spend_resource("ore", int(cost["ore"])):
		add_resource("coin", int(cost["coin"]))
		return { "ok": false, "reason": "陨铁不足" }
	wall_level += 1
	resources_changed.emit()
	return { "ok": true, "reason": "强化成功" }

## 武器升级费用：金币 + 陨铁，提升全队攻击。
func weapon_upgrade_cost() -> Dictionary:
	var coin := 18 * weapon_level
	var ore := weapon_level
	return { "coin": coin, "ore": ore }

func try_upgrade_weapon() -> Dictionary:
	if weapon_level >= WEAPON_LEVEL_CAP:
		return { "ok": false, "reason": "已达等级上限" }
	var cost := weapon_upgrade_cost()
	if not spend_resource("coin", int(cost["coin"])):
		return { "ok": false, "reason": "金币不足" }
	if int(cost["ore"]) > 0 and not spend_resource("ore", int(cost["ore"])):
		add_resource("coin", int(cost["coin"]))
		return { "ok": false, "reason": "陨铁不足" }
	weapon_level += 1
	resources_changed.emit()
	return { "ok": true, "reason": "强化成功" }
