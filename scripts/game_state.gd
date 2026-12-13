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
## 通用仙元（v5 起）：礼包产出，可 1:1 顶替任意职业仙元参与英雄升级。
var essence: int = 0
var ore: int = 0

## 职业仙元（v5 起）：class -> 数量。抽卡抽到英雄时按该英雄职业产出，
## 英雄升级优先扣本职业，不足部分用通用仙元 1:1 补。
var class_essence: Dictionary = {
	"warrior": 0, "ranger": 0, "mage": 0, "support": 0, "control": 0,
}

## 抽卡保底计数：距上次出金档（rarity 5）累计抽取次数；占位保底阈值见 dreamspirit.gd。
var pity_counter: int = 0

## 英雄整卡：id -> 整卡数。蓝/紫/橙/红抽到直接给整卡，是英雄升级的卡牌材料（存档 v4 起）。
var hero_cards: Dictionary = {}
## 英雄碎片：id -> 碎片数。只有金档产出碎片，满 15 片自动合 1 张整卡（见 gacha.shards_per_card）。
var hero_shards: Dictionary = {}
## 卡池累计抽数：测试期「抽 1 次升 1 级」，等级上限 6（见 dreamspirit.gd）。
var pool_pulls: int = 0

## 仙魄时间恢复：每 STAMINA_RECOVER_SECONDS 秒回 1 点（占位速率，GDD 未定，后续调平衡）；上限 max_stamina。
const STAMINA_RECOVER_SECONDS: int = 300
## 上次体力结算时刻（Unix 秒）；0 表示尚未初始化，不补发离线体力。
var stamina_ts: int = 0
## 在线恢复节流检查时刻（内存态，不写入存档）。
var _stamina_check_ts: int = 0

## 测试专用难度倍率（仅调试预设套用；默认 1，正式战斗不生效，不写入存档）。
var test_count_mult: int = 1
var test_hp_mult: float = 1.0

var stage_progress: int = 1
## 跨场景临时指定本次要挑战的关卡（0=未指定，按 stage_progress 走）；仅会话内有效，不写入存档。
var pending_stage: int = 0

## 萌仙页 → 详情页的入参（change_scene 无法直接传参，跳转前写入，详情页读取后清空）。
var pending_hero_detail: String = ""
## 开局固定首发三蓝（战/射/法各一）：前两关不抽卡也能打，悟空改为中期测试模板不进首发。
const STARTER_TEAM: Array[String] = ["bastet", "hermes", "zhurong"]
## 存档结构版本：v2 起开局队伍为 3 蓝；v3 起新增英雄碎片与卡池累计抽数；
## v4 起英雄材料拆成「整卡 + 金档碎片」（旧 v3 碎片按 10 片/张折算成整卡）；
## v5 起仙元拆成「5 种职业仙元 + 通用仙元」，旧档单一仙元原值折成通用仙元（1:1，不损失）。
## v6 起 R2 法师「普罗米修斯」替换为「河伯」，旧档持有/等级/整卡/碎片/编队一并迁移。
const SAVE_VERSION: int = 6
var save_version: int = SAVE_VERSION
var team: Array[String] = ["bastet", "hermes", "zhurong"]
var owned_heroes: Array[String] = ["bastet", "hermes", "zhurong"]
var hero_levels: Dictionary = {}
var wall_level: int = 1
var weapon_level: int = 1

## 快捷阵容：4 套方案槽，每套存一组英雄 id；active_lineup 为当前选中槽位索引。
const LINEUP_SLOT_COUNT: int = 4
var lineup_slots: Array = [[], [], [], []]
var active_lineup: int = 0

## 羁绊生效门槛：橙品（rarity>=3）及以上才计入职业羁绊；蓝紫不计入。
const SYNERGY_MIN_RARITY: int = 3

const CLASS_LABEL: Dictionary = {
	"warrior": "战士", "ranger": "射手", "mage": "法师",
	"support": "辅助", "control": "控场",
}

