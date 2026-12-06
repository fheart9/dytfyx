extends RefCounted
## 程序化绘制的国风头像 / 怪物底板（样片先行，不依赖外部 PNG）。
## 配色对齐 GDD 8.2 稀有度五色 + 职业配色；8.4 深靛蓝底、稀有度/鎏金描边、国风圆角。
## 本模块为表现层占位样片：后续批量时可直接复用 build_avatar()，替换为正式立绘。

## rarity 1=蓝 2=紫 3=橙 4=红 5=金（与 heroes.gd RARITY_COLORS 一致）。
const RARITY_COLORS: Array[Color] = [
	Color(0.25, 0.55, 0.95), # 蓝
	Color(0.62, 0.35, 0.95), # 紫
	Color(0.95, 0.60, 0.15), # 橙
	Color(0.90, 0.25, 0.25), # 红
	Color(1.00, 0.84, 0.20), # 金
]

## 职业配色：战士朱红 / 射手青碧 / 法师绛紫 / 控场幽蓝 / 辅助月白。
const CLASS_COLORS: Dictionary = {
	"warrior": Color(0.86, 0.28, 0.22),
	"ranger": Color(0.20, 0.72, 0.62),
	"mage": Color(0.55, 0.30, 0.80),
	"control": Color(0.25, 0.50, 0.86),
	"support": Color(0.92, 0.92, 0.86),
}

## 样片先行：5 职业各 1 名代表英雄 + 2 名 BOSS（对齐 GDD 8.5 样片范围）。
const SAMPLE_HEROES: Dictionary = {
	"sunwukong": true, # 战士 · 孙悟空
	"houyi": true,     # 射手 · 后羿
	"zhurong": true,   # 法师 · 祝融
	"loki": true,      # 控场 · 洛基
	"jiangziya": true, # 辅助 · 姜子牙
}
const SAMPLE_BOSSES: Dictionary = {
	"niu_mowang": true,  # 牛魔王
	"jiutong_chong": true, # 九头虫
}

static func rarity_color(rarity: int) -> Color:
	var idx := clampi(rarity - 1, 0, RARITY_COLORS.size() - 1)
	return RARITY_COLORS[idx]

static func class_color(class_id: String) -> Color:
	return CLASS_COLORS.get(class_id, Color(0.70, 0.70, 0.75))

static func is_sample_hero(hero_id: String) -> bool:
	return SAMPLE_HEROES.has(hero_id)

static func is_sample_boss(enemy_id: String) -> bool:
	return SAMPLE_BOSSES.has(enemy_id)

## 构建国风圆角头像底板：深靛蓝半透底 + 稀有度色描边（BOSS 加粗鎏金）+ 职业色角标，中心保留 emoji。
## size 为底板外尺寸；emoji 居中，职业色以右下角小圆点角标体现。
static func build_avatar(size: Vector2, emoji: String, rarity: int, class_id: String, boss: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = size
	panel.size = size

	var border := rarity_color(rarity)
	if boss:
		border = Color(1.00, 0.84, 0.20) # BOSS 鎏金描边

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.20, 0.92)
	sb.border_color = border
	var bw := 3 if not boss else 5
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)

	var inner := Control.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(inner)

	var lbl := Label.new()
	lbl.text = emoji
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", clampi(int(size.x * 0.52), 20, 48))
	inner.add_child(lbl)

	# 职业色角标（右下角圆点）：程序化样片阶段区分阵营职业的最小表达。
	var badge := Panel.new()
	badge.size = Vector2(10, 10)
	badge.position = Vector2(size.x - 16, size.y - 16)
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = class_color(class_id)
	badge_sb.set_corner_radius_all(5)
	badge.add_theme_stylebox_override("panel", badge_sb)
	inner.add_child(badge)

	return panel
