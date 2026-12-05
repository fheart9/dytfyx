extends Control
## 妖魔图鉴：普通小怪 / 精英 / BOSS 三组分页，点击条目查看面板、被动（精英）与主动（BOSS）。
## 数值与技能均为虚构占位；数据来源于 enemies.json。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const KIND_TABS: Array = [["normal", "普通小妖"], ["elite", "精英妖魔"], ["boss", "镇塔 BOSS"]]
const KIND_COLORS: Dictionary = {
	"normal": Color(0.55, 0.75, 0.55),
	"elite": Color(0.62, 0.35, 0.95),
	"boss": Color(0.90, 0.25, 0.25),
}

var _kind: String = "normal"
var _grid: GridContainer
var _detail_box: VBoxContainer
var _selected_id: String = ""
var _kind_buttons: Dictionary = {}

func _ready() -> void:
	_build_layout()
	_refresh()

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

	# 顶栏：标题 + 返回
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "妖魔图鉴"
	title.add_theme_font_size_override("font_size", 30)
	top_bar.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(_goto_main)
	top_bar.add_child(back)

	# 分类切换
	var kind_bar := HBoxContainer.new()
	kind_bar.add_theme_constant_override("separation", 10)
	root.add_child(kind_bar)
	for tab in KIND_TABS:
		var k: String = tab[0]
		var label: String = tab[1]
		var btn := Button.new()
		btn.text = label
		btn.add_theme_font_size_override("font_size", 18)
		btn.pressed.connect(_on_kind_picked.bind(k))
		kind_bar.add_child(btn)
		_kind_buttons[k] = btn

	# 列表 + 详情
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
	_refresh_kind_buttons()
	_rebuild_grid()
	var list := DataRegistry.enemies_of_kind(_kind)
	if _selected_id == "" or not _in_list(_selected_id, list):
		_selected_id = String(list[0].get("id", "")) if not list.is_empty() else ""
	_show_detail(_selected_id)

func _refresh_kind_buttons() -> void:
	for k in _kind_buttons:
		var btn: Button = _kind_buttons[k]
		btn.modulate = KIND_COLORS[k] if k == _kind else Color(0.55, 0.55, 0.55)

func _in_list(enemy_id: String, list: Array) -> bool:
	for e in list:
		if String(e.get("id", "")) == enemy_id:
			return true
	return false

func _rebuild_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	var list := DataRegistry.enemies_of_kind(_kind)
	list.sort_custom(func(a: Dictionary, b: Dictionary):
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	for enemy_data in list:
		_grid.add_child(_make_entry(enemy_data))

func _make_entry(enemy_data: Dictionary) -> Button:
	var enemy_id := String(enemy_data.get("id", ""))
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(128, 56)
	btn.text = "%s %s" % [String(enemy_data.get("emoji", "?")), String(enemy_data.get("name", "?"))]
	btn.add_theme_font_size_override("font_size", 15)
	btn.modulate = KIND_COLORS[_kind]
	btn.pressed.connect(_on_entry_picked.bind(enemy_id))
	return btn

func _on_kind_picked(kind: String) -> void:
	_kind = kind
	_selected_id = ""
	_refresh()

func _on_entry_picked(enemy_id: String) -> void:
	_selected_id = enemy_id
	_show_detail(enemy_id)

func _show_detail(enemy_id: String) -> void:
	for child in _detail_box.get_children():
		child.queue_free()
	var data := DataRegistry.enemy(enemy_id)
	if data.is_empty():
		var empty := Label.new()
		empty.text = "暂无妖魔"
		_detail_box.add_child(empty)
		return

	var color: Color = KIND_COLORS[_kind]

	var head := Label.new()
	head.text = "%s  %s" % [String(data.get("emoji", "?")), String(data.get("name", "?"))]
	head.add_theme_font_size_override("font_size", 24)
	head.modulate = color
	_detail_box.add_child(head)

	var meta := Label.new()
	meta.text = "类别：%s　特性：%s" % [_kind_label(), String(data.get("trait", "—"))]
	meta.add_theme_font_size_override("font_size", 16)
	_detail_box.add_child(meta)

	var stats := Label.new()
	stats.text = "血量 %d　移速 %.0f　攻塔 %d" % [
		int(data.get("hp", 0)), float(data.get("speed", 0)), int(data.get("atk", 0))
	]
	stats.add_theme_font_size_override("font_size", 18)
	_detail_box.add_child(stats)

	var reward := Label.new()
	reward.text = "击败奖励：🪙%d　经验 %d" % [int(data.get("coin", 0)), int(data.get("exp", 0))]
	reward.add_theme_font_size_override("font_size", 15)
	reward.modulate = Color(0.8, 0.8, 0.8)
	_detail_box.add_child(reward)

	if bool(data.get("elite", false)):
		var passive: Dictionary = data.get("passive", {})
		var p_name := Label.new()
		p_name.text = "被动：%s　[%s]" % [String(passive.get("name", "—")), String(passive.get("tag", "—"))]
		p_name.add_theme_font_size_override("font_size", 18)
		p_name.modulate = color
		_detail_box.add_child(p_name)
		var p_desc := Label.new()
		p_desc.text = String(passive.get("desc", ""))
		p_desc.add_theme_font_size_override("font_size", 16)
		p_desc.modulate = Color(0.82, 0.82, 0.82)
		p_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(p_desc)
	elif bool(data.get("boss", false)):
		var ult: Dictionary = data.get("ultimate", {})
		var u_name := Label.new()
		u_name.text = "主动：%s　[%s]" % [String(ult.get("name", "—")), String(ult.get("tag", "—"))]
		u_name.add_theme_font_size_override("font_size", 18)
		u_name.modulate = color
		_detail_box.add_child(u_name)
		var u_desc := Label.new()
		u_desc.text = String(ult.get("desc", ""))
		u_desc.add_theme_font_size_override("font_size", 16)
		u_desc.modulate = Color(0.82, 0.82, 0.82)
		u_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail_box.add_child(u_desc)
	else:
		var plain := Label.new()
		plain.text = "普通小妖，无被动技能。"
		plain.add_theme_font_size_override("font_size", 16)
		plain.modulate = Color(0.7, 0.7, 0.7)
		_detail_box.add_child(plain)

func _kind_label() -> String:
	for tab in KIND_TABS:
		if tab[0] == _kind:
			return String(tab[1])
	return "—"