## 同职业 ×2 羁绊规则（数值为虚构占位初值，后续调平衡）。
const CLASS_SYNERGY: Dictionary = {
	"warrior": { "need": 2, "desc": "全体对前排/近距离敌人伤害 +10%" },
	"ranger": { "need": 2, "desc": "全体攻速 +12%" },
	"mage": { "need": 2, "desc": "全体技能/奥义总伤害 +15%" },
	"support": { "need": 2, "desc": "全体攻击 +8%" },
	"control": { "need": 2, "desc": "全体对被控制/减速敌人伤害 +12%" },
}

## 混搭羁绊：按上阵不同职业种类触发（数值占位）。
const MIX_SYNERGY: Array = [
	{ "need_classes": 3, "desc": "上阵 3 种不同职业：全体总伤害 +5%" },
	{ "need_classes": 4, "desc": "上阵 4 种不同职业：全体总伤害 +10%" },
]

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
		"stamina":
			# 调试构建体力无限，不扣减；正式 release 正常扣除。
			if not OS.is_debug_build():
				stamina -= amount
				stamina_ts = int(Time.get_unix_time_from_system())
		"ticket": ticket -= amount
		"essence": essence -= amount
		"ore": ore -= amount
	resources_changed.emit()
	return true

## 按时间结算仙魄恢复（离线/在线通用）；满体力只刷新计时，不累计补发。
## 速率为占位初值（STAMINA_RECOVER_SECONDS 回 1 点），GDD 未定，后续调平衡。
func apply_stamina_recovery() -> void:
	var now: int = int(Time.get_unix_time_from_system())
	if stamina >= max_stamina:
		stamina_ts = now
		return
	if stamina_ts <= 0:
		stamina_ts = now
		return
	var elapsed: int = now - stamina_ts
	if elapsed < STAMINA_RECOVER_SECONDS:
		return
	var recover: int = elapsed / STAMINA_RECOVER_SECONDS
	stamina = mini(max_stamina, stamina + recover)
	if stamina >= max_stamina:
		stamina_ts = now
	else:
		# 保留不足一周期的余数，避免下次重复补发。
		stamina_ts = now - (elapsed % STAMINA_RECOVER_SECONDS)
	resources_changed.emit()

func _process(_delta: float) -> void:
	var now: int = int(Time.get_unix_time_from_system())
	if now - _stamina_check_ts >= 30:
		_stamina_check_ts = now
		apply_stamina_recovery()

func set_team(new_team: Array[String]) -> void:
	team = new_team.duplicate()
	for h in team:
		hero_levels[h] = hero_levels.get(h, 1)
	team_changed.emit()

func to_dict() -> Dictionary:
	return {
		"save_version": SAVE_VERSION,
		"coin": coin, "jade": jade, "stamina": stamina, "ticket": ticket,
		"essence": essence, "ore": ore, "stage_progress": stage_progress,
		"class_essence": class_essence,
		"team": team, "owned_heroes": owned_heroes, "hero_levels": hero_levels,
		"wall_level": wall_level, "weapon_level": weapon_level,
		"lineup_slots": lineup_slots, "active_lineup": active_lineup,
		"pity": pity_counter,
		"hero_shards": hero_shards, "hero_cards": hero_cards, "pool_pulls": pool_pulls,
		"stamina_ts": stamina_ts,
	}

