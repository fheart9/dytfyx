extends Control
## 萌仙详情页（M33 定版一期）：顶栏（等级 / 名字 / 品级 / 符文占位 / 放大镜）
## + 立绘舞台与左右切人 + 三技能六边形槽 + 职业图标 / 战力 / i 属性弹窗
## + 六档里程碑占位 + 升级区（通用仙元 / 职业仙元 / 整卡 / 升级）+ 底部返回 / 梦灵 / 皮肤。
## 升级只扣「同名整卡 + 仙元（本职业优先，通用 1:1 顶替）」，不扣金币；逻辑全走 GameState。
## 皮肤页本期不做，只留按钮占位；里程碑只做解锁状态，效果文案待定稿后接入。

const HEROES_SCENE := "res://scenes/heroes/heroes.tscn"

const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95), # 蓝
	Color(0.62, 0.35, 0.95), # 紫
	Color(0.95, 0.60, 0.15), # 橙
	Color(0.90, 0.25, 0.25), # 红
	Color(1.00, 0.84, 0.20), # 金
]
const RARITY_NAMES: Array[String] = ["蓝", "紫", "橙", "红", "金"]

const CLASS_EMOJI: Dictionary = {
	"warrior": "⚔️", "ranger": "🏹", "mage": "🔮",
	"support": "🛡️", "control": "🌀",
}

const MS_TYPE: Dictionary = {
	5: "技能解锁",
	10: "普攻强化 I",
	15: "技能强化",
	20: "职业挂件",
	25: "被动强化",
	30: "普攻强化 II",
}

var _ids: Array[String] = []
var _idx: int = 0
var _hero_id: String = ""

var _shield: PanelContainer
var _level_label: Label
var _name_label: Label
var _rarity_panel: PanelContainer
var _rarity_label: Label
var _title_label: Label
var _stage_inner: Control
var _skill_row: HBoxContainer
var _ms_box: VBoxContainer
var _up_btn: Button
var _up_hint: Label
var _cell_generic: Label
var _cell_class: Label
var _cell_class_sub: Label
var _cell_card: Label
var _cell_card_sub: Label
var _tip: Label

var _popup_layer: ColorRect
var _popup_panel: PanelContainer
var _popup_title: Label
var _popup_body: Label
var _popup_img: TextureRect

func _ready() -> void:
	self.set_anchors_preset(Control.PRESET_TOP_LEFT)
	self.position = Vector2.ZERO
	self.size = get_viewport().get_visible_rect().size

	_ids = _sorted_ids()
	var want := String(GameState.pending_hero_detail)
	GameState.pending_hero_detail = ""
	_idx = 0
	if want != "":
		var hit := _ids.find(want)
		if hit >= 0:
			_idx = hit
	_hero_id = _ids[_idx] if not _ids.is_empty() else ""

	_build_layout()
	_build_popup()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()

func _exit_tree() -> void:
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)
	if GameState.team_changed.is_connected(_refresh):
		GameState.team_changed.disconnect(_refresh)

