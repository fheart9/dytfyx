extends Control
## 队伍编队界面：英雄列表、上阵/下阵、上阵位限制、战力与属性汇总。
## 数据来自 DataRegistry，队伍状态由 GameState 维护。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95), # 蓝
	Color(0.62, 0.35, 0.95), # 紫
	Color(0.95, 0.60, 0.15), # 橙
	Color(0.90, 0.25, 0.25), # 红
	Color(1.00, 0.84, 0.20), # 金
]

var _list_box: VBoxContainer
var _slots_box: HBoxContainer
var _summary_label: Label
var _tip_label: Label

func _ready() -> void:
	_build_layout()
	GameState.team_changed.connect(_rebuild)
	_rebuild()

func _exit_tree() -> void:
	if GameState.team_changed.is_connected(_rebuild):
		GameState.team_changed.disconnect(_rebuild)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	root.offset_left = 24
	root.offset_top = 24
	root.offset_right = -24
	root.offset_bottom = -24
	add_child(root)

	# 顶部栏
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "队伍编队"
	title.add_theme_font_size_override("font_size", 30)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_bar.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(_goto_main)
	top_bar.add_child(back)

	# 上阵位区
	var slots_panel := PanelContainer.new()
	root.add_child(slots_panel)
	var slots_vbox := VBoxContainer.new()
	slots_vbox.add_theme_constant_override("separation", 8)
	slots_panel.add_child(slots_vbox)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 20)
	slots_vbox.add_child(_summary_label)

	_slots_box = HBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 12)
	slots_vbox.add_child(_slots_box)

	# 提示条
	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 18)
	_tip_label.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip_label)

	# 英雄列表
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_box)

func _rebuild() -> void:
	_refresh_slots()
	_refresh_list()

func _refresh_slots() -> void:
	for child in _slots_box.get_children():
		child.queue_free()

	var power := GameState.team_total_power()
	_summary_label.text = "已上阵 %d/%d　总攻击 %d" % [
		power.count, GameState.MAX_TEAM_SIZE, power.atk
	]

	for i in GameState.MAX_TEAM_SIZE:
		var slot := _make_slot_panel()
		if i < GameState.team.size():
			var hero_id := GameState.team[i]
			_fill_slot(slot, DataRegistry.hero(hero_id), hero_id)
		else:
			_fill_slot(slot, {}, "")
		_slots_box.add_child(slot)

func _refresh_list() -> void:
	for child in _list_box.get_children():
		child.queue_free()

	var heroes := DataRegistry.all_heroes()
	heroes.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
	)
	for hero_data in heroes:
		_list_box.add_child(_make_hero_card(hero_data))

func _make_slot_panel() -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(210, 150)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	slot.add_child(inner)
	slot.set_meta("inner", inner)
	return slot

func _fill_slot(slot: PanelContainer, hero_data: Dictionary, hero_id: String) -> void:
	var inner: VBoxContainer = slot.get_meta("inner")
	for child in inner.get_children():
		child.queue_free()

	if hero_id == "":
		var empty := Label.new()
		empty.text = "空位"
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.modulate = Color(0.6, 0.6, 0.6)
		inner.add_child(empty)
		return

	var emoji := Label.new()
	emoji.text = str(hero_data.get("emoji", "?"))
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", 40)
	inner.add_child(emoji)

	var name_lbl := Label.new()
	name_lbl.text = str(hero_data.get("name", "?"))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 20)
	inner.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = str(hero_data.get("role", ""))
	role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role_lbl.add_theme_font_size_override("font_size", 15)
	role_lbl.modulate = Color(0.75, 0.75, 0.75)
	inner.add_child(role_lbl)

func _make_hero_card(hero_data: Dictionary) -> PanelContainer:
	var hero_id := str(hero_data.get("id", ""))
	var unlocked := GameState.is_hero_unlocked(hero_data)
	var on_team := GameState.team.has(hero_id)
	var rarity_idx := clampi(int(hero_data.get("rarity", 1)) - 1, 0, RARITY_COLORS.size() - 1)

	var card := PanelContainer.new()
	# 品级色作为卡片底色，立绘与文字保持原色不被染色；未解锁整体置灰兜底。
	var rarity_col := RARITY_COLORS[rarity_idx] if unlocked else Color(0.5, 0.5, 0.5)
	card.modulate = Color(1, 1, 1) if unlocked else Color(0.5, 0.5, 0.5)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = rarity_col.darkened(0.55)
	card_sb.border_color = rarity_col
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(10)
	card_sb.content_margin_left = 10
	card_sb.content_margin_right = 10
	card_sb.content_margin_top = 8
	card_sb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", card_sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(hbox)

	# 左：头像 + 名称
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.custom_minimum_size = Vector2(220, 0)
	hbox.add_child(left)

	var emoji := Label.new()
	emoji.text = str(hero_data.get("emoji", "?"))
	emoji.add_theme_font_size_override("font_size", 36)
	left.add_child(emoji)

	var name_line := Label.new()
	name_line.text = "%s · %s" % [str(hero_data.get("name", "?")), str(hero_data.get("title", ""))]
	name_line.add_theme_font_size_override("font_size", 20)
	left.add_child(name_line)

	var role_lbl := Label.new()
	role_lbl.text = str(hero_data.get("role", ""))
	role_lbl.add_theme_font_size_override("font_size", 15)
	role_lbl.modulate = Color(0.8, 0.8, 0.8)
	left.add_child(role_lbl)

	# 中：属性
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	hbox.add_child(mid)

	var atk := int(round(GameState.hero_atk(hero_id)))
	var interval := float(hero_data.get("attack_interval", 1.0))

	var stats := Label.new()
	stats.text = "攻击 %d　攻速 %.2fs" % [atk, interval]
	stats.add_theme_font_size_override("font_size", 18)
	mid.add_child(stats)

	var unlock_text: String
	if on_team:
		unlock_text = "已上阵"
	elif unlocked:
		unlock_text = "可上阵"
	else:
		unlock_text = "解锁条件：" + str(hero_data.get("unlock", "—"))
	var cond := Label.new()
	cond.text = unlock_text
	cond.add_theme_font_size_override("font_size", 15)
	cond.modulate = Color(0.75, 0.75, 0.75)
	mid.add_child(cond)

	# 右：操作按钮
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(120, 56)
	btn.add_theme_font_size_override("font_size", 18)
	if on_team:
		btn.text = "下阵"
	elif unlocked:
		btn.text = "上阵"
	else:
		btn.text = "未解锁"
		btn.disabled = true
	btn.pressed.connect(_on_toggle.bind(hero_id))
	hbox.add_child(btn)

	return card

func _on_toggle(hero_id: String) -> void:
	var result := GameState.toggle_team_member(hero_id)
	if bool(result.get("ok", false)):
		_tip_label.text = str(result.get("reason", ""))
	else:
		_tip_label.text = "无法上阵：" + str(result.get("reason", ""))
