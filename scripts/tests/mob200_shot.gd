extends Node
## 200 只/关 实跑取证：真实 battle.tscn 里跑第 1 关，按游戏时间节点连拍，
## 记录 HUD（妖 x/200）、能量等级、单只血量等，用于核对「怪多但总血不变」。
## 注意：必须走真实时间（不能在一帧里连调多次 _process，会让表现层节点在同一帧被反复创建/释放并触发引擎崩溃）。
## 运行：Godot --path <proj> res://scenes/tests/mob200_shot.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const OUT_DIR := "res://_shots/mob200/"
const CHECKPOINTS: Array = [3.0, 30.0, 90.0, 150.0, 230.0]

var battle: Node


func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.debug_fill_team()
	GameState.hero_levels = {}
	for h in GameState.team:
		GameState.hero_levels[String(h)] = 5
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	battle = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.auto_replay = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	for i in CHECKPOINTS.size():
		await get_tree().create_timer(1.0).timeout   # 按 1s 粒度等待，避免依赖 _process 频次
		var target := float(CHECKPOINTS[i])
		while float(battle._battle_time) < target:
			await get_tree().create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("%sshot_%02d.png" % [OUT_DIR, i]))
		var first_hp := -1.0
		if not battle.enemies.is_empty():
			first_hp = float(battle.enemies[0]["max_hp"])
		print("[mob200shot] t=%.0fs kills=%d/%d energy=%d wall=%d/%d 首怪max_hp=%.1f alive=%d" % [
			float(battle._battle_time), int(battle.kills), int(battle._total_mobs),
			int(battle.energy_level), int(battle.wall_hp), int(battle.wall_max),
			first_hp, battle.enemies.size()])
	get_tree().quit(0)
