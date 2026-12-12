extends Control
## 仙灵祈福（抽卡）+ 萌仙图鉴。
## 口径（GDD 第 4.5 / 4.6 节，2026-12-12 定版）：英雄占 50%、材料占 50%；
## 测试期抽 1 次升 1 级卡池（上限 6 级）；蓝/紫/橙/红出 1 张整卡，金出 1 片碎片（15 片合 1 张整卡）；
## 英雄升级只吃「同名整卡 + 卡池产出的仙元」，金币不参与。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const JADE_PER_PULL := 10
const RARITY_NAMES := ["蓝", "紫", "橙", "红", "金"]
const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95),
	Color(0.62, 0.35, 0.95),
	Color(0.95, 0.60, 0.15),
	Color(0.90, 0.25, 0.25),
	Color(1.00, 0.84, 0.20),
]

var _resource_label: Label
var _pool_label: Label
var _pity_label: Label
var _pull_button: Button
var _ten_button: Button
var _grid: GridContainer
var _detail_box: VBoxContainer
var _selected_id: String = ""
var _overlay: Control

func _ready() -> void:
	# 整页 change_scene 后 FULL_RECT 锚点首帧不传播（根 size 停在 0,0），图鉴区被压塌。
	# 与 shop.gd 同口径：改左上等对锚点，再手动铺满视口。
	self.set_anchors_preset(Control.PRESET_TOP_LEFT)
	self.position = Vector2.ZERO
	self.size = get_viewport().get_visible_rect().size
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

func _cfg() -> Dictionary:
	var v: Variant = DataRegistry.balance_at("gacha", {})
	return v if v is Dictionary else {}

func _res_meta(id: String) -> Dictionary:
	for r in DataRegistry.items().get("resources", []):
		if str(r.get("id", "")) == id:
			return r
	return { "name": id, "emoji": "?" }

# ---------- 布局 ----------

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	root.offset_left = 20
	root.offset_top = 18
	root.offset_right = -20
	root.offset_bottom = -18
	add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	# 返回按钮放最左：顶栏右侧会被抖音开发者工具的浮动工具条（⌄ ◎）盖住，点不到。
	var back := Button.new()
	back.text = "← 返回主城"
	back.custom_minimum_size = Vector2(150, 48)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_goto_main)
	top_bar.add_child(back)

	var title := Label.new()
	title.text = "仙灵祈福"
	title.add_theme_font_size_override("font_size", 30)
	top_bar.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	_resource_label = Label.new()
	_resource_label.add_theme_font_size_override("font_size", 16)
	top_bar.add_child(_resource_label)

	# 卡池面板
	var panel := PanelContainer.new()
	root.add_child(panel)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(pv)

	_pool_label = Label.new()
	_pool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pool_label.add_theme_font_size_override("font_size", 20)
	pv.add_child(_pool_label)

	_pity_label = Label.new()
	_pity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pity_label.add_theme_font_size_override("font_size", 15)
	_pity_label.modulate = Color(0.75, 0.78, 0.85)
	pv.add_child(_pity_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	pv.add_child(btn_row)

	_pull_button = Button.new()
	_pull_button.custom_minimum_size = Vector2(150, 60)
	_pull_button.add_theme_font_size_override("font_size", 20)
	_pull_button.pressed.connect(_on_pull)
	btn_row.add_child(_pull_button)

	_ten_button = Button.new()
	_ten_button.custom_minimum_size = Vector2(170, 60)
	_ten_button.add_theme_font_size_override("font_size", 20)
	_ten_button.pressed.connect(_on_ten)
	btn_row.add_child(_ten_button)

	var prob_btn := Button.new()
	prob_btn.text = "概率说明"
	prob_btn.custom_minimum_size = Vector2(120, 60)
	prob_btn.add_theme_font_size_override("font_size", 18)
	prob_btn.pressed.connect(_open_probability)
	btn_row.add_child(prob_btn)

	var tip := Label.new()
	tip.text = "萌仙图鉴 · 点击条目查看面板与技能"
	tip.add_theme_font_size_override("font_size", 17)
	root.add_child(tip)

	# 图鉴：左列表 + 右详情
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(300, 0)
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

	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(detail_scroll)

	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 8)
	detail_scroll.add_child(_detail_box)

