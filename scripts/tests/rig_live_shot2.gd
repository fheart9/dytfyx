extends Node
## 实战取证（不含三选一弹窗窗口）：跑 0.9s 抓一张局内截图，确认小人站位、朝向、弹道。
## 运行：Godot --path <proj> res://scenes/tests/rig_live_shot2.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["sunwukong", "houyi", "zhurong", "bastet", "loki"])
	GameState.hero_levels = { "sunwukong": 5, "houyi": 5, "zhurong": 5, "bastet": 5, "loki": 5 }
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.auto_replay = false
	await get_tree().create_timer(0.9).timeout
	for t in battle.turrets:
		print("[live2] turret=", t["id"], " pos=", t["pos"], " anim=", (t["rig"].anim.current_animation if t.get("rig", null) != null else "-"))
	await RenderingServer.frame_post_draw
	(get_viewport().get_texture().get_image()).save_png(
		ProjectSettings.globalize_path("res://_shots/live2.png"))
	print("[live2] saved enemies=", battle.enemies.size(), " projectiles=", battle.projectiles.size())
	get_tree().quit(0)