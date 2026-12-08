extends Node
## 实战取证：不干预战斗，跑 3 秒后抓一张局内截图，确认普攻/弹道/怪物同屏正常。
## 运行：Godot --path <proj> res://scenes/tests/rig_live_shot.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const OUT := "res://_shots/live.png"

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["sunwukong", "houyi", "zhurong"])
	GameState.hero_levels = { "sunwukong": 5, "houyi": 5, "zhurong": 5 }
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.auto_replay = false
	await get_tree().create_timer(3.0).timeout
	for t in battle.turrets:
		print("[live] turret=", t["id"], " rig=", t.get("rig", null), " anim=", (t["rig"].anim.current_animation if t.get("rig", null) != null else "-"))
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("[live] saved ", OUT, " enemies=", battle.enemies.size(), " kills=", battle.kills, " wall=", battle.wall_hp)
	get_tree().quit(0)