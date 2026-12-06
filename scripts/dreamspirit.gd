extends Control
## 仙灵抽卡 + 萌仙图鉴：抽卡获取护卫，图鉴可查看每位萌仙的基础面板与技能。
## 概率与数值为 MVP 虚构占位；图鉴持有记录在 GameState.owned_heroes。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const PULL_TICKET_COST := 1
const PULL_JADE_COST := 10
const TEN_TICKET_COST := 10
const TEN_JADE_COST := 100
const DUPLICATE_ESSENCE := 2
## 占位保底阈值：连续 PITY_MAX 抽未出金档（rarity 5），下次必出金；GDD 未定，后续调平衡。
const PITY_MAX := 50
## 十连保底：至少 1 个橙及以上（rarity>=3），占位规则。
const TEN_MIN_RARITY := 3

const RARITY_NAMES := ["蓝", "紫", "橙", "红", "金"]
const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95),
	Color(0.62, 0.35, 0.95),
	Color(0.95, 0.60, 0.15),
	Color(0.90, 0.25, 0.25),
	Color(1.00, 0.84, 0.20),
]

var _resource_label: Label
var _result_label: Label
var _pull_button: Button
var _ten_button: Button
var _pity_label: Label
var _result_box: VBoxContainer
var _grid: GridContainer
var _detail_box: VBoxContainer
var _selected_id: String = ""

func _ready() -> void:
	_build_layout()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()