func from_dict(d: Dictionary) -> void:
	save_version = int(d.get("save_version", 1))
	coin = int(d.get("coin", coin))
	jade = int(d.get("jade", jade))
	stamina = int(d.get("stamina", stamina))
	ticket = int(d.get("ticket", ticket))
	essence = int(d.get("essence", essence))
	# v5：旧档没有 class_essence，5 种职业仙元保持 0；旧 essence 原值直接作通用仙元（1:1）。
	var saved_ce: Variant = d.get("class_essence", {})
	if saved_ce is Dictionary:
		for k in class_essence.keys():
			class_essence[k] = int((saved_ce as Dictionary).get(k, 0))
	ore = int(d.get("ore", ore))
	stage_progress = int(d.get("stage_progress", stage_progress))
	var saved_team: Array = d.get("team", team)
	team.clear()
	team.append_array(saved_team)
	var saved_owned: Array = d.get("owned_heroes", owned_heroes)
	owned_heroes.clear()
	owned_heroes.append_array(saved_owned)
	hero_levels = d.get("hero_levels", hero_levels)
	wall_level = int(d.get("wall_level", wall_level))
	weapon_level = int(d.get("weapon_level", weapon_level))
	_lineup_from_dict(d.get("lineup_slots", []))
	active_lineup = clampi(int(d.get("active_lineup", active_lineup)), 0, LINEUP_SLOT_COUNT - 1)
	pity_counter = int(d.get("pity", pity_counter))
	var saved_shards: Variant = d.get("hero_shards", {})
	hero_shards = (saved_shards as Dictionary).duplicate() if saved_shards is Dictionary else {}
	var saved_cards: Variant = d.get("hero_cards", {})
	hero_cards = (saved_cards as Dictionary).duplicate() if saved_cards is Dictionary else {}
	pool_pulls = int(d.get("pool_pulls", 0))
	stamina_ts = int(d.get("stamina_ts", 0))
	# v1 旧档开局只有悟空一只，v2 起固定 3 蓝首发，这里做一次性补齐。
	if save_version < 2:
		_migrate_to_starter_team()
	# v3 只有碎片计数（非金 10 片/张、红 15、金 25），v4 起拆成整卡 + 金档碎片。
	if save_version < 4:
		_migrate_shards_to_cards()
	# v5→v6：普罗米修斯下线，河伯接替 R2 法师位。
	if save_version < 6:
		_migrate_prometheus_to_hebo()
	if save_version < SAVE_VERSION:
		save_version = SAVE_VERSION
	# 载入存档后按离线时长结算体力恢复（占位速率）；调试构建随后补满，不影响旁路。
	apply_stamina_recovery()
	# 调试构建载入存档后体力补满，避免测试时显示 0/被卡；正式 release 沿用存档值。
	if OS.is_debug_build():
		stamina = max_stamina
	resources_changed.emit()
	team_changed.emit()

## 旧档迁移：三名首发蓝将补进持有池；若队伍仍是旧的「单悟空/空队」，替换为 3 蓝首发。
## 悟空不删（老档已持有就留着，方便继续用测试模板），只是不再占开局队伍。
func _migrate_to_starter_team() -> void:
	for hid in STARTER_TEAM:
		if not owned_heroes.has(hid):
			owned_heroes.append(hid)
		hero_levels[hid] = int(hero_levels.get(hid, 1))
	var is_old_default := team.is_empty() or (team.size() == 1 and team[0] == "sunwukong")
	if is_old_default:
		team = STARTER_TEAM.duplicate()
		for hid in team:
			hero_levels[hid] = int(hero_levels.get(hid, 1))

## v3→v4 存档迁移：旧档只有碎片总数，按旧口径折成整卡。
## 非金档（蓝紫橙红）旧值 10 片/张（红 15 片也给 1 张，剩余零头丢弃）；金档保留碎片，满 15 片当场兑成整卡。
func _migrate_shards_to_cards() -> void:
	var per_card := _shards_per_card()
	var legacy_per := 10
	var rest: Dictionary = {}
	for key in hero_shards.keys():
		var hid := str(key)
		var n := int(hero_shards[key])
		if n <= 0:
			continue
		var rarity := int(DataRegistry.hero(hid).get("rarity", 1))
		if rarity >= 5:
			var gold_cards := n / per_card
			if gold_cards > 0:
				hero_cards[hid] = hero_cards_of(hid) + gold_cards
			rest[hid] = n % per_card
		else:
			var cards := n / legacy_per
			if cards > 0:
				hero_cards[hid] = hero_cards_of(hid) + cards
	hero_shards = rest

