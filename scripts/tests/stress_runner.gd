extends Node
## 闭环三无头压测：两套队伍口径 × 10 关，采集胜负 / 防线余量 / 击杀漏怪 / 能量 / 耗时。
## 运行：Godot --headless --path <proj> res://scenes/tests/stress_runner.tscn
## 纯测试驱动：不写存档、不改正式数值；报表走 stdout（CSV 行）。
## 驱动方式：关闭战斗节点的主循环自动回调，由本脚本逐帧同步调用 battle._process 步进，
## 避免无头协程 / 暂停面板干扰；三选一在 debug 构建下自动选首张，不会卡住。

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
## 新手基线队伍：3 名蓝色（rarity 1）基础进攻英雄。
const WEAK_TEAM: Array[String] = ["bastet", "hermes", "zhurong"]
## 单关兜底帧数（60fps × 420 秒游戏时间）。每关 200 只小怪、gap 约 1.2s，纯出怪约 240s，
## 帧数必须覆盖整段出怪 + 清场，否则会误报 TIMEOUT。
const MAX_FRAMES: int = 60 * 420

## 成型度档位（对齐 GDD 6.6 分段队伍成型度）：
## weak=初始 Lv1（新手段 1-2）；g3=Lv3/法宝2（成长段 3-4）；g5=Lv5/法宝3（中段 6-7）；
## g7=Lv7/法宝4（后段 8-9）；full=满级（终局 10）。mode: weak=三蓝将，fill=流派满编 5 人。
const LOADOUTS: Array = [
	{ "name": "weak", "mode": "weak", "hero_lvl": 1, "weapon_lvl": 1, "wall_lvl": 1 },
	{ "name": "g3", "mode": "weak", "hero_lvl": 3, "weapon_lvl": 2, "wall_lvl": 2 },
	{ "name": "g5", "mode": "fill", "hero_lvl": 5, "weapon_lvl": 3, "wall_lvl": 5 },
	{ "name": "g7", "mode": "fill", "hero_lvl": 7, "weapon_lvl": 4, "wall_lvl": 7 },
	{ "name": "full", "mode": "fill", "hero_lvl": 10, "weapon_lvl": 10, "wall_lvl": 10 },
]

var _results: Array = []

func _ready() -> void:
	# 等一帧确保 Autoload（DataRegistry / GameState）就绪。
	await get_tree().process_frame
	for cfg in LOADOUTS:
		_run_preset(cfg)
	_print_report()
	get_tree().quit(0)

# ---------- 队伍口径 ----------

## 按档位配置编队与养成等级；不改正式数值，仅内存态。
func _setup_loadout(cfg: Dictionary) -> void:
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	if String(cfg["mode"]) == "weak":
		GameState.set_team(WEAK_TEAM)
	else:
		GameState.debug_fill_team()
	var ids: Array = GameState.team.duplicate()
	var lv := {}
	for h in ids:
		lv[String(h)] = int(cfg["hero_lvl"])
	GameState.hero_levels = lv
	GameState.weapon_level = int(cfg["weapon_lvl"])
	GameState.wall_level = int(cfg["wall_lvl"])
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

## 静态估算本关缩放后怪物理论总血量（用于和实际总伤害对比，判断勉强 / 碾压）。
func _theory_hp(stage: int, hp_mult: float) -> int:
	var lvl: Dictionary = DataRegistry.level_by_stage(stage)
	var lvl_mult: float = float(lvl.get("hp_scale", 1.0))
	var total: float = 0.0
	for wave in lvl.get("waves", []):
		var data: Dictionary = DataRegistry.enemy(String(wave.get("enemy", "")))
		total += float(data.get("hp", 40)) * hp_mult * lvl_mult * int(wave.get("count", 1))
	var boss_id := String(lvl.get("boss_id", ""))
	if boss_id != "":
		total += float(DataRegistry.enemy(boss_id).get("hp", 40)) * hp_mult * lvl_mult
	return int(total)

## 汇总编队面板稳态 DPS（基础攻击 / 基础间隔；不含局内攻速牌、暴击、burn、技能爆发与能量断档）。
## 口径偏保守下限，用于对照 GDD 6.6 的 1.15 安全系数。
func _panel_dps(battle: Node) -> float:
	var dps := 0.0
	for t in battle.turrets:
		var atk := float(t.get("atk_base", 0.0))
		var interval := float(t.get("interval_base", 0.8))
		if interval > 0.0:
			dps += atk / interval
	return dps

## 关卡是否 BOSS 关（boss_id 非空）。
func _is_boss_stage(stage: int) -> bool:
	var lvl: Dictionary = DataRegistry.level_by_stage(stage)
	return String(lvl.get("boss_id", "")) != ""