# ---------- 刷新 ----------

func _pool_level() -> int:
	var cfg := _cfg()
	var per: int = maxi(1, int(cfg.get("pulls_per_level", 1)))
	var max_lv: int = int(cfg.get("pool_max_level", 6))
	return clampi(1 + GameState.pool_pulls / per, 1, max_lv)

func _pity_max() -> int:
	return int(_cfg().get("pity_max", 50))

func _refresh() -> void:
	if not is_instance_valid(_pool_label):
		return
	var lv := _pool_level()
	var max_lv := int(_cfg().get("pool_max_level", 6))
	if lv >= max_lv:
		_pool_label.text = "卡池 Lv.%d / %d　已满级" % [lv, max_lv]
		_pool_label.modulate = RARITY_COLORS[4]
	else:
		_pool_label.text = "卡池 Lv.%d / %d　再抽 %d 次升 Lv.%d" % [
			lv, max_lv, 1, lv + 1
		]
		_pool_label.modulate = Color(1, 1, 1)
	_resource_label.text = "🌀%d　🎫%d　💎%d" % [GameState.essence, GameState.ticket, GameState.jade]
	_pity_label.text = "金档保底 %d/%d（满则下一抽必出金）" % [GameState.pity_counter, _pity_max()]
	_pull_button.text = "召将 1 次\n🎫1 / 💎%d" % JADE_PER_PULL
	_ten_button.text = "召将 10 次\n🎫10 / 💎%d" % (JADE_PER_PULL * 10)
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
	btn.custom_minimum_size = Vector2(140, 78)
	btn.add_theme_font_size_override("font_size", 14)
	var level_text := "Lv.%d" % GameState.hero_level(hero_id)
	var prog := GameState.hero_card_progress(hero_id)
	var card_text := "MAX" if bool(prog["capped"]) else "%d/%d" % [int(prog["have"]), int(prog["need"])]
	var mat_text := ""
	if int(hero_data.get("rarity", 1)) >= 5:
		mat_text = "整卡%s · 碎片%d/%d" % [
			card_text, GameState.hero_shards_of(hero_id), GameState.hero_shards_per_card()
		]
	else:
		mat_text = "整卡%s" % card_text
	btn.text = "%s %s\n%s · %s" % [
		String(hero_data.get("emoji", "?")), String(hero_data.get("name", "?")),
		level_text, mat_text
	]
	var rarity_col := RARITY_COLORS[rarity_idx] if owned else Color(0.5, 0.5, 0.5)
	btn.modulate = Color(1, 1, 1) if owned else Color(0.5, 0.5, 0.5)
	var btn_sb := StyleBoxFlat.new()
	btn_sb.bg_color = rarity_col.darkened(0.6)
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
	var rarity_val := int(hero_data.get("rarity", 1))
	var dprog := GameState.hero_card_progress(hero_id)
	var dcard := "满级" if bool(dprog["capped"]) else "整卡 %d/%d" % [int(dprog["have"]), int(dprog["need"])]
	var mat_desc := dcard
	if rarity_val >= 5:
		mat_desc = "%s（碎片 %d/%d，%d 片合 1 张整卡）" % [
			dcard, GameState.hero_shards_of(hero_id), GameState.hero_shards_per_card(),
			GameState.hero_shards_per_card()
		]
	stats.text = "攻击 %d　生命 %d　攻速 %.2fs　等级 Lv.%d　%s" % [
		int(hero_data.get("base_atk", 0)),
		GameState.hero_hp(hero_id),
		float(hero_data.get("attack_interval", 1.0)),
		GameState.hero_level(hero_id), mat_desc
	]
	stats.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(stats)

	var normal: Dictionary = hero_data.get("normal", {})
	var passive: Dictionary = hero_data.get("passive", {})
	var skill_unlocked := GameState.hero_skill_unlocked(hero_id)

	var normal_name := Label.new()
	normal_name.text = "普攻：%s　[%s]" % [String(normal.get("name", "—")), String(normal.get("tag", "—"))]
	normal_name.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(normal_name)

	var normal_desc := Label.new()
	normal_desc.text = String(normal.get("desc", hero_data.get("attack", "—")))
	normal_desc.add_theme_font_size_override("font_size", 16)
	normal_desc.modulate = Color(0.82, 0.82, 0.82)
	normal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(normal_desc)

	var passive_name := Label.new()
	passive_name.text = "被动：%s　[%s]" % [String(passive.get("name", "—")), String(passive.get("tag", "—"))]
	passive_name.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(passive_name)

	var passive_desc := Label.new()
	passive_desc.text = String(passive.get("desc", "—"))
	passive_desc.add_theme_font_size_override("font_size", 16)
	passive_desc.modulate = Color(0.82, 0.82, 0.82)
	passive_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(passive_desc)

	var skill_name := Label.new()
	skill_name.text = "技能：%s　[%s]　%s" % [
		String(skill.get("name", "—")), String(skill.get("tag", "—")),
		"已解锁" if skill_unlocked else "Lv.5 解锁"
	]
	skill_name.add_theme_font_size_override("font_size", 18)
	if not skill_unlocked:
		skill_name.modulate = Color(0.6, 0.6, 0.6)
	_detail_box.add_child(skill_name)

	var skill_desc := Label.new()
	skill_desc.text = String(skill.get("desc", ""))
	skill_desc.add_theme_font_size_override("font_size", 16)
	skill_desc.modulate = Color(0.82, 0.82, 0.82)
	skill_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(skill_desc)

	# 六档里程碑：5 解锁技能 / 10 普攻 I / 15 技能强化 / 20 挂件 / 25 被动强化 / 30 普攻 II。
	var ms_title := Label.new()
	ms_title.text = "里程碑（Lv.5 / 10 / 15 / 20 / 25 / 30）"
	ms_title.add_theme_font_size_override("font_size", 17)
	ms_title.modulate = Color(0.95, 0.86, 0.55)
	_detail_box.add_child(ms_title)

	for row in GameState.hero_milestones(hero_id):
		var line := Label.new()
		line.text = "Lv.%d　%s：%s" % [
			int(row.get("level", 0)), String(row.get("title", "")), String(row.get("desc", ""))
		]
		line.add_theme_font_size_override("font_size", 14)
		if bool(row.get("unlocked", false)):
			line.modulate = Color(0.90, 0.90, 0.90)
		else:
			line.modulate = Color(0.56, 0.56, 0.56)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(line)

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