func _sorted_ids() -> Array[String]:
	var heroes := DataRegistry.all_heroes()
	heroes.sort_custom(func(a: Dictionary, b: Dictionary):
		if int(a.get("rarity", 0)) != int(b.get("rarity", 0)):
			return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	var out: Array[String] = []
	for h in heroes:
		out.append(String(h.get("id", "")))
	return out

func current_hero_id() -> String:
	return _hero_id

# ---------- 样式小工具 ----------

func _style(bg: Color, border: Color, radius: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _label(text: String, size: int, color: Color = Color(0.92, 0.93, 0.96)) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.modulate = color
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb

func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# ---------- 布局 ----------

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.09, 0.10, 0.16)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 12
	root.offset_top = 10
	root.offset_right = -12
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# 顶栏
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)

	_shield = PanelContainer.new()
	_shield.custom_minimum_size = Vector2(88, 64)
	_shield.add_theme_stylebox_override("panel", _style(Color(0.08, 0.09, 0.14, 0.96), Color(0.85, 0.86, 0.90, 0.5), 14))
	top.add_child(_shield)
	_level_label = _label("Lv.1", 22)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shield.add_child(_level_label)

	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.add_theme_constant_override("separation", 2)
	top.add_child(name_box)
	_name_label = _label("—", 28)
	name_box.add_child(_name_label)
	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8)
	name_box.add_child(sub_row)
	_rarity_panel = PanelContainer.new()
	_rarity_panel.custom_minimum_size = Vector2(44, 24)
	sub_row.add_child(_rarity_panel)
	_rarity_label = _label("蓝", 14, Color(0.12, 0.10, 0.08))
	_rarity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rarity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rarity_panel.add_child(_rarity_label)
	_title_label = _label("", 15, Color(0.72, 0.74, 0.80))
	sub_row.add_child(_title_label)

	var rune_btn := Button.new()
	rune_btn.text = "🔯"
	rune_btn.custom_minimum_size = Vector2(56, 56)
	rune_btn.add_theme_font_size_override("font_size", 24)
	rune_btn.pressed.connect(func(): _set_tip("符文系统后续开放（占位）"))
	top.add_child(rune_btn)

	var zoom_btn := Button.new()
	zoom_btn.text = "🔍"
	zoom_btn.custom_minimum_size = Vector2(56, 56)
	zoom_btn.add_theme_font_size_override("font_size", 24)
	zoom_btn.pressed.connect(_show_portrait)
	top.add_child(zoom_btn)

	# 立绘舞台
	var stage := PanelContainer.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(0, 286)
	stage.add_theme_stylebox_override("panel", _style(Color(0.12, 0.14, 0.22), Color(0.35, 0.38, 0.50), 16))
	root.add_child(stage)
	_stage_inner = Control.new()
	_stage_inner.custom_minimum_size = Vector2(0, 286)
	stage.add_child(_stage_inner)

	# 三技能
	var skill_panel := PanelContainer.new()
	skill_panel.add_theme_stylebox_override("panel", _style(Color(0.11, 0.12, 0.19), Color(0.30, 0.33, 0.44), 14))
	root.add_child(skill_panel)
	var skill_v := VBoxContainer.new()
	skill_v.add_theme_constant_override("separation", 4)
	skill_panel.add_child(skill_v)
	var skill_head := HBoxContainer.new()
	skill_v.add_child(skill_head)
	skill_head.add_child(_label("三技能", 18))
	skill_head.add_child(_spacer())
	skill_head.add_child(_label("点击查看", 13, Color(0.6, 0.62, 0.70)))
	_skill_row = HBoxContainer.new()
	_skill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_skill_row.add_theme_constant_override("separation", 8)
	skill_v.add_child(_skill_row)

	# 里程碑
	var ms_panel := PanelContainer.new()
	ms_panel.add_theme_stylebox_override("panel", _style(Color(0.11, 0.12, 0.19), Color(0.30, 0.33, 0.44), 14))
	root.add_child(ms_panel)
	var ms_v := VBoxContainer.new()
	ms_v.add_theme_constant_override("separation", 4)
	ms_panel.add_child(ms_v)
	var ms_head := HBoxContainer.new()
	ms_v.add_child(ms_head)
	ms_head.add_child(_label("里程碑", 18))
	ms_head.add_child(_spacer())
	ms_head.add_child(_label("每 5 级一档 · 效果待定", 13, Color(0.6, 0.62, 0.70)))
	_ms_box = VBoxContainer.new()
	_ms_box.add_theme_constant_override("separation", 3)
	ms_v.add_child(_ms_box)

	# 升级区
	var up_panel := PanelContainer.new()
	up_panel.add_theme_stylebox_override("panel", _style(Color(0.11, 0.12, 0.19), Color(0.30, 0.33, 0.44), 14))
	root.add_child(up_panel)
	var up_v := VBoxContainer.new()
	up_v.add_theme_constant_override("separation", 4)
	up_panel.add_child(up_v)
	var up_head := HBoxContainer.new()
	up_v.add_child(up_head)
	up_head.add_child(_label("升级", 18))
	up_head.add_child(_spacer())
	up_head.add_child(_label("只扣整卡与仙元，不扣金币", 13, Color(0.6, 0.62, 0.70)))
	var up_row := HBoxContainer.new()
	up_row.add_theme_constant_override("separation", 8)
	up_v.add_child(up_row)

	var generic_cell := _make_cell(up_row, "通用仙元")
	_cell_generic = generic_cell["value"]
	(generic_cell["sub"] as Label).text = "可 1:1 顶替"
	var class_cell := _make_cell(up_row, "职业仙元")
	_cell_class = class_cell["value"]
	_cell_class_sub = class_cell["sub"]
	var card_cell := _make_cell(up_row, "同名整卡")
	_cell_card = card_cell["value"]
	_cell_card_sub = card_cell["sub"]

	_up_btn = Button.new()
	_up_btn.custom_minimum_size = Vector2(0, 56)
	_up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_up_btn.add_theme_font_size_override("font_size", 16)
	_up_btn.pressed.connect(_on_upgrade)
	up_v.add_child(_up_btn)

	_up_hint = _label("", 13, Color(0.78, 0.80, 0.86))
	up_v.add_child(_up_hint)

	# 底部
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	root.add_child(bottom)
	var back_btn := Button.new()
	back_btn.text = "← 返回"
	back_btn.custom_minimum_size = Vector2(0, 60)
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.add_theme_font_size_override("font_size", 18)
	back_btn.pressed.connect(_goto_heroes)
	bottom.add_child(back_btn)
	var dream_btn := Button.new()
	dream_btn.text = "🌙 梦灵"
	dream_btn.custom_minimum_size = Vector2(0, 60)
	dream_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dream_btn.add_theme_font_size_override("font_size", 18)
	dream_btn.pressed.connect(func(): _set_tip("梦灵页后续开放（占位）"))
	bottom.add_child(dream_btn)
	var skin_btn := Button.new()
	skin_btn.name = "SkinBtn"
	skin_btn.text = "🎨 皮肤"
	skin_btn.custom_minimum_size = Vector2(0, 60)
	skin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skin_btn.add_theme_font_size_override("font_size", 18)
	skin_btn.pressed.connect(func(): _set_tip("皮肤页后续开放（占位）"))
	bottom.add_child(skin_btn)

	# 顶部浮动提示：不占布局高度，避免小屏把提示挤出画面。
	_tip = _label("", 15, Color(1.0, 0.84, 0.35))
	_tip.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_tip.offset_left = -200
	_tip.offset_top = 14
	_tip.offset_right = 200
	_tip.offset_bottom = 48
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_tip.add_theme_constant_override("outline_size", 6)
	_tip.z_index = 30
	_tip.visible = false
	add_child(_tip)