## v5→v6 存档迁移：普罗米修斯 → 河伯。
## 持有、队伍、等级、整卡、碎片、编队槽全部改键；两边都有时取较高等级、材料相加。
func _migrate_prometheus_to_hebo() -> void:
	var old := "prometheus"
	var new := "hebo"
	for i in owned_heroes.size():
		if owned_heroes[i] == old:
			owned_heroes[i] = new
	var owned_seen: Array[String] = []
	for hid in owned_heroes:
		if not owned_seen.has(hid):
			owned_seen.append(hid)
	owned_heroes = owned_seen
	for i in team.size():
		if team[i] == old:
			team[i] = new
	var team_seen: Array[String] = []
	for hid in team:
		if not team_seen.has(hid):
			team_seen.append(hid)
	team = team_seen
	if hero_levels.has(old):
		hero_levels[new] = maxi(int(hero_levels.get(new, 1)), int(hero_levels[old]))
		hero_levels.erase(old)
	for bucket in [hero_cards, hero_shards]:
		if bucket.has(old):
			bucket[new] = int(bucket.get(new, 0)) + int(bucket[old])
			bucket.erase(old)
	for slot in lineup_slots:
		if slot is Array:
			for i in slot.size():
				if slot[i] == old:
					slot[i] = new

func _lineup_from_dict(raw: Variant) -> void:
	lineup_slots = [[], [], [], []]
	if raw is Array:
		for i in mini(raw.size(), LINEUP_SLOT_COUNT):
			if raw[i] is Array:
				lineup_slots[i] = (raw[i] as Array).duplicate()

# ---- 派生数值（占位成长公式，后期调平衡）----

func hero_level(id: String) -> int:
	return int(hero_levels.get(id, 1))

func hero_atk(id: String) -> float:
	return hero_atk_at(id, hero_level(id))

func hero_atk_at(id: String, lvl: int) -> float:
	var base: float = float(DataRegistry.hero(id).get("base_atk", 10))
	var hero_g: float = float(DataRegistry.balance_at("growth.hero_atk_per_level", 0.12))
	var late_g: float = float(DataRegistry.balance_at("growth.hero_atk_per_level_late", 0.08))
	var wpn_g: float = float(DataRegistry.balance_at("growth.weapon_atk_per_level", 0.08))
	# 11 级起成长减半（0.08/级），避免满级把前期「3~4 发一只」的基准打穿。
	var early_steps: int = mini(lvl, 10) - 1
	var late_steps: int = maxi(0, lvl - 10)
	var hero_mult: float = 1.0 + hero_g * early_steps + late_g * late_steps
	return base * hero_mult * (1.0 + wpn_g * (weapon_level - 1))

## 英雄生命：heroes.json 的 hp 为 1 级基准，hp_growth 为每级成长（默认 6%）。
## 战斗改为 5 人物血量制后，生命是承伤主体；怪物停在炮台前持续攻击，归零即倒下。
func hero_hp(id: String) -> int:
	return hero_hp_at(id, hero_level(id))

func hero_hp_at(id: String, lvl: int) -> int:
	var base: float = float(DataRegistry.hero(id).get("hp", 150))
	var g: float = float(DataRegistry.hero(id).get("hp_growth", 0.06))
	var global_mult: float = float(DataRegistry.balance_at("combat.hero_hp_mult", 1.0))
	return int(round(base * (1.0 + g * maxi(0, lvl - 1)) * global_mult))

## 技能槽（第三个槽）在 5 级解锁；普攻 1 级可用、被动常驻。
const HERO_SKILL_UNLOCK_LEVEL: int = 5

func hero_skill_unlocked(id: String) -> bool:
	return hero_level(id) >= HERO_SKILL_UNLOCK_LEVEL

## 英雄六档里程碑：返回 6 条（含 unlocked 标记），供详情页与战斗读取。
## 口径：5 解锁技能 / 10 普攻 I / 15 技能强化 / 20 职业挂件 / 25 被动强化 / 30 普攻 II。
func hero_milestones(id: String) -> Array:
	var rows: Array = DataRegistry.hero(id).get("milestones", [])
	var lvl := hero_level(id)
	var out: Array = []
	for row in rows:
		var item: Dictionary = (row as Dictionary).duplicate(true)
		item["unlocked"] = lvl >= int(item.get("level", 999))
		out.append(item)
	return out

