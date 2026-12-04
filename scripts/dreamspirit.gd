extends Control
## 仙灵抽卡界面：消耗召将券（不足扣仙玉）随机获得神话护卫；重复获得折算仙魄。
## 概率与数值为 MVP 虚构占位，后续在编辑器/数据表内调平衡。图鉴持有记录在 GameState.owned_heroes。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const PULL_TICKET_COST := 1
const PULL_JADE_COST := 10
const DUPLICATE_ESSENCE := 2

const RARITY_COLORS: Array[Color] = [
	Color(0.62, 0.62, 0.62), # 白
	Color(0.30, 0.78, 0.30), # 绿
	Color(0.25, 0.55, 0.95), # 蓝
	Color(0.62, 0.35, 0.95), # 紫
	Color(0.95, 0.60, 0.15), # 橙
	Color(0.90, 0.25, 0.25), # 红
]

var _resource_label: Label
var _result_label: Label
var _pull_button: Button
var _grid: GridContainer

func _ready() -> void:
	_build_layout()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()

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

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "仙灵抽卡"
	title.add_theme_font_size_override("font_size", 30)
	top_bar.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	_resource_label = Label.new()
	_resource_label.add_theme_font_size_override("font_size", 18)
	top_bar.add_child(_resource_label)

	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(func(): get_tree().change_scene_to_file(MAIN_SCENE))
	top_bar.add_child(back)

	# 抽卡面板
	var panel := PanelContainer.new()
	root.add_child(panel)
	var panel_vbox := VBoxContainer.new()
	panel_vbox.add_theme_constant_override("separation", 12)
	panel_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(panel_vbox)

	_result_label = Label.new()
	_result_label.text = "消耗 1 召将券，或 %d 仙玉，抽取一位仙灵护卫" % PULL_JADE_COST
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.add_theme_font_size_override("font_size", 18)
	panel_vbox.add_child(_result_label)

	_pull_button = Button.new()
	_pull_button.custom_minimum_size = Vector2(260, 70)
	_pull_button.add_theme_font_size_override("font_size", 24)
	_pull_button.pressed.connect(_on_pull)
	panel_vbox.add_child(_pull_button)

	var tip := Label.new()
	tip.text = "图鉴"
	tip.add_theme_font_size_override("font_size", 20)
	root.add_child(tip)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

func _refresh() -> void:
	if is_instance_valid(_resource_label):
		_resource_label.text = "🎫%d  💎%d" % [GameState.ticket, GameState.jade]
	if is_instance_valid(_pull_button):
		_pull_button.text = "召将 · 🎫%d / 💎%d" % [PULL_TICKET_COST, PULL_JADE_COST]
	_rebuild_grid()

func _rebuild_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()

	var heroes := DataRegistry.all_heroes()
	heroes.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
	)
	for hero_data in heroes:
		_grid.add_child(_make_entry(hero_data))

func _make_entry(hero_data: Dictionary) -> PanelContainer:
	var hero_id := String(hero_data.get("id", ""))
	var owned := GameState.has_hero(hero_id)
	var rarity := clampi(int(hero_data.get("rarity", 0)), 0, RARITY_COLORS.size() - 1)

	var card := PanelContainer.new()
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4)
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(inner)

	var emoji := Label.new()
	emoji.text = String(hero_data.get("emoji", "?")) if owned else "❓"
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", 34)
	inner.add_child(emoji)

	var name_lbl := Label.new()
	name_lbl.text = String(hero_data.get("name", "?")) if owned else "未收录"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	inner.add_child(name_lbl)

	var rarity_lbl := Label.new()
	rarity_lbl.modulate = RARITY_COLORS[rarity]
	rarity_lbl.text = "★".repeat(int(hero_data.get("rarity", 0)))
	rarity_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rarity_lbl.add_theme_font_size_override("font_size", 14)
	inner.add_child(rarity_lbl)

	if not owned:
		card.modulate = Color(0.45, 0.45, 0.45)
	return card

# ---------- 抽卡 ----------

## 稀有度抽卡权重（占位概率）：越高越易出。
func _weight(hero_data: Dictionary) -> int:
	match int(hero_data.get("rarity", 4)):
		6: return 1
		5: return 3
		4: return 8
	return 5

func _roll_hero() -> Dictionary:
	var pool := DataRegistry.all_heroes()
	var total := 0
	for h in pool:
		total += _weight(h)
	var roll := randf() * float(total)
	var acc := 0.0
	var picked: Dictionary = pool[0] if not pool.is_empty() else {}
	for h in pool:
		acc += float(_weight(h))
		if roll < acc:
			picked = h
			break
	return picked

func _on_pull() -> void:
	# 优先消耗召将券，不足再扣仙玉。
	if GameState.ticket >= PULL_TICKET_COST:
		GameState.spend_resource("ticket", PULL_TICKET_COST)
	elif GameState.jade >= PULL_JADE_COST:
		GameState.spend_resource("jade", PULL_JADE_COST)
	else:
		_result_label.text = "召将券与仙玉不足，无法召将"
		return

	var hero := _roll_hero()
	if hero.is_empty():
		_result_label.text = "卡池为空"
		return
	var hero_id := String(hero.get("id", ""))
	var is_new := GameState.own_hero(hero_id)

	if is_new:
		_result_label.text = "✨ 新仙灵收录：%s %s" % [String(hero.get("emoji", "")), String(hero.get("name", ""))]
	else:
		GameState.add_resource("essence", DUPLICATE_ESSENCE)
		_result_label.text = "重复获取 %s，折算 ✨%d 仙魄" % [String(hero.get("name", "")), DUPLICATE_ESSENCE]

	SaveManager.save_game()
	_refresh()