# ---------- 抽卡逻辑 ----------

func _rarity_rates(level: int) -> Dictionary:
	var levels: Array = _cfg().get("levels", [])
	if levels.is_empty():
		return {}
	var idx := clampi(level - 1, 0, levels.size() - 1)
	var entry: Variant = levels[idx]
	if entry is Dictionary:
		var r: Variant = (entry as Dictionary).get("rarity", {})
		return r if r is Dictionary else {}
	return {}

func _material_table() -> Array:
	var mats: Variant = _cfg().get("materials", [])
	return mats if mats is Array else []

func _roll_slot(force_min_rarity: int = 0) -> Dictionary:
	var rates := _rarity_rates(_pool_level())
	var hero_total := 0.0
	for key in rates:
		if int(key) >= force_min_rarity:
			hero_total += float(rates[key])
	var mat_total := 0.0
	var mats := _material_table()
	for m in mats:
		mat_total += float(m.get("weight", 0.0))

	var roll := randf() * (hero_total + mat_total)
	if roll < hero_total:
		# 先按品质权重定档，再在同档 5 人内等概率选人。
		var pick_roll := randf() * hero_total
		var acc := 0.0
		var picked_rarity := force_min_rarity
		for key in rates:
			var rar := int(key)
			if rar < force_min_rarity:
				continue
			acc += float(rates[key])
			if pick_roll < acc:
				picked_rarity = rar
				break
		var candidates: Array = DataRegistry.all_heroes().filter(
			func(h: Dictionary): return int(h.get("rarity", 1)) == picked_rarity
		)
		if candidates.is_empty():
			candidates = DataRegistry.all_heroes()
		return { "kind": "hero", "hero": candidates[randi() % candidates.size()] }

	var acc2 := 0.0
	var mat_roll := roll - hero_total
	for m in mats:
		acc2 += float(m.get("weight", 0.0))
		if mat_roll < acc2:
			return { "kind": "mat", "id": str(m.get("id", "")), "amount": int(m.get("amount", 0)) }
	return { "kind": "mat", "id": "coin", "amount": 100 }

