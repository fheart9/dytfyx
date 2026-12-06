extends Control
## 萌仙（英雄）总览页（定版一期）：站位舞台 + 快捷阵容槽 + 战力横幅 + 萌仙卡片网格 + 羁绊弹窗。
## 详情页 / 挂件 / 暴击 / 升星 / 皮肤本期占位；所有战斗加成数值均为虚构占位，后续调平衡。
## 数据来自 DataRegistry，队伍与阵容状态由 GameState 维护。

const MAIN_SCENE := "res://scenes/main/main.tscn"
const SHOP_SCENE := "res://scenes/shop/shop.tscn"

const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95), # 蓝
	Color(0.62, 0.35, 0.95), # 紫
	Color(0.95, 0.60, 0.15), # 橙
	Color(0.90, 0.25, 0.25), # 红
	Color(1.00, 0.84, 0.20), # 金
]

const CLASS_EMOJI: Dictionary = {
	"warrior": "⚔️", "ranger": "🏹", "mage": "🔮",
	"support": "🛡️", "control": "🌀",
}

var _resource_label: Label
var _stage_box: HBoxContainer
var _lineup_box: HBoxContainer
var _power_label: Label
var _tip_label: Label
var _grid: GridContainer
var _synergy_popup: PanelContainer
var _synergy_list: VBoxContainer

func _ready() -> void:
	# 整页 change_scene 后，FULL_RECT 锚点首帧不传播（根 size 停在 0,0），滚动区被压塌。
	# 改用左上角等对锚点(TOP_LEFT)，由代码手动铺满视口；等对锚点下手动 size 不触发“非等对锚点”警告。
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

# ---------- 布局 ----------

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.10, 0.12, 0.20)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -112
	add_child(root)

	# 顶部栏：标题 + 资源（返回入口移到底部导航原位萌仙格）
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "萌仙"
	title.add_theme_font_size_override("font_size", 30)
	top_bar.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	_resource_label = Label.new()
	_resource_label.add_theme_font_size_override("font_size", 18)
	top_bar.add_child(_resource_label)

	# 舞台站位区
	var stage_panel := PanelContainer.new()
	root.add_child(stage_panel)
	var stage_v := VBoxContainer.new()
	stage_v.add_theme_constant_override("separation", 10)
	stage_v.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_panel.add_child(stage_v)

	_stage_box = HBoxContainer.new()
	_stage_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage_box.add_theme_constant_override("separation", 12)
	stage_v.add_child(_stage_box)

	var stage_actions := HBoxContainer.new()
	stage_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_actions.add_theme_constant_override("separation", 16)
	stage_v.add_child(stage_actions)

	var synergy_btn := Button.new()
	synergy_btn.text = "🔮 阵型羁绊"
	synergy_btn.custom_minimum_size = Vector2(200, 52)
	synergy_btn.add_theme_font_size_override("font_size", 18)
	synergy_btn.pressed.connect(_open_synergy)
	stage_actions.add_child(synergy_btn)

	var charm_btn := Button.new()
	charm_btn.text = "🧸 挂件"
	charm_btn.custom_minimum_size = Vector2(200, 52)
	charm_btn.add_theme_font_size_override("font_size", 18)
	charm_btn.disabled = true
	charm_btn.modulate = Color(0.6, 0.6, 0.6)
	charm_btn.pressed.connect(func(): _set_tip("挂件玩法后续开放（占位）"))
	stage_actions.add_child(charm_btn)

	# 快捷阵容槽
	var lineup_row := HBoxContainer.new()
	lineup_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lineup_row.add_theme_constant_override("separation", 10)
	root.add_child(lineup_row)

	_lineup_box = HBoxContainer.new()
	_lineup_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_lineup_box.add_theme_constant_override("separation", 10)
	lineup_row.add_child(_lineup_box)

	var save_btn := Button.new()
	save_btn.text = "💾 存入当前方案"
	save_btn.custom_minimum_size = Vector2(180, 52)
	save_btn.add_theme_font_size_override("font_size", 17)
	save_btn.pressed.connect(_on_save_lineup)
	lineup_row.add_child(save_btn)

	# 战力横幅
	var power_panel := PanelContainer.new()
	root.add_child(power_panel)
	_power_label = Label.new()
	_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power_label.add_theme_font_size_override("font_size", 24)
	power_panel.add_child(_power_label)

	# 暴击增幅占位条
	var crit_lbl := Label.new()
	crit_lbl.text = "暴击伤害增幅：—（占位，后续开放）"
	crit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crit_lbl.add_theme_font_size_override("font_size", 16)
	crit_lbl.modulate = Color(0.7, 0.7, 0.7)
	root.add_child(crit_lbl)

	# 提示条
	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 16)
	_tip_label.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip_label)

	# 卡片网格
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	# 商城页验证可行写法：scroll 内先包一层 VBox，再放网格，避免网格在滚动容器内塌缩成 0。
	var grid_host := VBoxContainer.new()
	grid_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid_host)

	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_host.add_child(_grid)

	_build_synergy_popup()
	_build_bottom_nav()

