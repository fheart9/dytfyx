extends Node
## 萌仙页卡片取证：造三档持有量（Lv.1 7/10、Lv.8 7/30、满级 MAX）→ 截图首屏。
## 运行：Godot --path <proj> res://scenes/tests/hero_card_shot.tscn --resolution 720x1280

const HEROES_SCENE := "res://scenes/heroes/heroes.tscn"
const OUT_DIR := "res://_shots/hero_cards/"

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 7
	GameState.hero_levels["hermes"] = 8
	GameState.hero_cards["hermes"] = 7
	GameState.hero_levels["zhurong"] = GameState.hero_level_cap()
	GameState.hero_cards["zhurong"] = 0
	GameState.hero_cards["loki"] = 32
	GameState.hero_cards["sunwukong"] = 118
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var page: Control = load(HEROES_SCENE).instantiate()
	add_child(page)
	await get_tree().process_frame

	# 滚到英雄网格区再截一张
	var grid: GridContainer = _find_grid(page)
	var scroll := _find_scroll(page)
	if grid != null and scroll != null:
		await get_tree().process_frame
		scroll.scroll_vertical = int(maxf(0.0, grid.position.y - 40.0))
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot("grid")

	# 滚到底部：看蓝档 7/10、8 级 7/30、满级 MAX
	if scroll != null:
		scroll.scroll_vertical = 999999
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_shot("grid_bottom")
	print("[hero_card_shot] cap=", GameState.hero_level_cap())
	get_tree().quit(0)

func _find_grid(node: Node) -> GridContainer:
	if node is GridContainer:
		return node as GridContainer
	for child in node.get_children():
		var hit := _find_grid(child)
		if hit != null:
			return hit
	return null

func _find_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node as ScrollContainer
	for child in node.get_children():
		var hit := _find_scroll(child)
		if hit != null:
			return hit
	return null

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("%s%s.png" % [OUT_DIR, name]))