func _make_cell(parent: HBoxContainer, title: String) -> Dictionary:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 1)
	parent.add_child(cell)
	cell.add_child(_label(title, 13, Color(0.66, 0.68, 0.76)))
	var value := _label("0", 24)
	cell.add_child(value)
	var sub := _label("", 12, Color(0.62, 0.64, 0.72))
	cell.add_child(sub)
	return { "value": value, "sub": sub }

func _build_popup() -> void:
	_popup_layer = ColorRect.new()
	_popup_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_popup_layer.color = Color(0, 0, 0, 0.66)
	_popup_layer.visible = false
	_popup_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup_layer.gui_input.connect(_on_popup_input)
	add_child(_popup_layer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(580, 0)
	panel.add_theme_stylebox_override("panel", _style(Color(0.13, 0.14, 0.22), Color(0.45, 0.48, 0.62), 16))
	center.add_child(panel)
	_popup_panel = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_popup_title = _label("", 22)
	_popup_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_popup_title)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(48, 48)
	close.add_theme_font_size_override("font_size", 18)
	close.pressed.connect(func(): _popup_layer.visible = false)
	head.add_child(close)
	_popup_img = TextureRect.new()
	_popup_img.custom_minimum_size = Vector2(360, 460)
	_popup_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_popup_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_popup_img.visible = false
	v.add_child(_popup_img)
	_popup_body = _label("", 17)
	_popup_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_popup_body.custom_minimum_size = Vector2(540, 0)
	v.add_child(_popup_body)