## 汇总已解锁档位的 stats（战斗侧一次性读取；level_override 供自检用）。
func hero_milestone_stats(id: String, level_override: int = -1) -> Dictionary:
	var lvl := hero_level(id)
	if level_override >= 0:
		lvl = level_override
	var out: Dictionary = {}
	for row in DataRegistry.hero(id).get("milestones", []):
		if lvl < int(row.get("level", 999)):
			continue
		var st: Dictionary = row.get("stats", {})
		for k in st:
			out[k] = float(out.get(k, 0.0)) + float(st[k])
	return out

func wall_max_hp() -> int:
	var wall_g: float = float(DataRegistry.balance_at("growth.wall_hp_per_level", 0.15))
	return int(100 * (1.0 + wall_g * (wall_level - 1)))

func upgrade_hero_level(id: String) -> void:
	hero_levels[id] = hero_level(id) + 1
	resources_changed.emit()

# ---- 队伍编队 ----

const MAX_TEAM_SIZE: int = 5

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

## 汇总当前上阵队伍的攻击 / 人数（萌仙不承伤，无生命属性）。
func team_total_power() -> Dictionary:
	var total_atk := 0.0
	for h in team:
		total_atk += hero_atk(h)
	return { "atk": int(round(total_atk)), "count": team.size() }

# ---- 快捷阵容（方案槽保存 / 套用）----

func lineup_at(slot: int) -> Array:
	if slot < 0 or slot >= LINEUP_SLOT_COUNT:
		return []
	return (lineup_slots[slot] as Array).duplicate()

## 把当前队伍存入指定方案槽，并设为当前方案。
func save_lineup(slot: int) -> Dictionary:
	if slot < 0 or slot >= LINEUP_SLOT_COUNT:
		return { "ok": false, "reason": "槽位无效" }
	lineup_slots[slot] = team.duplicate()
	active_lineup = slot
	team_changed.emit()
	return { "ok": true, "reason": "已保存到方案 %d" % (slot + 1) }

## 套用指定方案槽保存的队伍。
func apply_lineup(slot: int) -> Dictionary:
	if slot < 0 or slot >= LINEUP_SLOT_COUNT:
		return { "ok": false, "reason": "槽位无效" }
	var saved: Array = lineup_at(slot)
	if saved.is_empty():
		return { "ok": false, "reason": "该方案尚未保存" }
	set_team(saved)
	active_lineup = slot
	team_changed.emit()
	return { "ok": true, "reason": "已套用方案 %d" % (slot + 1) }

# ---- 职业羁绊（激活判定，数值占位；不参与实战结算）----

func _hero_class(id: String) -> String:
	return str(DataRegistry.hero(id).get("class", ""))

## 统计当前队伍的职业分布与各羁绊激活状态。
## 仅橙品（rarity>=SYNERGY_MIN_RARITY）及以上计入。
func synergy_report() -> Dictionary:
	var counts: Dictionary = {}
	var distinct: Array = []
	for h in team:
		var data := DataRegistry.hero(h)
		if int(data.get("rarity", 1)) < SYNERGY_MIN_RARITY:
			continue
		var cls := str(data.get("class", ""))
		if cls == "":
			continue
		counts[cls] = int(counts.get(cls, 0)) + 1
		if not distinct.has(cls):
			distinct.append(cls)

	var rules: Array = []
	for cls in CLASS_SYNERGY:
		var rule: Dictionary = CLASS_SYNERGY[cls]
		var need := int(rule["need"])
		var cnt := int(counts.get(cls, 0))
		rules.append({
			"kind": "class", "class": cls,
			"label": str(CLASS_LABEL.get(cls, cls)),
			"need": need, "count": cnt,
			"desc": str(rule["desc"]), "active": cnt >= need,
		})
	for mix in MIX_SYNERGY:
		var need_cls := int(mix["need_classes"])
		rules.append({
			"kind": "mix", "need_classes": need_cls,
			"count": distinct.size(), "desc": str(mix["desc"]),
			"active": distinct.size() >= need_cls,
		})
	return { "counts": counts, "distinct": distinct, "rules": rules }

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

const HERO_LEVEL_CAP: int = 30
const WALL_LEVEL_CAP: int = 10
const WEAPON_LEVEL_CAP: int = 10