## 单抽：先判保底，再按当前卡池等级的概率表掷。
func _roll_one(force_min_rarity: int = 0) -> Dictionary:
	var slot := _roll_slot(force_min_rarity)
	var is_hero: bool = str(slot.get("kind", "")) == "hero"
	var rarity: int = 0
	if is_hero:
		var hero: Dictionary = slot.get("hero", {})
		rarity = int(hero.get("rarity", 0))
	if is_hero and rarity == 5:
		GameState.pity_counter = 0
	elif is_hero:
		GameState.pity_counter += 1
	return slot

func _apply_slot(slot: Dictionary) -> Dictionary:
	if str(slot.get("kind", "")) == "mat":
		var mid := str(slot.get("id", ""))
		var amount := int(slot.get("amount", 0))
		GameState.add_resource(mid, amount)
		var meta := _res_meta(mid)
		return {
			"kind": "mat", "id": mid, "amount": amount,
			"name": str(meta.get("name", mid)), "emoji": str(meta.get("emoji", "?")),
		}
	var hero: Dictionary = slot.get("hero", {})
	var hid := str(hero.get("id", ""))
	var is_new := GameState.own_hero(hid)
	var rarity := int(hero.get("rarity", 1))
	var got_cards := 0
	var got_shards := 0
	var made_cards := 0
	var got_class_essence := 0
	var cls := String(hero.get("class", ""))
	# 职业仙元：抽到英雄时按该英雄职业一并产出，作为英雄升级的本职业材料（v5 口径）。
	if cls != "":
		var per_key := "class_essence_per_pull_gold" if rarity >= 5 else "class_essence_per_pull"
		got_class_essence = int(_cfg().get(per_key, 8 if rarity >= 5 else 5))
		GameState.add_class_essence(cls, got_class_essence)
	if rarity >= 5:
		got_shards = int(_cfg().get("gold_shards_per_pull", 1))
		var cards_before := GameState.hero_cards_of(hid)
		GameState.add_hero_shards(hid, got_shards)
		made_cards = GameState.hero_cards_of(hid) - cards_before
	else:
		got_cards = int(_cfg().get("cards_per_pull", 1))
		GameState.add_hero_cards(hid, got_cards)
	return {
		"kind": "hero", "id": hid, "name": str(hero.get("name", "")),
		"emoji": str(hero.get("emoji", "")), "rarity": rarity,
		"is_new": is_new, "card": got_cards, "shard": got_shards, "made_card": made_cards,
		"cls": cls, "class_essence": got_class_essence,
		"shard_have": GameState.hero_shards_of(hid),
		"shard_need": GameState.hero_shards_per_card(),
	}

func _spend_for(count: int) -> bool:
	var ticket_cost := count
	var jade_cost := JADE_PER_PULL * count
	if GameState.ticket >= ticket_cost:
		GameState.spend_resource("ticket", ticket_cost)
	elif GameState.jade >= jade_cost:
		GameState.spend_resource("jade", jade_cost)
	else:
		_pity_label.text = "召将券与仙玉不足，无法召将"
		return false
	return true

