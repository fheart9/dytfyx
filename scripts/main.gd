extends Control
## 主界面（定版）：顶部资源栏、左右竖栏、关卡舞台、离线收益、公告条、底部五导航 toggle。
## 商店为独立整页场景跳转（change_scene）；其余子页暂以覆盖层面板嵌入，后续逐个改独立整页。
## 界面方案与占位数值均为虚构创作，后续接真实养成/活动数据。

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const TEAM_SCENE := "res://scenes/team/team.tscn"
const DREAM_SCENE := "res://scenes/heroes/heroes.tscn"
const SHOP_SCENE := "res://scenes/shop/shop.tscn"
const UPGRADE_SCENE := "res://scenes/upgrade/upgrade.tscn"
const CODEX_SCENE := "res://scenes/monster/monster_codex.tscn"
const DEBUG_PANEL_SCENE := "res://scenes/debug/debug_panel.tscn"

## 调试面板总开关；仅调试构建（--export-debug）显示入口，正式 release 不加载。
const DEBUG_ENTRY_ENABLED := true

## 每次挑战消耗仙魄（定版 10 点）
const STAMINA_COST := 10

## 底部五导航：[key, 图标, 名称]
const NAV_ITEMS: Array = [
	["shop", "🏪", "商店"],
	["dream", "🏮", "萌仙"],
	["master", "🧙", "仙主"],
	["court", "🏯", "仙庭"],
	["guild", "🤝", "公会"],
]

## 嵌入覆盖层已存在场景面板的 key -> 场景路径（商店、萌仙已独立整页跳转，不在此列）
const SCENE_PANELS: Dictionary = {
	"court": UPGRADE_SCENE,
	"codex": CODEX_SCENE,
	"team": TEAM_SCENE,
}

var _coin_label: Label
var _jade_label: Label
var _stamina_label: Label
var _stage_label: Label
var _enemy_label: Label
var _team_box: HBoxContainer
var _power_label: Label
var _start_button: Button

var _overlay: PanelContainer
var _overlay_host: Control
var _panel_cache: Dictionary = {}
var _active: String = ""
var _nav_buttons: Dictionary = {}

var _cur_stage: int = 1

func _ready() -> void:
	_cur_stage = GameState.stage_progress
	_build_ui()
	GameState.resources_changed.connect(_refresh)
	GameState.team_changed.connect(_refresh)
	_refresh()
	_refresh_stage()

func _exit_tree() -> void:
	# 出树断开常驻 autoload 信号，避免旧页面在场景切换后残留回调触达已释放控件。
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)
	if GameState.team_changed.is_connected(_refresh):
		GameState.team_changed.disconnect(_refresh)

## 延迟到帧末再切换场景，避免在按钮 pressed 回调同一帧内拆除场景树，降低宿主时序竞态。
func _goto_scene(path: String) -> void:
	get_tree().call_deferred("change_scene_to_file", path)

# ---------- 布局 ----------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.10, 0.12, 0.20)
	add_child(bg)

	_build_top_bar()
	_build_left_rail()
	_build_right_rail()
	_build_stage_area()
	_build_offline_income()
	_build_start_button()
	_build_notice_bar()
	_build_bottom_nav()
	_build_overlay()
	_build_debug_entry()

