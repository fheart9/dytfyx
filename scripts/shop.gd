extends Control
## 商店界面：资源补给购买（本地货币结算）；广告补给与内购礼包为占位，需平台资质后再接。
## 货币与存档由 GameState / SaveManager 维护。

const MAIN_SCENE := "res://scenes/main/main.tscn"

const CURRENCY_META := {
	"coin": { "emoji": "🪙", "name": "金币" },
	"jade": { "emoji": "💎", "name": "仙玉" },
	"essence": { "emoji": "✨", "name": "仙魄" },
	"ore": { "emoji": "🪨", "name": "陨铁" },
	"stamina": { "emoji": "⚡", "name": "体力" },
	"ticket": { "emoji": "🎫", "name": "召将券" },
}

var _list_box: VBoxContainer
var _resource_label: Label
var _tip_label: Label

func _ready() -> void:
	_build_layout()
	GameState.resources_changed.connect(_refresh)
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
	title.text = "商店"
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

	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 18)
	_tip_label.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_list_box)

func _refresh() -> void:
	if is_instance_valid(_resource_label):
		_resource_label.text = "🪙%d  💎%d  🎫%d" % [GameState.coin, GameState.jade, GameState.ticket]
	_rebuild_goods()

func _rebuild_goods() -> void:
	for child in _list_box.get_children():
		child.queue_free()

	var goods: Array = DataRegistry.items().get("shop_goods", [])
	for item in goods:
		_list_box.add_child(_make_goods_card(item))

	# 广告补给 / 内购礼包占位（不开放购买）
	var ad_offers: Array = DataRegistry.items().get("ad_offers", [])
	if not ad_offers.is_empty():
		var section := Label.new()
		section.text = "—— 广告补给（看广告领取，待接入广告组件）——"
		section.add_theme_font_size_override("font_size", 16)
		section.modulate = Color(0.7, 0.7, 0.7)
		_list_box.add_child(section)
		for offer in ad_offers:
			_list_box.add_child(_make_placeholder_card(offer))

	var pkgs: Array = DataRegistry.items().get("payment_reserved", [])
	if not pkgs.is_empty():
		var section2 := Label.new()
		section2.text = "—— 礼包（内购，需主体认证与支付资质后开放）——"
		section2.add_theme_font_size_override("font_size", 16)
		section2.modulate = Color(0.7, 0.7, 0.7)
		_list_box.add_child(section2)
		for pkg in pkgs:
			_list_box.add_child(_make_placeholder_card(pkg))

func _make_goods_card(item: Dictionary) -> PanelContainer:
	var currency := String(item.get("currency", "coin"))
	var price := int(item.get("price", 0))
	var meta: Dictionary = CURRENCY_META.get(currency, CURRENCY_META["coin"])

	var card := PanelContainer.new()
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(hbox)

	var emoji := Label.new()
	emoji.text = String(item.get("emoji", "🎁"))
	emoji.add_theme_font_size_override("font_size", 36)
	hbox.add_child(emoji)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	hbox.add_child(mid)

	var name_lbl := Label.new()
	name_lbl.text = String(item.get("name", ""))
	name_lbl.add_theme_font_size_override("font_size", 20)
	mid.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(item.get("desc", ""))
	desc_lbl.add_theme_font_size_override("font_size", 15)
	desc_lbl.modulate = Color(0.78, 0.78, 0.78)
	mid.add_child(desc_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(150, 56)
	btn.text = "%s %d" % [String(meta.get("emoji", "")), price]
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(_on_buy.bind(item))
	hbox.add_child(btn)

	return card

func _make_placeholder_card(item: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.modulate = Color(0.6, 0.6, 0.6)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(hbox)

	var emoji := Label.new()
	emoji.text = String(item.get("emoji", "🎁"))
	emoji.add_theme_font_size_override("font_size", 30)
	hbox.add_child(emoji)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(mid)

	var name_lbl := Label.new()
	name_lbl.text = String(item.get("name", ""))
	name_lbl.add_theme_font_size_override("font_size", 18)
	mid.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(item.get("desc", ""))
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.modulate = Color(0.7, 0.7, 0.7)
	mid.add_child(desc_lbl)

	var soon := Label.new()
	soon.text = "敬请期待"
	soon.add_theme_font_size_override("font_size", 16)
	soon.modulate = Color(0.6, 0.6, 0.6)
	hbox.add_child(soon)

	return card

func _on_buy(item: Dictionary) -> void:
	var currency := String(item.get("currency", "coin"))
	var price := int(item.get("price", 0))
	var amount: Dictionary = item.get("amount", {})

	if not GameState.spend_resource(currency, price):
		_tip_label.text = "货币不足：需要 %s %d" % [String(CURRENCY_META.get(currency, {}).get("name", currency)), price]
		return

	for res_id in amount:
		GameState.add_resource(String(res_id), int(amount[res_id]))

	_tip_label.text = "购买成功：%s" % String(item.get("name", ""))
	SaveManager.save_game()
	_refresh()