# ---------- 底部导航 ----------

## 底部五格导航：与主城一致；当前所在的萌仙格被「返回」替换，点击回主城。
func _build_bottom_nav() -> void:
	var nav := HBoxContainer.new()
	nav.position = Vector2(0, 1150)
	nav.size = Vector2(720, 100)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 18)
	add_child(nav)

	var items := [
		["🏪", "商店", "scene"],
		["⬅️", "返回", "back"],
		["🧙", "仙主", "placeholder"],
		["🏯", "仙庭", "placeholder"],
		["🤝", "公会", "placeholder"],
	]
	for item in items:
		var btn := Button.new()
		btn.text = "%s\n%s" % [String(item[0]), String(item[1])]
		btn.custom_minimum_size = Vector2(120, 88)
		btn.add_theme_font_size_override("font_size", 18)
		match String(item[2]):
			"scene":
				btn.pressed.connect(_goto_scene.bind(SHOP_SCENE))
			"back":
				btn.modulate = Color(1.0, 0.86, 0.30)
				btn.pressed.connect(_goto_main)
			_:
				btn.disabled = true
				btn.modulate = Color(0.55, 0.55, 0.55)
		nav.add_child(btn)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _goto_scene(path: String) -> void:
	get_tree().call_deferred("change_scene_to_file", path)

# ---------- 羁绊弹窗 ----------

func _build_synergy_popup() -> void:
	_synergy_popup = PanelContainer.new()
	_synergy_popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_synergy_popup.z_index = 30
	_synergy_popup.visible = false
	add_child(_synergy_popup)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.55)
	_synergy_popup.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(600, 720)
	_synergy_popup.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.offset_left = 20
	vbox.offset_top = 20
	vbox.offset_right = -20
	vbox.offset_bottom = -20
	panel.add_child(vbox)

	var head := Label.new()
	head.text = "梦灵阵型"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 28)
	vbox.add_child(head)

	var summary := Label.new()
	summary.name = "Summary"
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_theme_font_size_override("font_size", 16)
	summary.modulate = Color(0.82, 0.82, 0.82)
	vbox.add_child(summary)

	_synergy_list = VBoxContainer.new()
	_synergy_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_synergy_list.add_theme_constant_override("separation", 10)
	vbox.add_child(_synergy_list)

	var close := Button.new()
	close.text = "关闭"
	close.custom_minimum_size = Vector2(0, 52)
	close.add_theme_font_size_override("font_size", 20)
	close.pressed.connect(func(): _synergy_popup.visible = false)
	vbox.add_child(close)

