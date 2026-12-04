extends Control
## 战斗场景（MVP）：波次出怪、炮台自动攻击、防线血量、胜负结算。
## 局内技能构筑见 skill_choice 与本脚本的技能效果汇总。

signal battle_finished(victory: bool, rewards: Dictionary)

const VIEW_W := 720.0
const VIEW_H := 1280.0
const MAX_TURRETS: int = 3
const TURRET_Y := 1180.0

var level: Dictionary = {}
var enemies: Array = []
var projectiles: Array = []
var spawn_queue: Array = []
var turrets: Array = []

var wall_hp: int = 100
var wall_max: int = 100
var gold: int = 0
var exp: int = 0
var exp_next: int = 3
var owned_skills: Dictionary = {}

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
		var atk: float = GameState.hero_atk(hero_id)
		var interval: float = float(hero_data.get("attack_interval", 0.8))
		var pos := _turret_slot(i, count)
		var turret := {
			"id": hero_id,
			"atk": atk,
			"interval": interval,
			"pos": pos,
			"fire_timer": randf_range(0.0, interval),
			"emoji": String(hero_data.get("emoji", "⭐")),
		}
		turrets.append(turret)
		_spawn_turret_node(turret)

## 底部一排均匀排布炮台槽位。
func _turret_slot(index: int, count: int) -> Vector2:
	var x: float = VIEW_W * 0.5
	if count == 2:
		x = VIEW_W * (0.35 if index == 0 else 0.65)
	elif count >= 3:
		x = VIEW_W * (0.25 if index == 0 else (0.5 if index == 1 else 0.75))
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
	# BOSS 追加到队尾
	if String(level.get("boss_id", "")) != "":
		spawn_queue.append({ "id": level["boss_id"], "delay": 1.5 })

# ---------- 生命周期 ----------

func _process(delta: float) -> void:
	if not _running:
		return
	_process_spawn(delta)
	_process_enemies(delta)
	_process_fire(delta)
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
		"burn_until": 0.0, "burn_dps": 0.0,
		"dead": false
	})

