extends Node
## 英雄详情页自检（无头）：
## A. 数据 —— 25 人普攻 / 技能槽都有名字（被动允许 R1 为空）。
## B. 结构 —— 顶栏等级/名字、3 个技能槽、6 档里程碑、升级按钮、底部皮肤按钮。
## C. 交互 —— 左右切人、升级扣整卡+仙元（先本职业后通用）、满级禁用、材料不足禁用。
## D. 解锁 —— 技能槽 Lv.5 前显示锁定。
## 运行：Godot --headless --path <proj> res://scenes/tests/hero_detail_check.tscn

const DETAIL_SCENE := "res://scenes/hero/hero_detail.tscn"

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	var snapshot: Dictionary = GameState.to_dict()
	_test_data()
	await _test_page()
	GameState.from_dict(snapshot)
	print("[hero_detail] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[hero_detail] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[hero_detail] FAIL ", label, " ", detail)

func _test_data() -> void:
	var missing_normal: Array = []
	var missing_skill: Array = []
	var bad_r1_passive: Array = []
	var missing_r2_passive: Array = []
	for h in DataRegistry.all_heroes():
		var hid := String(h.get("id", ""))
		if String(h.get("normal", {}).get("name", "")) == "":
			missing_normal.append(hid)
		if String(h.get("skill", {}).get("name", "")) == "":
			missing_skill.append(hid)
		var rarity := int(h.get("rarity", 1))
		if rarity == 1 and not (h.get("passive", {}) as Dictionary).is_empty():
			bad_r1_passive.append(hid)
		if rarity > 1 and String(h.get("passive", {}).get("name", "")) == "":
			missing_r2_passive.append(hid)
	_ok(missing_normal.is_empty(), "25 人普攻槽都有名字", str(missing_normal))
	_ok(missing_skill.is_empty(), "25 人技能槽都有名字", str(missing_skill))
	_ok(bad_r1_passive.is_empty(), "R1 不设被动字段", str(bad_r1_passive))
	_ok(missing_r2_passive.is_empty(), "R2+ 被动字段齐全", str(missing_r2_passive))
	_ok(String(DataRegistry.hero("hebo").get("name", "")) == "河伯", "R2 法师位为河伯")
	_ok(int(DataRegistry.hero("shiva").get("rarity", 0)) == 3, "湿婆回到 R3")
	_ok(int(DataRegistry.hero("apollo").get("rarity", 0)) == 4, "阿波罗升到 R4")
	_ok(String(DataRegistry.hero("sunwukong").get("skill", {}).get("name", "")) == "一棒定乾坤", "孙悟空技能名已对齐")
	_ok(String(DataRegistry.hero("lijing").get("normal", {}).get("name", "")) == "玲珑宝塔", "李靖普攻名已对齐")
	_ok(String(DataRegistry.hero("indra").get("normal", {}).get("name", "")) == "怒雷杵掷击", "因陀罗普攻名已对齐")

