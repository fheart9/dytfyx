extends RefCounted
## 程序化绘制的国风头像 / 怪物底板（不依赖外部 PNG）。
## 配色对齐 GDD 8.2 稀有度五色 + 职业配色；8.4 深靛蓝底、稀有度/鎏金描边、国风圆角。
## 本模块为表现层占位：后续批量时可直接复用 build_*()，替换为正式立绘。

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

## 怪物分级描边：普通暗红 / 精英紫 / BOSS 鎏金。
const ENEMY_NORMAL_BORDER: Color = Color(0.70, 0.32, 0.32)
const ENEMY_ELITE_BORDER: Color = Color(0.62, 0.35, 0.95)
const ENEMY_BOSS_BORDER: Color = Color(1.00, 0.84, 0.20)

## 普攻/技能流派投射物配色（扁平国风符光，半透明叠加）。
const PROJECTILE_COLORS: Dictionary = {
	"crit": Color(1.00, 0.95, 0.60),   # 暴击金白
	"burn": Color(1.00, 0.45, 0.15),   # 灼烧红橙
	"slow": Color(0.45, 0.80, 1.00),   # 减速冰蓝
	"chain": Color(0.70, 0.50, 1.00),  # 连锁紫电
	"pierce": Color(0.30, 0.90, 0.80),  # 穿透青碧
	"explode": Color(1.00, 0.55, 0.20), # 爆炸橙红
	"multishot": Color(1.00, 0.85, 0.35), # 连击暖黄
	"control": Color(0.40, 0.60, 1.00),# 控制幽蓝
	"shield": Color(0.92, 0.92, 0.86),  # 护塔月白
	"aura_atk": Color(1.00, 0.84, 0.20),# 增益金白
	"aura_speed": Color(0.45, 0.80, 1.00),
}
const PROJECTILE_DEFAULT: Color = Color(1.00, 0.90, 0.30)

static func rarity_color(rarity: int) -> Color:
	var idx := clampi(rarity - 1, 0, RARITY_COLORS.size() - 1)
	return RARITY_COLORS[idx]

static func class_color(class_id: String) -> Color:
	return CLASS_COLORS.get(class_id, Color(0.70, 0.70, 0.75))

## 投射物配色：优先普攻流派 style_tag，其次技能机制 type，缺省暖黄。
static func projectile_color(style_tag: String, eff_type: String = "") -> Color:
	if PROJECTILE_COLORS.has(style_tag):
		return PROJECTILE_COLORS[style_tag]
	if PROJECTILE_COLORS.has(eff_type):
		return PROJECTILE_COLORS[eff_type]
	return PROJECTILE_DEFAULT

## 英雄底板：品级色暗底 + 稀有度色描边 + 职业色右下角标，中心优先立绘、无立绘回退 emoji。
static func build_hero_avatar(data: Dictionary, size: Vector2) -> PanelContainer:
	var rarity: int = int(data.get("rarity", 1))
	var class_id: String = String(data.get("class", ""))
	var emoji: String = String(data.get("emoji", "⭐"))
	var portrait: String = String(data.get("portrait", ""))
	var rarity_col := rarity_color(rarity)
	return _make_panel(size, emoji, rarity_col, 3, 12, class_color(class_id), true, portrait, rarity_col.darkened(0.55))

## 怪物底板：按普通/精英/BOSS 分级描边与圆角，中心 emoji；无职业角标。
static func build_enemy_avatar(data: Dictionary, size: Vector2) -> PanelContainer:
	var boss: bool = bool(data.get("boss", false))
	var elite: bool = bool(data.get("elite", false))
	var emoji: String = String(data.get("emoji", "👾"))
	var border: Color = ENEMY_NORMAL_BORDER
	var bw := 2
	var corner := 10
	if boss:
		border = ENEMY_BOSS_BORDER
		bw = 5
		corner = 14
	elif elite:
		border = ENEMY_ELITE_BORDER
		bw = 3
		corner = 12
	return _make_panel(size, emoji, border, bw, corner, Color.TRANSPARENT, false)

## 内部统一底板构造。badge_color 为右下角职业色圆点；badge_visible=false 时不画角标。
## portrait_path 非空且资源存在时中心显示立绘，否则回退 emoji。
static func _make_panel(
	size: Vector2, emoji: String, border: Color, border_w: int,
	corner: int, badge_color: Color, badge_visible: bool, portrait_path: String = "",
	bg_color: Color = Color(0.10, 0.12, 0.20, 0.92)
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = size
	panel.size = size

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(corner)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)

	var inner := Control.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(inner)

	var tex: Texture2D = null
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		tex = load(portrait_path) as Texture2D

	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = 5 # STRETCH_MODE_KEEP_ASPECT_CENTERED
		inner.add_child(tr)
	else:
		var lbl := Label.new()
		lbl.text = emoji
		lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", clampi(int(size.x * 0.52), 20, 48))
		inner.add_child(lbl)

	if badge_visible:
		var badge := Panel.new()
		badge.size = Vector2(10, 10)
		badge.position = Vector2(size.x - 16, size.y - 16)
		var badge_sb := StyleBoxFlat.new()
		badge_sb.bg_color = badge_color
		badge_sb.set_corner_radius_all(5)
		badge.add_theme_stylebox_override("panel", badge_sb)
		inner.add_child(badge)

	return panel

# ---------- 兼容旧接口（样片先行阶段保留，战斗层已改走通用接口） ----------

const SAMPLE_HEROES: Dictionary = {
	"sunwukong": true, "houyi": true, "zhurong": true, "loki": true, "jiangziya": true,
}
const SAMPLE_BOSSES: Dictionary = { "niu_mowang": true, "jiutong_chong": true }

static func is_sample_hero(hero_id: String) -> bool:
	return SAMPLE_HEROES.has(hero_id)

static func is_sample_boss(enemy_id: String) -> bool:
	return SAMPLE_BOSSES.has(enemy_id)

static func build_avatar(size: Vector2, emoji: String, rarity: int, class_id: String, boss: bool = false) -> PanelContainer:
	var border: Color = rarity_color(rarity)
	var bw := 3
	if boss:
		border = ENEMY_BOSS_BORDER
		bw = 5
	return _make_panel(size, emoji, border, bw, 12, class_color(class_id), not boss)
