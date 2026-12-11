extends Node
## 战斗接入探针：在真实 battle.tscn 里验证孙悟空炮台换成拆件小人后，
## ①炮台节点是 rig ②普攻从棒尖 FirePoint 出弹 ③数值链路不受影响 ④技能走 skill_cast。
## 运行：Godot --headless --path <proj> res://scenes/tests/rig_battle_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT := 1.0 / 60.0

var _fails: int = 0

func _check(ok: bool, label: String, extra: String = "") -> void:
	print("[battle-rig] ", "PASS " if ok else "FAIL ", label, (" " + extra) if extra != "" else "")
	if not ok:
		_fails += 1

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["sunwukong"])
	GameState.hero_levels = { "sunwukong": 5 }
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.set_process(false)
	battle.auto_replay = true
	battle.show_floats = false
	# 清掉实例化到 set_process(false) 之间（真实 dt 下）已经飞出去的在途弹体，
	# 否则「首弹」可能是旧弹，位移早就超过一帧行程，delta 断言会假失败。
	for p in battle.projectiles:
		if p["node"] != null and is_instance_valid(p["node"]):
			p["node"].queue_free()
	battle.projectiles.clear()

	var t: Dictionary = battle.turrets[0]
	var rig = t.get("rig", null)
	_check(rig != null, "孙悟空炮台使用拆件小人")
	if rig == null:
		_finish()
		return
	_check(t.get("node") == rig, "turret.node 指向小人（旧表现层已让位）")

	# 手动步进到第一次出弹（第 1 关首只怪出现后）
	var frames := 0
	var shot_frame := -1
	while frames < 60 * 20 and shot_frame < 0:
		battle._running = true
		battle._process(DT)
		frames += 1
		if battle.projectiles.size() > 0:
			shot_frame = frames
	_check(shot_frame > 0, "步进出弹成功", "frame=%d" % shot_frame)
	if shot_frame > 0:
		var p: Dictionary = battle.projectiles[0]
		var fp: Vector2 = rig.fire_point_global()
		# 弹体按中心对齐、且出弹后已按 620px/s 前进，故用中心点 + 24px 容差判定。
		var center: Vector2 = p["node"].position + p["node"].size * 0.5
		var spawn: Vector2 = p.get("spawn", fp)
		var delta: float = center.distance_to(spawn)
		_check(delta <= 24.0, "弹道从出弹点直线飞出", "delta=%.1f frames=%d" % [delta, frames])
		# 出弹点应落在棒尖区域（而非炮台中心）：离脚下原点约 1 个身高的量级。
		var tip_dist: float = spawn.distance_to(rig.global_position)
		_check(tip_dist > 60.0 and tip_dist < 200.0, "出弹点在棒尖一侧（非炮台中心）",
			"tip_dist=%.1f fp_now=%.1f" % [tip_dist, fp.distance_to(rig.global_position)])

	# 技能走 skill_cast，且同帧多发子弹不会顶掉技能动画
	t["skill_unlocked"] = true
	battle._trigger_skill(t, { "type": "multishot", "extra_projectiles": 1 })
	# 悟空已换成 7 帧序列帧小人（无 AnimationPlayer），拆件小人仍有 anim；两种都要认
	if rig.get("anim") != null:
		_check(rig.anim.current_animation == "skill_cast", "技能触发播放 skill_cast", rig.anim.current_animation)
	else:
		_check(String(rig.get("_mode")) == "skill", "技能触发播放 skill 模式", String(rig.get("_mode")))
	_check(battle.projectiles.size() >= 2, "连击技能同帧发出多发弹体", "n=%d" % battle.projectiles.size())

	# 数值链路：普攻伤害仍按 atk/间隔走
	_check(float(t["atk_base"]) > 0.0 and float(t["interval_base"]) > 0.0, "炮台数值字段完好")
	_check(int(battle.wall_max) > 0 and battle.turrets.size() == 1, "战斗结算字段完好")

	battle.queue_free()
	_finish()

func _finish() -> void:
	print("[battle-rig] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)