func hero_level_cap() -> int:
	return int(DataRegistry.balance_at("level_cap.hero", HERO_LEVEL_CAP))

func wall_level_cap() -> int:
	return int(DataRegistry.balance_at("level_cap.wall", WALL_LEVEL_CAP))

func weapon_level_cap() -> int:
	return int(DataRegistry.balance_at("level_cap.weapon", WEAPON_LEVEL_CAP))

## 金档碎片合成比例：15 片 = 1 张整卡（配置见 gacha.shards_per_card）。
func _shards_per_card() -> int:
	return maxi(1, int(DataRegistry.balance_at("gacha.shards_per_card", 15)))

## 供界面显示「碎片 x/15」用的公开比例。
func hero_shards_per_card() -> int:
	return _shards_per_card()

## 英雄升级费用（存档 v4 口径）：只吃「同名整卡 + 卡池产出的仙元」，金币不参与。
## 分档口径（测试期，后续要改）按「当前等级所在档位」取值：
##   1-4 级 10 张 / 5-9 级 30 / 10-14 级 50 / 15-19 级 90 / 20-24 级 120，仙元同档同步。
## 曲线配置在 balance.json 的 gacha.upgrade_tiers，缺配置时回退 gacha.upgrade_card / upgrade_essence。
func hero_upgrade_cost(id: String) -> Dictionary:
	var lv := hero_level(id)
	var tiers: Variant = DataRegistry.balance_at("gacha.upgrade_tiers", [])
	if tiers is Array:
		for row in (tiers as Array):
			if not (row is Dictionary):
				continue
			var d: Dictionary = row
			if lv >= int(d.get("from", 0)) and lv <= int(d.get("to", 0)):
				return { "card": int(d.get("card", 1)), "essence": int(d.get("essence", 0)) }
	var card: int = int(DataRegistry.balance_at("gacha.upgrade_card", 1))
	var essence: int = int(DataRegistry.balance_at("gacha.upgrade_essence", 20))
	return { "card": card, "essence": essence }

## 当前持有整卡数 / 升到下一级所需张数，供卡片进度条使用。
## capped 为真表示已满级（此时 need 取满级前一级的消耗，仅作条宽兜底）。
func hero_card_progress(id: String) -> Dictionary:
	var have := hero_cards_of(id)
	var capped := hero_level(id) >= hero_level_cap()
	var need: int = 0
	if not capped:
		need = int(hero_upgrade_cost(id)["card"])
	else:
		# 满级：用「满级那一档」的消耗当分母，条显示为满格。
		var lv := hero_level(id)
		var probe := { "card": 120 }
		var tiers: Variant = DataRegistry.balance_at("gacha.upgrade_tiers", [])
		if tiers is Array:
			for row in (tiers as Array):
				if not (row is Dictionary):
					continue
				var d: Dictionary = row
				if lv - 1 >= int(d.get("from", 0)) and lv - 1 <= int(d.get("to", 0)):
					probe = d
					break
		need = int(probe.get("card", 120))
	need = maxi(1, need)
	return {
		"have": have,
		"need": need,
		"ratio": 1.0 if capped else clampf(float(have) / float(need), 0.0, 1.0),
		"capped": capped,
	}

func hero_cards_of(id: String) -> int:
	return int(hero_cards.get(id, 0))

func add_hero_cards(id: String, amount: int) -> void:
	if id == "" or amount <= 0:
		return
	hero_cards[id] = hero_cards_of(id) + amount
	resources_changed.emit()

