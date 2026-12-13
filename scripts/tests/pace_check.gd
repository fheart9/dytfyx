extends Node
## 十关 5 分钟节奏自检（无头）：
## A. 调参口径 —— 怪物移速/血量、人物血量/攻速、出怪窗口倍率已从 balance.json 读入并生效。
## B. 十关实跑 —— 每关满编 5 人满级，逐关跑完；必须胜利、不团灭、时长 ≥300 秒。
## 运行：Godot --headless --path <proj> res://scenes/tests/pace_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const MAX_FRAMES: int = 60 * 900
const MIN_SECONDS: float = 300.0
const PACE_TEAM: Array[String] = ["sunwukong", "shiva", "zeus", "hercules", "bastet"]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	await _check_knobs()
	for stage in range(1, 11):
		await _run_stage(stage)
	print("[pace] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[pace] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[pace] FAIL ", label, " ", detail)

func _make_battle(stage: int, maxed: bool = true) -> Node:
	GameState.debug_reset_to_default()
	if maxed:
		GameState.debug_unlock_all()
		GameState.debug_max_levels()
		GameState.set_team(PACE_TEAM)
	GameState.stage_progress = stage
	GameState.pending_stage = 0
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

func _check_knobs() -> void:
	var battle := _make_battle(1, false)
	await get_tree().process_frame
	_ok(is_equal_approx(float(battle._mob_speed_mult), 0.6), "怪物移速倍率=0.6",
		"value=%.2f" % float(battle._mob_speed_mult))
	_ok(is_equal_approx(float(battle._mob_hp_mult), 1.6), "怪物血量倍率=1.6",
		"value=%.2f" % float(battle._mob_hp_mult))
	_ok(is_equal_approx(float(battle._hero_interval_mult), 1.25), "人物攻速间隔倍率=1.25",
		"value=%.2f" % float(battle._hero_interval_mult))
	_ok(is_equal_approx(float(battle._stage_spawn_seconds), 315.0), "普通关出怪窗口=315s",
		"value=%.1f" % float(battle._stage_spawn_seconds))
	_ok(is_equal_approx(float(battle._boss_spawn_seconds), 345.0), "BOSS 关出怪窗口=345s",
		"value=%.1f" % float(battle._boss_spawn_seconds))
	# 英雄血量：巴斯泰特 1 级基准 220 × 全局 2.0 = 440。
	_ok(GameState.hero_hp_at("bastet", 1) == 440, "人物血量全局 ×2",
		"bastet_lv1=%d" % GameState.hero_hp_at("bastet", 1))
	var t0: Dictionary = battle.turrets[0]
	var base_interval := float(DataRegistry.hero(String(t0["id"])).get("attack_interval", 0.8))
	_ok(is_equal_approx(float(t0["interval_base"]), base_interval * 1.25), "炮台攻速间隔 ×1.25",
		"%s base=%.3f actual=%.3f" % [String(t0["id"]), base_interval, float(t0["interval_base"])])
	_ok(int(battle.spawn_queue.size()) == 200, "第 1 关出怪队列=200", "size=%d" % int(battle.spawn_queue.size()))
	var expected_delay := 0.75 * (315.0 / 147.75)
	var actual_delay := float(battle.spawn_queue[1]["delay"]) if battle.spawn_queue.size() > 1 else -1.0
	_ok(absf(actual_delay - expected_delay) < 0.05, "出怪间隔已归一到 315s 窗口",
		"expected=%.3f actual=%.3f" % [expected_delay, actual_delay])
	battle._spawn_enemy("nian_shou", 0.85)
	var e: Dictionary = battle.enemies[0]
	_ok(is_equal_approx(float(e["speed"]), 72.0 * 0.6), "怪物移速已乘 0.6",
		"speed=%.2f" % float(e["speed"]))
	_ok(absf(float(e["max_hp"]) - 38.08) < 0.1, "怪物血量已乘 1.6",
		"hp=%.2f" % float(e["max_hp"]))
	battle.queue_free()
	await get_tree().process_frame

func _run_stage(stage: int) -> void:
	var battle := _make_battle(stage, true)
	var outcome := { "finished": false, "victory": false }
	battle.battle_finished.connect(func(v: bool, _r: Dictionary):
		outcome["finished"] = true
		outcome["victory"] = v
	)
	var frames := 0
	while not outcome["finished"] and frames < MAX_FRAMES:
		battle._running = true
		battle._process(DT)
		frames += 1
	var battle_time := float(battle._battle_time)
	var wall_left := int(battle.wall_hp)
	var wall_max := int(battle.wall_max)
	var victory := bool(outcome["victory"])
	var total := int(battle._total_mobs)
	print("[pace] lv%02d victory=%s time=%.1fs wall=%d/%d kills=%d total=%d" % [
		stage, str(victory), battle_time, wall_left, wall_max, int(battle.kills), total])
	_ok(bool(outcome["finished"]), "lv%02d 战斗可结束" % stage,
		"time=%.1fs" % battle_time)
	_ok(victory, "lv%02d 满级满编能过关" % stage,
		"victory=%s wall=%d/%d" % [str(victory), wall_left, wall_max])
	_ok(battle_time >= MIN_SECONDS, "lv%02d 时长≥5分钟" % stage,
		"time=%.1fs（下限 %.0fs）" % [battle_time, MIN_SECONDS])
	_ok(total == 200 or total == 201, "lv%02d 总怪量=200/BOSS" % stage,
		"total=%d" % total)
	battle.queue_free()
	await get_tree().process_frame