# 顶部资源栏：左头像/昵称/等级占位，右货币仙魄
func _build_top_bar() -> void:
	var top := HBoxContainer.new()
	top.position = Vector2(16, 14)
	top.size = Vector2(688, 52)
	top.add_theme_constant_override("separation", 12)
	add_child(top)

	var avatar := Label.new()
	avatar.text = "🧙\nLv.1"
	avatar.custom_minimum_size = Vector2(72, 52)
	avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar.add_theme_font_size_override("font_size", 16)
	top.add_child(avatar)

	var name_lbl := Label.new()
	name_lbl.text = "仙主"
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 20)
	top.add_child(name_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	_coin_label = _make_resource(top)
	_jade_label = _make_resource(top)
	_stamina_label = _make_resource(top)

func _make_resource(parent: HBoxContainer) -> Label:
	var lab := Label.new()
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", 18)
	parent.add_child(lab)
	return lab

# 左竖栏：特权 / 特惠 / 悬赏 / 冲刺（二期占位，灰显不可点）
func _build_left_rail() -> void:
	var rail := VBoxContainer.new()
	rail.position = Vector2(12, 110)
	rail.size = Vector2(84, 420)
	rail.add_theme_constant_override("separation", 14)
	add_child(rail)

	_make_side_button("👑", "特权", rail, false)
	_make_side_button("🎁", "特惠", rail, false)
	_make_side_button("📜", "悬赏", rail, false)
	_make_side_button("🏆", "冲刺", rail, false)

	var fold := Button.new()
	fold.text = "▲"
	fold.custom_minimum_size = Vector2(72, 48)
	fold.add_theme_font_size_override("font_size", 18)
	fold.pressed.connect(func(): rail.visible = not rail.visible)
	rail.add_child(fold)

# 右竖栏：任务 / 福利 / 妖鉴(可点) / 好友 / 邮件 / 客服（其余二期占位灰显）
func _build_right_rail() -> void:
	var rail := VBoxContainer.new()
	rail.position = Vector2(624, 110)
	rail.size = Vector2(84, 420)
	rail.add_theme_constant_override("separation", 14)
	add_child(rail)

	_make_side_button("📋", "任务", rail, false)
	_make_side_button("🎀", "福利", rail, false)
	_make_side_button("📖", "妖鉴", rail, true, _on_open_codex)
	_make_side_button("👥", "好友", rail, false)
	_make_side_button("✉️", "邮件", rail, false)
	_make_side_button("💬", "客服", rail, false)

func _make_side_button(emoji: String, text: String, parent: VBoxContainer, enabled: bool, callback: Callable = Callable()) -> Button:
	var btn := Button.new()
	btn.text = "%s\n%s" % [emoji, text]
	btn.custom_minimum_size = Vector2(76, 64)
	btn.add_theme_font_size_override("font_size", 15)
	btn.disabled = not enabled
	if not enabled:
		btn.modulate = Color(0.55, 0.55, 0.55)
	if enabled and callback.is_valid():
		btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

# 中央关卡舞台：怪物形象 + 关卡名切换 + 队伍 + 战力 + 星级宝箱占位
func _build_stage_area() -> void:
	_enemy_label = Label.new()
	_enemy_label.position = Vector2(110, 150)
	_enemy_label.size = Vector2(500, 150)
	_enemy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_enemy_label.add_theme_font_size_override("font_size", 80)
	add_child(_enemy_label)

	var stage_row := HBoxContainer.new()
	stage_row.position = Vector2(110, 320)
	stage_row.size = Vector2(500, 44)
	stage_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stage_row.add_theme_constant_override("separation", 16)
	add_child(stage_row)

	var left_btn := Button.new()
	left_btn.text = "◀"
	left_btn.custom_minimum_size = Vector2(56, 44)
	left_btn.add_theme_font_size_override("font_size", 22)
	left_btn.pressed.connect(_on_stage_delta.bind(-1))
	stage_row.add_child(left_btn)

	_stage_label = Label.new()
	_stage_label.custom_minimum_size = Vector2(320, 44)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_label.add_theme_font_size_override("font_size", 24)
	stage_row.add_child(_stage_label)

	var right_btn := Button.new()
	right_btn.text = "▶"
	right_btn.custom_minimum_size = Vector2(56, 44)
	right_btn.add_theme_font_size_override("font_size", 22)
	right_btn.pressed.connect(_on_stage_delta.bind(1))
	stage_row.add_child(right_btn)

	# 队伍横排（5 站位）
	_team_box = HBoxContainer.new()
	_team_box.position = Vector2(70, 420)
	_team_box.size = Vector2(580, 130)
	_team_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_team_box.add_theme_constant_override("separation", 14)
	add_child(_team_box)

	_power_label = Label.new()
	_power_label.position = Vector2(0, 560)
	_power_label.size = Vector2(720, 32)
	_power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power_label.add_theme_font_size_override("font_size", 22)
	add_child(_power_label)

	# 星级宝箱预览（二期占位，灰显）
	var chest_row := HBoxContainer.new()
	chest_row.position = Vector2(260, 600)
	chest_row.size = Vector2(200, 56)
	chest_row.alignment = BoxContainer.ALIGNMENT_CENTER
	chest_row.add_theme_constant_override("separation", 14)
	add_child(chest_row)
	for i in 3:
		var chest := Button.new()
		chest.text = "⭐"
		chest.custom_minimum_size = Vector2(56, 56)
		chest.add_theme_font_size_override("font_size", 24)
		chest.disabled = true
		chest.modulate = Color(0.55, 0.55, 0.55)
		chest_row.add_child(chest)

	# 编队入口
	var team_btn := Button.new()
	team_btn.text = "编队"
	team_btn.position = Vector2(300, 670)
	team_btn.size = Vector2(120, 44)
	team_btn.add_theme_font_size_override("font_size", 18)
	team_btn.pressed.connect(_on_open_team)
	add_child(team_btn)

# 左下：离线收益（二期占位，灰显）
func _build_offline_income() -> void:
	var btn := Button.new()
	btn.text = "💤\n睡后收入"
	btn.position = Vector2(16, 900)
	btn.size = Vector2(110, 96)
	btn.add_theme_font_size_override("font_size", 16)
	btn.disabled = true
	btn.modulate = Color(0.55, 0.55, 0.55)
	add_child(btn)

# 开始挑战
func _build_start_button() -> void:
	_start_button = Button.new()
	_start_button.position = Vector2(180, 800)
	_start_button.size = Vector2(360, 96)
	_start_button.add_theme_font_size_override("font_size", 30)
	_start_button.pressed.connect(_on_start)
	add_child(_start_button)

# 公告 / 聊天跑马灯条（首发占位文案，真实滚动二期接）
func _build_notice_bar() -> void:
	var notice := Label.new()
	notice.position = Vector2(16, 1010)
	notice.size = Vector2(688, 40)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 16)
	notice.modulate = Color(0.82, 0.82, 0.82)
	notice.text = "【系统】萌仙镇妖塔 测试版本，玩法与活动持续开放中"
	add_child(notice)

