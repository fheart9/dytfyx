extends Node
## 悟空 7 帧序列图实战取证：真实 battle.tscn 里跑，连拍多张，抓挥棒过程。
## 运行：Godot --path <proj> res://scenes/tests/wk_frames_shot.tscn --resolution 720x1280

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const OUT_DIR := "res://_shots/wk_frames/"

var battle: Node


func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(["sunwukong"])
	GameState.hero_levels = { "sunwukong": 5 }
	GameState.stage_progress = 1
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0

	battle = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.auto_replay = false

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	await get_tree().create_timer(1.2).timeout
	var t: Dictionary = battle.turrets[0]
	var rig = t.get("rig", null)
	print("[wkf] turret=", t.get("id"), " rig=", rig, " available=", (rig.is_available() if rig != null else false))
	if rig != null:
		print("[wkf] node=", rig.name, " script=", rig.get_script().resource_path if rig.get_script() != null else "-")
		var art = rig.get_node_or_null("Art")
		if art != null:
			print("[wkf] art_tex=", art.texture.resource_path if art.texture != null else "-",
				" scale=", art.scale, " pos=", rig.position)

	# 连拍：每 0.07s 一张，覆盖至少一轮完整挥棒（1.0s）
	for i in 14:
		await get_tree().create_timer(0.07).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("%sshot_%02d.png" % [OUT_DIR, i]))
		var idx := -1
		var mode := "-"
		if rig != null:
			idx = int(rig.get("_idx"))
			mode = String(rig.get("_mode"))
		print("[wkf] shot_%02d mode=%s idx=%d enemies=%d" % [i, mode, idx, battle.enemies.size()])
	get_tree().quit(0)