func _open_synergy() -> void:
	var report := GameState.synergy_report()
	for child in _synergy_list.get_children():
		child.queue_free()

	var counts: Dictionary = report["counts"]
	var distinct: Array = report["distinct"]
	var summary_lbl := _find_summary(_synergy_popup)
	if summary_lbl:
		var parts: Array[String] = []
		for cls in distinct:
			parts.append("%s%s ×%d" % [
				String(CLASS_EMOJI.get(cls, "")), String(GameState.CLASS_LABEL.get(cls, cls)), int(counts[cls])
			])
		summary_lbl.text = "已上阵：%s　共 %d 种职业" % [
			"　".join(parts) if not parts.is_empty() else "无", distinct.size()
		]

	for rule in report["rules"]:
		_synergy_list.add_child(_make_rule_row(rule))

	var note := Label.new()
	note.text = "门槛：橙品及以上萌仙计入羁绊（占位规则，后续可调）"
	note.add_theme_font_size_override("font_size", 14)
	note.modulate = Color(0.7, 0.7, 0.7)
	_synergy_list.add_child(note)

	_synergy_popup.visible = true

func _find_summary(node: Node) -> Label:
	for child in node.get_children():
		if child is Label and child.name == "Summary":
			return child
		var inner := _find_summary(child)
		if inner:
			return inner
	return null

func _make_rule_row(rule: Dictionary) -> PanelContainer:
	var row := PanelContainer.new()
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hbox)

	var active := bool(rule.get("active", false))
	row.modulate = Color(1, 1, 1) if active else Color(0.55, 0.55, 0.55)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	hbox.add_child(left)

	var cond := Label.new()
	if String(rule.get("kind", "")) == "class":
		var cls := String(rule.get("class", ""))
		cond.text = "%s 上阵 %d 个%s（%d/%d）" % [
			String(CLASS_EMOJI.get(cls, "")), int(rule["count"]),
			String(rule.get("label", "")), int(rule["count"]), int(rule["need"])
		]
	else:
		cond.text = "上阵 %d 种不同职业（%d/%d）" % [
			int(rule["need_classes"]), int(rule["count"]), int(rule["need_classes"])
		]
	cond.add_theme_font_size_override("font_size", 18)
	left.add_child(cond)

	var desc := Label.new()
	desc.text = String(rule.get("desc", ""))
	desc.add_theme_font_size_override("font_size", 15)
	desc.modulate = Color(0.82, 0.82, 0.82)
	left.add_child(desc)

	var state := Label.new()
	state.text = "激活" if active else "未激活"
	state.add_theme_font_size_override("font_size", 18)
	state.modulate = Color(0.45, 0.95, 0.5) if active else Color(0.7, 0.7, 0.7)
	hbox.add_child(state)

	return row

# ---------- 刷新 ----------

func _refresh() -> void:
	if is_instance_valid(_resource_label):
		_resource_label.text = "🪙%d  💎%d  ✨%d" % [GameState.coin, GameState.jade, GameState.stamina]
	_refresh_stage()
	_refresh_lineup()
	_refresh_power()
	_refresh_grid()

func _refresh_stage() -> void:
	for child in _stage_box.get_children():
		child.queue_free()
	for i in GameState.MAX_TEAM_SIZE:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(120, 150)
		var inner := VBoxContainer.new()
		inner.add_theme_constant_override("separation", 6)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(inner)

		if i < GameState.team.size():
			var hero_id := GameState.team[i]
			var data := DataRegistry.hero(hero_id)
			var emoji := Label.new()
			emoji.text = String(data.get("emoji", "?"))
			emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			emoji.add_theme_font_size_override("font_size", 38)
			inner.add_child(emoji)
			var name_lbl := Label.new()
			name_lbl.text = String(data.get("name", "?"))
			name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_lbl.add_theme_font_size_override("font_size", 16)
			inner.add_child(name_lbl)
			var cls_lbl := Label.new()
			var cls := String(data.get("class", ""))
			cls_lbl.text = "%s%s" % [String(CLASS_EMOJI.get(cls, "")), String(GameState.CLASS_LABEL.get(cls, cls))]
			cls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cls_lbl.add_theme_font_size_override("font_size", 13)
			cls_lbl.modulate = Color(0.8, 0.8, 0.8)
			inner.add_child(cls_lbl)
		else:
			var empty := Label.new()
			empty.text = "＋"
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty.add_theme_font_size_override("font_size", 36)
			empty.modulate = Color(0.5, 0.5, 0.5)
			inner.add_child(empty)
		_stage_box.add_child(slot)