# 底部五导航
func _build_bottom_nav() -> void:
	var nav := HBoxContainer.new()
	nav.position = Vector2(0, 1150)
	nav.size = Vector2(720, 100)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 18)
	add_child(nav)

	for item in NAV_ITEMS:
		var key := String(item[0])
		var emoji := String(item[1])
		var text := String(item[2])
		var btn := Button.new()
		btn.text = "%s\n%s" % [emoji, text]
		btn.custom_minimum_size = Vector2(120, 88)
		btn.add_theme_font_size_override("font_size", 18)
		btn.pressed.connect(_on_nav.bind(key))
		nav.add_child(btn)
		_nav_buttons[key] = btn

# 覆盖层面板容器
func _build_overlay() -> void:
	_overlay = PanelContainer.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.z_index = 20
	_overlay.visible = false
	add_child(_overlay)
	_overlay_host = Control.new()
	_overlay_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(_overlay_host)

## 调试入口：仅调试构建显示，跳转独立调试面板；正式 release 不渲染该按钮。
func _build_debug_entry() -> void:
	if not (DEBUG_ENTRY_ENABLED and OS.is_debug_build()):
		return
	var dbg := Button.new()
	dbg.text = "调试数据"
	dbg.position = Vector2(560, 1060)
	dbg.size = Vector2(140, 56)
	dbg.add_theme_font_size_override("font_size", 18)
	dbg.pressed.connect(func(): _goto_scene(DEBUG_PANEL_SCENE))
	add_child(dbg)

# ---------- 面板 toggle ----------

func _on_nav(key: String) -> void:
	# 商店、萌仙：独立整页场景跳转，不经过嵌入覆盖层
	if key == "shop":
		_goto_scene(SHOP_SCENE)
		return
	if key == "dream":
		_goto_scene(DREAM_SCENE)
		return
	# 仙庭养成是整页场景（内容占满 720×1280），以覆盖层嵌入会被压缩成半屏，改为整页跳转。
	if key == "court":
		_goto_scene(UPGRADE_SCENE)
		return
	if _active == key:
		_hide_panel()
	else:
		_show_panel(key)

func _on_open_team() -> void:
	# 编队入口直达萌仙总览页（独立整页）
	_goto_scene(DREAM_SCENE)

func _on_open_codex() -> void:
	_show_panel("codex")

