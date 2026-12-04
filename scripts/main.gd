extends Control
## 主界面：资源栏、队伍展示、开始挑战、底部导航。

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const TEAM_SCENE := "res://scenes/team/team.tscn"
const DREAM_SCENE := "res://scenes/dreamspirit/dreamspirit.tscn"
const SHOP_SCENE := "res://scenes/shop/shop.tscn"
const UPGRADE_SCENE := "res://scenes/upgrade/upgrade.tscn"
const CODEX_SCENE := "res://scenes/monster/monster_codex.tscn"

var _coin_label: Label
var _jade_label: Label
var _stamina_label: Label
var _team_box: HBoxContainer
var _stage_label: Label

func _ready() -> void:
	_build_ui()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()

func _build_ui() -> void:
	# 顶部资源栏
	var top := HBoxContainer.new()
	top.position = Vector2(16, 16)
	top.size = Vector2(688, 40)
	top.add_theme_constant_override("separation", 12)
	add_child(top)

	_coin_label = _make_resource("🪙", top)
	_jade_label = _make_resource("💎", top)
	_stamina_label = _make_resource("⚡", top)

	# 标题
	var title := Label.new()
	title.text = "萌仙镇妖塔"
	title.position = Vector2(0, 150)
	title.size = Vector2(720, 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	add_child(title)

	_stage_label = Label.new()
	_stage_label.position = Vector2(0, 210)
	_stage_label.size = Vector2(720, 28)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.add_theme_font_size_override("font_size", 20)
	add_child(_stage_label)

	# 队伍展示
	_team_box = HBoxContainer.new()
	_team_box.position = Vector2(0, 300)
	_team_box.size = Vector2(720, 120)
	_team_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_team_box.add_theme_constant_override("separation", 18)
	add_child(_team_box)

	# 开始挑战按钮
	var start := Button.new()
	start.text = "开始挑战"
	start.position = Vector2(180, 520)
	start.size = Vector2(360, 90)
	start.add_theme_font_size_override("font_size", 30)
	start.pressed.connect(_on_start)
	add_child(start)

	# 底部导航
	var nav := HBoxContainer.new()
	nav.position = Vector2(0, 1120)
	nav.size = Vector2(720, 100)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 24)
	add_child(nav)
	_make_nav("队伍", TEAM_SCENE, nav)
	_make_nav("养成", UPGRADE_SCENE, nav)
	_make_nav("仙灵", DREAM_SCENE, nav)
	_make_nav("妖鉴", CODEX_SCENE, nav)
	_make_nav("商店", SHOP_SCENE, nav)

func _make_resource(emoji: String, parent: HBoxContainer) -> Label:
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", 18)
	parent.add_child(lab)
	return lab

func _make_nav(text: String, scene: String, parent: HBoxContainer) -> void:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(108, 70)
	btn.add_theme_font_size_override("font_size", 20)
	btn.pressed.connect(_on_nav.bind(scene))
	parent.add_child(btn)

func _refresh() -> void:
	_coin_label.text = "🪙 %d" % GameState.coin
	_jade_label.text = "💎 %d" % GameState.jade
	_stamina_label.text = "⚡ %d/%d" % [GameState.stamina, GameState.max_stamina]
	_stage_label.text = "推进至 第 %d 关" % GameState.stage_progress

	for c in _team_box.get_children():
		c.queue_free()
	for hero_id in GameState.team:
		var data := DataRegistry.hero(hero_id)
		var card := Label.new()
		card.custom_minimum_size = Vector2(96, 96)
		card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		card.add_theme_font_size_override("font_size", 34)
		card.text = "%s\n%s" % [String(data.get("emoji", "❓")), String(data.get("name", hero_id))]
		_team_box.add_child(card)

func _on_start() -> void:
	if GameState.stamina < 1:
		_show_toast("体力不足，可看广告补充")
		return
	GameState.spend_resource("stamina", 1)
	get_tree().change_scene_to_file(BATTLE_SCENE)

func _on_nav(scene: String) -> void:
	get_tree().change_scene_to_file(scene)

func _show_toast(_msg: String) -> void:
	# 二期接统一弹窗提示
	print(_msg)
