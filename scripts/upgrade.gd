extends Control
## 局外养成界面：英雄升级、城墙强化、武器强化。
## 数值与扣费走 GameState；本地存档由 SaveManager 负责。

const MAIN_SCENE := "res://scenes/main/main.tscn"

var _selected: String = ""

var _coin_label: Label
var _essence_label: Label
var _ore_label: Label
var _select_box: HBoxContainer

var _hero_emoji: Label
var _hero_name: Label
var _hero_role: Label
var _hero_stat: Label
var _hero_next: Label
var _hero_btn: Button

var _wall: Dictionary = {}
var _weapon: Dictionary = {}

var _tip: Label

func _ready() -> void:
	_build_layout()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	var unlocked := _unlocked_heroes()
	if not unlocked.is_empty():
		_selected = String(unlocked[0].get("id", ""))
	_refresh()

func _exit_tree() -> void:
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)
	if GameState.team_changed.is_connected(_refresh):
		GameState.team_changed.disconnect(_refresh)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _unlocked_heroes() -> Array:
	var out: Array = []
	for h in DataRegistry.all_heroes():
		if GameState.is_hero_unlocked(h):
			out.append(h)
	out.sort_custom(func(a: Dictionary, b: Dictionary):
		return String(a.get("id", "")) < String(b.get("id", ""))
	)
	return out

# ---------- 布局 ----------

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24
	root.offset_top = 24
	root.offset_right = -24
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	# 顶部栏
	var top := HBoxContainer.new()
	root.add_child(top)
	var title := Label.new()
	title.text = "仙庭养成"
	title.add_theme_font_size_override("font_size", 30)
	top.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(_goto_main)
	top.add_child(back)

	# 资源条
	var res := HBoxContainer.new()
	res.add_theme_constant_override("separation", 18)
	root.add_child(res)
	_coin_label = _res_label(res)
	_essence_label = _res_label(res)
	_ore_label = _res_label(res)

	# 英雄选择条
	_select_box = HBoxContainer.new()
	_select_box.add_theme_constant_override("separation", 10)
	root.add_child(_select_box)

	# 英雄详情
	var detail_panel := PanelContainer.new()
	root.add_child(detail_panel)
	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 16)
	detail_panel.add_child(detail)

	_hero_emoji = Label.new()
	_hero_emoji.custom_minimum_size = Vector2(96, 96)
	_hero_emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_emoji.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hero_emoji.add_theme_font_size_override("font_size", 48)
	detail.add_child(_hero_emoji)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 6)
	detail.add_child(info)
	_hero_name = Label.new()
	_hero_name.add_theme_font_size_override("font_size", 24)
	info.add_child(_hero_name)
	_hero_role = Label.new()
	_hero_role.add_theme_font_size_override("font_size", 16)
	_hero_role.modulate = Color(0.75, 0.75, 0.75)
	info.add_child(_hero_role)
	_hero_stat = Label.new()
	_hero_stat.add_theme_font_size_override("font_size", 18)
	info.add_child(_hero_stat)
	_hero_next = Label.new()
	_hero_next.add_theme_font_size_override("font_size", 16)
	_hero_next.modulate = Color(0.6, 0.85, 0.6)
	info.add_child(_hero_next)

	_hero_btn = Button.new()
	_hero_btn.custom_minimum_size = Vector2(130, 64)
	_hero_btn.add_theme_font_size_override("font_size", 18)
	_hero_btn.pressed.connect(_on_upgrade_hero)
	detail.add_child(_hero_btn)

	# 全局强化
	_wall = _make_global_card("城墙防线", root, _on_upgrade_wall)
	_weapon = _make_global_card("武器锻冶", root, _on_upgrade_weapon)

	_tip = Label.new()
	_tip.add_theme_font_size_override("font_size", 18)
	_tip.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip)

func _res_label(parent: HBoxContainer) -> Label:
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", 18)
	parent.add_child(lab)
	return lab

func _make_global_card(name: String, root: VBoxContainer, slot: Callable) -> Dictionary:
	var card := PanelContainer.new()
	root.add_child(card)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	card.add_child(hbox)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	hbox.add_child(left)
	var title := Label.new()
	title.text = name
	title.add_theme_font_size_override("font_size", 22)
	left.add_child(title)
	var level_lbl := Label.new()
	level_lbl.add_theme_font_size_override("font_size", 18)
	left.add_child(level_lbl)
	var stat_lbl := Label.new()
	stat_lbl.add_theme_font_size_override("font_size", 16)
	stat_lbl.modulate = Color(0.75, 0.75, 0.75)
	left.add_child(stat_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 64)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(slot)
	hbox.add_child(btn)

	return { "level": level_lbl, "stat": stat_lbl, "btn": btn }

# ---------- 刷新 ----------

func _refresh() -> void:
	_coin_label.text = "🪙 %d" % GameState.coin
	_essence_label.text = "🌀 %d" % GameState.essence
	_ore_label.text = "🪨 %d" % GameState.ore

	var unlocked := _unlocked_heroes()
	var ids: Array = unlocked.map(func(h: Dictionary): return String(h.get("id", "")))
	if not ids.has(_selected):
		_selected = ids[0] if not ids.is_empty() else ""

	_refresh_select(ids)
	_refresh_hero_detail()
	_refresh_global()