func _show_panel(key: String) -> void:
	if _active == key:
		_hide_panel()
		return

	var panel: Control = _panel_cache.get(key, null)
	if panel == null or not is_instance_valid(panel):
		panel = _create_panel(key)
		_panel_cache[key] = panel

	# 旧面板立即摘除并释放：queue_free 是延迟释放，若同一缓存实例还挂在宿主下，
	# 直接 add_child 会报 “already has a parent”，而 queue_free 又会把缓存实例一起销毁。
	for c in _overlay_host.get_children():
		if c == panel:
			continue
		_overlay_host.remove_child(c)
		c.queue_free()
	if panel.get_parent() == null:
		_overlay_host.add_child(panel)
	_overlay.visible = true
	_active = key
	_refresh_nav_highlight()

func _hide_panel() -> void:
	_overlay.visible = false
	_active = ""
	_refresh_nav_highlight()

func _create_panel(key: String) -> Control:
	if key == "master":
		return _build_master_panel()
	if key == "guild":
		return _build_guild_panel()

	var path := String(SCENE_PANELS.get(key, ""))
	if path == "":
		return Control.new()
	var inst: Node = load(path).instantiate()
	if inst is Control:
		inst.set_anchors_preset(Control.PRESET_FULL_RECT)
	return inst

func _refresh_nav_highlight() -> void:
	for key in _nav_buttons:
		var btn: Button = _nav_buttons[key]
		btn.modulate = Color(1.0, 0.86, 0.30) if key == _active else Color(1, 1, 1)

# ---------- 占位面板 ----------

## 仙主：主角自身成长页（等级 / 升级方向 / 人物技能，数值二期接）
func _build_master_panel() -> Control:
	var root := Control.new()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	root.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 24
	vbox.offset_top = 24
	vbox.offset_right = -24
	vbox.offset_bottom = -24
	vbox.add_theme_constant_override("separation", 16)
	root.add_child(vbox)

	var title := Label.new()
	title.text = "仙主 · 主角成长"
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)

	var avatar := Label.new()
	avatar.text = "🧙"
	avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar.add_theme_font_size_override("font_size", 72)
	vbox.add_child(avatar)

	var lv := Label.new()
	lv.text = "主角 Lv.1　经验 0/100（占位）"
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_font_size_override("font_size", 20)
	vbox.add_child(lv)

	var dir_title := Label.new()
	dir_title.text = "升级方向（二期开放）"
	dir_title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(dir_title)

	var dir_row := HBoxContainer.new()
	dir_row.add_theme_constant_override("separation", 14)
	vbox.add_child(dir_row)
	for opt in ["强攻", "御守", "辅佑"]:
		var b := Button.new()
		b.text = opt
		b.custom_minimum_size = Vector2(140, 60)
		b.disabled = true
		b.modulate = Color(0.55, 0.55, 0.55)
		dir_row.add_child(b)

	var skill_title := Label.new()
	skill_title.text = "人物技能（升级解锁 / 强化，二期开放）"
	skill_title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(skill_title)

	var skill_row := HBoxContainer.new()
	skill_row.add_theme_constant_override("separation", 14)
	vbox.add_child(skill_row)
	for i in 3:
		var s := Button.new()
		s.text = "技能 %d" % (i + 1)
		s.custom_minimum_size = Vector2(140, 80)
		s.disabled = true
		s.modulate = Color(0.55, 0.55, 0.55)
		skill_row.add_child(s)

	var tip := Label.new()
	tip.text = "主角等级、天赋路线与人物技能数值将在后续版本接入存档。"
	tip.add_theme_font_size_override("font_size", 16)
	tip.modulate = Color(0.7, 0.7, 0.7)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(tip)

	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(_hide_panel)
	vbox.add_child(back)

	return root