func _refresh_lineup() -> void:
	for child in _lineup_box.get_children():
		child.queue_free()
	for i in GameState.LINEUP_SLOT_COUNT:
		var saved: Array = GameState.lineup_at(i)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(120, 52)
		btn.add_theme_font_size_override("font_size", 17)
		if saved.is_empty():
			btn.text = "%d　空方案" % (i + 1)
			btn.modulate = Color(0.6, 0.6, 0.6)
		else:
			btn.text = "%d　方案%d · %d人" % [i + 1, i + 1, saved.size()]
		if i == GameState.active_lineup:
			btn.modulate = Color(1.0, 0.86, 0.30)
		btn.pressed.connect(_on_apply_lineup.bind(i))
		_lineup_box.add_child(btn)

func _refresh_power() -> void:
	var power := GameState.team_total_power()
	_power_label.text = "⚔ 战力 %d　上阵 %d/%d" % [power.atk, power.count, GameState.MAX_TEAM_SIZE]

func _refresh_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	var heroes := DataRegistry.all_heroes()
	heroes.sort_custom(func(a: Dictionary, b: Dictionary):
		if int(a.get("rarity", 0)) != int(b.get("rarity", 0)):
			return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	for hero_data in heroes:
		_grid.add_child(_make_hero_card(hero_data))

# ---------- 英雄卡片 ----------

func _make_hero_card(hero_data: Dictionary) -> PanelContainer:
	var hero_id := String(hero_data.get("id", ""))
	if hero_id == "sunwukong":
		return _make_preview_card(hero_data)
	var unlocked := GameState.is_hero_unlocked(hero_data)
	var on_team := GameState.team.has(hero_id)
	var rarity_idx := clampi(int(hero_data.get("rarity", 1)) - 1, 0, RARITY_COLORS.size() - 1)

	var card := PanelContainer.new()
	# 品级色作为卡片底色，立绘与文字保持原色不被染色；未解锁整体置灰兜底。
	var rarity_col := RARITY_COLORS[rarity_idx] if unlocked else Color(0.45, 0.45, 0.45)
	card.modulate = Color(1, 1, 1) if unlocked else Color(0.45, 0.45, 0.45)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = rarity_col.darkened(0.55)
	card_sb.border_color = rarity_col
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(10)
	card_sb.content_margin_left = 8
	card_sb.content_margin_right = 8
	card_sb.content_margin_top = 6
	card_sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", card_sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var portrait_path := String(hero_data.get("portrait", ""))
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		var portrait := TextureRect.new()
		portrait.texture = load(portrait_path)
		portrait.expand_mode = 4 # EXPAND_MODE_FIT_SIZE
		portrait.stretch_mode = 5 # STRETCH_MODE_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size = Vector2(96, 96)
		vbox.add_child(portrait)
	else:
		var emoji := Label.new()
		emoji.text = String(hero_data.get("emoji", "?"))
		emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		emoji.add_theme_font_size_override("font_size", 34)
		vbox.add_child(emoji)

	var name_lbl := Label.new()
	name_lbl.text = String(hero_data.get("name", "?"))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	vbox.add_child(name_lbl)

	var cls := String(hero_data.get("class", ""))
	var cls_lbl := Label.new()
	cls_lbl.text = "%s%s" % [String(CLASS_EMOJI.get(cls, "")), String(GameState.CLASS_LABEL.get(cls, cls))]
	cls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cls_lbl.add_theme_font_size_override("font_size", 13)
	cls_lbl.modulate = Color(0.82, 0.82, 0.82)
	vbox.add_child(cls_lbl)

	var stats := Label.new()
	stats.text = "Lv.%d　攻 %d" % [GameState.hero_level(hero_id), int(round(GameState.hero_atk(hero_id)))]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 13)
	vbox.add_child(stats)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 40)
	btn.add_theme_font_size_override("font_size", 15)
	if on_team:
		btn.text = "出战中 · 下阵"
	elif unlocked:
		btn.text = "上阵"
	else:
		btn.text = "未解锁"
		btn.disabled = true
	btn.pressed.connect(_on_toggle.bind(hero_id))
	vbox.add_child(btn)

	# 卡片主体点击：详情页占位
	card.gui_input.connect(_on_card_input.bind(hero_id, unlocked))
	return card

