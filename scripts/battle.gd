extends Control
## 战斗场景（第一批）：波次出怪、5 炮台自动普攻、普攻能量条、局内三选一英雄成长、技能独立冷却释放。
## 数值均为虚构占位初值，后续统一调平衡；英雄不承伤。

signal battle_finished(victory: bool, rewards: Dictionary)

const VIEW_W := 720.0
const VIEW_H := 1280.0
const MAX_TURRETS: int = 5
const TURRET_Y := 1180.0

const STYLE_LABEL := {
	"crit": "暴击流", "atk_speed": "迅疾流", "burn": "灼烧流", "control": "控场流",
	"explode": "崩裂流", "pierce": "穿甲流", "slow": "寒霜流", "shield": "护佑流",
	"multishot": "连击流", "aura_atk": "战阵流", "chain": "雷霆流", "burst": "狂战流",
	"deferred": "预留"
}

const STYLE_DESC := {
	"crit": "暴击率与暴伤提升",
	"atk_speed": "出手速度提升",
	"burn": "灼烧伤害与时长提升",
	"control": "停顿概率与时长提升",
	"explode": "爆炸范围与溅射提升",
	"pierce": "穿透与命中伤害提升",
	"slow": "减速比例与时长提升",
	"shield": "护塔护盾上限提升",
	"multishot": "分身副弹伤害提升",
	"aura_atk": "本人攻击提升",
	"chain": "连锁跳跃与衰减提升",
	"burst": "爆发攻击提升",
	"deferred": "预留方向"
}

var level: Dictionary = {}
var enemies: Array = []
var projectiles: Array = []
var spawn_queue: Array = []
var turrets: Array = []

var wall_hp: int = 100
var wall_max: int = 100
var wall_shield: int = 0
var gold: int = 0
var exp: int = 0
var exp_next: int = 3

## 队伍级常驻光环（由 aura 类技能解锁后累加，与普攻能量无关）。
var _team_atk_mult: float = 0.0
var _team_speed_mult: float = 0.0

var _spawn_timer: float = 0.0
var _running: bool = true

@onready var world: Node2D = $World
@onready var hud: Control = $Hud

var _wall_bar: ColorRect
var _wall_label: Label
var _wave_label: Label
var _gold_label: Label

func _ready() -> void:
	_setup_level()
	_build_hud()
	_build_spawn_queue()

func _setup_level() -> void:
	var stage := GameState.stage_progress
	level = DataRegistry.level_by_stage(stage)
	if level.is_empty():
		level = DataRegistry.levels()[0]
	wall_max = GameState.wall_max_hp()
	wall_hp = wall_max
	_build_turrets()

## 为编队中全部上阵英雄各建一座独立炮台（最多 MAX_TURRETS 座）。
func _build_turrets() -> void:
	turrets.clear()
	var ids: Array = GameState.team.duplicate()
	if ids.is_empty():
		ids.append("sunwukong")
	var count: int = mini(ids.size(), MAX_TURRETS)
	for i in count:
		var hero_id := String(ids[i])
		var hero_data := DataRegistry.hero(hero_id)
		if hero_data.is_empty():
			hero_id = "sunwukong"
			hero_data = DataRegistry.hero(hero_id)
		var energy: Dictionary = hero_data.get("energy", {})
		var atk: float = GameState.hero_atk(hero_id)
		var interval: float = float(hero_data.get("attack_interval", 0.8))
		var pos := _turret_slot(i, count)
		var turret := {
			"id": hero_id,
			"data": hero_data,
			"atk_base": atk,
			"interval_base": interval,
			"pos": pos,
			"fire_timer": randf_range(0.0, interval),
			"emoji": String(hero_data.get("emoji", "⭐")),
			# 普攻能量条：耗尽停火，回满恢复；普攻/流派牌不改动能量。
			"energy": float(energy.get("max", 100)),
			"energy_max": float(energy.get("max", 100)),
			"energy_cost": float(energy.get("cost", 12)),
			"energy_regen": float(energy.get("regen", 16)),
			"exhausted": false,
			# 局内成长层
			"atk_stack": 0,
			"style_stack": 0,
			# 技能：一次性解锁，独立固定冷却循环自动释放
			"skill_unlocked": false,
			"skill_cd": 0.0,
			"burst_until": 0.0,
			"burst_atk_mult": 0.0,
			"burst_speed_mult": 0.0,
		}
		turrets.append(turret)
		_spawn_turret_node(turret)