func _pull_slots(count: int) -> Array:
	var results: Array = []
	for i in count:
		GameState.pool_pulls += 1
		var force := 0
		if GameState.pity_counter >= _pity_max():
			force = 5
		results.append(_roll_one(force))
	# 十连保底：至少 1 个橙档（rarity>=3）。
	if count >= 10:
		var min_rarity := int(_cfg().get("ten_min_rarity", 3))
		var got := false
		for slot in results:
			if str(slot.get("kind", "")) == "hero" and int((slot.get("hero", {}) as Dictionary).get("rarity", 1)) >= min_rarity:
				got = true
				break
		if not got:
			var replaced := false
			for i in results.size():
				if str(results[i].get("kind", "")) == "hero":
					results[i] = _roll_one(min_rarity)
					replaced = true
					break
			if not replaced:
				results[results.size() - 1] = _roll_one(min_rarity)
	var applied: Array = []
	for slot in results:
		applied.append(_apply_slot(slot))
	return applied

func _on_pull() -> void:
	if not _spend_for(1):
		return
	var applied := _pull_slots(1)
	SaveManager.save_game()
	_refresh()
	_show_result(applied, 1)

func _on_ten() -> void:
	if not _spend_for(10):
		return
	var applied := _pull_slots(10)
	SaveManager.save_game()
	_refresh()
	_show_result(applied, 10)

# ---------- 结果页 ----------

func _clear_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null

func _make_overlay_base(title_text: String) -> VBoxContainer:
	_clear_overlay()
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 遮罩容器本身不吃点击，交给全屏暗底接管，否则 CenterContainer 会吞掉"点空白关闭"。
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_dim_input)
	_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600, 0)
	# 弹窗本体的空白区也要能关：PanelContainer 默认 STOP 会吞掉点击，这里主动接管。
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_dim_input)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.16)
	sb.border_color = Color(0.85, 0.72, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	# 容器默认 STOP 会把弹窗内部空白也吃掉，全部改成 IGNORE 让点击落到 panel 上。
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1.0, 0.86, 0.42)
	vbox.add_child(title)
	return vbox

func _on_dim_input(event: InputEvent) -> void:
	# 鼠标（编辑器/网页）与触摸（抖音小游戏）两路都接：任一处按下即关闭弹窗。
	var pressed := false
	if event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	if pressed:
		print("[gacha] overlay closed by tap")
		_clear_overlay()

func _show_result(applied: Array, count: int) -> void:
	var vbox := _make_overlay_base("本轮召将获得 %d 次奖励" % count)

	var heroes: Array = applied.filter(func(r: Dictionary): return str(r.get("kind", "")) == "hero")
	var mats: Array = applied.filter(func(r: Dictionary): return str(r.get("kind", "")) == "mat")

	var sub := Label.new()
	sub.text = "获得萌仙 %d 位" % heroes.size()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.85, 0.85, 0.9)
	vbox.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(grid)
	for r in heroes:
		grid.add_child(_make_result_card(r))

	var sep := Label.new()
	sep.text = "—— 获得道具 ——"
	sep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sep.add_theme_font_size_override("font_size", 17)
	sep.modulate = Color(0.8, 0.78, 0.7)
	vbox.add_child(sep)

	var mat_row := HBoxContainer.new()
	mat_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mat_row.add_theme_constant_override("separation", 14)
	mat_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(mat_row)
	if mats.is_empty():
		var none := Label.new()
		none.text = "无"
		none.add_theme_font_size_override("font_size", 16)
		mat_row.add_child(none)
	else:
		var merged := _merge_materials(mats)
		for m in merged:
			mat_row.add_child(_make_mat_chip(m))

	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_row.add_theme_constant_override("separation", 12)
	action_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(action_row)

	var again := Button.new()
	again.text = "继续召将 · 10 次"
	again.custom_minimum_size = Vector2(360, 62)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.add_theme_font_size_override("font_size", 22)
	again.pressed.connect(func():
		_clear_overlay()
		_on_ten()
	)
	action_row.add_child(again)

	# 显式关闭按钮：手机上"点空白"不好命中时可以直接点它返回。
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(150, 62)
	close_btn.add_theme_font_size_override("font_size", 22)
	close_btn.pressed.connect(_clear_overlay)
	action_row.add_child(close_btn)

	var hint := Label.new()
	hint.text = "点「关闭」或弹窗任意空白处返回"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.modulate = Color(0.6, 0.6, 0.65)
	vbox.add_child(hint)