## 试点参考版式卡片（仅孙悟空）：立绘铺满上半区 + 品级色块衬底 + 左上职业徽章 + 出战角标 + 底部等级/占位进度条 + 居底角色名。
## 其余英雄暂走旧版式；版式验收后再推广。
func _make_preview_card(hero_data: Dictionary) -> PanelContainer:
	var hero_id := String(hero_data.get("id", ""))
	var unlocked := GameState.is_hero_unlocked(hero_data)
	var on_team := GameState.team.has(hero_id)
	var rarity_idx := clampi(int(hero_data.get("rarity", 1)) - 1, 0, RARITY_COLORS.size() - 1)
	var cls := String(hero_data.get("class", ""))
	var rarity_col := RARITY_COLORS[rarity_idx] if unlocked else Color(0.45, 0.45, 0.45)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(150, 210)
	card.modulate = Color(1, 1, 1) if unlocked else Color(0.45, 0.45, 0.45)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = rarity_col.darkened(0.35)
	card_sb.border_color = rarity_col
	card_sb.set_border_width_all(2)
	card_sb.set_corner_radius_all(10)
	card_sb.content_margin_left = 6
	card_sb.content_margin_right = 6
	card_sb.content_margin_top = 6
	card_sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", card_sb)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(root)

	# 上半立绘区：透明底立绘铺满，无立绘回退 emoji。
	var portrait_path := String(hero_data.get("portrait", ""))
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		var portrait := TextureRect.new()
		portrait.texture = load(portrait_path)
		portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
		portrait.anchor_bottom = 0.70
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = 5 # KEEP_ASPECT_CENTERED
		root.add_child(portrait)
	else:
		var emoji := Label.new()
		emoji.text = String(hero_data.get("emoji", "?"))
		emoji.set_anchors_preset(Control.PRESET_FULL_RECT)
		emoji.anchor_bottom = 0.70
		emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		emoji.add_theme_font_size_override("font_size", 40)
		root.add_child(emoji)

	# 左上圆形职业徽章。
	var badge := Panel.new()
	badge.position = Vector2(6, 6)
	badge.size = Vector2(26, 26)
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.08, 0.09, 0.14, 0.85)
	badge_sb.set_corner_radius_all(13)
	badge.add_theme_stylebox_override("panel", badge_sb)
	var badge_lbl := Label.new()
	badge_lbl.text = String(CLASS_EMOJI.get(cls, ""))
	badge_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_lbl.add_theme_font_size_override("font_size", 13)
	badge.add_child(badge_lbl)
	root.add_child(badge)

	# 右上品级角标（蓝/紫/橙/红/金）。
	var RARITY_NAMES := ["蓝", "紫", "橙", "红", "金"]
	var rank := Panel.new()
	rank.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	rank.offset_left = -42
	rank.offset_right = -6
	rank.offset_top = 6
	rank.offset_bottom = 24
	var rank_sb := StyleBoxFlat.new()
	rank_sb.bg_color = rarity_col
	rank_sb.set_corner_radius_all(6)
	rank.add_theme_stylebox_override("panel", rank_sb)
	var rank_lbl := Label.new()
	rank_lbl.text = RARITY_NAMES[rarity_idx]
	rank_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_lbl.add_theme_font_size_override("font_size", 12)
	rank_lbl.modulate = Color(0.12, 0.10, 0.08)
	rank.add_child(rank_lbl)
	root.add_child(rank)

	# 立绘下部居中「出战中」标签（仅上阵中）。
	if on_team:
		var tag := Panel.new()
		tag.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		tag.offset_left = -36
		tag.offset_right = 36
		tag.offset_top = -88
		tag.offset_bottom = -66
		var tag_sb := StyleBoxFlat.new()
		tag_sb.bg_color = Color(1.0, 0.84, 0.20)
		tag_sb.set_corner_radius_all(6)
		tag.add_theme_stylebox_override("panel", tag_sb)
		var tag_lbl := Label.new()
		tag_lbl.text = "出战中"
		tag_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 12)
		tag_lbl.modulate = Color(0.15, 0.12, 0.05)
		tag.add_child(tag_lbl)
		root.add_child(tag)

	# 底部信息区：角色名 + 等级/攻击 + 占位进度条。
	var info := VBoxContainer.new()
	info.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	info.offset_top = -78
	info.add_theme_constant_override("separation", 3)
	root.add_child(info)

	# 等级/经验行：左等级圆标 + 经验进度条（占位）+ 右升级箭头。
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 6)
	info.add_child(level_row)

	var lvl_badge := Panel.new()
	lvl_badge.custom_minimum_size = Vector2(24, 24)
	var lb_sb := StyleBoxFlat.new()
	lb_sb.bg_color = Color(0.12, 0.12, 0.16, 0.95)
	lb_sb.set_corner_radius_all(12)
	lvl_badge.add_theme_stylebox_override("panel", lb_sb)
	var lvl_lbl := Label.new()
	lvl_lbl.text = str(GameState.hero_level(hero_id))
	lvl_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lvl_lbl.add_theme_font_size_override("font_size", 13)
	lvl_lbl.modulate = Color.WHITE
	lvl_badge.add_child(lvl_lbl)
	level_row.add_child(lvl_badge)

	# 占位经验条：成长/经验数据二期接入，当前为示意条。
	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = 100
	bar.value = 50
	bar.show_percentage = false
	level_row.add_child(bar)

	var arrow := Label.new()
	arrow.text = "↑"
	arrow.custom_minimum_size = Vector2(20, 24)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.add_theme_font_size_override("font_size", 18)
	arrow.modulate = Color(0.45, 0.90, 0.45)
	level_row.add_child(arrow)

	var name_lbl := Label.new()
	name_lbl.text = String(hero_data.get("name", "?"))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 15)
	info.add_child(name_lbl)

	# 试点期保留上阵/下阵入口；版式验收后再决定是否收成角标交互。
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 24)
	btn.add_theme_font_size_override("font_size", 12)
	if on_team:
		btn.text = "下阵"
	elif unlocked:
		btn.text = "上阵"
	else:
		btn.text = "未解锁"
		btn.disabled = true
	btn.pressed.connect(_on_toggle.bind(hero_id))
	info.add_child(btn)

	card.gui_input.connect(_on_card_input.bind(hero_id, unlocked))
	return card