## 底部一排均匀排布炮台槽位。
func _turret_slot(index: int, count: int) -> Vector2:
	var x: float = VIEW_W * 0.5
	if count == 1:
		x = VIEW_W * 0.5
	elif count == 2:
		x = VIEW_W * (0.35 if index == 0 else 0.65)
	elif count == 3:
		x = VIEW_W * (0.25 if index == 0 else (0.5 if index == 1 else 0.75))
	elif count == 4:
		x = VIEW_W * (0.2 if index == 0 else (0.4 if index == 1 else (0.6 if index == 2 else 0.8)))
	else:
		x = VIEW_W * (0.15 if index == 0 else (0.325 if index == 1 else (0.5 if index == 2 else (0.675 if index == 3 else 0.85))))
	return Vector2(x, TURRET_Y)

## 在场上绘制炮台标识（占位：色块 + 英雄表情），便于区分多座炮台。
func _spawn_turret_node(turret: Dictionary) -> void:
	var node := ColorRect.new()
	node.size = Vector2(64, 64)
	node.position = Vector2(turret["pos"].x - 32.0, turret["pos"].y - 32.0)
	node.color = Color(0.35, 0.55, 0.95, 0.9)
	var label := Label.new()
	label.text = String(turret["emoji"])
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	node.add_child(label)
	world.add_child(node)
	turret["node"] = node

func _build_spawn_queue() -> void:
	spawn_queue.clear()
	for wave in level.get("waves", []):
		var enemy_id: String = wave.get("enemy", "nian_shou")
		var count: int = int(wave.get("count", 1))
		var gap: float = float(wave.get("gap", 1.0))
		for i in count:
			spawn_queue.append({ "id": enemy_id, "delay": gap * i })
	if String(level.get("boss_id", "")) != "":
		spawn_queue.append({ "id": level["boss_id"], "delay": 1.5 })

# ---------- 生命周期 ----------

func _exit_tree() -> void:
	# 出树即停进程并清空动态集合，避免场景切换后残留回调/引用触达已释放节点。
	_running = false
	set_process(false)
	enemies.clear()
	projectiles.clear()
	turrets.clear()
	spawn_queue.clear()

func _process(delta: float) -> void:
	if not _running:
		return
	_process_spawn(delta)
	_process_enemies(delta)
	_process_fire(delta)
	_process_skills(delta)
	_process_projectiles(delta)
	_check_end()

func _process_spawn(delta: float) -> void:
	if spawn_queue.is_empty():
		return
	var next: Dictionary = spawn_queue[0]
	next["delay"] = float(next["delay"]) - delta
	if float(next["delay"]) <= 0.0:
		spawn_queue.pop_front()
		_spawn_enemy(next["id"])

func _spawn_enemy(enemy_id: String) -> void:
	var data := DataRegistry.enemy(enemy_id)
	if data.is_empty():
		return
	var node := ColorRect.new()
	node.size = Vector2(float(data.get("size", 44)), float(data.get("size", 44)))
	node.position = Vector2(randf_range(170.0, 550.0), -60.0)
	node.color = Color(0.85, 0.45, 0.45)
	var label := Label.new()
	label.text = String(data.get("emoji", "👾"))
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 26)
	node.add_child(label)
	world.add_child(node)

	var hp := float(data.get("hp", 40))
	enemies.append({
		"node": node, "label": label, "data": data,
		"hp": hp, "max_hp": hp,
		"speed": float(data.get("speed", 50)),
		"slow_pct": 0.0, "slow_until": 0.0,
		"stun_until": 0.0,
		"burn_until": 0.0, "burn_dps": 0.0,
		"dead": false
	})