## 设计可作战时长（秒）：普通关 60–90s 中值 75，BOSS 关 90–120s 中值 105（对齐 GDD 6.0 / 6.6）。
func _design_time(stage: int) -> float:
	return 105.0 if _is_boss_stage(stage) else 75.0

# ---------- 逐关压测 ----------

func _run_preset(cfg: Dictionary) -> void:
	_setup_loadout(cfg)
	var preset := String(cfg["name"])
	var total: int = DataRegistry.levels().size()
	print("[stress] preset=", preset, " stages=", total)
	for stage in range(1, total + 1):
		GameState.stage_progress = stage
		var battle: Node = load(BATTLE_SCENE).instantiate()
		add_child(battle)
		# 关闭主循环自动驱动，改由下方循环手动步进一帧；静默表现层避免 Tween 跨关悬空。
		battle.set_process(false)
		battle.perf_silent = true
		battle.auto_replay = true
		battle.show_floats = false

		var outcome := { "victory": false, "finished": false }
		battle.battle_finished.connect(func(v: bool, _r: Dictionary):
			outcome["victory"] = v
			outcome["finished"] = true
		)

		var frames := 0
		while not outcome["finished"] and frames < MAX_FRAMES:
			battle._running = true
			battle._process(DT)
			frames += 1

		var theory := int(_theory_hp(stage, float(battle._stage_hp_mult)))
		var panel_dps := _panel_dps(battle)
		var design_t := _design_time(stage)
		var margin_design := 0.0
		var margin_actual := 0.0
		if theory > 0:
			margin_design = panel_dps * design_t / theory
			margin_actual = panel_dps * float(battle._battle_time) / theory

		_results.append({
			"preset": preset,
			"stage": stage,
			"victory": bool(outcome["victory"]),
			"timeout": not outcome["finished"],
			"wall_hp": int(battle.wall_hp),
			"wall_max": int(battle.wall_max),
			"kills": int(battle.kills),
			"total": int(battle._total_mobs),
			"gold": int(battle.gold),
			"energy": int(battle.energy_level),
			"time": float(battle._battle_time),
			"frames": frames,
			"theory_hp": theory,
			"dealt": int(round(battle.total_damage)),
			"panel_dps": panel_dps,
			"design_t": design_t,
			"margin_design": margin_design,
			"margin_actual": margin_actual,
		})
		print("[stress] ", _row_brief(_results[-1]))

		battle.queue_free()

# ---------- 报表 ----------

func _row_brief(r: Dictionary) -> String:
	var pct := 0
	if int(r["wall_max"]) > 0:
		pct = int(round(100.0 * int(r["wall_hp"]) / int(r["wall_max"])))
	var leak: int = int(r["total"]) - int(r["kills"])
	return "%s stage=%d %s wall=%d/%d(%d%%) kill=%d/%d leak=%d gold=%d energy=%d time=%.1fs%s" % [
		r["preset"], r["stage"],
		"win" if r["victory"] else "lose",
		r["wall_hp"], r["wall_max"], pct,
		r["kills"], r["total"], leak,
		r["gold"], r["energy"], r["time"],
		" TIMEOUT" if r["timeout"] else "",
	]

func _print_report() -> void:
	var safety := float(DataRegistry.balance_at("combat.safety_margin", 1.15))
	print("=== STRESS REPORT BEGIN ===")
	print("safety_margin=", safety, " (margin_design = panel_dps x design_T / theory_hp; 红线=", safety, ")")
	print("preset,stage,result,timeout,wall_hp,wall_max,wall_pct,kills,total,leak,gold,energy,time_s,theory_hp,dealt,hp_ratio,panel_dps,design_t,margin_design,margin_actual")
	for r in _results:
		var pct := 0
		if int(r["wall_max"]) > 0:
			pct = int(round(100.0 * int(r["wall_hp"]) / int(r["wall_max"])))
		var leak: int = int(r["total"]) - int(r["kills"])
		var ratio := 0.0
		if int(r["theory_hp"]) > 0:
			ratio = float(r["dealt"]) / float(r["theory_hp"])
		print("%s,%d,%s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%.1f,%d,%d,%.2f,%.1f,%.0f,%.2f,%.2f" % [
			r["preset"], r["stage"],
			"win" if r["victory"] else "lose",
			"timeout" if r["timeout"] else "-",
			r["wall_hp"], r["wall_max"], pct,
			r["kills"], r["total"], leak,
			r["gold"], r["energy"], r["time"],
			r["theory_hp"], r["dealt"], ratio,
			r["panel_dps"], r["design_t"], r["margin_design"], r["margin_actual"],
		])
	print("=== STRESS REPORT END ===")