func _merge_materials(mats: Array) -> Array:
	var merged: Array = []
	for m in mats:
		var key := "%s:%d" % [str(m.get("id", "")), int(m.get("amount", 0))]
		var found := false
		for e in merged:
			if str(e.get("key", "")) == key:
				e["count"] = int(e.get("count", 1)) + 1
				found = true
				break
		if not found:
			merged.append({ "key": key, "id": m.get("id", ""), "name": m.get("name", ""),
				"emoji": m.get("emoji", ""), "amount": int(m.get("amount", 0)), "count": 1 })
	return merged

func _make_mat_chip(m: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.18, 0.24)
	sb.border_color = Color(0.35, 0.38, 0.48)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var icon := Label.new()
	icon.text = str(m.get("emoji", "?"))
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 28)
	v.add_child(icon)
	var cnt := Label.new()
	var text := "%s×%d" % [str(m.get("name", "")), int(m.get("amount", 0))]
	if int(m.get("count", 1)) > 1:
		text += "\n(%d 份)" % int(m.get("count", 1))
	cnt.text = text
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cnt.add_theme_font_size_override("font_size", 14)
	v.add_child(cnt)
	return panel

func _make_result_card(r: Dictionary) -> PanelContainer:
	var rarity := int(r.get("rarity", 1))
	var col := RARITY_COLORS[clampi(rarity - 1, 0, RARITY_COLORS.size() - 1)]

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(148, 190)
	# 卡片本身不接管点击，让"点弹窗任意处关闭"一路通到遮罩。
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = col.darkened(0.68)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)

	var rarity_tag := Label.new()
	rarity_tag.text = RARITY_NAMES[clampi(rarity - 1, 0, RARITY_NAMES.size() - 1)]
	rarity_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rarity_tag.add_theme_font_size_override("font_size", 14)
	rarity_tag.modulate = col
	v.add_child(rarity_tag)

	var emoji := Label.new()
	emoji.text = str(r.get("emoji", "?"))
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", 40)
	v.add_child(emoji)

	var name_lbl := Label.new()
	name_lbl.text = str(r.get("name", ""))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	name_lbl.modulate = col
	v.add_child(name_lbl)

	var gain_lbl := Label.new()
	if int(r.get("shard", 0)) > 0:
		gain_lbl.text = "碎片 ×%d" % int(r.get("shard", 0))
	else:
		gain_lbl.text = "整卡 ×%d" % int(r.get("card", 1))
	gain_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gain_lbl.add_theme_font_size_override("font_size", 14)
	v.add_child(gain_lbl)

	if int(r.get("shard", 0)) > 0:
		var prog_lbl := Label.new()
		prog_lbl.text = "碎片 %d/%d" % [int(r.get("shard_have", 0)), int(r.get("shard_need", 15))]
		prog_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		prog_lbl.add_theme_font_size_override("font_size", 13)
		prog_lbl.modulate = Color(0.8, 0.8, 0.8)
		v.add_child(prog_lbl)
		if int(r.get("made_card", 0)) > 0:
			var made_lbl := Label.new()
			made_lbl.text = "合成整卡 ×%d" % int(r.get("made_card", 0))
			made_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			made_lbl.add_theme_font_size_override("font_size", 13)
			made_lbl.modulate = Color(1.0, 0.85, 0.35)
			v.add_child(made_lbl)

	var lvl_lbl := Label.new()
	var hid := str(r.get("id", ""))
	var lvl_text := "Lv.%d" % GameState.hero_level(hid)
	if GameState.hero_can_upgrade(hid):
		lvl_text += " ↑"
	lvl_lbl.text = lvl_text
	lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvl_lbl.add_theme_font_size_override("font_size", 14)
	lvl_lbl.modulate = Color(0.55, 0.95, 0.6) if GameState.hero_can_upgrade(hid) else Color(0.8, 0.8, 0.8)
	v.add_child(lvl_lbl)

	if bool(r.get("is_new", false)):
		var new_lbl := Label.new()
		new_lbl.text = "新收录"
		new_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		new_lbl.add_theme_font_size_override("font_size", 13)
		new_lbl.modulate = Color(1.0, 0.85, 0.35)
		v.add_child(new_lbl)
	return panel