## 公会：交流区（公会 / 好友 / 邮件 / 聊天，二期占位）
func _build_guild_panel() -> Control:
	var root := Control.new()
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	root.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 24
	vbox.offset_top = 24
	vbox.offset_right = -24
	vbox.offset_bottom = -24
	vbox.add_theme_constant_override("separation", 16)
	root.add_child(vbox)

	var title := Label.new()
	title.text = "公会 · 交流"
	title.add_theme_font_size_override("font_size", 30)
	vbox.add_child(title)

	for entry in ["公会大厅", "好友列表", "系统邮件", "公会聊天"]:
		var b := Button.new()
		b.text = entry
		b.custom_minimum_size = Vector2(0, 64)
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = true
		b.modulate = Color(0.55, 0.55, 0.55)
		vbox.add_child(b)

	var tip := Label.new()
	tip.text = "公会、好友、邮件与聊天功能将在后续版本开放。"
	tip.add_theme_font_size_override("font_size", 16)
	tip.modulate = Color(0.7, 0.7, 0.7)
	vbox.add_child(tip)

	var back := Button.new()
	back.text = "返回主城"
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(_hide_panel)
	vbox.add_child(back)

	return root

# ---------- 刷新 ----------

func _refresh() -> void:
	_coin_label.text = "🪙 %d" % GameState.coin
	_jade_label.text = "💎 %d" % GameState.jade
	_stamina_label.text = "✨ %d/%d" % [GameState.stamina, GameState.max_stamina]
	_start_button.text = "开始挑战 ✨%d" % STAMINA_COST

	for c in _team_box.get_children():
		c.queue_free()
	for i in GameState.MAX_TEAM_SIZE:
		if i < GameState.team.size():
			var hero_id := GameState.team[i]
			var data := DataRegistry.hero(hero_id)
			var card := Label.new()
			card.custom_minimum_size = Vector2(100, 120)
			card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			card.add_theme_font_size_override("font_size", 30)
			card.text = "%s\n%s" % [String(data.get("emoji", "❓")), String(data.get("name", hero_id))]
			_team_box.add_child(card)
		else:
			var empty := Label.new()
			empty.custom_minimum_size = Vector2(100, 120)
			empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			empty.add_theme_font_size_override("font_size", 30)
			empty.modulate = Color(0.5, 0.5, 0.5)
			empty.text = "＋"
			_team_box.add_child(empty)

	var power := GameState.team_total_power()
	_power_label.text = "⚔ 战力 %d　上阵 %d/%d" % [power.atk, power.count, GameState.MAX_TEAM_SIZE]

func _refresh_stage() -> void:
	var level := DataRegistry.level_by_stage(_cur_stage)
	if level.is_empty() and not DataRegistry.levels().is_empty():
		level = DataRegistry.levels()[0]
	if level.is_empty():
		_stage_label.text = "第 %d 关" % _cur_stage
		_enemy_label.text = "👾"
		return
	_stage_label.text = "第 %d 关 · %s" % [_cur_stage, String(level.get("name", "—"))]
	_enemy_label.text = _stage_enemy_emoji(level)

func _stage_enemy_emoji(level: Dictionary) -> String:
	var boss_id := String(level.get("boss_id", ""))
	if boss_id != "":
		var boss := DataRegistry.enemy(boss_id)
		if not boss.is_empty():
			return String(boss.get("emoji", "👾"))
	var waves: Array = level.get("waves", [])
	if not waves.is_empty():
		var first := DataRegistry.enemy(String(waves[0].get("enemy", "")))
		if not first.is_empty():
			return String(first.get("emoji", "👾"))
	return "👾"

func _on_stage_delta(d: int) -> void:
	# 可选范围：1 .. 当前进度关（已解锁关可回刷；未解锁关不可选）。
	var total := maxi(1, mini(DataRegistry.levels().size(), GameState.stage_progress))
	_cur_stage = clampi(_cur_stage + d, 1, total)
	_refresh_stage()

# ---------- 交互 ----------

func _on_start() -> void:
	# 调试构建体力无限：不校验、不扣仙魄；正式 release 仍按规则校验并扣费。
	if not OS.is_debug_build() and GameState.stamina < STAMINA_COST:
		_show_toast("仙魄不足，需要 %d 点仙魄" % STAMINA_COST)
		return
	if not OS.is_debug_build():
		GameState.spend_resource("stamina", STAMINA_COST)
	# 把界面选中的关卡带给战斗场景；0 占位由战斗回退到进度关。
	GameState.pending_stage = _cur_stage
	_goto_scene(BATTLE_SCENE)

func _show_toast(msg: String) -> void:
	# 二期接统一弹窗提示
	print(msg)
