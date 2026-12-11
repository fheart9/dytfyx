extends Control
## 商城主页面（定版）：顶部资源条 + 纵向滚动分区。
## 首发可买：每日精品本地商品；祈福入口跳转萌仙页；神铸/神藏/礼包/充值/金币商店为灰显占位。
## 货币与存档由 GameState / SaveManager 维护；界面与数值均为虚构占位。

const MAIN_SCENE := "res://scenes/main/main.tscn"
const DREAM_SCENE := "res://scenes/dreamspirit/dreamspirit.tscn"

## 每日精品免费刷新周期（秒，12 小时）；倒计时与金币刷新二期接逻辑
const DAILY_REFRESH_SECONDS := 12 * 60 * 60
const REFRESH_COIN_COST := 500

const CURRENCY_META := {
	"coin": { "emoji": "🪙", "name": "金币" },
	"jade": { "emoji": "💎", "name": "仙玉" },
	"stamina": { "emoji": "✨", "name": "仙魄" },
	"ticket": { "emoji": "🎫", "name": "召将券" },
	"essence": { "emoji": "🌀", "name": "仙元" },
	"ore": { "emoji": "🪨", "name": "陨铁" },
}

var _resource_label: Label
var _tip_label: Label
var _daily_grid: GridContainer
var _scroll: ScrollContainer
var _ad_stamina_btn: Button
var _ad_busy: bool = false

## 广告补给奖励（占位口径，对齐 GDD 9.2：补充仙魄 +1）。
const AD_STAMINA_REWARD := 1

func _ready() -> void:
	# 整页 change_scene 后，FULL_RECT 锚点首帧不传播（根 size 停在 0,0），滚动区被压塌。
	# 改用左上角等对锚点(TOP_LEFT)，由代码手动铺满视口；等对锚点下手动 size 不触发“非等对锚点”警告。
	self.set_anchors_preset(Control.PRESET_TOP_LEFT)
	self.position = Vector2.ZERO
	self.size = get_viewport().get_visible_rect().size
	_build_layout()
	GameState.resources_changed.connect(_refresh)
	_refresh()

func _exit_tree() -> void:
	if GameState.resources_changed.is_connected(_refresh):
		GameState.resources_changed.disconnect(_refresh)

# ---------- 布局 ----------

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.10, 0.12, 0.20)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 12)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	add_child(root)

	# 顶部栏：标题 + 资源条 + 返回
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "商城"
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

	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 16)
	_tip_label.modulate = Color(1.0, 0.85, 0.4)
	root.add_child(_tip_label)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	_scroll.add_child(list)

	# 头图横幅占位
	var banner := PanelContainer.new()
	list.add_child(banner)
	var banner_v := VBoxContainer.new()
	banner_v.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.add_child(banner_v)
	var banner_emoji := Label.new()
	banner_emoji.text = "🏪"
	banner_emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_emoji.add_theme_font_size_override("font_size", 56)
	banner_v.add_child(banner_emoji)
	var banner_txt := Label.new()
	banner_txt.text = "萌仙镇妖塔 · 商城"
	banner_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_txt.add_theme_font_size_override("font_size", 20)
	banner_v.add_child(banner_txt)

	# 区块 1：仙灵祈福（入口跳转萌仙页）
	_build_blessing(list)

	# 占位区块：灵宝神铸 / 上古神藏 / 章节礼包 / 仙玉充值 / 金币商店
	for section in DataRegistry.items().get("placeholder_sections", []):
		_build_placeholder_section(list, section)

	# 区块：每日精品（首发唯一可买区）
	_build_daily_section(list)

	# 区块：免费广告补给（当前仅接入「补充仙魄」Mock 激励广告）
	_build_ad_section(list)

# ---------- 各区块 ----------

func _section_title(parent: VBoxContainer, text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 22)
	parent.add_child(lbl)
	return lbl

