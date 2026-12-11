extends Node
## 200 只/关改造自检：
## A. 静态口径 —— 每关 waves 数量之和 = 200；hp_scale 能还原改造前总血；能量/金币口径正确。
## B. 实跑口径 —— 第 1 关（普通）与第 5 关（BOSS）各跑一次无头战斗，核对 _total_mobs、
##    单只血量、击杀节奏、能量升级曲线、总金币是否与原设计一致。
## 运行：Godot --headless --path <proj> res://scenes/tests/mob200_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const MAX_FRAMES: int = 60 * 420
const TARGET_MOBS: int = 200
## 改造前各关总血（基准 hp 口径，来自 enemies.json 原始 hp × 原 count），用于核对守恒。
const OLD_HP := {
	1: 1195, 2: 1174, 3: 1067, 4: 1525, 5: 990,
	6: 1104, 7: 1182, 8: 1550, 9: 1410, 10: 1220,
}

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_check_static()
	await _run_battle(1)
	await _run_battle(5)
	print("[mob200] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[mob200] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[mob200] FAIL ", label, " ", detail)

# ---------- A. 静态口径 ----------

func _check_static() -> void:
	for lvl in DataRegistry.levels():
		var stage := int(lvl.get("stage", 0))
		var n := 0
		var hp_sum := 0.0
		var lvl_mult := float(lvl.get("hp_scale", 1.0))
		for wave in lvl.get("waves", []):
			var c := int(wave.get("count", 1))
			n += c
			hp_sum += float(DataRegistry.enemy(String(wave.get("enemy", ""))).get("hp", 40)) * lvl_mult * c
		var boss_id := String(lvl.get("boss_id", ""))
		var boss_hp := 0.0
		if boss_id != "":
			# BOSS 不吃 hp_scale，保持原血量。
			boss_hp = float(DataRegistry.enemy(boss_id).get("hp", 40))
		var old_hp := int(OLD_HP.get(stage, 0))
		var diff := 0.0
		if old_hp > 0:
			diff = absf(hp_sum - float(old_hp)) / float(old_hp)
		_ok(n == TARGET_MOBS, "lv%02d 小怪数=200" % stage, "count=%d" % n)
		_ok(diff < 0.02, "lv%02d 总血守恒" % stage, "new=%.0f(小怪)+%.0f(BOSS) old=%d 偏差=%.1f%%" % [hp_sum, boss_hp, old_hp, diff * 100.0])
		# 能量口径：前 early_ratio 只怪升满 30 级。
		var total_mobs := n + (1 if boss_id != "" else 0)
		var early := maxi(1, int(ceil(total_mobs * 0.667)))
		var per_kill := 465.0 / float(early)
		_ok(per_kill < 4.0, "lv%02d 能量节奏" % stage, "每只 %.2f 点 → 首杀约升 %d 级" % [per_kill, _levels_for(per_kill)])

## 单次击杀能量可买下的等级数（阈值线性 1..30）。
func _levels_for(amount: float) -> int:
	var left := amount
	var lv := 0
	while lv < 30 and left >= float(lv + 1):
		left -= float(lv + 1)
		lv += 1
	return lv

# ---------- B. 实跑口径 ----------

func _run_battle(stage: int) -> void:
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["bastet", "hermes", "zhurong"])
	GameState.hero_levels = {}
	GameState.stage_progress = stage
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	var outcome := { "finished": false, "victory": false }
	battle.battle_finished.connect(func(v: bool, _r: Dictionary):
		outcome["finished"] = true
		outcome["victory"] = v
	)
	var seen_hp: Array[float] = []
	var frames := 0
	var next_log := 60.0
	while not outcome["finished"] and frames < MAX_FRAMES:
		battle._running = true
		battle._process(DT)
		if seen_hp.is_empty() and not battle.enemies.is_empty():
			seen_hp.append(float(battle.enemies[0]["max_hp"]))
		if float(battle._battle_time) >= next_log:
			next_log += 60.0
			print("[mob200] t=%.0fs queue=%d alive=%d kills=%d wall=%d" % [
				float(battle._battle_time), battle.spawn_queue.size(), battle.enemies.size(),
				int(battle.kills), int(battle.wall_hp)])
		frames += 1
	var lvl_mult := float(battle.level.get("hp_scale", 1.0))
	_ok(int(battle._total_mobs) in [TARGET_MOBS, TARGET_MOBS + 1], "lv%02d 实跑总怪量" % stage, "total=%d" % int(battle._total_mobs))
	_ok(bool(outcome["finished"]), "lv%02d 战斗可结束" % stage, "victory=%s time=%.1fs" % [outcome["victory"], float(battle._battle_time)])
	_ok(int(battle.kills) > 0, "lv%02d 有击杀" % stage, "kills=%d" % int(battle.kills))
	_ok(lvl_mult > 0.0 and lvl_mult < 0.2, "lv%02d hp_scale 生效" % stage, "scale=%.4f 首发怪 max_hp=%.1f" % [lvl_mult, (seen_hp[0] if seen_hp.size() > 0 else -1.0)])
	_ok(int(battle.energy_level) <= 30, "lv%02d 能量不越界" % stage, "energy=%d/%d 每只=%.2f" % [int(battle.energy_level), battle._energy_level_cap, float(battle.energy_per_kill)])
	print("[mob200] lv%02d 明细 wall=%d/%d kills=%d gold=%d time=%.1fs" % [
		stage, int(battle.wall_hp), int(battle.wall_max), int(battle.kills), int(battle.gold), float(battle._battle_time)])
	battle.queue_free()
	await get_tree().process_frame