func _on_popup_input(event: InputEvent) -> void:
	var tapped: bool = (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	) or (event is InputEventScreenTouch and event.pressed)
	if not tapped:
		return
	if _popup_panel.get_global_rect().has_point(get_global_mouse_position()):
		return
	_popup_layer.visible = false

# ---------- 刷新 ----------

func _refresh() -> void:
	if _hero_id == "":
		return
	var data := DataRegistry.hero(_hero_id)
	var rarity := clampi(int(data.get("rarity", 1)) - 1, 0, RARITY_COLORS.size() - 1)
	var col := RARITY_COLORS[rarity]

	_level_label.text = "Lv.%d" % GameState.hero_level(_hero_id)
	_shield.add_theme_stylebox_override("panel", _style(Color(0.08, 0.09, 0.14, 0.96), col, 14, 2))
	_name_label.text = String(data.get("name", "?"))
	_rarity_label.text = RARITY_NAMES[rarity]
	_rarity_panel.add_theme_stylebox_override("panel", _style(col, col, 6, 0))
	_title_label.text = String(data.get("title", ""))

	_build_stage(data, rarity, col)
	_build_skills(data, rarity, col)
	_build_milestones()
	_refresh_upgrade(data)

func _clear(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()

func _build_stage(data: Dictionary, rarity: int, col: Color) -> void:
	_clear(_stage_inner)
	var hid := _hero_id
	var unlocked := GameState.is_hero_unlocked(data)

	var portrait_path := String(data.get("portrait", ""))
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		var tr := TextureRect.new()
		tr.texture = load(portrait_path)
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 10
		tr.offset_top = 10
		tr.offset_right = -10
		tr.offset_bottom = -10
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage_inner.add_child(tr)
	else:
		var emoji := Label.new()
		emoji.text = String(data.get("emoji", "?"))
		emoji.set_anchors_preset(Control.PRESET_FULL_RECT)
		emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		emoji.add_theme_font_size_override("font_size", 150)
		emoji.modulate = Color(1, 1, 1, 0.92)
		_stage_inner.add_child(emoji)

	# 左上职业徽章
	var cls := String(data.get("class", ""))
	var badge := Panel.new()
	badge.position = Vector2(14, 14)
	badge.size = Vector2(46, 46)
	var badge_sb := _style(Color(0.07, 0.08, 0.12, 0.9), col, 23, 2)
	badge_sb.content_margin_left = 0
	badge_sb.content_margin_right = 0
	badge.add_theme_stylebox_override("panel", badge_sb)
	var badge_lbl := Label.new()
	badge_lbl.text = String(CLASS_EMOJI.get(cls, ""))
	badge_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_lbl.add_theme_font_size_override("font_size", 22)
	badge.add_child(badge_lbl)
	_stage_inner.add_child(badge)

	# 出战中 / 未解锁标签
	var tag := Panel.new()
	tag.position = Vector2(14, 68)
	tag.size = Vector2(86, 26)
	var on_team := GameState.team.has(hid)
	var tag_col := Color(1.0, 0.84, 0.20) if on_team else Color(0.42, 0.43, 0.48)
	tag.add_theme_stylebox_override("panel", _style(tag_col, tag_col, 6, 0))
	var tag_lbl := Label.new()
	tag_lbl.text = "出战中" if on_team else ("未解锁" if not unlocked else "已拥有")
	tag_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag_lbl.add_theme_font_size_override("font_size", 12)
	tag_lbl.modulate = Color(0.12, 0.10, 0.05) if on_team else Color(0.92, 0.93, 0.96)
	tag.add_child(tag_lbl)
	_stage_inner.add_child(tag)

	# 左右切人
	var left := Button.new()
	left.text = "‹"
	left.add_theme_font_size_override("font_size", 40)
	left.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left.offset_left = 8
	left.offset_top = -42
	left.offset_right = 56
	left.offset_bottom = 42
	left.pressed.connect(_step_hero.bind(-1))
	_stage_inner.add_child(left)
	var right := Button.new()
	right.text = "›"
	right.add_theme_font_size_override("font_size", 40)
	right.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right.offset_left = -56
	right.offset_top = -42
	right.offset_right = -8
	right.offset_bottom = 42
	right.pressed.connect(_step_hero.bind(1))
	_stage_inner.add_child(right)

	# 底部信息条：职业 / 战力 / i
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_top = -54
	bottom.offset_right = -16
	bottom.offset_bottom = -10
	bottom.add_theme_constant_override("separation", 10)
	_stage_inner.add_child(bottom)
	var cls_lbl := _label("%s %s" % [String(CLASS_EMOJI.get(cls, "")), String(GameState.CLASS_LABEL.get(cls, cls))], 17)
	bottom.add_child(cls_lbl)
	bottom.add_child(_spacer())
	var power := _label("⚔ 战力 %d" % int(round(GameState.hero_atk(hid))), 19)
	bottom.add_child(power)
	var info_btn := Button.new()
	info_btn.name = "InfoBtn"
	info_btn.text = "i"
	info_btn.custom_minimum_size = Vector2(40, 40)
	info_btn.add_theme_font_size_override("font_size", 20)
	info_btn.pressed.connect(_show_attributes)
	bottom.add_child(info_btn)

func _hex_points(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(w * 0.25, 0), Vector2(w * 0.75, 0), Vector2(w, h * 0.5),
		Vector2(w * 0.75, h), Vector2(w * 0.25, h), Vector2(0, h * 0.5),
	])