func _exit_tree() -> void:
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)
	if GameState.team_changed.is_connected(_refresh):
		GameState.team_changed.disconnect(_refresh)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	root.offset_left = 24
	root.offset_top = 24
	root.offset_right = -24
	root.offset_bottom = -24
	add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "萌仙召将"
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
	back.pressed.connect(_goto_main)
	top_bar.add_child(back)

	# 抽卡面板
	var panel := PanelContainer.new()
	root.add_child(panel)
	var panel_vbox := VBoxContainer.new()
	panel_vbox.add_theme_constant_override("separation", 10)
	panel_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(panel_vbox)

	_result_label = Label.new()
	_result_label.text = "消耗 1 召将券，或 %d 仙玉，抽取一位仙灵护卫" % PULL_JADE_COST
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.add_theme_font_size_override("font_size", 18)
	panel_vbox.add_child(_result_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	panel_vbox.add_child(btn_row)

	_pull_button = Button.new()
	_pull_button.custom_minimum_size = Vector2(200, 64)
	_pull_button.add_theme_font_size_override("font_size", 22)
	_pull_button.pressed.connect(_on_pull)
	btn_row.add_child(_pull_button)

	_ten_button = Button.new()
	_ten_button.custom_minimum_size = Vector2(200, 64)
	_ten_button.add_theme_font_size_override("font_size", 22)
	_ten_button.pressed.connect(_on_ten)
	btn_row.add_child(_ten_button)

	_pity_label = Label.new()
	_pity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pity_label.add_theme_font_size_override("font_size", 16)
	_pity_label.modulate = Color(0.75, 0.78, 0.85)
	panel_vbox.add_child(_pity_label)

	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", 4)
	panel_vbox.add_child(_result_box)

	var tip := Label.new()
	tip.text = "萌仙图鉴 · 点击条目查看面板与技能"
	tip.add_theme_font_size_override("font_size", 18)
	root.add_child(tip)

	# 图鉴：左列表 + 右详情
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(280, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

	var detail_panel := PanelContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(detail_panel)

	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 8)
	detail_panel.add_child(_detail_box)

func _refresh() -> void:
	if is_instance_valid(_resource_label):
		_resource_label.text = "🎫%d  💎%d" % [GameState.ticket, GameState.jade]
	if is_instance_valid(_pull_button):
		_pull_button.text = "单抽 · 🎫%d/💎%d" % [PULL_TICKET_COST, PULL_JADE_COST]
	if is_instance_valid(_ten_button):
		_ten_button.text = "十连 · 🎫%d/💎%d" % [TEN_TICKET_COST, TEN_JADE_COST]
	if is_instance_valid(_pity_label):
		_pity_label.text = "保底进度 %d/%d（满保底下次必出金档）" % [GameState.pity_counter, PITY_MAX]
	if is_instance_valid(_result_box):
		for child in _result_box.get_children():
			child.queue_free()
	_rebuild_grid()
	if _selected_id == "" and DataRegistry.all_heroes().size() > 0:
		_selected_id = String(DataRegistry.all_heroes()[0].get("id", ""))
	_show_detail(_selected_id)

func _rebuild_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()

	var heroes := DataRegistry.all_heroes()
	heroes.sort_custom(func(a: Dictionary, b: Dictionary):
		return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
	)
	for hero_data in heroes:
		_grid.add_child(_make_entry(hero_data))

func _make_entry(hero_data: Dictionary) -> Button:
	var hero_id := String(hero_data.get("id", ""))
	var owned := GameState.has_hero(hero_id)
	var rarity_idx := clampi(int(hero_data.get("rarity", 1)) - 1, 0, RARITY_COLORS.size() - 1)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(128, 56)
	btn.text = "%s %s" % [String(hero_data.get("emoji", "?")), String(hero_data.get("name", "?"))]
	btn.add_theme_font_size_override("font_size", 16)
	var rarity_col := RARITY_COLORS[rarity_idx] if owned else Color(0.5, 0.5, 0.5)
	btn.modulate = Color(1, 1, 1) if owned else Color(0.5, 0.5, 0.5)
	var btn_sb := StyleBoxFlat.new()
	btn_sb.bg_color = rarity_col.darkened(0.55)
	btn_sb.border_color = rarity_col
	btn_sb.set_border_width_all(2)
	btn_sb.set_corner_radius_all(8)
	btn.add_theme_stylebox_override("panel", btn_sb)
	btn.pressed.connect(_on_entry_picked.bind(hero_id))
	return btn

func _on_entry_picked(hero_id: String) -> void:
	_selected_id = hero_id
	_show_detail(hero_id)

func _show_detail(hero_id: String) -> void:
	for child in _detail_box.get_children():
		child.queue_free()
	var hero_data := DataRegistry.hero(hero_id)
	if hero_data.is_empty():
		var empty := Label.new()
		empty.text = "暂无萌仙"
		_detail_box.add_child(empty)
		return

	var owned := GameState.has_hero(hero_id)
	var rarity_idx := clampi(int(hero_data.get("rarity", 1)) - 1, 0, RARITY_NAMES.size() - 1)
	var skill: Dictionary = hero_data.get("skill", {})

	var head := Label.new()
	head.text = "%s  %s · %s" % [String(hero_data.get("emoji", "?")), String(hero_data.get("name", "?")), String(hero_data.get("title", ""))]
	head.add_theme_font_size_override("font_size", 24)
	head.modulate = RARITY_COLORS[rarity_idx]
	_detail_box.add_child(head)

	var meta := Label.new()
	meta.text = "档位：%s　阵营：%s　定位：%s　%s" % [
		RARITY_NAMES[rarity_idx], String(hero_data.get("faction", "—")),
		String(hero_data.get("role", "—")), "未收录" if not owned else "已收录"
	]
	meta.add_theme_font_size_override("font_size", 16)
	_detail_box.add_child(meta)

	var stats := Label.new()
	stats.text = "攻击 %d　攻速 %.2fs" % [
		int(hero_data.get("base_atk", 0)),
		float(hero_data.get("attack_interval", 1.0))
	]
	stats.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(stats)

	var attack_lbl := Label.new()
	attack_lbl.text = "普攻：%s" % String(hero_data.get("attack", "—"))
	attack_lbl.add_theme_font_size_override("font_size", 16)
	attack_lbl.modulate = Color(0.82, 0.82, 0.82)
	attack_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(attack_lbl)

	var skill_name := Label.new()
	skill_name.text = "技能：%s　[%s]" % [String(skill.get("name", "—")), String(skill.get("tag", "—"))]
	skill_name.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(skill_name)

	var skill_desc := Label.new()
	skill_desc.text = String(skill.get("desc", ""))
	skill_desc.add_theme_font_size_override("font_size", 16)
	skill_desc.modulate = Color(0.82, 0.82, 0.82)
	skill_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(skill_desc)

	var synergy: Dictionary = hero_data.get("synergy", {})
	if not synergy.is_empty():
		var syn_name := Label.new()
		syn_name.text = "附加协同：%s" % String(synergy.get("name", "—"))
		syn_name.add_theme_font_size_override("font_size", 17)
		syn_name.modulate = RARITY_COLORS[rarity_idx]
		_detail_box.add_child(syn_name)

		var syn_desc := Label.new()
		syn_desc.text = String(synergy.get("desc", ""))
		syn_desc.add_theme_font_size_override("font_size", 15)
		syn_desc.modulate = Color(0.82, 0.82, 0.82)
		syn_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(syn_desc)

	var desc := Label.new()
	desc.text = String(hero_data.get("desc", ""))
	desc.add_theme_font_size_override("font_size", 15)
	desc.modulate = Color(0.7, 0.7, 0.7)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(desc)

# ---------- 抽卡 ----------

func _weight(hero_data: Dictionary) -> int:
	match int(hero_data.get("rarity", 1)):
		5: return 1
		4: return 3
		3: return 6
		_: return 10

func _roll_hero(min_rarity: int) -> Dictionary:
	var pool := DataRegistry.all_heroes()
	var candidates := pool.filter(func(h: Dictionary): return int(h.get("rarity", 1)) >= min_rarity)
	if candidates.is_empty():
		candidates = pool
	var total := 0
	for h in candidates:
		total += _weight(h)
	var roll := randf() * float(total)
	var acc := 0.0
	var picked: Dictionary = candidates[0] if not candidates.is_empty() else {}
	for h in candidates:
		acc += float(_weight(h))
		if roll < acc:
			picked = h
			break
	return picked

## 单次抽取：保底计数满则强制金档；出金清零，否则累计。
func _roll_one(min_rarity: int) -> Dictionary:
	var force_gold: bool = GameState.pity_counter >= PITY_MAX
	var hero := _roll_hero(5 if force_gold else min_rarity)
	if int(hero.get("rarity", 1)) == 5:
		GameState.pity_counter = 0
	else:
		GameState.pity_counter += 1
	return hero

## 收录/折算单条，返回结果描述用于展示。
func _apply_one(hero: Dictionary) -> Dictionary:
	var hero_id := String(hero.get("id", ""))
	var is_new := GameState.own_hero(hero_id)
	var essence_gain := 0
	if not is_new:
		GameState.add_resource("essence", DUPLICATE_ESSENCE)
		essence_gain = DUPLICATE_ESSENCE
	return {
		"id": hero_id, "name": String(hero.get("name", "")),
		"emoji": String(hero.get("emoji", "")), "rarity": int(hero.get("rarity", 1)),
		"is_new": is_new, "essence": essence_gain,
	}

func _spend_for(count: int) -> bool:
	var ticket_cost := PULL_TICKET_COST * count
	var jade_cost := PULL_JADE_COST * count
	if GameState.ticket >= ticket_cost:
		GameState.spend_resource("ticket", ticket_cost)
	elif GameState.jade >= jade_cost:
		GameState.spend_resource("jade", jade_cost)
	else:
		_result_label.text = "召将券与仙玉不足，无法召将"
		return false
	return true

func _result_line(res: Dictionary) -> Label:
	var idx := clampi(res["rarity"] - 1, 0, RARITY_NAMES.size() - 1)
	var tag := "✨新收录" if res["is_new"] else "重复 · 🌀%d" % res["essence"]
	var line := Label.new()
	line.text = "%s %s · %s　%s" % [res["emoji"], res["name"], RARITY_NAMES[idx], tag]
	line.add_theme_font_size_override("font_size", 16)
	line.modulate = RARITY_COLORS[idx]
	return line

func _on_pull() -> void:
	if not _spend_for(1):
		return
	var hero := _roll_one(1)
	if hero.is_empty():
		_result_label.text = "卡池为空"
		return
	var res := _apply_one(hero)
	_selected_id = res["id"]
	if res["is_new"]:
		_result_label.text = "✨ 新仙灵收录：%s %s" % [res["emoji"], res["name"]]
	else:
		_result_label.text = "重复获取 %s，折算 🌀%d 仙元" % [res["name"], res["essence"]]
	SaveManager.save_game()
	_refresh()

func _on_ten() -> void:
	if not _spend_for(10):
		return
	var results: Array = []
	var got_min := false
	for i in 10:
		var h := _roll_one(1)
		if int(h.get("rarity", 1)) >= TEN_MIN_RARITY:
			got_min = true
		results.append(h)
	# 十连保底：若全低于橙档，将首抽替换为橙及以上。
	if not got_min:
		results[0] = _roll_hero(TEN_MIN_RARITY)
	var applied: Array = []
	for h in results:
		applied.append(_apply_one(h))
	var new_count: int = applied.filter(func(r: Dictionary): return r["is_new"]).size()
	_result_label.text = "十连完成：%d 位新收录，其余折算仙元" % new_count
	_selected_id = applied[0]["id"]
	SaveManager.save_game()
	_refresh()
	for res in applied:
		_result_box.add_child(_result_line(res))