func _test_page() -> void:
	GameState.hero_levels["bastet"] = 4
	GameState.hero_cards["bastet"] = 5
	GameState.pending_hero_detail = "bastet"

	var packed: PackedScene = load(DETAIL_SCENE)
	var page: Control = packed.instantiate()
	add_child(page)
	# 按工程基准分辨率 720×1280 排版校验。
	page.size = Vector2(720, 1280)
	await get_tree().process_frame
	await get_tree().process_frame

	_ok(page.current_hero_id() == "bastet", "入参英雄 = 巴斯泰特", page.current_hero_id())
	_ok(GameState.pending_hero_detail == "", "入参读取后清空")
	var name_lb: Label = page.get("_name_label")
	_ok(name_lb != null and name_lb.text == "巴斯泰特", "顶栏显示英雄名", name_lb.text if name_lb else "null")
	var lv_lb: Label = page.get("_level_label")
	_ok(lv_lb != null and lv_lb.text == "Lv.4", "顶栏显示等级", lv_lb.text if lv_lb else "null")

	var skill_row: HBoxContainer = page.get("_skill_row")
	_ok(skill_row != null and skill_row.get_child_count() == 3, "三技能槽 = 3", str(skill_row.get_child_count() if skill_row else -1))
	var ms_box: VBoxContainer = page.get("_ms_box")
	_ok(ms_box != null and ms_box.get_child_count() == 6, "里程碑 = 6 档", str(ms_box.get_child_count() if ms_box else -1))
	var ms_blocked := 0
	for row in ms_box.get_children():
		for c in row.get_children():
			if c is Control and (c as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
				ms_blocked += 1
	_ok(ms_blocked == 0, "里程碑行整行可点（无拦截层）", "blocked=%d" % ms_blocked)

	var skin_btn: Button = page.find_child("SkinBtn", true, false)
	_ok(skin_btn != null, "底部有皮肤按钮（占位）")
	var info_btn: Button = page.find_child("InfoBtn", true, false)
	_ok(info_btn != null, "战力条有 i 属性按钮")

	# Lv.4：技能槽应显示 Lv.5 解锁
	var locked_text := _collect_text(skill_row.get_child(2))
	_ok(locked_text.contains("Lv.5 解锁"), "4 级技能槽显示 Lv.5 解锁", locked_text)

	# 属性弹窗：正文必须完整落在面板内，不允许最后一行溢出。
	page._show_attributes()
	await get_tree().process_frame
	await get_tree().process_frame
	var popup_panel: PanelContainer = page.get("_popup_panel")
	var popup_body: Label = page.get("_popup_body")
	var panel_rect := popup_panel.get_global_rect()
	var body_rect := popup_body.get_global_rect()
	print("[hero_detail] popup panel=", panel_rect, " body=", body_rect,
		" lines=", popup_body.get_line_count(), " line_h=", popup_body.get_line_height())
	_ok(body_rect.end.y <= panel_rect.end.y + 0.5, "属性弹窗内容不溢出面板",
		"panel_bottom=%.1f body_bottom=%.1f" % [panel_rect.end.y, body_rect.end.y])

	# 切人
	page.debug_select("hermes")
	await get_tree().process_frame
	_ok(page.current_hero_id() == "hermes" and name_lb.text == "赫尔墨斯", "切人到赫尔墨斯", name_lb.text)

	# 升级：Lv.24 升 25（20-24 档：整卡 120 + 仙元 120，先扣本职业）
	GameState.debug_unlock_all()
	GameState.hero_levels["hermes"] = 24
	GameState.hero_cards["hermes"] = 130
	GameState.class_essence["ranger"] = 100
	GameState.essence = 50
	page.debug_select("hermes")
	await get_tree().process_frame
	var before_lv := GameState.hero_level("hermes")
	var result: Dictionary = page.debug_upgrade()
	_ok(bool(result.get("ok", false)), "升级成功", str(result.get("reason", "")))
	_ok(GameState.hero_level("hermes") == before_lv + 1, "等级 24 → 25", str(GameState.hero_level("hermes")))
	_ok(GameState.hero_cards_of("hermes") == 10, "整卡扣 120（130→10）", str(GameState.hero_cards_of("hermes")))
	_ok(GameState.class_essence_of("ranger") == 0, "本职业仙元先扣（100→0）", str(GameState.class_essence_of("ranger")))
	_ok(GameState.essence == 30, "通用仙元补差 20（50→30）", str(GameState.essence))

	# 满级禁用
	GameState.hero_levels["hermes"] = GameState.hero_level_cap()
	page.debug_select("hermes")
	await get_tree().process_frame
	var up_btn: Button = page.get("_up_btn")
	_ok(up_btn.disabled and up_btn.text.contains("已满级"), "满级按钮禁用", up_btn.text)
	var page_rect := Rect2(Vector2.ZERO, page.size)
	var btn_rect := up_btn.get_global_rect()
	print("[hero_detail] page=", page_rect, " up_btn=", btn_rect)
	_ok(btn_rect.position.x >= -0.5 and btn_rect.end.x <= page_rect.end.x + 0.5,
		"升级按钮横向完整在屏内", "x=%.1f..%.1f 屏宽=%.1f" % [btn_rect.position.x, btn_rect.end.x, page_rect.end.x])
	_ok(btn_rect.end.y <= page_rect.end.y + 0.5,
		"升级按钮纵向完整在屏内", "bottom=%.1f 屏高=%.1f" % [btn_rect.end.y, page_rect.end.y])

	# 材料不足禁用
	GameState.hero_levels["hermes"] = 1
	GameState.hero_cards["hermes"] = 0
	page.debug_select("hermes")
	await get_tree().process_frame
	_ok(up_btn.disabled, "整卡不足按钮禁用")

	page.queue_free()
	await get_tree().process_frame

func _collect_text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + " "
	for child in node.get_children():
		out += _collect_text(child)
	return out