func _build_skills(data: Dictionary, rarity: int, col: Color) -> void:
	_clear(_skill_row)
	var defs := [["normal", "普攻"], ["passive", "被动"], ["skill", "技能"]]
	for kind in defs:
		var key := String(kind[0])
		var slot := _make_skill_slot(data, key, String(kind[1]), rarity, col)
		_skill_row.add_child(slot)

func _make_skill_slot(data: Dictionary, key: String, kind_name: String, rarity: int, col: Color) -> Control:
	var d: Dictionary = data.get(key, {})
	var has := not d.is_empty()
	var name := String(d.get("name", "—")) if has else "—"
	var locked := key == "skill" and not GameState.hero_skill_unlocked(_hero_id)
	var dim := Color(0.55, 0.56, 0.62) if (locked or not has) else col

	var slot := Control.new()
	slot.name = "Skill_" + key
	slot.custom_minimum_size = Vector2(212, 150)
	slot.size = Vector2(212, 150)
	slot.tooltip_text = name

	var poly := Polygon2D.new()
	poly.polygon = _hex_points(212, 150)
	poly.color = Color(0.16, 0.18, 0.28) if not locked else Color(0.13, 0.14, 0.19)
	slot.add_child(poly)
	var line := Line2D.new()
	var pts := _hex_points(212, 150)
	var loop := PackedVector2Array(pts)
	loop.append(pts[0])
	line.points = loop
	line.width = 2.0
	line.default_color = dim
	slot.add_child(line)

	var kind_lbl := _label(kind_name, 12, Color(0.66, 0.68, 0.76))
	kind_lbl.position = Vector2(0, 12)
	kind_lbl.size = Vector2(212, 16)
	kind_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.add_child(kind_lbl)

	var icon := _label(String({"normal": "⚔️", "passive": "🛡️", "skill": "✨"}.get(key, "✨")), 26, dim)
	icon.position = Vector2(0, 34)
	icon.size = Vector2(212, 36)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.add_child(icon)

	var name_lbl := _label(name, 14, Color(0.95, 0.95, 0.98) if not locked else Color(0.6, 0.62, 0.68))
	name_lbl.position = Vector2(12, 74)
	name_lbl.size = Vector2(188, 44)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot.add_child(name_lbl)

	var foot := ""
	if locked:
		foot = "Lv.5 解锁"
	elif not has and int(data.get("rarity", 1)) == 1:
		foot = "R1 无被动"
	elif not has:
		foot = "暂无"
	var foot_lbl := _label(foot, 11, Color(1.0, 0.84, 0.35))
	foot_lbl.position = Vector2(0, 122)
	foot_lbl.size = Vector2(212, 16)
	foot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.add_child(foot_lbl)

	slot.gui_input.connect(_on_skill_input.bind(key))
	return slot

