extends Node
## 序列帧小人接入自检（无头可用）：确认悟空炮台换成 7 帧序列图、换帧在走、出弹点/数值链路未破。
## 运行：Godot --headless --path <proj> res://scenes/tests/wk_frames_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT := 1.0 / 60.0

var _fails := 0


func _check(ok: bool, label: String, extra: String = "") -> void:
	print("[wkf-check] ", "PASS " if ok else "FAIL ", label, (" " + extra) if extra != "" else "")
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
	for p in battle.projectiles:
		if p["node"] != null and is_instance_valid(p["node"]):
			p["node"].queue_free()
	battle.projectiles.clear()

	var t: Dictionary = battle.turrets[0]
	var rig = t.get("rig", null)
	_check(rig != null, "悟空炮台挂上了战斗小人")
	if rig == null:
		_finish()
		return
	_check(rig.get_script().resource_path == "res://scripts/ui/wk_frames_rig.gd", "用的是序列帧小人脚本")
	_check(rig.is_available(), "7 帧素材加载成功")
	_check(t.get("node") == rig, "turret.node 指向小人")
	# 探针里手动步进，先关掉引擎自动 _process，否则每帧走两遍、速度翻倍
	rig.set_process(false)

	# 步进到第一次出弹，途中记录出现过的帧号
	var seen := {}
	var shot_at := -1
	var hit_seen := false
	for f in 60 * 20:
		battle._running = true
		battle._process(DT)
		rig._process(DT)
		seen[int(rig.get("_idx"))] = true
		if int(rig.get("_idx")) == 3:
			hit_seen = true
		if shot_at < 0 and battle.projectiles.size() > 0:
			shot_at = f
			_check(String(rig.get("_mode")) == "attack", "出弹瞬间小人进入挥棒状态")
		if shot_at > 0 and f > shot_at + 90:
			break

	_check(shot_at > 0, "战斗内确实出弹", "frame=%d" % shot_at)
	_check(hit_seen, "挥棒过程中出现过横扫帧(idx=3)")
	_check(seen.size() >= 2, "换帧有效（不是静止一张）", "frames=%s" % str(seen.keys()))
	var fp: Vector2 = rig.fire_point_global()
	_check(fp.distance_to(rig.global_position) > 40.0, "出弹点在身前（非脚底原点）",
		"d=%.1f" % fp.distance_to(rig.global_position))
	_check(float(t["atk_base"]) > 0.0 and float(t["interval_base"]) > 0.0, "炮台数值字段完好")

	# 技能：走 skill 模式并抛 skill_frame
	var skill_hits := [0]
	rig.skill_frame.connect(func(): skill_hits[0] += 1)
	rig.play_skill()
	for f in 12:
		rig._process(DT)
	_check(String(rig.get("_mode")) == "skill", "技能播放进入 skill 模式")
	for f in 60:
		rig._process(DT)
	_check(skill_hits[0] >= 1, "横扫帧抛出了 skill_frame", "n=%d" % skill_hits[0])

	battle.queue_free()
	_finish()


func _finish() -> void:
	print("[wkf-check] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)