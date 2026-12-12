extends Control
## 局内三选一构筑面板（Roguelike）。
## 暂停战斗树后弹出，三列竖卡；选一项回调战斗继续；支持整局有限次刷新。

const RARITY_COLOR := {
	1: Color(0.45, 0.65, 0.95),  # 蓝
	2: Color(0.65, 0.50, 0.95),  # 紫
	3: Color(0.95, 0.65, 0.30),  # 橙
	4: Color(0.95, 0.40, 0.35),  # 红
	5: Color(0.95, 0.80, 0.30),  # 金
}

const CLASS_LABEL := {
	"warrior": "战士", "ranger": "射手", "mage": "法师",
	"control": "控场", "support": "辅助",
}

var _on_picked: Callable = Callable()
var _options: Array = []
var _battle: Node = null
var _cards_box: HBoxContainer
var _reroll_btn: Button
var _reroll_count: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## options：候选牌数组；on_picked：选牌回调；battle：战斗场景引用（刷新用）。
func setup(options: Array, on_picked: Callable, battle: Node = null) -> void:
	_options = options
	_on_picked = on_picked
	_battle = battle
	_build_ui()

func _build_ui() -> void:
	# 根节点是 Node2D 时锚点无效，必须显式撑满视口，否则面板只按最小尺寸贴在左上角。
	# 场景里根节点是 full-rect 锚点（左右/上下不相等），此时直接赋值 size 会被引擎在
	# _ready 之后覆写，并刷 "Nodes with non-equal opposite anchors..." 的 WARNING；
	# 所以先把四个锚点归零，再显式设尺寸。
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = 0.0
	offset_top = 0.0
	position = Vector2.ZERO
	size = get_viewport_rect().size
	pivot_offset = size * 0.5

	var mask := ColorRect.new()
	mask.color = Color(0.05, 0.05, 0.15, 0.55)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mask)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 24)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(root)

	var title := Label.new()
	title.text = "请选择"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	root.add_child(title)

	var center := CenterContainer.new()
	root.add_child(center)

	_cards_box = HBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 16)
	center.add_child(_cards_box)

	var rerow := HBoxContainer.new()
	rerow.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(rerow)

	_reroll_btn = Button.new()
	_reroll_btn.custom_minimum_size = Vector2(200, 60)
	_reroll_btn.add_theme_font_size_override("font_size", 22)
	_reroll_btn.pressed.connect(_on_reroll)
	rerow.add_child(_reroll_btn)

	_reroll_count = Label.new()
	_reroll_count.add_theme_font_size_override("font_size", 18)
	rerow.add_child(_reroll_count)

	_rebuild_cards()
	_update_reroll_btn()

func _rebuild_cards() -> void:
	for c in _cards_box.get_children():
		c.queue_free()
	for opt in _options:
		_cards_box.add_child(_build_card(opt))

func _build_card(opt: Dictionary) -> PanelContainer:
	var rarity := int(opt.get("rarity", 1))
	var accent: Color = RARITY_COLOR.get(rarity, Color.GRAY)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(200, 510)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	# 顶部类型胶囊标签。
	var kind_label := Label.new()
	kind_label.text = String(opt.get("kind_label", ""))
	kind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kind_label.add_theme_font_size_override("font_size", 18)
	kind_label.modulate = accent
	vb.add_child(kind_label)

	# 立绘区：有立绘用图，无色块 + emoji 兜底（预留位，后续直接替换）。
	var portrait := String(opt.get("portrait", ""))
	var tex: Texture2D = null
	if portrait != "" and ResourceLoader.exists(portrait):
		tex = load(portrait) as Texture2D
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.custom_minimum_size = Vector2(180, 180)
		vb.add_child(tr)
	else:
		var block := ColorRect.new()
		block.color = accent.darkened(0.35)
		block.custom_minimum_size = Vector2(180, 180)
		# 立绘色块必须放行点击：ColorRect 默认 MOUSE_FILTER_STOP，会吃掉卡片 gui_input，
		# 实跑表现为「点卡片图没反应、点文字才有反应」。
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var em := Label.new()
		em.text = String(opt.get("emoji", "⭐"))
		em.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		em.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		em.set_anchors_preset(Control.PRESET_FULL_RECT)
		em.add_theme_font_size_override("font_size", 52)
		block.add_child(em)
		vb.add_child(block)

	# 名字条：职业 + 名称。
	var cls := String(opt.get("class", ""))
	var cls_text: String = CLASS_LABEL.get(cls, "")
	var name_text := String(opt.get("name", ""))
	var name_label := Label.new()
	name_label.text = ("%s · %s" % [cls_text, name_text]) if cls_text != "" else name_text
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 20)
	vb.add_child(name_label)

	# 词条名（M31）：把「谁的三选一」和「这条叫什么」分开显示，避免只剩通用描述。
	var card_name := String(opt.get("card_name", ""))
	if card_name != "":
		var tier := int(opt.get("tier", 0))
		var cn := Label.new()
		cn.text = card_name + (" Ⅱ" if tier >= 2 else "")
		cn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cn.add_theme_font_size_override("font_size", 21)
		cn.modulate = accent
		vb.add_child(cn)

	# 描述（自动换行）。
	var desc := Label.new()
	desc.text = String(opt.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(180, 110)
	desc.add_theme_font_size_override("font_size", 16)
	vb.add_child(desc)

	panel.gui_input.connect(_on_card_input.bind(opt))
	return panel

func _on_card_input(event: InputEvent, opt: Dictionary) -> void:
	# 真机（抖音小游戏）走 InputEventScreenTouch，桌面/Web 鼠标走 InputEventMouseButton，两条都要接。
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_choose(opt)
	elif event is InputEventScreenTouch and event.pressed:
		_on_choose(opt)

func _update_reroll_btn() -> void:
	var left := 0
	if _battle != null:
		var raw = _battle.get("reroll_left")
		left = int(raw) if raw != null else 0
	_reroll_btn.text = "🔄 刷新"
	_reroll_btn.disabled = left <= 0
	_reroll_count.text = "剩余 %d 次" % left

func _on_reroll() -> void:
	if _battle == null or not _battle.has_method("reroll_options"):
		return
	if not _battle.can_reroll():
		return
	_options = _battle.reroll_options()
	_rebuild_cards()
	_update_reroll_btn()

func _on_choose(card: Dictionary) -> void:
	if _on_picked.is_valid():
		_on_picked.call(card)
	queue_free()
