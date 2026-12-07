extends Node
## 定向诊断：单关单口径，打印阶段缩放 / 炮台面板与秒伤 / 总伤害 / 分炮台伤害 / 怪物理论总血。
## 运行：Godot --headless --path <proj> res://scenes/tests/diag_stage.tscn --stage 10 --preset weak
## 纯只读探针，不改存档与正式数值。

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const MAX_FRAMES: int = 60 * 120

func _ready() -> void:
	await get_tree().process_frame
	var stage := 10
	var preset := "weak"
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--stage" and i + 1 < args.size():
			stage = int(args[i + 1])
		elif args[i] == "--preset" and i + 1 < args.size():
			preset = args[i + 1]
	_diag(preset, stage)
	get_tree().quit(0)

func _setup(preset: String) -> void:
	GameState.debug_reset_to_default()
	if preset == "full":
		GameState.debug_unlock_all()
		GameState.debug_fill_team()
		GameState.debug_max_levels()
	else:
		var weak_team: Array[String] = ["bastet", "hermes", "zhurong"]
		GameState.owned_heroes = weak_team.duplicate()
		GameState.hero_levels = { "bastet": 1, "hermes": 1, "zhurong": 1 }
		GameState.set_team(weak_team)
		GameState.wall_level = 1
		GameState.weapon_level = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

func _theory_hp(stage: int, hp_mult: float) -> Dictionary:
	var lvl: Dictionary = DataRegistry.level_by_stage(stage)
	var total: float = 0.0
	var per: Dictionary = {}
	for wave in lvl.get("waves", []):
		var data: Dictionary = DataRegistry.enemy(String(wave.get("enemy", "")))
		var hp := float(data.get("hp", 40)) * hp_mult
		var cnt := int(wave.get("count", 1))
		per[data.get("id", "?")] = per.get(data.get("id", "?"), 0) + cnt
		total += hp * cnt
	var boss_id := String(lvl.get("boss_id", ""))
	if boss_id != "":
		var bdata: Dictionary = DataRegistry.enemy(boss_id)
		var bhp := float(bdata.get("hp", 40)) * hp_mult
		per[boss_id] = per.get(boss_id, 0) + 1
		total += bhp
	return { "hp": total, "per": per }

func _diag(preset: String, stage: int) -> void:
	_setup(preset)
	GameState.stage_progress = stage
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false

	var outcome := { "victory": false, "finished": false }
	battle.battle_finished.connect(func(v: bool, _r: Dictionary):
		outcome["finished"] = true
		outcome["victory"] = v
	)

	var frames := 0
	var last_alive_frame := 0
	var stuck_logged := false
	while not outcome["finished"] and frames < MAX_FRAMES:
		battle._running = true
		battle._process(DT)
		frames += 1
		var alive := 0
		for e in battle.enemies:
			if not e["dead"]:
				alive += 1
		if alive > 0:
			last_alive_frame = frames
		if (not battle._running or get_tree().paused) and not stuck_logged:
			stuck_logged = true
			print("  [monitor] frame=", frames, " time=", round(battle._battle_time * 10.0) / 10.0,
				" running=", battle._running, " paused=", get_tree().paused,
				" kills=", battle.kills, " alive=", alive)
	print("last_alive_frame=", last_alive_frame, " final_frame=", frames)

	var theory := _theory_hp(stage, float(battle._stage_hp_mult))
	print("=== DIAG ", preset, " stage=", stage, " ===")
	print("hp_mult=", battle._stage_hp_mult, " atk_mult=", battle._stage_atk_mult)
	print("theory_total_hp=", int(theory["hp"]), " composition=", theory["per"])
	print("turret_count=", battle.turrets.size())
	for t in battle.turrets:
		var dpt := float(t["atk_base"]) / float(t["interval_base"])
		print("  turret ", t["id"], " atk=", t["atk_base"], " interval=", t["interval_base"],
			" dpt=", round(dpt * 10.0) / 10.0, " dealt=", round(float(t["deal_damage"])))
	print("total_damage=", round(battle.total_damage), " kills=", battle.kills,
		" total=", battle._total_mobs, " wall=", battle.wall_hp, "/", battle.wall_max,
		" time=", round(battle._battle_time * 10.0) / 10.0, " frames=", frames,
		" victory=", outcome["victory"], " timeout=", not outcome["finished"], " running=", battle._running)
	print("enemies_count=", battle.enemies.size(), " spawn_queue=", battle.spawn_queue.size())
	var alive := 0
	for i in battle.enemies:
		if not i["dead"]:
			alive += 1
	print("alive_count=", alive)
	if not outcome["finished"]:
		battle._check_end()
		print("after manual _check_end: victory=", outcome["victory"], " finished=", outcome["finished"], " running=", battle._running)
	for i in battle.enemies:
		print("  enemy[", battle.enemies.find(i), "] ", i["data"].get("id", "?"),
			" dead=", i["dead"], " hp=", round(float(i["hp"]) * 10.0) / 10.0,
			" valid=", is_instance_valid(i["node"]), " boss=", i.get("boss", false))
	battle.queue_free()
