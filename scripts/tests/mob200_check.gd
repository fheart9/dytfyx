extends Node
## 开局 3 蓝 + 前两关节奏自检：
## A. 阵容口径 —— 默认队伍 = 巴斯泰特/赫尔墨斯/祝融（不含悟空）；旧档 v1 单悟空队能迁移成 3 蓝。
## B. 静态口径 —— 每关 waves 数量之和 = 200；第 1/2 关按 3 蓝平均单发（约 11.3）核对「3 发左右一只」；
##    关内 hp_mult 必须逐波不降（后段更肉，抵消局内三选一成长）。
## C. 实跑口径 —— 第 1 关与第 2 关各跑一次无头战斗：第 1 关时长 ≥300 秒且不破墙；
##    第 2 关能过、不破墙，且总血量/时长高于第 1 关（稍难但不卡死）。
## 运行：Godot --headless --path <proj> res://scenes/tests/mob200_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const MAX_FRAMES: int = 60 * 900
const TARGET_MOBS: int = 200
## 参考单发伤害：开局 3 蓝（巴斯泰特 11 / 赫尔墨斯 10 / 祝融 13）平均。
const REF_HIT_DMG: float = 11.33
## 第 1 关时长硬下限（用户口径：一局 5 分钟以上）。
const MIN_SECONDS_STAGE1: float = 300.0

var _fails: int = 0
var _run: Dictionary = {}

func _ready() -> void:
	await get_tree().process_frame
	_check_starter_team()
	_check_save_migration()
	_check_static()
	await _run_battle(1)
	await _run_battle(2)
	_check_progression()
	print("[mob200] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[mob200] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[mob200] FAIL ", label, " ", detail)

# ---------- A. 阵容口径 ----------

func _check_starter_team() -> void:
	GameState.debug_reset_to_default()
	_ok(GameState.team == ["bastet", "hermes", "zhurong"], "开局默认上阵 3 蓝",
		"team=%s" % str(GameState.team))
	_ok(not GameState.team.has("sunwukong"), "开局队伍不含悟空", "team=%s" % str(GameState.team))
	var owned_ok := true
	for hid in ["bastet", "hermes", "zhurong"]:
		if not GameState.owned_heroes.has(hid) or not GameState.is_hero_unlocked(DataRegistry.hero(hid)):
			owned_ok = false
	_ok(owned_ok, "3 蓝开局即持有可上阵", "owned=%s" % str(GameState.owned_heroes))
	var power := GameState.team_total_power()
	_ok(int(power["count"]) == 3, "开局上阵人数=3", "count=%d atk=%d" % [int(power["count"]), int(power["atk"])])

## 旧档（v1，无 save_version 字段、队伍只有悟空）载入后应自动补齐 3 蓝首发。
func _check_save_migration() -> void:
	var old_save := {
		"team": ["sunwukong"],
		"owned_heroes": ["sunwukong"],
		"hero_levels": { "sunwukong": 3 },
		"stage_progress": 3,
	}
	GameState.from_dict(old_save)
	_ok(GameState.team == ["bastet", "hermes", "zhurong"], "旧档迁移：单悟空队→3 蓝首发",
		"team=%s" % str(GameState.team))
	_ok(GameState.owned_heroes.has("bastet") and GameState.owned_heroes.has("sunwukong"),
		"旧档迁移：蓝将补进持有池且保留悟空", "owned=%s" % str(GameState.owned_heroes))
	_ok(int(GameState.save_version) == GameState.SAVE_VERSION, "旧档迁移：版本号已升级",
		"ver=%d" % int(GameState.save_version))
	GameState.debug_reset_to_default()

# ---------- B. 静态口径 ----------

func _check_static() -> void:
	for lvl in DataRegistry.levels():
		var stage := int(lvl.get("stage", 0))
		var n := 0
		var hp_sum := 0.0
		var coin_sum := 0.0
		var hp_mult := float(lvl.get("hp_scale", 1.0))
		var gold_mult := float(lvl.get("gold_scale", hp_mult))
		var mob_hp_mult := float(DataRegistry.balance_at("combat.mob_hp_mult", 1.0))
		var stage_hp := 1.0
		var sc: Variant = DataRegistry.balance_at("stage_scale.%d" % stage, {})
		if sc is Dictionary:
			stage_hp = float(sc.get("hp", 1.0))
		var last_wave_mult := 0.0
		var ramp_ok := true
		var first_wave_mult := -1.0
		var final_wave_mult := -1.0
		for wave in lvl.get("waves", []):
			var c := int(wave.get("count", 1))
			var wm := float(wave.get("hp_mult", 1.0))
			if first_wave_mult < 0.0:
				first_wave_mult = wm
			final_wave_mult = wm
			if wm < last_wave_mult - 0.0001 and stage <= 2:
				ramp_ok = false
			last_wave_mult = wm
			var edata := DataRegistry.enemy(String(wave.get("enemy", "")))
			n += c
			hp_sum += float(edata.get("hp", 40)) * hp_mult * stage_hp * wm * c * mob_hp_mult
			coin_sum += float(edata.get("coin", 8)) * gold_mult * c
		var boss_id := String(lvl.get("boss_id", ""))
		var boss_hp := 0.0
		if boss_id != "":
			# BOSS 不吃 hp_scale，但吃全局怪物血量倍率。
			boss_hp = float(DataRegistry.enemy(boss_id).get("hp", 40)) * mob_hp_mult
		_ok(n == TARGET_MOBS, "lv%02d 小怪数=200" % stage, "count=%d" % n)
		var avg_hp := hp_sum / float(n)
		var shots := avg_hp / REF_HIT_DMG
		if stage <= 2:
			_ok(shots >= 4.0 and shots <= 6.6, "lv%02d 3 蓝约 4~6 发击杀" % stage,
				"平均单只 %.1f 血 / 单发 %.2f = %.2f 发" % [avg_hp, REF_HIT_DMG, shots])
			_ok(ramp_ok and final_wave_mult > first_wave_mult, "lv%02d 关内血量爬坡" % stage,
				"首波×%.2f → 末波×%.2f" % [first_wave_mult, final_wave_mult])
		else:
			print("[mob200] lv%02d 平均单只 %.1f 血（后期靠英雄升级压回 3 发）" % [stage, avg_hp])
		print("[mob200] lv%02d 总血 %.0f(小怪)+%.0f(BOSS) 总金币约 %.0f" % [stage, hp_sum, boss_hp, coin_sum])
		_ok(gold_mult < 1.0, "lv%02d 金币倍率已摊薄" % stage,
			"hp_scale=%.3f gold_scale=%.4f 总金币≈%.0f" % [hp_mult, gold_mult, coin_sum])