func _process_enemies(delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for e in enemies:
		if e["dead"]:
			continue
		if now < float(e["burn_until"]):
			_apply_damage(e, float(e["burn_dps"]) * delta, true)
		if now < float(e["stun_until"]):
			continue  # 被停顿，本帧不移动
		var spd: float = e["speed"]
		if now < float(e["slow_until"]):
			spd *= (1.0 - float(e["slow_pct"]))
		e["node"].position.y += spd * delta
		if e["node"].position.y > VIEW_H - 60.0:
			_wall_hit(int(e["data"].get("atk", 6)))
			_kill_enemy(e, false)

func _wall_hit(damage: int) -> void:
	var remain := damage
	if wall_shield > 0:
		var absorbed: int = mini(wall_shield, remain)
		wall_shield -= absorbed
		remain -= absorbed
	wall_hp -= remain
	_update_hud()
	if wall_hp <= 0:
		wall_hp = 0
		_finish(false)

# ---------- 派生数值 ----------

func _now_sec() -> float:
	return Time.get_ticks_msec() / 1000.0

func _is_burst(t: Dictionary) -> bool:
	return _now_sec() < float(t["burst_until"])

func _atk_of(t: Dictionary) -> float:
	var mult := 1.0 + 0.10 * int(t["atk_stack"]) + _team_atk_mult
	if _is_burst(t):
		mult += float(t["burst_atk_mult"])
	return float(t["atk_base"]) * mult

func _interval_of(t: Dictionary) -> float:
	var speed_mult := _team_speed_mult
	if String(t["data"].get("style_tag", "")) == "atk_speed":
		speed_mult += 0.05 * int(t["style_stack"])
	if _is_burst(t):
		speed_mult += float(t["burst_speed_mult"])
	return float(t["interval_base"]) / (1.0 + speed_mult)

## 汇总本人普攻/流派/已解锁技能提供的子弹参数（占位增量，后续调平衡）。
func _mods_of(t: Dictionary) -> Dictionary:
	var mods := {
		"crit_rate": 0.05, "crit_dmg_mult": 0.0,
		"pierce": 0, "explode_radius": 0.0, "explode_mult": 0.0,
		"chain": 0, "chain_radius": 0.0, "chain_mult": 0.0,
		"slow_pct": 0.0, "slow_duration": 0.0,
		"burn_dps": 0.0, "burn_duration": 0.0,
		"stun_chance": 0.0, "stun_duration": 0.0,
	}
	var tag := String(t["data"].get("style_tag", ""))
	var layers := int(t["style_stack"])
	match tag:
		"crit":
			mods["crit_rate"] += 0.04 * layers
			mods["crit_dmg_mult"] += 0.08 * layers
		"burn":
			mods["burn_dps"] += 0.15 * layers
			mods["burn_duration"] += 0.2 * layers
		"control":
			mods["stun_chance"] += 0.05 * layers
			mods["stun_duration"] += 0.1 * layers
		"explode":
			mods["explode_radius"] += 0.10 * layers
			mods["explode_mult"] += 0.08 * layers
		"pierce":
			mods["pierce"] += int(0.25 * layers)
			mods["crit_dmg_mult"] += 0.08 * layers
		"slow":
			mods["slow_pct"] += 0.05 * layers
			mods["slow_duration"] += 0.15 * layers
		"chain":
			mods["chain"] += int(0.1 * layers)
			mods["chain_mult"] += 0.05 * layers
	# 已解锁技能的常驻方向参数并入普攻子弹（技能主动效果另走冷却触发）。
	if bool(t["skill_unlocked"]):
		var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
		match String(eff.get("type", "")):
			"burn":
				mods["burn_dps"] += float(eff.get("burn_dps", 0.0))
				mods["burn_duration"] = max(float(mods["burn_duration"]), float(eff.get("burn_duration", 0.0)))
			"slow":
				mods["slow_pct"] += float(eff.get("slow_pct", 0.0))
				mods["slow_duration"] = max(float(mods["slow_duration"]), float(eff.get("slow_duration", 0.0)))
			"stun":
				mods["stun_chance"] += float(eff.get("stun_chance", 0.0))
				mods["stun_duration"] = max(float(mods["stun_duration"]), float(eff.get("stun_duration", 0.0)))
	return mods

# ---------- 普攻与能量 ----------

func _process_fire(delta: float) -> void:
	for t in turrets:
		# 能量恢复：耗尽后须回满才恢复普攻；普攻/流派牌不碰能量。
		var energy: float = float(t["energy"])
		if energy < float(t["energy_max"]):
			energy = minf(float(t["energy_max"]), energy + float(t["energy_regen"]) * delta)
			t["energy"] = energy
			if energy >= float(t["energy_max"]):
				t["exhausted"] = false
		t["fire_timer"] = float(t["fire_timer"]) - delta
		if bool(t["exhausted"]) or float(t["fire_timer"]) > 0.0:
			continue
		if energy < float(t["energy_cost"]):
			continue
		var target = _nearest_enemy()
		if target == null:
			continue
		t["fire_timer"] = _interval_of(t)
		_shoot(t, target, {}, 1.0, false)
		t["energy"] = energy - float(t["energy_cost"])
		if float(t["energy"]) <= 0.0:
			t["exhausted"] = true

func _nearest_enemy():
	var best = null
	var best_y := INF
	for e in enemies:
		if e["dead"]:
			continue
		if e["node"].position.y < best_y:
			best_y = e["node"].position.y
			best = e
	return best

func _shoot(t: Dictionary, target: Dictionary, over: Dictionary, damage_mult: float, force_crit: bool) -> void:
	var mods := _mods_of(t)
	for k in over:
		mods[k] = over[k]
	var damage := _atk_of(t) * damage_mult
	var crit := force_crit or (randf() < float(mods.get("crit_rate", 0.05)))
	if crit:
		damage *= (1.5 + float(mods.get("crit_dmg_mult", 0.0)))
	var node := ColorRect.new()
	node.size = Vector2(12, 12)
	node.position = t["pos"]
	node.color = Color(1, 0.9, 0.3)
	world.add_child(node)
	projectiles.append({
		"node": node, "target": target, "damage": damage,
		"crit": crit, "pierce": int(mods.get("pierce", 0)),
		"explode_radius": float(mods.get("explode_radius", 0.0)),
		"explode_mult": float(mods.get("explode_mult", 0.0)),
		"chain": int(mods.get("chain", 0)),
		"chain_radius": float(mods.get("chain_radius", 90.0)),
		"chain_mult": float(mods.get("chain_mult", 0.55)),
		"slow_pct": float(mods.get("slow_pct", 0.0)),
		"slow_duration": float(mods.get("slow_duration", 0.0)),
		"burn_dps": float(mods.get("burn_dps", 0.0)),
		"burn_duration": float(mods.get("burn_duration", 0.0)),
		"stun_chance": float(mods.get("stun_chance", 0.0)),
		"stun_duration": float(mods.get("stun_duration", 0.0))
	})

func _process_projectiles(delta: float) -> void:
	var speed := 620.0
	for p in projectiles:
		if not is_instance_valid(p["node"]):
			continue
		var target = p["target"]
		var dest: Vector2
		if target != null and not target["dead"] and is_instance_valid(target["node"]):
			dest = target["node"].position + target["node"].size * 0.5
		else:
			dest = p["node"].position + Vector2(0, -1)
		var dir: Vector2 = dest - p["node"].position
		if dir.length() < 14.0:
			_hit_projectile(p, target)
			p["node"].queue_free()
			continue
		p["node"].position += dir.normalized() * speed * delta

func _hit_projectile(p: Dictionary, target: Dictionary) -> void:
	if target != null and not target["dead"]:
		_apply_damage(target, float(p["damage"]), false)
		_apply_debuff(target, p)
		if float(p["explode_radius"]) > 0.0:
			_explode(target, float(p["explode_radius"]), float(p["damage"]) * float(p["explode_mult"]))
		_chain(p, target)

## 连锁：在半径内就近跳跃，伤害逐跳衰减。
func _chain(p: Dictionary, first: Dictionary) -> void:
	var jumps := int(p["chain"])
	if jumps <= 0 or first == null:
		return
	var hit: Array = [first]
	var cur = first
	for j in jumps:
		var next = _nearest_in_radius(cur, float(p["chain_radius"]), hit)
		if next == null:
			break
		var mult: float = float(p["chain_mult"]) ** (j + 1)
		_apply_damage(next, float(p["damage"]) * mult, false)
		_apply_debuff(next, p)
		hit.append(next)
		cur = next

func _nearest_in_radius(from: Dictionary, radius: float, excluded: Array):
	var best = null
	var best_d := radius
	for e in enemies:
		if e["dead"] or excluded.has(e):
			continue
		var d: float = e["node"].position.distance_to(from["node"].position)
		if d <= best_d:
			best_d = d
			best = e
	return best

func _apply_debuff(e: Dictionary, p: Dictionary) -> void:
	var now: float = _now_sec()
	if float(p["slow_pct"]) > 0.0:
		e["slow_pct"] = float(p["slow_pct"])
		e["slow_until"] = now + float(p["slow_duration"])
	if float(p["burn_dps"]) > 0.0:
		e["burn_dps"] = float(p["burn_dps"])
		e["burn_until"] = now + float(p["burn_duration"])
	if float(p["stun_chance"]) > 0.0 and randf() < float(p["stun_chance"]):
		e["stun_until"] = now + float(p["stun_duration"])

func _explode(origin: Dictionary, radius: float, damage: float) -> void:
	for e in enemies:
		if e["dead"] or e == origin:
			continue
		if e["node"].position.distance_to(origin["node"].position) <= radius:
			_apply_damage(e, damage, false)

func _apply_damage(e: Dictionary, amount: float, is_dot: bool) -> void:
	if e["dead"]:
		return
	e["hp"] = float(e["hp"]) - amount
	if e["hp"] <= 0.0:
		_kill_enemy(e, true)

func _kill_enemy(e: Dictionary, killed_by_player: bool) -> void:
	if e["dead"]:
		return
	e["dead"] = true
	if is_instance_valid(e["node"]):
		e["node"].queue_free()
	if killed_by_player:
		gold += int(e["data"].get("coin", 8))
		exp += int(e["data"].get("exp", 1))
		_update_hud()
		_check_level_up()

# ---------- 技能：独立固定冷却循环自动释放 ----------

func _process_skills(delta: float) -> void:
	for t in turrets:
		if not bool(t["skill_unlocked"]):
			continue
		var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
		if String(eff.get("type", "")) == "deferred":
			continue
		var cooldown: float = float(t["data"].get("skill", {}).get("cooldown", 8.0))
		if cooldown <= 0.0:
			continue
		t["skill_cd"] = float(t["skill_cd"]) + delta
		if float(t["skill_cd"]) >= cooldown:
			t["skill_cd"] = 0.0
			_trigger_skill(t, eff)

func _trigger_skill(t: Dictionary, eff: Dictionary) -> void:
	var target = _nearest_enemy()
	match String(eff.get("type", "")):
		"crit":
			if target != null:
				_shoot(t, target, { "crit": true }, 1.6, true)
		"explode":
			if target != null:
				_explode(target, float(eff.get("radius", 80.0)), _atk_of(t) * float(eff.get("damage_mult", 0.8)))
		"chain":
			if target != null:
				_shoot(t, target, {
					"chain": int(eff.get("jump", 2)),
					"chain_radius": float(eff.get("radius", 90.0)),
					"chain_mult": float(eff.get("chain_mult", 0.55)),
					"stun_chance": float(eff.get("stun_chance", 0.0)),
					"stun_duration": float(eff.get("stun_duration", 0.0))
				}, 1.0, false)
		"burn":
			if target != null:
				_shoot(t, target, {
					"burn_dps": float(eff.get("burn_dps", 0.0)),
					"burn_duration": float(eff.get("burn_duration", 0.0))
				}, 1.0, false)
		"slow":
			if target != null:
				_shoot(t, target, {
					"slow_pct": float(eff.get("slow_pct", 0.0)),
					"slow_duration": float(eff.get("slow_duration", 0.0))
				}, 1.0, false)
		"stun":
			if target != null:
				_shoot(t, target, {
					"stun_chance": float(eff.get("stun_chance", 0.0)),
					"stun_duration": float(eff.get("stun_duration", 0.0)),
					"slow_pct": float(eff.get("slow_pct", 0.0)),
					"slow_duration": float(eff.get("slow_duration", 0.0))
				}, 1.0, false)
		"pierce":
			if target != null:
				_shoot(t, target, { "pierce": int(eff.get("pierce_count", 1)) }, float(eff.get("damage_mult", 1.15)), false)
		"multishot":
			if target != null:
				_shoot(t, target, {}, 1.0, false)
				var extra := int(eff.get("extra_projectiles", 1))
				for i in extra:
					_shoot(t, target, {}, float(eff.get("split_mult", 0.6)), false)
		"aura_atk", "aura_speed":
			pass  # 常驻光环在解锁时累加，冷却到点无需重复触发
		"shield":
			_apply_shield(eff)
		"burst":
			t["burst_until"] = _now_sec() + float(eff.get("duration", 4.0))
			t["burst_atk_mult"] = float(eff.get("atk_mult", 0.3))
			t["burst_speed_mult"] = float(eff.get("speed_mult", 0.2))
		_:
			pass

func _apply_shield(eff: Dictionary) -> void:
	if wall_hp < wall_max:
		var heal: int = int(round(float(wall_max) * float(eff.get("regen_pct", 0.08))))
		wall_hp = mini(wall_max, wall_hp + heal)
	else:
		var cap: int = int(eff.get("shield_cap", 30))
		wall_shield = mini(cap, wall_shield + int(round(float(wall_max) * 0.05)))
	wall_shield = mini(int(eff.get("shield_cap", 30)), wall_shield)
	_update_hud()

# ---------- 三选一英雄牌 ----------

func _check_level_up() -> void:
	# 面板已弹出（战斗暂停）时，同帧后续击杀不再叠加第二个升级弹窗；残余经验留待恢复后结算。
	if not _running:
		return
	if exp >= exp_next:
		exp -= exp_next
		exp_next = int(exp_next * 1.35)
		_open_skill_choice()

## 候选池只从己方上阵英雄派生：普攻牌 / 流派牌可叠层；技能牌一次性，已解锁或二批预留不再出现。
func _roll_card_options() -> Array:
	var pool: Array = []
	for t in turrets:
		pool.append(_make_card("attack", t))
		pool.append(_make_card("style", t))
		var skill: Dictionary = t["data"].get("skill", {})
		var eff: Dictionary = skill.get("effect", {})
		if not bool(t["skill_unlocked"]) and String(eff.get("type", "")) != "deferred":
			pool.append(_make_card("skill", t))
	pool.shuffle()
	return pool.slice(0, mini(3, pool.size()))

func _make_card(kind: String, t: Dictionary) -> Dictionary:
	var data: Dictionary = t["data"]
	var skill: Dictionary = data.get("skill", {})
	var tag := String(data.get("style_tag", ""))
	match kind:
		"attack":
			return {
				"kind": "attack", "hero_id": String(t["id"]),
				"emoji": String(data.get("emoji", "⭐")),
				"name": String(data.get("name", "")),
				"tag": "普攻强化",
				"desc": "攻击 +10%（可叠加）"
			}
		"style":
			return {
				"kind": "style", "hero_id": String(t["id"]),
				"emoji": String(data.get("emoji", "⭐")),
				"name": String(data.get("name", "")),
				"tag": String(STYLE_LABEL.get(tag, "强化")),
				"desc": String(STYLE_DESC.get(tag, "方向强化")) + "（可叠加）"
			}
		_:
			return {
				"kind": "skill", "hero_id": String(t["id"]),
				"emoji": String(data.get("emoji", "⭐")),
				"name": String(skill.get("name", "")),
				"tag": String(skill.get("tag", "技能")),
				"desc": String(skill.get("desc", ""))
			}

func _open_skill_choice() -> void:
	if not _running:
		return
	_running = false
	get_tree().paused = true
	var options := _roll_card_options()
	if options.is_empty():
		_on_skill_picked({})
		return
	var scene := load("res://scenes/battle/skill_choice.tscn")
	if scene == null:
		_on_skill_picked({})
		return
	var panel: Node = scene.instantiate()
	add_child(panel)
	panel.setup(options, _on_skill_picked)

func _on_skill_picked(card: Dictionary) -> void:
	if not card.is_empty():
		_apply_card(card)
	get_tree().paused = false
	_running = true

func _apply_card(card: Dictionary) -> void:
	var t = _turret_by_id(String(card.get("hero_id", "")))
	if t == null:
		return
	match String(card.get("kind", "")):
		"attack":
			t["atk_stack"] = int(t["atk_stack"]) + 1
		"style":
			t["style_stack"] = int(t["style_stack"]) + 1
		"skill":
			if bool(t["skill_unlocked"]):
				return
			t["skill_unlocked"] = true
			t["skill_cd"] = 0.0
			var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
			match String(eff.get("type", "")):
				"aura_atk":
					_team_atk_mult += float(eff.get("atk_mult", 0.0))
				"aura_speed":
					_team_speed_mult += float(eff.get("speed_mult", 0.0))

func _turret_by_id(hero_id: String):
	for t in turrets:
		if String(t["id"]) == hero_id:
			return t
	return null

# ---------- 结算 ----------

func _check_end() -> void:
	if not _running:
		return
	if not spawn_queue.is_empty():
		return
	var any_alive := false
	for e in enemies:
		if not e["dead"]:
			any_alive = true
			break
	if not any_alive:
		_finish(true)

const MAIN_SCENE := "res://scenes/main/main.tscn"

func _finish(victory: bool) -> void:
	if not _running:
		return
	_running = false
	var rewards := {
		"coin": gold if victory else int(gold * 0.3),
		"victory": victory
	}
	battle_finished.emit(victory, rewards)
	_show_result(victory, rewards)

func _show_result(victory: bool, rewards: Dictionary) -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(layer)

	var mask := ColorRect.new()
	mask.color = Color(0.05, 0.05, 0.12, 0.8)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(mask)

	var title := Label.new()
	title.text = "🎉 防线守住了" if victory else "💔 防线被攻破"
	title.position = Vector2(0, 420)
	title.size = Vector2(720, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	layer.add_child(title)

	var reward := Label.new()
	reward.text = "获得 🪙 %d" % int(rewards.get("coin", 0))
	reward.position = Vector2(0, 500)
	reward.size = Vector2(720, 36)
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward.add_theme_font_size_override("font_size", 22)
	layer.add_child(reward)

	var back := Button.new()
	back.text = "返回主城"
	back.position = Vector2(200, 600)
	back.size = Vector2(320, 80)
	back.add_theme_font_size_override("font_size", 24)
	back.pressed.connect(_on_exit.bind(victory, rewards))
	layer.add_child(back)

func _on_exit(victory: bool, rewards: Dictionary) -> void:
	GameState.add_resource("coin", int(rewards.get("coin", 0)))
	if victory:
		var max_stage := DataRegistry.levels().size()
		if GameState.stage_progress < max_stage:
			GameState.stage_progress += 1
	SaveManager.save_game()
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

# ---------- HUD ----------

func _build_hud() -> void:
	_wall_label = Label.new()
	_wall_label.position = Vector2(16, 16)
	_wall_label.add_theme_font_size_override("font_size", 20)
	hud.add_child(_wall_label)

	_wall_bar = ColorRect.new()
	_wall_bar.position = Vector2(16, 46)
	_wall_bar.size = Vector2(240, 16)
	_wall_bar.color = Color(0.3, 0.85, 0.4)
	hud.add_child(_wall_bar)

	_wave_label = Label.new()
	_wave_label.position = Vector2(260, 16)
	_wave_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(_wave_label)

	_gold_label = Label.new()
	_gold_label.position = Vector2(560, 16)
	_gold_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(_gold_label)
	_update_hud()

func _update_hud() -> void:
	if not is_instance_valid(_wall_label):
		return
	var shield_text := ("  🛡%d" % wall_shield) if wall_shield > 0 else ""
	_wall_label.text = "防线 %d/%d%s" % [wall_hp, wall_max, shield_text]
	_wave_label.text = "第 %d 关" % int(level.get("stage", 1))
	_gold_label.text = "🪙 %d" % gold
	if is_instance_valid(_wall_bar):
		var ratio := clampf(float(wall_hp) / float(wall_max), 0.0, 1.0)
		_wall_bar.size.x = 240.0 * ratio
		_wall_bar.color = Color(0.3, 0.85, 0.4) if ratio > 0.4 else Color(0.9, 0.3, 0.3)
