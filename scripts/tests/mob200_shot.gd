extends Node
## 开局 3 蓝实跑取证：不改队伍、不拉等级，直接走默认存档状态进第 1 关，
## 按游戏时间节点连拍，核对「3 个炮台 / 妖 x/200 / 时长 2 分半」。
## 注意：必须走真实时间（不能在一帧里连调多次 _process，会让表现层节点在同一帧被反复创建/释放并触发引擎崩溃）。
## 运行：Godot --path <proj> res://scenes/tests/mob200_shot.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const OUT_DIR := "res://_shots/start3blue/"
const CHECKPOINTS: Array = [3.0, 40.0, 100.0, 150.0]

var battle: Node


func _ready() -> void:
	await get_tree().process_frame
	# 走真实开局：只重置到出厂默认（3 蓝 Lv1），不 debug_unlock_all / 不 fill_team。
	GameState.debug_reset_to_default()
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0
	print("[start3blue] team=%s levels=%s" % [str(GameState.team), str(GameState.hero_levels)])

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
		print("[start3blue] t=%.0fs kills=%d/%d energy=%d wall=%d/%d 首怪max_hp=%.1f turrets=%d" % [
			float(battle._battle_time), int(battle.kills), int(battle._total_mobs),
			int(battle.energy_level), int(battle.wall_hp), int(battle.wall_max),
			first_hp, battle.turrets.size()])
	get_tree().quit(0)