# ---------- C. 实跑口径 ----------

func _run_battle(stage: int) -> void:
	GameState.debug_reset_to_default()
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
	var hits := int(battle.stat_hits)
	var kills_n := int(battle.kills)
	var shots_per_kill := (float(hits) / float(kills_n)) if kills_n > 0 else 0.0
	var lvl_hp_sum := 0.0
	for wave in battle.level.get("waves", []):
		var edata := DataRegistry.enemy(String(wave.get("enemy", "")))
		lvl_hp_sum += float(edata.get("hp", 40)) * float(battle.level.get("hp_scale", 1.0)) \
			* float(battle._stage_hp_mult) * float(wave.get("hp_mult", 1.0)) * int(wave.get("count", 1)) \
			* float(battle._mob_hp_mult)
	var battle_time := float(battle._battle_time)
	var wall_left := int(battle.wall_hp)
	var victory := bool(outcome["victory"])
	_ok(int(battle._total_mobs) in [TARGET_MOBS, TARGET_MOBS + 1], "lv%02d 实跑总怪量" % stage, "total=%d" % int(battle._total_mobs))
	_ok(bool(outcome["finished"]), "lv%02d 战斗可结束" % stage, "victory=%s time=%.1fs" % [victory, battle_time])
	_ok(victory and wall_left > 0, "lv%02d 3 蓝能过关且不破墙" % stage,
		"victory=%s wall=%d/%d" % [victory, wall_left, int(battle.wall_max)])
	if stage == 1:
		_ok(battle_time >= MIN_SECONDS_STAGE1, "lv%02d 时长≥5分钟" % stage,
			"time=%.1fs（下限 %.0fs）" % [battle_time, MIN_SECONDS_STAGE1])
	_ok(shots_per_kill >= 3.5 and shots_per_kill <= 8.0, "lv%02d 实跑发数已抬升" % stage,
		"总命中=%d 击杀=%d 平均 %.2f 发/只 首发怪 max_hp=%.1f" % [hits, kills_n, shots_per_kill, (seen_hp[0] if seen_hp.size() > 0 else -1.0)])
	_ok(int(battle.energy_level) <= int(battle._energy_level_cap), "lv%02d 能量不越界" % stage,
		"energy=%d/%d 每只=%.2f 三选一=%d 次" % [int(battle.energy_level), battle._energy_level_cap,
			float(battle.energy_per_kill), int(battle.choice_count)])
	print("[mob200] lv%02d 三选一节奏 弹出 %d 次 @击杀 %s" % [
		stage, int(battle.choice_count), str(battle.choice_at_kills)])
	_run[stage] = { "time": battle_time, "hp": lvl_hp_sum, "wall": wall_left, "shots": shots_per_kill, "victory": victory }
	print("[mob200] lv%02d 明细 wall=%d/%d kills=%d gold=%d time=%.1fs 总血=%.0f 平均发数=%.2f" % [
		stage, wall_left, int(battle.wall_max), kills_n, int(battle.gold), battle_time, lvl_hp_sum, shots_per_kill])
	battle.queue_free()
	await get_tree().process_frame

## 第 2 关必须比第 1 关「稍难」：总血更高、时长不短于第 1 关，但仍能通关。
func _check_progression() -> void:
	if not _run.has(1) or not _run.has(2):
		_ok(false, "两关实跑数据齐全", "run=%s" % str(_run.keys()))
		return
	var s1: Dictionary = _run[1]
	var s2: Dictionary = _run[2]
	_ok(bool(s2["victory"]) and bool(s1["victory"]), "前两关均可通关",
		"lv01=%s lv02=%s" % [str(s1["victory"]), str(s2["victory"])])
	_ok(float(s2["hp"]) > float(s1["hp"]) * 1.05, "第 2 关总血高于第 1 关",
		"lv01=%.0f → lv02=%.0f（+%.0f%%）" % [float(s1["hp"]), float(s2["hp"]), (float(s2["hp"]) / maxf(1.0, float(s1["hp"])) - 1.0) * 100.0])
	_ok(float(s2["time"]) >= float(s1["time"]) - 3.0, "第 2 关时长不短于第 1 关",
		"lv01=%.1fs lv02=%.1fs" % [float(s1["time"]), float(s2["time"])])