# ---------- 概率说明 ----------

func _open_probability() -> void:
	_show_probability_page(_pool_level())

func _show_probability_page(level: int) -> void:
	_clear_overlay()
	var vbox := _make_overlay_base("概率说明")
	var max_lv := int(_cfg().get("pool_max_level", 6))

	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 16)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(nav)

	var prev := Button.new()
	prev.text = "◀"
	prev.custom_minimum_size = Vector2(64, 52)
	prev.disabled = level <= 1
	prev.pressed.connect(func(): _show_probability_page(maxi(1, level - 1)))
	nav.add_child(prev)

	var lv_lbl := Label.new()
	lv_lbl.text = "卡池 Lv.%d / %d" % [level, max_lv]
	lv_lbl.add_theme_font_size_override("font_size", 22)
	lv_lbl.custom_minimum_size = Vector2(220, 0)
	lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(lv_lbl)

	var next := Button.new()
	next.text = "▶"
	next.custom_minimum_size = Vector2(64, 52)
	next.disabled = level >= max_lv
	next.pressed.connect(func(): _show_probability_page(mini(max_lv, level + 1)))
	nav.add_child(next)

	var rates := _rarity_rates(level)
	for rar in [5, 4, 3, 2, 1]:
		var pct := float(rates.get(str(rar), 0.0))
		var row := _make_rate_row(
			RARITY_NAMES[rar - 1] + "档萌仙", pct, RARITY_COLORS[rar - 1], "—" if pct <= 0.0 else "%.1f%%" % pct
		)
		vbox.add_child(row)

	for m in _material_table():
		var meta := _res_meta(str(m.get("id", "")))
		var label := "%s ×%d" % [str(meta.get("name", m.get("id", ""))), int(m.get("amount", 0))]
		vbox.add_child(_make_rate_row(label, float(m.get("weight", 0.0)), Color(0.8, 0.82, 0.9), "%.1f%%" % float(m.get("weight", 0.0))))

	var footer := Label.new()
	footer.text = "进行招募可提升卡池等级；出金档触发后金档保底计数清零。"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_font_size_override("font_size", 14)
	footer.modulate = Color(0.72, 0.72, 0.78)
	vbox.add_child(footer)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(0, 56)
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.pressed.connect(_clear_overlay)
	vbox.add_child(close_btn)

	var hint := Label.new()
	hint.text = "点「关闭」或弹窗任意空白处返回"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(0.55, 0.55, 0.6)
	vbox.add_child(hint)

func _make_rate_row(label: String, _pct: float, col: Color, value_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.17, 0.22)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)

	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(h)
	var tag := Label.new()
	tag.text = "◆"
	tag.add_theme_font_size_override("font_size", 16)
	tag.modulate = col
	h.add_child(tag)
	var name_lbl := Label.new()
	name_lbl.text = label
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_lbl)
	var val := Label.new()
	val.text = value_text
	val.add_theme_font_size_override("font_size", 18)
	h.add_child(val)
	return panel