func _build_blessing(list: VBoxContainer) -> void:
	var blessing: Dictionary = DataRegistry.items().get("blessing", {})
	_section_title(list, String(blessing.get("title", "仙灵祈福")))

	var card := PanelContainer.new()
	list.add_child(card)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var desc := Label.new()
	desc.text = String(blessing.get("desc", "祈福召唤萌仙护卫"))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 16)
	desc.modulate = Color(0.82, 0.82, 0.82)
	vbox.add_child(desc)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 16)
	vbox.add_child(btns)

	var once := Button.new()
	once.text = "祈福 1 次"
	once.custom_minimum_size = Vector2(160, 60)
	once.add_theme_font_size_override("font_size", 20)
	once.pressed.connect(_goto_dream)
	btns.add_child(once)

	var ten := Button.new()
	ten.text = "祈福 10 次"
	ten.custom_minimum_size = Vector2(160, 60)
	ten.add_theme_font_size_override("font_size", 20)
	ten.pressed.connect(_goto_dream)
	btns.add_child(ten)

func _build_placeholder_section(list: VBoxContainer, section: Dictionary) -> void:
	_section_title(list, String(section.get("title", "")))

	var card := PanelContainer.new()
	card.modulate = Color(0.6, 0.6, 0.6)
	list.add_child(card)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(hbox)

	var emoji := Label.new()
	emoji.text = "🔒"
	emoji.add_theme_font_size_override("font_size", 32)
	hbox.add_child(emoji)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	hbox.add_child(mid)

	var name_lbl := Label.new()
	name_lbl.text = String(section.get("title", ""))
	name_lbl.add_theme_font_size_override("font_size", 20)
	mid.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(section.get("desc", ""))
	desc_lbl.add_theme_font_size_override("font_size", 15)
	desc_lbl.modulate = Color(0.75, 0.75, 0.75)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(desc_lbl)

	var soon := Label.new()
	soon.text = "敬请期待"
	soon.add_theme_font_size_override("font_size", 16)
	soon.modulate = Color(0.6, 0.6, 0.6)
	hbox.add_child(soon)

func _build_daily_section(list: VBoxContainer) -> void:
	_section_title(list, "每日精品")

	# 刷新行：免费倒计时占位 + 金币刷新占位
	var refresh_row := HBoxContainer.new()
	refresh_row.add_theme_constant_override("separation", 12)
	list.add_child(refresh_row)

	var free_lbl := Label.new()
	free_lbl.text = "免费刷新：12:00:00（占位）"
	free_lbl.add_theme_font_size_override("font_size", 16)
	free_lbl.modulate = Color(0.75, 0.9, 0.6)
	refresh_row.add_child(free_lbl)

	var refresh_spacer := Control.new()
	refresh_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_row.add_child(refresh_spacer)

	var refresh_btn := Button.new()
	refresh_btn.text = "🪙%d 刷新" % REFRESH_COIN_COST
	refresh_btn.add_theme_font_size_override("font_size", 16)
	refresh_btn.disabled = true
	refresh_btn.modulate = Color(0.6, 0.6, 0.6)
	refresh_row.add_child(refresh_btn)

	_daily_grid = GridContainer.new()
	_daily_grid.columns = 3
	_daily_grid.add_theme_constant_override("h_separation", 12)
	_daily_grid.add_theme_constant_override("v_separation", 12)
	_daily_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(_daily_grid)

func _build_ad_section(list: VBoxContainer) -> void:
	_section_title(list, "免费补给")

	# 读取广告位配置（items.json ad_offers 中 ad_stamina），缺失时回退默认文案。
	var ad_name := "补充仙魄"
	var ad_desc := "看广告恢复 1 点仙魄"
	for offer in DataRegistry.items().get("ad_offers", []):
		if String(offer.get("id", "")) == "ad_stamina":
			ad_name = String(offer.get("name", ad_name))
			ad_desc = String(offer.get("desc", ad_desc))
			break

	var card := PanelContainer.new()
	list.add_child(card)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(hbox)

	var emoji := Label.new()
	emoji.text = "📺"
	emoji.add_theme_font_size_override("font_size", 32)
	hbox.add_child(emoji)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	hbox.add_child(mid)

	var name_lbl := Label.new()
	name_lbl.text = ad_name
	name_lbl.add_theme_font_size_override("font_size", 20)
	mid.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = ad_desc
	desc_lbl.add_theme_font_size_override("font_size", 15)
	desc_lbl.modulate = Color(0.75, 0.75, 0.75)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(desc_lbl)

	_ad_stamina_btn = Button.new()
	_ad_stamina_btn.custom_minimum_size = Vector2(150, 56)
	_ad_stamina_btn.add_theme_font_size_override("font_size", 18)
	_ad_stamina_btn.pressed.connect(_on_ad_stamina)
	hbox.add_child(_ad_stamina_btn)