func _on_skill_input(event: InputEvent, key: String) -> void:
	var tapped: bool = (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	) or (event is InputEventScreenTouch and event.pressed)
	if not tapped:
		return
	var d: Dictionary = DataRegistry.hero(_hero_id).get(key, {})
	var kind_name: String = String({"normal": "普攻", "passive": "被动", "skill": "技能"}.get(key, ""))
	if d.is_empty():
		var why := "R1 不设被动" if key == "passive" and int(DataRegistry.hero(_hero_id).get("rarity", 1)) == 1 else "暂无数据"
		_show_popup("%s · %s" % [kind_name, why], "该槽位暂无技能数据。")
		return
	var unlock := "1 级可用"
	if key == "passive":
		unlock = "常驻生效"
	elif key == "skill":
		unlock = "Lv.5 解锁"
	var body := "%s\n\n%s\n\n解锁：%s" % [String(d.get("name", "")), String(d.get("desc", "")), unlock]
	var tag := String(d.get("tag", ""))
	if tag != "":
		body = "【%s】\n%s" % [tag, body]
	_show_popup("%s · %s" % [kind_name, String(d.get("name", ""))], body)

func _build_milestones() -> void:
	_clear(_ms_box)
	var rows := GameState.hero_milestones(_hero_id)
	var lvl := GameState.hero_level(_hero_id)
	for row in rows:
		var need := int(row.get("level", 0))
		var unlocked := lvl >= need
		var p := PanelContainer.new()
		p.name = "MS_%d" % need
		p.custom_minimum_size = Vector2(0, 32)
		var bg := Color(0.15, 0.17, 0.25) if unlocked else Color(0.12, 0.13, 0.19)
		p.add_theme_stylebox_override("panel", _style(bg, Color(0.28, 0.30, 0.40), 8))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(h)
		var lv_lbl := _label("Lv.%d" % need, 14, Color(1.0, 0.84, 0.35) if unlocked else Color(0.62, 0.64, 0.72))
		lv_lbl.custom_minimum_size = Vector2(52, 0)
		h.add_child(lv_lbl)
		var ty_text := String(MS_TYPE.get(need, "里程碑"))
		if need == 25 and int(DataRegistry.hero(_hero_id).get("rarity", 1)) == 1:
			ty_text = "特性强化"
		var ty := _label(ty_text, 14)
		h.add_child(ty)
		h.add_child(_spacer())
		var st := _label("已解锁" if unlocked else "未解锁", 13, Color(0.42, 0.92, 0.45) if unlocked else Color(0.55, 0.57, 0.65))
		h.add_child(st)
		h.add_child(_label("效果待定", 12, Color(0.5, 0.52, 0.60)))
		p.gui_input.connect(_on_ms_input.bind(need))
		_ms_box.add_child(p)

func _on_ms_input(event: InputEvent, need: int) -> void:
	var tapped: bool = (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	) or (event is InputEventScreenTouch and event.pressed)
	if tapped:
		_show_popup("里程碑 · Lv.%d" % need, "档位效果待定（占位）。\n当前只做解锁状态展示，内容定稿后接入数值与说明。")