func _on_card_input(event: InputEvent, hero_id: String, unlocked: bool) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if unlocked:
			_set_tip("「%s」详情页后续开放（占位）" % String(DataRegistry.hero(hero_id).get("name", "?")))
		else:
			_set_tip("尚未解锁该萌仙")

func _on_toggle(hero_id: String) -> void:
	var result := GameState.toggle_team_member(hero_id)
	if bool(result.get("ok", false)):
		_set_tip(String(result.get("reason", "")))
	else:
		_set_tip("无法上阵：" + String(result.get("reason", "")))
	SaveManager.save_game()
	_refresh()

# ---------- 快捷阵容交互 ----------

func _on_apply_lineup(slot: int) -> void:
	var result := GameState.apply_lineup(slot)
	_set_tip(String(result.get("reason", "")))
	if bool(result.get("ok", false)):
		SaveManager.save_game()
	_refresh()

func _on_save_lineup() -> void:
	if GameState.team.is_empty():
		_set_tip("当前队伍为空，无法保存")
		return
	var result := GameState.save_lineup(GameState.active_lineup)
	_set_tip(String(result.get("reason", "")))
	SaveManager.save_game()
	_refresh()

# ---------- 提示 ----------

func _set_tip(msg: String) -> void:
	if is_instance_valid(_tip_label):
		_tip_label.text = msg
