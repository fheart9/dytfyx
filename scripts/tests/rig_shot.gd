extends Node
## 视觉取证：真实战斗场景里跑一遍孙悟空拆件小人，定格抓「待机 / 普攻命中帧 / 技能释放帧」三张图。
## 为了让姿势可复现，先停战斗主循环（_running=false），再用 AnimationPlayer.seek + pause 定格。
## 运行（需要渲染，不能 --headless）：
##   Godot --path <proj> res://scenes/tests/rig_shot.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const OUT_DIR := "res://_shots/"

func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["sunwukong"])
	GameState.hero_levels = { "sunwukong": 5 }
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.auto_replay = false
	await get_tree().create_timer(0.4).timeout
	# 停掉主循环与敌方推进，避免普攻把姿势打断。
	battle._running = false
	await get_tree().process_frame

	var t: Dictionary = battle.turrets[0]
	var rig = t.get("rig", null)
	print("[shot] turret rig=", rig, " node=", t.get("node", null))
	if rig == null:
		get_tree().quit(1)
		return

	rig.anim.play("idle")
	rig.anim.seek(1.0, true)
	rig.anim.pause()
	await _snap("1_idle")

	rig.anim.play("attack")
	rig.anim.seek(0.08, true)
	rig.anim.pause()
	await _snap("2_attack")

	rig.anim.play("skill_cast")
	rig.anim.seek(0.30, true)
	rig.anim.pause()
	await _snap("3_skill")

	get_tree().quit(0)

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := OUT_DIR + name + ".png"
	img.save_png(ProjectSettings.globalize_path(path))
	print("[shot] saved ", path, " size=", img.get_size())