func _refresh_select(ids: Array) -> void:
	for c in _select_box.get_children():
		c.queue_free()
	for id in ids:
		var data := DataRegistry.hero(id)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(72, 72)
		btn.add_theme_font_size_override("font_size", 28)
		btn.text = str(data.get("emoji", "?"))
		btn.modulate = Color(1.0, 1.0, 1.0) if id == _selected else Color(0.6, 0.6, 0.6)
		btn.pressed.connect(_select_hero.bind(id))
		_select_box.add_child(btn)

func _refresh_hero_detail() -> void:
	if _selected == "":
		_hero_emoji.text = "—"
		_hero_name.text = "无可养成英雄"
		_hero_role.text = ""
		_hero_stat.text = ""
		_hero_next.text = ""
		_hero_btn.disabled = true
		return
	var data := DataRegistry.hero(_selected)
	var lvl := GameState.hero_level(_selected)
	var atk := int(round(GameState.hero_atk(_selected)))
	_hero_emoji.text = str(data.get("emoji", "?"))
	_hero_name.text = "%s · %s（Lv.%d）" % [str(data.get("name", "?")), str(data.get("title", "")), lvl]
	var cost_now := GameState.hero_upgrade_cost(_selected)
	var mat_now := "整卡 %d/%d" % [GameState.hero_cards_of(_selected), int(cost_now["card"])]
	if int(data.get("rarity", 1)) >= 5:
		mat_now = "整卡 %d/%d（碎片 %d/%d）" % [
			GameState.hero_cards_of(_selected), int(cost_now["card"]),
			GameState.hero_shards_of(_selected), GameState.hero_shards_per_card()
		]
	var cls := GameState.hero_class_of(_selected)
	var cls_name := str(GameState.CLASS_LABEL.get(cls, cls))
	_hero_role.text = "%s　%s　%s仙元 %d/%d（通用 %d）" % [
		str(data.get("role", "")), mat_now, cls_name,
		GameState.class_essence_of(cls), int(cost_now["essence"]),
		GameState.essence,
	]
	_hero_stat.text = "攻击 %d" % atk

	if lvl >= GameState.hero_level_cap():
		_hero_next.text = "已达等级上限"
		_hero_btn.text = "满级"
		_hero_btn.disabled = true
	else:
		var next_atk := int(round(GameState.hero_atk_at(_selected, lvl + 1)))
		var cost := GameState.hero_upgrade_cost(_selected)
		_hero_next.text = "下级：攻击 %d" % next_atk
		_hero_btn.text = "升级\n整卡%d · 仙元%d" % [int(cost["card"]), int(cost["essence"])]
		_hero_btn.disabled = not GameState.hero_can_upgrade(_selected)

func _refresh_global() -> void:
	# 城墙
	_wall["level"].text = "Lv.%d / %d" % [GameState.wall_level, GameState.WALL_LEVEL_CAP]
	_wall["stat"].text = "防线血量 %d" % GameState.wall_max_hp()
	if GameState.wall_level >= GameState.WALL_LEVEL_CAP:
		_wall["btn"].text = "满级"
		_wall["btn"].disabled = true
	else:
		var wc := GameState.wall_upgrade_cost()
		_wall["btn"].text = "强化\n🪙%d 🪨%d" % [int(wc["coin"]), int(wc["ore"])]
		_wall["btn"].disabled = false

	# 武器
	_weapon["level"].text = "Lv.%d / %d" % [GameState.weapon_level, GameState.WEAPON_LEVEL_CAP]
	var wpn_g: float = float(DataRegistry.balance_at("growth.weapon_atk_per_level", 0.08))
	_weapon["stat"].text = "全队攻击 +%d%%" % int(round(wpn_g * 100 * (GameState.weapon_level - 1)))
	if GameState.weapon_level >= GameState.WEAPON_LEVEL_CAP:
		_weapon["btn"].text = "满级"
		_weapon["btn"].disabled = true
	else:
		var wpc := GameState.weapon_upgrade_cost()
		_weapon["btn"].text = "强化\n🪙%d 🪨%d" % [int(wpc["coin"]), int(wpc["ore"])]
		_weapon["btn"].disabled = false

# ---------- 交互 ----------

func _select_hero(id: String) -> void:
	_selected = id
	_refresh()

func _on_upgrade_hero() -> void:
	if _selected == "":
		return
	var result := GameState.try_upgrade_hero(_selected)
	_tip.text = str(result.get("reason", ""))
	_after_change()

func _on_upgrade_wall() -> void:
	var result := GameState.try_upgrade_wall()
	_tip.text = str(result.get("reason", ""))
	_after_change()

func _on_upgrade_weapon() -> void:
	var result := GameState.try_upgrade_weapon()
	_tip.text = str(result.get("reason", ""))
	_after_change()

func _after_change() -> void:
	SaveManager.save_game()
	_refresh()