# ---------- 广告补给 ----------

func _on_ad_stamina() -> void:
	if _ad_busy:
		return
	if GameState.stamina >= GameState.max_stamina:
		_tip_label.text = "仙魄已满，无需补充"
		return
	_ad_busy = true
	_refresh_ad_button()
	# 当前 AdManager 为本地 Mock（_ads_enabled=false），看完即发奖；阶段 D 接真实激励视频位。
	AdManager.show_rewarded_ad("stamina", _on_ad_stamina_result)

func _on_ad_stamina_result(granted: bool) -> void:
	_ad_busy = false
	if granted:
		GameState.add_resource("stamina", AD_STAMINA_REWARD)
		SaveManager.save_game()
		_tip_label.text = "已恢复 %d 点仙魄" % AD_STAMINA_REWARD
	else:
		_tip_label.text = "未看完广告，未获得奖励"
	_refresh()

func _refresh_ad_button() -> void:
	if not is_instance_valid(_ad_stamina_btn):
		return
	var full := GameState.stamina >= GameState.max_stamina
	_ad_stamina_btn.disabled = _ad_busy or full
	_ad_stamina_btn.text = "📺 看广告 · ✨+%d" % AD_STAMINA_REWARD

# ---------- 商品 ----------

func _refresh() -> void:
	if is_instance_valid(_resource_label):
		_resource_label.text = "🪙%d  💎%d  ✨%d" % [GameState.coin, GameState.jade, GameState.stamina]
	_rebuild_daily()
	_refresh_ad_button()

func _rebuild_daily() -> void:
	if not is_instance_valid(_daily_grid):
		return
	for child in _daily_grid.get_children():
		child.queue_free()

	for item in DataRegistry.items().get("daily_goods", []):
		_daily_grid.add_child(_make_goods_card(item))

func _make_goods_card(item: Dictionary) -> PanelContainer:
	var currency := String(item.get("currency", "coin"))
	var price := int(item.get("price", 0))
	var meta: Dictionary = CURRENCY_META.get(currency, CURRENCY_META["coin"])

	var card := PanelContainer.new()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var emoji := Label.new()
	emoji.text = String(item.get("emoji", "🎁"))
	emoji.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji.add_theme_font_size_override("font_size", 32)
	vbox.add_child(emoji)

	var name_lbl := Label.new()
	name_lbl.text = String(item.get("name", ""))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	vbox.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(item.get("desc", ""))
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.modulate = Color(0.75, 0.75, 0.75)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc_lbl)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 48)
	btn.text = "%s %d" % [String(meta.get("emoji", "")), price]
	btn.add_theme_font_size_override("font_size", 17)
	btn.pressed.connect(_on_buy.bind(item))
	vbox.add_child(btn)

	return card

# ---------- 交互 ----------

func _goto_dream() -> void:
	get_tree().call_deferred("change_scene_to_file", DREAM_SCENE)

func _goto_main() -> void:
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

func _on_buy(item: Dictionary) -> void:
	var currency := String(item.get("currency", "coin"))
	var price := int(item.get("price", 0))
	var amount: Dictionary = item.get("amount", {})
	var meta: Dictionary = CURRENCY_META.get(currency, CURRENCY_META["coin"])

	if not GameState.spend_resource(currency, price):
		_tip_label.text = "货币不足：需要 %s %d" % [String(meta.get("name", currency)), price]
		return

	for res_id in amount:
		GameState.add_resource(String(res_id), int(amount[res_id]))

	_tip_label.text = "购买成功：%s" % String(item.get("name", ""))
	SaveManager.save_game()
	_refresh()