func _process_enemies(delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for e in enemies:
		if e["dead"]:
			continue
		var spd: float = e["speed"]
		if now < float(e["slow_until"]):
			spd *= (1.0 - float(e["slow_pct"]))
		if now < float(e["burn_until"]):
			_apply_damage(e, float(e["burn_dps"]) * delta, true)
		e["node"].position.y += spd * delta
		# 到达底部：扣防线
		if e["node"].position.y > VIEW_H - 60.0:
			_wall_hit(int(e["data"].get("atk", 6)))
			_kill_enemy(e, false)

func _wall_hit(damage: int) -> void:
	wall_hp -= damage
	_update_hud()
	if wall_hp <= 0:
		wall_hp = 0
		_finish(false)

# ---------- 攻击与子弹 ----------

func _process_fire(delta: float) -> void:
	for turret in turrets:
		turret["fire_timer"] = float(turret["fire_timer"]) - delta
		if float(turret["fire_timer"]) > 0.0:
			continue
		var target = _nearest_enemy()
		if target == null:
			continue
		turret["fire_timer"] = _turret_interval_of(turret)
		_shoot(turret, target)

func _turret_interval_of(turret: Dictionary) -> float:
	var mods := _collect_skill_mods()
	return float(turret["interval"]) / (1.0 + float(mods.get("attack_speed_mult", 0.0)))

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

func _shoot(turret: Dictionary, target: Dictionary) -> void:
	var mods := _collect_skill_mods()
	var damage := float(turret["atk"]) * (1.0 + float(mods.get("attack_mult", 0.0)))
	var crit := randf() < float(mods.get("crit_rate", 0.05))
	if crit:
		damage *= (1.5 + float(mods.get("crit_dmg_mult", 0.0)))
	var node := ColorRect.new()
	node.size = Vector2(12, 12)
	node.position = turret["pos"]
	node.color = Color(1, 0.9, 0.3)
	world.add_child(node)
	projectiles.append({
		"node": node, "target": target, "damage": damage,
		"crit": crit, "pierce": int(mods.get("pierce_count", 0)),
		"explode_radius": float(mods.get("explode_radius", 0.0)),
		"explode_mult": float(mods.get("explode_damage_mult", 0.0)),
		"chain": int(mods.get("chain_count", 0)),
		"slow_pct": float(mods.get("slow_pct", 0.0)),
		"slow_duration": float(mods.get("slow_duration", 0.0)),
		"burn_dps": float(mods.get("burn_dps", 0.0)),
		"burn_duration": float(mods.get("burn_duration", 0.0))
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

func _hit_projectile(p: Dictionary, target) -> void:
	if target != null and not target["dead"]:
		_apply_damage(target, float(p["damage"]), false)
		_apply_debuff(target, p)
		if float(p["explode_radius"]) > 0.0:
			_explode(target, float(p["explode_radius"]), float(p["damage"]) * float(p["explode_mult"]))

func _apply_debuff(e: Dictionary, p: Dictionary) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	if float(p["slow_pct"]) > 0.0:
		e["slow_pct"] = float(p["slow_pct"])
		e["slow_until"] = now + float(p["slow_duration"])
	if float(p["burn_dps"]) > 0.0:
		e["burn_dps"] = float(p["burn_dps"])
		e["burn_until"] = now + float(p["burn_duration"])
	# 穿透/爆炸的简单残留处理（二期扩展）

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
	elif not is_dot:
		pass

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

# ---------- 技能 ----------

func _collect_skill_mods() -> Dictionary:
	var mods := {}
	for skill_id in owned_skills:
		var stack := int(owned_skills[skill_id])
		var sk := DataRegistry.skill(skill_id)
		if sk.is_empty():
			continue
		var eff: Dictionary = sk.get("effect", {})
		for key in eff:
			var value: float = float(eff[key]) * stack
			mods[key] = float(mods.get(key, 0.0)) + value
	return mods

func add_skill(skill_id: String) -> void:
	owned_skills[skill_id] = int(owned_skills.get(skill_id, 0)) + 1

func _check_level_up() -> void:
	if exp >= exp_next:
		exp -= exp_next
		exp_next = int(exp_next * 1.35)
		_open_skill_choice()

func _roll_skill_options() -> Array:
	var pool := DataRegistry.all_skills().duplicate()
	pool.shuffle()
	var options: Array = []
	for sk in pool:
		var id := String(sk.get("id", ""))
		var stack := int(owned_skills.get(id, 0))
		if stack < int(sk.get("max_stack", 99)):
			options.append(sk)
		if options.size() >= 3:
			break
	return options

func _open_skill_choice() -> void:
	_running = false
	get_tree().paused = true
	var options := _roll_skill_options()
	if options.is_empty():
		_on_skill_picked("")
		return
	var scene := load("res://scenes/battle/skill_choice.tscn")
	if scene == null:
		_on_skill_picked("")
		return
	var panel: Node = scene.instantiate()
	add_child(panel)
	panel.setup(options, _on_skill_picked)

func _on_skill_picked(skill_id: String) -> void:
	if skill_id != "":
		add_skill(skill_id)
	get_tree().paused = false
	_running = true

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
	get_tree().change_scene_to_file(MAIN_SCENE)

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
	_wall_label.text = "防线 %d/%d" % [wall_hp, wall_max]
	_wave_label.text = "第 %d 关" % int(level.get("stage", 1))
	_gold_label.text = "🪙 %d" % gold
	if is_instance_valid(_wall_bar):
		var ratio := clampf(float(wall_hp) / float(wall_max), 0.0, 1.0)
		_wall_bar.size.x = 240.0 * ratio
		_wall_bar.color = Color(0.3, 0.85, 0.4) if ratio > 0.4 else Color(0.9, 0.3, 0.3)
