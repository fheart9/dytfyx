extends Node
## 悟空样式预览：干净纸上底 + 1:1 拆件小人，出两张图
##   1) poses.png      —— 待机 / 普攻命中帧 / 技能释放帧 三态并排
##   2) formation5.png —— 3 前 2 后排错位展开（按《荣耀仙灵》实测间距 111px、错位 49px 折算到 720 宽）
## 运行：Godot --path <proj> res://scenes/tests/wk_preview.tscn --resolution 720x1280

const RIG_SCRIPT := "res://scripts/ui/hero_rig.gd"
const OUT_DIR := "res://_shots/wk_preview/"

func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _poses()
	await _formation()
	get_tree().quit(0)

func _bg() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color("f3e7d3")
	r.size = Vector2(720, 1280)
	add_child(r)
	return r

func _rig(pos: Vector2) -> Node2D:
	var rig = load(RIG_SCRIPT).new()
	rig.position = pos
	add_child(rig)
	return rig

func _pose(rig: Node2D, name: String, t: float) -> void:
	rig.anim.play(name)
	rig.anim.seek(t, true)
	rig.anim.pause()

func _poses() -> void:
	_bg()
	# 上排：现版头身比；下排：头缩到 0.78（对标 2 头身方向）作 A/B 对照。
	var rows := [[1.0, 720.0]]
	for row in rows:
		var hs: float = row[0]
		var y: float = row[1]
		var i := 0
		for spec in [["idle", 1.0], ["attack", 0.08], ["skill_cast", 0.30]]:
			var rig := _rig(Vector2(200.0 + i * 160.0, y))
			await get_tree().process_frame
			if hs != 1.0:
				rig.head.scale = Vector2(hs, hs)
			_pose(rig, spec[0], spec[1])
			await get_tree().process_frame
			i += 1
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + "poses.png"))
	print("[wk] poses saved ", img.get_size())

func _formation() -> void:
	for c in get_children():
		c.queue_free()
	await get_tree().process_frame
	_bg()
	# 3 前（y=1010）+ 2 后（y=961，错位 49px），横向 111px 间距
	var spots := [
		Vector2(249, 961), Vector2(471, 961),          # 后排
		Vector2(138, 1010), Vector2(360, 1010), Vector2(582, 1010),  # 前排
	]
	for p in spots:
		var rig := _rig(p)
		await get_tree().process_frame
		_pose(rig, "idle", 1.0)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + "formation5.png"))
	print("[wk] formation saved ", img.get_size())