func spend_hero_cards(id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if hero_cards_of(id) < amount:
		return false
	hero_cards[id] = hero_cards_of(id) - amount
	resources_changed.emit()
	return true

func hero_shards_of(id: String) -> int:
	return int(hero_shards.get(id, 0))

## 金档碎片入账：满 shards_per_card 片自动合成 1 张整卡，余数留到下次。
func add_hero_shards(id: String, amount: int) -> void:
	if id == "" or amount <= 0:
		return
	var per := _shards_per_card()
	var total := hero_shards_of(id) + amount
	var made := total / per
	hero_shards[id] = total % per
	if made > 0:
		hero_cards[id] = hero_cards_of(id) + made
	resources_changed.emit()

## 是否满足升级条件（等级上限 / 整卡 / 仙元合计），供界面显示按钮可用态。
func hero_can_upgrade(id: String) -> bool:
	if hero_level(id) >= hero_level_cap():
		return false
	var cost := hero_upgrade_cost(id)
	if hero_cards_of(id) < int(cost["card"]):
		return false
	return hero_essence_pool(id) >= int(cost["essence"])

# ---- 职业仙元（v5）----

func hero_class_of(id: String) -> String:
	return String(DataRegistry.hero(id).get("class", ""))

func class_essence_of(cls: String) -> int:
	return int(class_essence.get(cls, 0))

func add_class_essence(cls: String, amount: int) -> void:
	if cls == "" or amount <= 0:
		return
	class_essence[cls] = class_essence_of(cls) + amount
	resources_changed.emit()

func spend_class_essence(cls: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var own := class_essence_of(cls)
	if own < amount:
		return false
	class_essence[cls] = own - amount
	resources_changed.emit()
	return true

## 某英雄当前可用的仙元总量（本职业 + 通用），供界面判断是否够升。
func hero_essence_pool(id: String) -> int:
	return class_essence_of(hero_class_of(id)) + essence

## 扣英雄升级仙元：先扣本职业，不足部分用通用仙元 1:1 补；总量不足则整体失败不扣。
## 返回扣费明细，供升级失败时按原路回滚。
func spend_hero_essence(id: String, amount: int) -> Dictionary:
	if amount <= 0:
		return { "ok": true, "class": 0, "generic": 0 }
	var cls := hero_class_of(id)
	var own := class_essence_of(cls)
	if own + essence < amount:
		return { "ok": false, "class": 0, "generic": 0 }
	var from_class: int = mini(own, amount)
	var from_generic: int = amount - from_class
	if from_class > 0:
		class_essence[cls] = own - from_class
	if from_generic > 0:
		essence -= from_generic
	resources_changed.emit()
	return { "ok": true, "class": from_class, "generic": from_generic }

## 失败回滚：把 spend_hero_essence 扣掉的额度按「职业 / 通用」原路退回。
func refund_hero_essence(id: String, from_class: int, from_generic: int) -> void:
	var cls := hero_class_of(id)
	if from_class > 0:
		class_essence[cls] = class_essence_of(cls) + from_class
	if from_generic > 0:
		essence += from_generic
	resources_changed.emit()

func try_upgrade_hero(id: String) -> Dictionary:
	if hero_level(id) >= hero_level_cap():
		return { "ok": false, "reason": "已达等级上限" }
	var cost := hero_upgrade_cost(id)
	if hero_cards_of(id) < int(cost["card"]):
		return { "ok": false, "reason": "整卡不足（需 %d 张）" % int(cost["card"]) }
	if hero_essence_pool(id) < int(cost["essence"]):
		return { "ok": false, "reason": "仙元不足（本职业 %d，通用 %d，需 %d）" % [
			class_essence_of(hero_class_of(id)), essence, int(cost["essence"])
		] }
	spend_hero_cards(id, int(cost["card"]))
	var paid := spend_hero_essence(id, int(cost["essence"]))
	if not bool(paid.get("ok", false)):
		add_hero_cards(id, int(cost["card"])) # 回滚整卡
		return { "ok": false, "reason": "仙元不足" }
	upgrade_hero_level(id)
	return { "ok": true, "reason": "升级成功" }

## 城墙升级费用：金币 + 陨铁，提升防线血量。
func wall_upgrade_cost() -> Dictionary:
	var coin_per := int(DataRegistry.balance_at("economy.wall_weapon_coin_per_level", 18))
	var coin := coin_per * wall_level
	var ore := wall_level
	return { "coin": coin, "ore": ore }

func try_upgrade_wall() -> Dictionary:
	if wall_level >= wall_level_cap():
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
	var coin_per := int(DataRegistry.balance_at("economy.wall_weapon_coin_per_level", 18))
	var coin := coin_per * weapon_level
	var ore := weapon_level
	return { "coin": coin, "ore": ore }

func try_upgrade_weapon() -> Dictionary:
	if weapon_level >= weapon_level_cap():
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

## 测试专用固定蓝队（rarity=1，战/射/法/控/辅各一）。
const TEST_TEAM: Array[String] = ["bastet", "hermes", "zhurong", "loki", "jiangziya"]

# ---- 调试辅助（仅调试面板调用；正式 release 不暴露入口，不改变默认初始值）----

## 解锁注册表内全部英雄（不直接改 team，仅加入持有池）。
func debug_unlock_all() -> void:
	for h in DataRegistry.all_heroes():
		var hid := str(h.get("id", ""))
		if hid == "":
			continue
		if not owned_heroes.has(hid):
			owned_heroes.append(hid)
		hero_levels[hid] = hero_levels.get(hid, 1)
	team_changed.emit()

## 材料拉满（仙魄回满上限，其余给大额测试值；非金英雄补 50 张整卡，金档补 100 片碎片）。
func debug_fill_resources() -> void:
	coin = 99999
	jade = 99999
	stamina = max_stamina
	ticket = 99999
	essence = 99999
	ore = 99999
	for k in class_essence.keys():
		class_essence[k] = 99999
	for h in owned_heroes:
		if int(DataRegistry.hero(h).get("rarity", 1)) >= 5:
			add_hero_shards(h, 100)
		else:
			add_hero_cards(h, 50)
	resources_changed.emit()

## 按普攻流派去重取前 MAX_TEAM_SIZE 名英雄满编，便于一次核对多种炮台机制；不足时补已持有英雄。
func debug_fill_team() -> void:
	var picked: Array[String] = []
	var seen_tags := {}
	for h in DataRegistry.all_heroes():
		var hid := str(h.get("id", ""))
		if hid == "":
			continue
		var tag := str(h.get("style_tag", ""))
		if seen_tags.has(tag):
			continue
		seen_tags[tag] = true
		picked.append(hid)
		if picked.size() >= MAX_TEAM_SIZE:
			break
	for h in owned_heroes:
		if picked.size() >= MAX_TEAM_SIZE:
			break
		if not picked.has(h):
			picked.append(h)
	set_team(picked)

## 养成拉满：城墙/武器满级，全部持有英雄满级。
func debug_max_levels() -> void:
	wall_level = wall_level_cap()
	weapon_level = weapon_level_cap()
	for h in owned_heroes:
		hero_levels[h] = hero_level_cap()
	resources_changed.emit()

## 内存态恢复到出厂默认（配合清空调试存档使用）。
func debug_reset_to_default() -> void:
	coin = 200
	jade = 60
	stamina = max_stamina
	ticket = 3
	essence = 0
	ore = 0
	for k in class_essence.keys():
		class_essence[k] = 0
	stage_progress = 1
	team = STARTER_TEAM.duplicate()
	owned_heroes = STARTER_TEAM.duplicate()
	hero_levels = { "bastet": 1, "hermes": 1, "zhurong": 1 }
	wall_level = 1
	weapon_level = 1
	lineup_slots = [[], [], [], []]
	active_lineup = 0
	hero_shards = {}
	hero_cards = {}
	pool_pulls = 0
	pity_counter = 0
	save_version = SAVE_VERSION
	resources_changed.emit()
	team_changed.emit()

## 套用测试预设：蓝队 5 人（不拉养成等级）+ 怪物数量×3、血量×5 + 资源拉满。仅调试面板调用。
func debug_apply_test_preset() -> void:
	for hid in TEST_TEAM:
		if not owned_heroes.has(hid):
			owned_heroes.append(hid)
		hero_levels[hid] = hero_levels.get(hid, 1)
	set_team(TEST_TEAM)
	coin = 999999
	jade = 999999
	ticket = 999999
	stamina = max_stamina
	test_count_mult = 3
	test_hp_mult = 5.0
	resources_changed.emit()
	team_changed.emit()

## 还原测试难度倍率为正式值；队伍与资源不在此还原（走既有重置调试存档）。
func debug_clear_test_preset() -> void:
	test_count_mult = 1
	test_hp_mult = 1.0
