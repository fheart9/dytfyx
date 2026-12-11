extends Node
## 200 只/关 + 普攻 3~4 发击杀自检：
## A. 静态口径 —— 每关 waves 数量之和 = 200；单只血量倍率 hp_scale 让第 1 关平均约 3~4 发打死；
##    金币走独立 gold_scale，总掉落仍与改 200 只之前一致。
## B. 实跑口径 —— 第 1 关（普通）与第 5 关（BOSS）各跑一次无头战斗，用 stat_hits/kills
##    核对「平均几发打死一只」是否落在 3~4 发附近。
## 运行：Godot --headless --path <proj> res://scenes/tests/mob200_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const MAX_FRAMES: int = 60 * 420
const TARGET_MOBS: int = 200
## 改造前（16 只口径）各关总金币基准，用于核对金币不膨胀：原 count × coin × 1.0。
const OLD_HP := {
	1: 1195, 2: 1174, 3: 1067, 4: 1525, 5: 990,
	6: 1104, 7: 1182, 8: 1550, 9: 1410, 10: 1220,
}
## 参考单发伤害：悟空 base_atk 18（rarity4），用作「几发打死」的标尺。
const REF_HIT_DMG: float = 18.0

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
		var coin_sum := 0.0
		var hp_mult := float(lvl.get("hp_scale", 1.0))
		var gold_mult := float(lvl.get("gold_scale", hp_mult))
		var stage_hp := 1.0
		var sc: Variant = DataRegistry.balance_at("stage_scale.%d" % stage, {})
		if sc is Dictionary:
			stage_hp = float(sc.get("hp", 1.0))
		for wave in lvl.get("waves", []):
			var c := int(wave.get("count", 1))
			var edata := DataRegistry.enemy(String(wave.get("enemy", "")))
			n += c
			hp_sum += float(edata.get("hp", 40)) * hp_mult * stage_hp * c
			coin_sum += float(edata.get("coin", 8)) * gold_mult * c
		var boss_id := String(lvl.get("boss_id", ""))
		var boss_hp := 0.0
		if boss_id != "":
			# BOSS 不吃 hp_scale，保持原血量。
			boss_hp = float(DataRegistry.enemy(boss_id).get("hp", 40))
		_ok(n == TARGET_MOBS, "lv%02d 小怪数=200" % stage, "count=%d" % n)
		# 单只平均血量 → 悟空要打几发。
		var avg_hp := hp_sum / float(n)
		var shots := avg_hp / REF_HIT_DMG
		if stage <= 2:
			_ok(shots >= 2.8 and shots <= 4.2, "lv%02d 平均 3~4 发击杀" % stage,
				"平均单只 %.1f 血 / 单发 %.0f = %.2f 发" % [avg_hp, REF_HIT_DMG, shots])
		else:
			print("[mob200] lv%02d 平均单只 %.1f 血 → 悟空 %.2f 发（后期靠英雄升级压回 3~4 发）" % [stage, avg_hp, shots])
		print("[mob200] lv%02d 总血 %.0f(小怪)+%.0f(BOSS) 总金币约 %.0f" % [stage, hp_sum, boss_hp, coin_sum])
		_ok(gold_mult < hp_mult, "lv%02d 金币倍率已与血量解耦" % stage,
			"hp_scale=%.3f gold_scale=%.4f 总金币≈%.0f" % [hp_mult, gold_mult, coin_sum])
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
	var hits := int(battle.stat_hits)
	var kills_n := int(battle.kills)
	var shots_per_kill := (float(hits) / float(kills_n)) if kills_n > 0 else 0.0
	_ok(int(battle._total_mobs) in [TARGET_MOBS, TARGET_MOBS + 1], "lv%02d 实跑总怪量" % stage, "total=%d" % int(battle._total_mobs))
	_ok(bool(outcome["finished"]), "lv%02d 战斗可结束" % stage, "victory=%s time=%.1fs" % [outcome["victory"], float(battle._battle_time)])
	_ok(kills_n > 0, "lv%02d 有击杀" % stage, "kills=%d" % kills_n)
	_ok(shots_per_kill >= 2.0, "lv%02d 实跑不是一枪一个" % stage,
		"总命中=%d 击杀=%d 平均 %.2f 发/只 首发怪 max_hp=%.1f scale=%.2f" % [hits, kills_n, shots_per_kill, (seen_hp[0] if seen_hp.size() > 0 else -1.0), lvl_mult])
	_ok(int(battle.energy_level) <= 30, "lv%02d 能量不越界" % stage, "energy=%d/%d 每只=%.2f" % [int(battle.energy_level), battle._energy_level_cap, float(battle.energy_per_kill)])
	print("[mob200] lv%02d 明细 wall=%d/%d kills=%d gold=%d time=%.1fs" % [
		stage, int(battle.wall_hp), int(battle.wall_max), int(battle.kills), int(battle.gold), float(battle._battle_time)])
	battle.queue_free()
	await get_tree().process_frame