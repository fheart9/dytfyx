extends Control
## 调试数据面板（仅调试构建由主界面入口进入）：一键解锁英雄 / 材料 / 满编 / 养成，独立调试存档。
## 注意：本页所有数值为测试用占位，非正式平衡配置；正式 release 包不显示入口。

const MAIN_SCENE := "res://scenes/main/main.tscn"
const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

var _info_label: Label
var _tip_label: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()

func _exit_tree() -> void:
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)
	if GameState.team_changed.is_connected(_refresh):
		GameState.team_changed.disconnect(_refresh)

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.10, 0.12, 0.20)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_top = 24
	root.offset_right = -24
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	var title := Label.new()
	title.text = "🧪 调试数据面板（仅测试）"
	title.add_theme_font_size_override("font_size", 28)
	root.add_child(title)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override("font_size", 18)
	_info_label.modulate = Color(0.8, 0.9, 1.0)
	root.add_child(_info_label)

	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 15)
	_tip_label.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip_label)

	_add_button(root, "🧪 测试预设：蓝队5人 · 数量×3 · 血量×5 · 资源拉满", GameState.debug_apply_test_preset)
	_add_button(root, "♻️ 还原测试难度倍率（数量/血量回 1）", GameState.debug_clear_test_preset)
	_add_button(root, "✨ 一键全量（解锁全英雄 + 材料拉满 + 满编5人 + 养成拉满）", _on_fill_all)
	_add_button(root, "解锁全部英雄", GameState.debug_unlock_all)
	_add_button(root, "材料拉满", GameState.debug_fill_resources)
	_add_button(root, "满编 5 人（按流派去重）", GameState.debug_fill_team)
	_add_button(root, "养成拉满（等级 / 城墙 / 武器）", GameState.debug_max_levels)
	_add_button(root, "💾 保存测试进度（独立调试存档）", _on_save_debug)
	_add_button(root, "📂 载入测试进度", _on_load_debug)
	_add_button(root, "🗑 清空调试存档并恢复默认", _on_reset_debug)
	_add_button(root, "⚔️ 直接进入战斗（调试旁路，复核形象/动画）", _goto_battle)

	var back := Button.new()
	back.text = "返回主城"
	back.custom_minimum_size = Vector2(560, 64)
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(_goto_main)
	root.add_child(back)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _goto_battle() -> void:
	get_tree().call_deferred("change_scene_to_file", BATTLE_SCENE)

func _add_button(parent: VBoxContainer, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(560, 60)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	parent.add_child(b)

func _on_fill_all() -> void:
	GameState.debug_unlock_all()
	GameState.debug_fill_resources()
	GameState.debug_fill_team()
	GameState.debug_max_levels()
	_set_tip("已一键填满测试数据。")

func _on_save_debug() -> void:
	SaveManager.save_debug()
	_set_tip("测试进度已存入独立调试存档。")

func _on_load_debug() -> void:
	if SaveManager.load_debug():
		_set_tip("已载入调试存档。")
	else:
		_set_tip("没有可载入的调试存档。")

func _on_reset_debug() -> void:
	SaveManager.reset_debug()
	GameState.debug_reset_to_default()
	_set_tip("调试存档已清空，内存恢复默认。")

func _refresh() -> void:
	var power := GameState.team_total_power()
	_info_label.text = "🪙%d  💎%d  ✨%d  🎫%d  🌀%d  🪨%d\n上阵 %d/%d　战力 %d　已解锁英雄 %d" % [
		GameState.coin, GameState.jade, GameState.stamina, GameState.ticket,
		GameState.essence, GameState.ore, power.count, GameState.MAX_TEAM_SIZE,
		power.atk, GameState.owned_heroes.size()]

func _set_tip(msg: String) -> void:
	_tip_label.text = msg