func _refresh_upgrade(data: Dictionary) -> void:
	var cls := String(data.get("class", ""))
	var cls_name := String(GameState.CLASS_LABEL.get(cls, cls))
	var lvl := GameState.hero_level(_hero_id)
	var cap := GameState.hero_level_cap()
	var cost := GameState.hero_upgrade_cost(_hero_id)
	var cards := GameState.hero_cards_of(_hero_id)
	var need_card := int(cost.get("card", 0))
	var need_ess := int(cost.get("essence", 0))

	_cell_generic.text = str(GameState.essence)
	_cell_class.text = str(GameState.class_essence_of(cls))
	_cell_class_sub.text = cls_name + "仙元"
	_cell_card.text = "%d/%d" % [cards, need_card]
	_cell_card_sub.text = "升下一级所需"
	_up_hint.text = "本级消耗：同名整卡 %d 张 · 仙元 %d（先扣%s，不足用通用 1:1 顶替）" % [
		need_card, need_ess, cls_name
	]

	if lvl >= cap:
		_up_btn.text = "已满级\nLv.%d / %d" % [lvl, cap]
		_up_btn.disabled = true
		return
	_up_btn.text = "升级 · 整卡 %d · 仙元 %d" % [need_card, need_ess]
	_up_btn.disabled = not GameState.hero_can_upgrade(_hero_id)

# ---------- 交互 ----------

func _step_hero(delta: int) -> void:
	if _ids.is_empty():
		return
	_idx = (_idx + delta + _ids.size()) % _ids.size()
	_hero_id = _ids[_idx]
	_tip.text = ""
	_refresh()

func _on_upgrade() -> void:
	var result := GameState.try_upgrade_hero(_hero_id)
	_tip.text = String(result.get("reason", ""))
	if bool(result.get("ok", false)):
		SaveManager.save_game()
	_refresh()

func _goto_heroes() -> void:
	get_tree().call_deferred("change_scene_to_file", HEROES_SCENE)

func _set_tip(msg: String) -> void:
	_tip.text = msg
	_tip.visible = msg != ""
	if msg == "":
		return
	var token := msg
	await get_tree().create_timer(2.5).timeout
	if is_instance_valid(_tip) and _tip.text == token:
		_tip.visible = false

func _show_popup(title: String, body: String) -> void:
	_popup_title.text = title
	_popup_body.text = body
	_popup_body.add_theme_font_size_override("font_size", 17)
	_popup_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_popup_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_popup_body.visible = true
	_popup_img.visible = false
	_popup_layer.visible = true

func _show_attributes() -> void:
	var data := DataRegistry.hero(_hero_id)
	var cls := String(data.get("class", ""))
	var cls_name := String(GameState.CLASS_LABEL.get(cls, cls))
	var energy: Dictionary = data.get("energy", {})
	var skill: Dictionary = data.get("skill", {})
	var rarity := clampi(int(data.get("rarity", 1)) - 1, 0, RARITY_NAMES.size() - 1)
	var body := "生命　%d\n攻击　%d\n攻速　%.2f 秒 / 次\n职业　%s\n品级　%s（R%d）\n普攻灵力　%d 格 · 每击 %d 格 · %.1f 秒回满\n技能冷却　%.1f 秒" % [
		int(GameState.hero_hp(_hero_id)),
		int(round(GameState.hero_atk(_hero_id))),
		float(data.get("attack_interval", 1.0)),
		cls_name,
		RARITY_NAMES[rarity],
		int(data.get("rarity", 1)),
		int(energy.get("cells", 0)),
		int(energy.get("cost", 1)),
		float(energy.get("cooldown", 6.0)),
		float(skill.get("cooldown", 0.0)),
	]
	_show_popup("属性详情 · %s" % String(data.get("name", "")), body)

func _show_portrait() -> void:
	var data := DataRegistry.hero(_hero_id)
	var path := String(data.get("portrait", ""))
	_popup_title.text = "立绘 · %s" % String(data.get("name", ""))
	if path != "" and ResourceLoader.exists(path):
		_popup_img.texture = load(path)
		_popup_img.visible = true
		_popup_body.visible = false
	else:
		_popup_img.visible = false
		_popup_body.visible = true
		_popup_body.text = String(data.get("emoji", "?"))
		_popup_body.add_theme_font_size_override("font_size", 120)
		_popup_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup_layer.visible = true

# ---------- 供无头自检调用 ----------

func debug_select(hero_id: String) -> void:
	var hit := _ids.find(hero_id)
	if hit >= 0:
		_idx = hit
		_hero_id = hero_id
		_refresh()

func debug_upgrade() -> Dictionary:
	var result := GameState.try_upgrade_hero(_hero_id)
	_refresh()
	return result
