extends Control
## 战斗场景（第一批）：波次出怪、5 炮台自动普攻、普攻灵力格、局内三选一英雄成长、技能独立冷却释放。
## 数值均为虚构占位初值，后续统一调平衡；英雄不承伤。

signal battle_finished(victory: bool, rewards: Dictionary)

const VIEW_W := 720.0
const VIEW_H := 1280.0
const MAX_TURRETS: int = 5
const TURRET_Y := 1180.0

## 阵型：前排 2（战士 / 控场）、后排 3（辅助 / 射手 / 法师）。
## 默认前排承伤优先级：只要前排还有存活英雄，怪物不会越过前排去打后排。
const FRONT_ROW_CAP: int = 2
const BACK_ROW_CAP: int = 3
const FRONT_ROW_Y := 1090.0
const BACK_ROW_Y := 1210.0
const FRONT_CLASSES: Array[String] = ["warrior", "control"]
const CLASS_PRIORITY := {
	"warrior": 0, "control": 1, "support": 2, "ranger": 3, "mage": 4,
}

## 普攻灵力：每名英雄独立按“格”计数，一次普攻消耗 1 格；
## 打空后停火，读各自 energy.cooldown（当前统一 6 秒）回满再继续。
const ENERGY_CELLS_BY_CLASS := {
	"warrior": 2, "support": 4, "control": 6, "mage": 10, "ranger": 20,
}
const ENERGY_COST_DEFAULT: int = 1
const ENERGY_RELOAD_DEFAULT: float = 6.0

const AvatarArt = preload("res://scripts/ui/avatar_art.gd")
const HeroRig = preload("res://scripts/ui/hero_rig.gd")
const EnergyCellBar = preload("res://scripts/ui/energy_cell_bar.gd")
## 序列帧战斗小人（悟空 7 帧普攻序列图，6fps）；优先于拆件小人使用。
const WkFramesRig = preload("res://scripts/ui/wk_frames_rig.gd")
## 已接入序列帧小人的英雄。
const FRAME_HEROES: Array[String] = ["sunwukong"]
## 已接入 GDD 8.7 剪纸拆件战斗小人的英雄；其余英雄仍走程序化底板。
const RIG_HEROES: Array[String] = ["sunwukong"]

const STYLE_LABEL := {
	"crit": "暴击流", "atk_speed": "迅疾流", "burn": "灼烧流", "control": "控场流",
	"explode": "崩裂流", "pierce": "穿甲流", "slow": "寒霜流", "shield": "护佑流",
	"multishot": "连击流", "aura_atk": "战阵流", "chain": "雷霆流", "burst": "狂战流",
	"deferred": "预留"
}

const STYLE_DESC := {
	"crit": "暴击率与暴伤提升",
	"atk_speed": "出手速度提升",
	"burn": "灼烧伤害与时长提升",
	"control": "停顿概率与时长提升",
	"explode": "爆炸范围与溅射提升",
	"pierce": "穿透与命中伤害提升",
	"slow": "减速比例与时长提升",
	"shield": "护塔护盾上限提升",
	"multishot": "分身副弹伤害提升",
	"aura_atk": "本人攻击提升",
	"chain": "连锁跳跃与衰减提升",
	"burst": "爆发攻击提升",
	"deferred": "预留方向"
}

var level: Dictionary = {}
var enemies: Array = []
var projectiles: Array = []
var floats: Array = []
var spawn_queue: Array = []
var turrets: Array = []

## 5 人血量制（v5）：战斗判负只看 5 名上阵英雄是否全灭，不再有塔血量。
## wall_hp / wall_max / wall_shield 保留为「全队聚合视图」——存活英雄当前血量之和、全队血量上限之和、护盾和，
## 供 HUD 与无头探针（stress_runner / mob200_check 等）沿用旧字段读数，语义已从「塔血」变为「全队血量」。
var wall_hp: int = 100
var wall_max: int = 100
var wall_shield: int = 0

## 怪物压到炮台前的停止线：到这里就不再前进，转为持续攻击最近的存活英雄。
const ENEMY_STOP_Y := TURRET_Y - 130.0
var gold: int = 0
## 本局累计统计：总伤害、击杀数（玩家击杀）。
var total_damage: float = 0.0
var kills: int = 0
var _total_mobs: int = 0
var _battle_time: float = 0.0
## 仅调试构建：自动选牌、定时弹/关统计面板、延长飘字停留，便于自动化复验；正式包不生效。
var _debug: bool = OS.is_debug_build()

## 局内能量条：击杀怪物掉能量汇入；每升 1 级弹一次三选一。等级上限读 balance.json（缺省回退 20）。
const ENERGY_LEVEL_CAP: int = 20
var _energy_level_cap: int = ENERGY_LEVEL_CAP
var energy_level: int = 0
var energy_exp: float = 0.0
var energy_per_kill: float = 1.0
## 三选一弹出次数与各次弹出时的击杀数（供调参与自检复盘）。
var choice_count: int = 0
var choice_at_kills: Array[int] = []
## 当前关卡段缩放倍率（血量 / 攻击），来自 balance.json 段缩放表。
var _stage_hp_mult: float = 1.0
var _stage_atk_mult: float = 1.0
## 本关 hp_scale（levels.json）：直接作为单只小怪血量倍率，用来控制「普攻几发打死一只」。
## 与金币脱钩——金币另用 gold_scale（默认回退 hp_scale），避免 200 只刷钱膨胀。
var _level_hp_mult: float = 1.0
## 本关金币倍率（levels.json gold_scale），缺省回退 hp_scale。
var _level_gold_mult: float = 1.0
## 金币累加器：单只金币已带小数（coin × gold_scale），累计后再向下取整，避免 200 只都取整成 0。
var _gold_acc: float = 0.0
## 战斗节奏全局倍率（balance.json combat）：怪物移速 / 血量、英雄血量 / 攻速、单关出怪窗口。
## 这些倍率只影响战斗，不改写 heroes.json / enemies.json 的基准表，便于后续继续调参。
var _mob_speed_mult: float = 1.0
var _mob_hp_mult: float = 1.0
var _hero_interval_mult: float = 1.0
var _stage_spawn_seconds: float = 0.0
var _boss_spawn_seconds: float = 0.0
## 本局累计的普攻/子弹命中次数（不含持续伤害），用于自检「平均几发打死一只」。
var stat_hits: int = 0
## 本局实际挑战的关卡号（来自界面选关，缺省回退进度关）。
var _run_stage: int = 1
## 整局共享的三选一刷新次数（开局 2 次）。
const REROLL_TOTAL: int = 2
var reroll_left: int = REROLL_TOTAL
## 面板已弹出时暂存的额外触发（精英/BOSS 死亡），恢复战斗后再弹。
var _extra_choice_pending: bool = false

## 队伍级常驻光环（由 aura 类技能解锁后累加，与普攻能量无关）。
var _team_atk_mult: float = 0.0
var _team_speed_mult: float = 0.0
## 限时全队增益（雅典娜战阵等）：到点自动失效，与永久牌面加成分开记账。
var _team_buff_atk: float = 0.0
var _team_buff_until: float = 0.0

## 倍速：1.0 常规 / 2.0 双倍，作用于出怪、移动、子弹、冷却与计时。
var speed_mult: float = 1.0
## 表现层开关（暂停面板切换）。
var show_floats: bool = true
## 压测静默钩子：无头批量压测时跳过纯表现 Tween / 临时节点，不影响数值与结算；默认 false。
var perf_silent: bool = false
## 自动化复验探针：仅无头压测 / 诊断脚本显式开启。开启后三选一自动选首张、并注册定时复验钩子（自动弹/关统计、自动切倍速、自动开暂停）；普通局默认关闭，绝不自动弹窗或切倍速。
var auto_replay: bool = false

var _spawn_timer: float = 0.0
var _running: bool = true
## 镜头微震占用标记：避免技能帧连续触发时叠加位移把战场推歪。
var _shake_busy: bool = false

@onready var world: Node2D = $World
@onready var hud: Control = $Hud

var _wall_bar: ColorRect
var _wall_label: Label
var _wave_label: Label
var _time_label: Label
var _gold_label: Label
var _energy_label: Label
var _energy_bar: ColorRect
var _speed_btn: Button
var _stats_panel: Control = null
var _pause_panel: Control = null
var _exit_dlg: Control = null

func _ready() -> void:
	_build_background()
	_setup_level()
	_build_hud()
	_build_spawn_queue()
	if auto_replay:
		print("[auto-replay] hooks armed, is_debug_build=", OS.is_debug_build())
		get_tree().create_timer(1.0).timeout.connect(_debug_open_stats)
		get_tree().create_timer(8.0).timeout.connect(_debug_close_stats)
		get_tree().create_timer(2.5).timeout.connect(_debug_toggle_speed)
		get_tree().create_timer(3.5).timeout.connect(_debug_open_pause)

## 战场背景：程序化上下底色渐变 + 中央路径条与地砖分隔线（占位主题背景，后续可替换正式场景素材）。
func _build_background() -> void:
	var bg := Node2D.new()
	bg.z_index = -10
	world.add_child(bg)
	var top := ColorRect.new()
	top.size = Vector2(VIEW_W, VIEW_H * 0.5)
	top.position = Vector2.ZERO
	top.color = Color(0.10, 0.13, 0.22)
	bg.add_child(top)
	var bottom := ColorRect.new()
	bottom.size = Vector2(VIEW_W, VIEW_H * 0.5)
	bottom.position = Vector2(0, VIEW_H * 0.5)
	bottom.color = Color(0.13, 0.16, 0.26)
	bg.add_child(bottom)
	var path_w := 260.0
	var path_x := VIEW_W * 0.5 - path_w * 0.5
	var path := ColorRect.new()
	path.size = Vector2(path_w, VIEW_H)
	path.position = Vector2(path_x, 0)
	path.color = Color(1, 1, 1, 0.05)
	bg.add_child(path)
	for y in range(120, int(VIEW_H), 90):
		var line := ColorRect.new()
		line.size = Vector2(path_w, 2)
		line.position = Vector2(path_x, y)
		line.color = Color(1, 1, 1, 0.06)
		bg.add_child(line)

func _debug_open_pause() -> void:
	_open_pause()
	print("[debug] pause opened")

func _debug_toggle_speed() -> void:
	if not _running:
		return
	_toggle_speed()
	print("[debug] speed -> ", speed_mult)

func _debug_open_stats() -> void:
	if _running:
		print("[debug] open stats panel")
		_build_stats_panel()

func _debug_close_stats() -> void:
	print("[debug] close stats panel")
	if _stats_panel != null and is_instance_valid(_stats_panel):
		_stats_panel.queue_free()
		_stats_panel = null

func _setup_level() -> void:
	# 优先用界面选中的关卡；未指定或越级（超过当前进度）时回退到进度关。
	var pending := GameState.pending_stage
	var stage := GameState.stage_progress
	if pending > 0 and pending <= DataRegistry.levels().size():
		stage = mini(pending, GameState.stage_progress)
	_run_stage = stage
	# 读取后清空临时选关，避免残留影响重试 / 下一关 / 重进。
	GameState.pending_stage = 0
	level = DataRegistry.level_by_stage(stage)
	if level.is_empty():
		level = DataRegistry.levels()[0]
	# 关卡段缩放倍率（balance.json 六段表）；缺省回退 ×1.0。
	var scale: Variant = DataRegistry.balance_at("stage_scale.%d" % stage, {})
	_stage_hp_mult = float(scale.get("hp", 1.0)) if scale is Dictionary else 1.0
	_stage_atk_mult = float(scale.get("atk", 1.0)) if scale is Dictionary else 1.0
	# 本关单只血量倍率（levels.json hp_scale）；缺省回退 ×1.0。
	_level_hp_mult = maxf(0.0001, float(level.get("hp_scale", 1.0)))
	# 金币倍率与血量解耦：优先 gold_scale，缺省回退 hp_scale（兼容旧数据）。
	_level_gold_mult = maxf(0.0001, float(level.get("gold_scale", _level_hp_mult)))
	# 战斗节奏：怪物更慢更肉、英雄更耐打但出手更慢；单关出怪窗口拉到 5 分钟以上。
	_mob_speed_mult = maxf(0.05, float(DataRegistry.balance_at("combat.mob_speed_mult", 1.0)))
	_mob_hp_mult = maxf(0.05, float(DataRegistry.balance_at("combat.mob_hp_mult", 1.0)))
	_hero_interval_mult = maxf(0.05, float(DataRegistry.balance_at("combat.hero_atk_interval_mult", 1.0)))
	_stage_spawn_seconds = maxf(0.0, float(DataRegistry.balance_at("combat.stage_spawn_seconds", 0.0)))
	_boss_spawn_seconds = maxf(0.0, float(DataRegistry.balance_at("combat.boss_spawn_seconds", _stage_spawn_seconds)))
	_gold_acc = 0.0
	stat_hits = 0
	# 血量不再取城墙值：炮台建好后按「英雄生命 × 等级成长」汇总，见 _sync_wall_view。
	wall_max = 1
	wall_hp = 1
	wall_shield = 0
	# 能量标定：前 early_ratio 怪物贡献升满等级上限所需总能量（阈值线性 1..N，累计 N(N+1)/2）。
	_energy_level_cap = int(DataRegistry.balance_at("energy.level_cap", ENERGY_LEVEL_CAP))
	var cap_sum := float(_energy_level_cap * (_energy_level_cap + 1)) * 0.5
	var threshold: float = float(DataRegistry.balance_at("energy.total_threshold", cap_sum))
	var early_ratio: float = float(DataRegistry.balance_at("energy.early_ratio", 0.667))
	var total_mobs := 0
	for wave in level.get("waves", []):
		total_mobs += int(wave.get("count", 1))
	if String(level.get("boss_id", "")) != "":
		total_mobs += 1
	_total_mobs = total_mobs
	var early: int = maxi(1, int(ceil(total_mobs * early_ratio)))
	energy_per_kill = threshold / float(early)
	_build_turrets()

## 按职业统一普攻基础间隔（combat.class_attack_interval）；未配置职业时回退到
## heroes.json 的个体 attack_interval × 全局倍率，保证旧数据仍能启动。
func _base_attack_interval(hero_data: Dictionary) -> float:
	var cls := String(hero_data.get("class", ""))
	var table: Dictionary = DataRegistry.balance_at("combat.class_attack_interval", {})
	if table.has(cls):
		return maxf(0.05, float(table[cls]))
	return maxf(0.05, float(hero_data.get("attack_interval", 0.8)) * _hero_interval_mult)

## 为编队中全部上阵英雄各建一座独立炮台（最多 MAX_TURRETS 座）。
func _build_turrets() -> void:
	turrets.clear()
	var ids: Array = GameState.team.duplicate()
	if ids.is_empty():
		# 兜底也走开局三蓝，不再塞悟空（悟空是中期测试模板，不进首发）。
		ids.append_array(GameState.STARTER_TEAM)
	var entries: Array = _formation_entries(ids)
	for entry in entries:
		var hero_id := String(entry["id"])
		var hero_data := DataRegistry.hero(hero_id)
		if hero_data.is_empty():
			hero_id = "sunwukong"
			hero_data = DataRegistry.hero(hero_id)
		var energy: Dictionary = hero_data.get("energy", {})
		var cls_id := String(hero_data.get("class", ""))
		var energy_cells := int(energy.get("cells", int(ENERGY_CELLS_BY_CLASS.get(cls_id, 4))))
		energy_cells = maxi(1, energy_cells)
		var energy_cost := maxi(1, int(energy.get("cost", ENERGY_COST_DEFAULT)))
		var energy_cooldown := maxf(0.5, float(energy.get("cooldown", ENERGY_RELOAD_DEFAULT)))
		var passive_params: Dictionary = hero_data.get("passive", {}).get("params", {})
		var atk: float = GameState.hero_atk(hero_id)
		var interval: float = _base_attack_interval(hero_data)
		var pos: Vector2 = entry["pos"]
		var row := String(entry["row"])
		var slot := int(entry["slot"])
		var turret := {
			"id": hero_id,
			"data": hero_data,
			"atk_base": atk,
			"interval_base": interval,
			"pos": pos,
			"slot": slot,
			"row": row,
			"fire_timer": randf_range(0.0, interval),
			"emoji": String(hero_data.get("emoji", "⭐")),
			# 普攻灵力：按格计数，打空停火，回满冷却后再攻击；普攻/流派牌不改动灵力。
			"energy": float(energy_cells),
			"energy_max": float(energy_cells),
			"energy_cost": float(energy_cost),
			"energy_regen": float(energy_cells) / energy_cooldown,
			"energy_cells": energy_cells,
			"energy_max_cells": energy_cells,
			"energy_cooldown": energy_cooldown,
			"energy_reload_t": 0.0,
			"exhausted": false,
			# 局内成长层
			"atk_stack": 0,
			"style_stack": 0,
			"deal_damage": 0.0,
			"idle_phase": randf() * TAU,
			# 技能：一次性解锁，独立固定冷却循环自动释放
			"skill_unlocked": false,
			"skill_cd": 0.0,
			"burst_until": 0.0,
			"burst_atk_mult": 0.0,
			"burst_speed_mult": 0.0,
			# 5 人血量制：每人独立血量与护盾，死亡即停火，5 人全灭判负。
			"hp_max": maxi(1, GameState.hero_hp_at(hero_id, GameState.hero_level(hero_id))),
			"hp": maxi(1, GameState.hero_hp_at(hero_id, GameState.hero_level(hero_id))),
			"dead": false,
			"shield": 0,
			"shield_until": 0.0,
			"dmg_reduce": 0.0,
			"dmg_reduce_until": 0.0,
			"hit_flash_until": 0.0,
			"revive_charges": int(hero_data.get("skill", {}).get("charges", 0)),
			# 六档里程碑汇总（等级达标即生效）：普攻/被动/技能三条线共用一套 stats 通道。
			"mstats": GameState.hero_milestone_stats(hero_id),
			"bonus_targets": 0,
			# 专属三选一（hero_cards.json v2）：已叠加的数值通道 + 已拿卡 id（每张唯一）。
			"card_stats": {},
			"taken_cards": {},
			"base_dodge": clampf(float(passive_params.get("dodge", 0.0)), 0.0, 0.85),
			"base_clone_chance": float(passive_params.get("chance", 0.0)),
			"base_clone_extra": maxi(0, int(passive_params.get("extra", 0)) - 1),
			"base_clone_mult": float(passive_params.get("mult", 0.0)),
			"passive_multi_counter": 0,
			"kill_haste_stack": 0,
			"regen_acc": 0.0,
			"shield_regen_t": 0.0,
			"team_regen_t": 0.0,
			"hp_bg": null,
			"hp_fill": null,
			"hp_label": null,
		}
		turrets.append(turret)
		_spawn_turret_node(turret)
		_spawn_turret_hp_bar(turret)
		if OS.is_debug_build() and not perf_silent:
			print("[formation] slot=%d hero=%s class=%s row=%s pos=(%.0f,%.0f)" % [
				slot, hero_id, String(hero_data.get("class", "")), row, pos.x, pos.y
			])
			print("[attack] hero=%s class=%s base=%.3f actual=%.3f" % [
				hero_id, String(hero_data.get("class", "")), interval, _interval_of(turret)
			])
			print("[energy] hero=%s class=%s cells=%d cost=%d cooldown=%.1f" % [
				hero_id, cls_id, energy_cells, energy_cost, energy_cooldown
			])
	_sync_wall_view()

## 炮台上方血量条 + 数值标签：5 人血量制下，玩家一眼看清谁快死了。
func _spawn_turret_hp_bar(t: Dictionary) -> void:
	var pos: Vector2 = t["pos"]
	var bg := ColorRect.new()
	bg.position = Vector2(pos.x - 33.0, pos.y - 78.0)
	bg.size = Vector2(66, 9)
	bg.color = Color(0.10, 0.09, 0.14, 0.85)
	world.add_child(bg)
	var fill := ColorRect.new()
	fill.position = Vector2(pos.x - 32.0, pos.y - 77.0)
	fill.size = Vector2(64, 7)
	fill.color = Color(0.35, 0.88, 0.45)
	world.add_child(fill)
	var lbl := Label.new()
	lbl.position = Vector2(pos.x - 48.0, pos.y - 96.0)
	lbl.size = Vector2(96, 16)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = Color(1, 1, 1, 0.94)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	lbl.add_theme_constant_override("outline_size", 3)
	world.add_child(lbl)
	var ebar := EnergyCellBar.new()
	ebar.position = Vector2(pos.x - 40.0, pos.y + 56.0)
	ebar.size = Vector2(80, 9)
	ebar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.add_child(ebar)
	t["hp_bg"] = bg
	t["hp_fill"] = fill
	t["hp_label"] = lbl
	t["energy_bar"] = ebar
	_update_turret_hp_bars()
	_update_turret_energy_bars()

## 刷新炮台血条与「当前/上限」文字；阵亡显示「阵亡」并染红。
func _update_turret_hp_bars() -> void:
	for t in turrets:
		if not is_instance_valid(t.get("hp_fill")):
			continue
		var hp_max: float = maxf(1.0, float(t.get("hp_max", 1)))
		var ratio := clampf(float(t.get("hp", 0)) / hp_max, 0.0, 1.0)
		t["hp_fill"].size.x = 64.0 * ratio
		t["hp_fill"].color = Color(0.35, 0.88, 0.45) if ratio > 0.35 else Color(0.95, 0.35, 0.30)
		var lbl: Label = t["hp_label"]
		if bool(t.get("dead", false)):
			lbl.text = "阵亡"
			lbl.modulate = Color(1.0, 0.45, 0.45, 0.95)
		else:
			var sh := int(t.get("shield", 0))
			lbl.text = "%d/%d" % [int(t.get("hp", 0)), int(t.get("hp_max", 0))]
			if sh > 0:
				lbl.text += " 🛡%d" % sh
			lbl.modulate = Color(1, 1, 1, 0.94)

func _update_turret_energy_bars() -> void:
	for t in turrets:
		var bar = t.get("energy_bar")
		if not is_instance_valid(bar):
			continue
		var dead := bool(t.get("dead", false))
		bar.visible = not dead
		if dead:
			continue
		bar.set_values(int(t.get("energy_cells", 0)), int(t.get("energy_max_cells", 1)),
			bool(t.get("exhausted", false)))

## 全队聚合视图：把存活英雄血量汇总回 wall_hp / wall_max / wall_shield，保证旧探针读数不崩。
func _sync_wall_view() -> void:
	var hp := 0
	var mx := 0
	var sh := 0
	for t in turrets:
		mx += int(t.get("hp_max", 0))
		if not bool(t.get("dead", false)):
			hp += int(t.get("hp", 0))
			sh += int(t.get("shield", 0))
	wall_max = maxi(1, mx)
	wall_hp = hp
	wall_shield = sh

func _alive_count() -> int:
	var n := 0
	for t in turrets:
		if not bool(t.get("dead", false)):
			n += 1
	return n

func _all_turrets_dead() -> bool:
	if turrets.is_empty():
		return false
	return _alive_count() == 0

## 找怪物该打谁：默认前排优先级——前排还有存活英雄时，只在前排里挑最近；
## 前排全倒后才打后排。这样即使后排某个站位离怪更近，也不会越过前排。
func _nearest_alive_turret(from: Vector2):
	var front_best = null
	var front_d := INF
	var back_best = null
	var back_d := INF
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		var d: float = from.distance_squared_to(t["pos"])
		if String(t.get("row", "back")) == "front":
			if d < front_d:
				front_d = d
				front_best = t
		else:
			if d < back_d:
				back_d = d
				back_best = t
	if front_best != null:
		return front_best
	return back_best

## 英雄承伤：闪避 → 先吃护盾 → 再吃减伤 → 最后扣血；血量归零即阵亡并停火。
## attacker 传入时才能结算「闪避反爪 / 欺诈反制」这类反击词条。
func _damage_turret(t: Dictionary, damage: int, attacker = null) -> void:
	if bool(t.get("dead", false)) or damage <= 0:
		return
	var cs: Dictionary = t.get("card_stats", {})
	var dodge := clampf(float(cs.get("dodge", 0.0)) + float(t.get("base_dodge", 0.0)), 0.0, 0.85)
	if dodge > 0.0 and randf() < dodge:
		_spawn_float(Vector2(t["pos"].x, t["pos"].y - 106.0), "闪避", Color(0.65, 0.95, 1.0), 20)
		var counter := float(cs.get("dodge_counter", 0.0))
		if counter > 0.0 and attacker != null and not bool(attacker.get("dead", false)):
			_shoot(t, attacker, {}, counter, false)
		return
	var remain := damage
	var hard_reduce := clampf(float(cs.get("dmg_taken_down", 0.0)), 0.0, 0.75)
	# 全队减伤（雅典娜铁壁）与低血队友减伤（辉夜姬守护强化）走独立通道，和自身减伤相加后封顶。
	var team_reduce := 0.0
	for tt in turrets:
		if not bool(tt.get("dead", false)):
			team_reduce += float(tt.get("card_stats", {}).get("team_dmg_reduce", 0.0))
	hard_reduce += clampf(team_reduce, 0.0, 0.40)
	if float(t.get("hp", 0)) / maxf(1.0, float(t.get("hp_max", 1))) < 0.40:
		hard_reduce += float(cs.get("low_hp_reduce", 0.0))
	hard_reduce = clampf(hard_reduce, 0.0, 0.80)
	if hard_reduce > 0.0:
		remain = maxi(1, int(ceil(float(remain) * (1.0 - hard_reduce))))
	var shield := int(t.get("shield", 0))
	if shield > 0:
		var absorbed: int = mini(shield, remain)
		t["shield"] = shield - absorbed
		remain -= absorbed
	if remain > 0 and _now_sec() < float(t.get("dmg_reduce_until", 0.0)):
		remain = maxi(1, int(ceil(float(remain) * (1.0 - float(t.get("dmg_reduce", 0.0))))))
	if remain > 0:
		t["hp"] = maxi(0, int(t.get("hp", 0)) - remain)
		t["hit_flash_until"] = _now_sec() + 0.12
		_spawn_float(Vector2(t["pos"].x, t["pos"].y - 106.0), "-%d" % remain, Color(1.0, 0.45, 0.42), 18)
	# 洛基「欺诈」：受击有概率让攻击者原地停顿（反制）。
	var cstun := float(cs.get("counter_stun", 0.0))
	if cstun > 0.0 and attacker != null and not bool(attacker.get("dead", false)) and randf() < cstun:
		attacker["stun_until"] = maxf(float(attacker.get("stun_until", 0.0)), _now_sec() + 0.5 + float(cs.get("counter_stun_dur", 0.0)))
		_spawn_float(Vector2(t["pos"].x, t["pos"].y - 128.0), "反制", Color(0.75, 0.6, 1.0), 18)
	_sync_wall_view()
	if int(t.get("hp", 0)) <= 0:
		_kill_turret(t)
	else:
		_update_turret_hp_bars()
		_update_hud()

## 英雄阵亡：停火、清技能循环、节点变灰下沉；最后一人倒下即判负。
func _kill_turret(t: Dictionary) -> void:
	if bool(t.get("dead", false)):
		return
	t["dead"] = true
	t["hp"] = 0
	t["energy"] = 0.0
	t["energy_cells"] = 0
	t["energy_reload_t"] = 0.0
	t["exhausted"] = true
	t["shield"] = 0
	t["skill_cd"] = 0.0
	var node = t.get("node")
	if node != null and is_instance_valid(node):
		node.modulate = Color(0.52, 0.52, 0.60, 0.85)
		if _rig_of(t) == null:
			node.scale = Vector2(1.0, 0.80)
			node.position.y += 12.0
	_spawn_float(Vector2(t["pos"].x, t["pos"].y - 118.0), "阵亡", Color(0.95, 0.35, 0.35), 20)
	_sync_wall_view()
	_update_turret_hp_bars()
	_update_hud()
	if _all_turrets_dead():
		_finish(false)

## 治疗：不超过上限；阵亡英雄不吃治疗（只能靠复活）。
func _heal_turret(t: Dictionary, amount: int) -> void:
	if bool(t.get("dead", false)) or amount <= 0:
		return
	var before := int(t.get("hp", 0))
	t["hp"] = mini(int(t.get("hp_max", 1)), before + amount)
	var healed: int = int(t["hp"]) - before
	if healed > 0:
		_spawn_float(Vector2(t["pos"].x, t["pos"].y - 106.0), "+%d" % healed, Color(0.45, 0.95, 0.55), 18)

## 复活：把一名阵亡英雄拉起来，按上限百分比回血；没有阵亡者返回 false。
func _revive_one(hp_pct: float) -> bool:
	for t in turrets:
		if not bool(t.get("dead", false)):
			continue
		t["dead"] = false
		t["hp"] = maxi(1, int(round(float(t.get("hp_max", 1)) * clampf(hp_pct, 0.05, 1.0))))
		t["shield"] = 0
		t["skill_cd"] = 0.0
		_refill_turret_energy(t)
		var node = t.get("node")
		if node != null and is_instance_valid(node):
			node.modulate = Color(1, 1, 1, 1)
			if _rig_of(t) == null:
				node.position.y -= 12.0
		_spawn_float(Vector2(t["pos"].x, t["pos"].y - 118.0), "复活！", Color(1.0, 0.88, 0.35), 22)
		_sync_wall_view()
		_update_turret_hp_bars()
		_update_hud()
		return true
	return false

## 阵型排位：先按职业归排——战士 / 控场进前排，辅助 / 射手 / 法师进后排；
## 同行内再按 1 战士 → 2 控场 → 3 辅助 → 4 射手 → 5 法师 的顺序稳定排列。
## 不足 5 人时行内居中铺开；某一排超员时把末尾溢出到另一排的空位。
func _formation_entries(ids: Array) -> Array:
	var front: Array = []
	var back: Array = []
	var order := 0
	for id in ids.slice(0, mini(ids.size(), MAX_TURRETS)):
		var hid := String(id)
		var hd := DataRegistry.hero(hid)
		var cls := String(hd.get("class", ""))
		var item := { "id": hid, "cls": cls, "order": order }
		order += 1
		if FRONT_CLASSES.has(cls):
			front.append(item)
		else:
			back.append(item)
	var by_priority := func(a: Dictionary, b: Dictionary):
		var pa := int(CLASS_PRIORITY.get(String(a["cls"]), 99))
		var pb := int(CLASS_PRIORITY.get(String(b["cls"]), 99))
		if pa != pb:
			return pa < pb
		return int(a["order"]) < int(b["order"])
	front.sort_custom(by_priority)
	back.sort_custom(by_priority)
	while front.size() > FRONT_ROW_CAP and back.size() < BACK_ROW_CAP:
		back.append(front.pop_back())
	while back.size() > BACK_ROW_CAP and front.size() < FRONT_ROW_CAP:
		front.append(back.pop_back())
	var out: Array = []
	var fxs := _row_xs(front.size(), true)
	for i in front.size():
		out.append({
			"id": String(front[i]["id"]), "row": "front",
			"slot": i + 1, "pos": Vector2(float(fxs[i]), FRONT_ROW_Y),
		})
	var bxs := _row_xs(back.size(), false)
	for i in back.size():
		out.append({
			"id": String(back[i]["id"]), "row": "back",
			"slot": i + 1 + FRONT_ROW_CAP, "pos": Vector2(float(bxs[i]), BACK_ROW_Y),
		})
	return out

## 单排横向坐标：1 人居中、2 人左右、后排 3 人左中右。
func _row_xs(n: int, front: bool) -> Array:
	if n <= 0:
		return []
	if n == 1:
		return [VIEW_W * 0.5]
	if front or n == 2:
		return [VIEW_W / 3.0, VIEW_W * 2.0 / 3.0]
	return [VIEW_W / 6.0, VIEW_W * 0.5, VIEW_W * 5.0 / 6.0]

## 在场上绘制炮台标识：全部上阵英雄走程序化国风底板（稀有度 + 职业配色）。
func _spawn_turret_node(turret: Dictionary) -> void:
	var size := Vector2(64, 64)
	var data: Dictionary = turret.get("data", {})
	var tid := String(turret.get("id", ""))
	# 序列帧小人的法阵光环直接画在图里，再叠职业色底座会糊成一块脏红/脏蓝，故这类英雄不画底座。
	if not FRAME_HEROES.has(tid):
		# 脚下职业色半透明底座光环（先加入，置于炮台底板下层）。
		var cls_col := AvatarArt.class_color(String(data.get("class", "")))
		var ring := Panel.new()
		ring.custom_minimum_size = Vector2(52, 14)
		var ring_sb := StyleBoxFlat.new()
		ring_sb.bg_color = Color(cls_col.r, cls_col.g, cls_col.b, 0.30)
		ring_sb.set_corner_radius_all(7)
		ring.add_theme_stylebox_override("panel", ring_sb)
		ring.position = Vector2(turret["pos"].x - 26.0, turret["pos"].y + 24.0)
		world.add_child(ring)
	# 已接入 7 帧序列图（普攻动作）的英雄：直接贴图换帧，优先于拆件小人。
	if FRAME_HEROES.has(String(turret.get("id", ""))):
		var fr = WkFramesRig.new()
		fr.position = Vector2(turret["pos"].x, turret["pos"].y + 30.0)
		world.add_child(fr)
		if fr.is_available():
			turret["node"] = fr
			turret["rig"] = fr
			fr.skill_frame.connect(_on_rig_skill_frame.bind(turret))
			return
		push_warning("[battle] 序列帧小人不可用，回退拆件小人：" + String(turret.get("id", "")))
		fr.queue_free()
	# 已接入 8.7 拆件小人的英雄：走 Sprite2D + AnimationPlayer 立绘骨架，替换 64×64 程序化底板。
	if RIG_HEROES.has(String(turret.get("id", ""))):
		var rig = HeroRig.new()
		rig.position = Vector2(turret["pos"].x, turret["pos"].y + 30.0)
		world.add_child(rig)
		if rig.is_available():
			turret["node"] = rig
			turret["rig"] = rig
			rig.skill_frame.connect(_on_rig_skill_frame.bind(turret))
			return
		push_warning("[battle] 拆件小人不可用，回退程序化底板：" + String(turret.get("id", "")))
		rig.queue_free()
	var node: Control = AvatarArt.build_hero_avatar(data, size)
	node.position = Vector2(turret["pos"].x - 32.0, turret["pos"].y - 32.0)
	world.add_child(node)
	turret["node"] = node

func _build_spawn_queue() -> void:
	spawn_queue.clear()
	# 注意：_process_spawn 只在队首倒计时，因此 delay 必须是「相对上一只的间隔」，
	# 不能写 gap * i（那样会累加成等差数列，200 只小怪会被拖成十几个小时）。
	# 这里统一成相对间隔：波内第一只立即出，其后每只隔 gap 秒。
	# 节奏倍率：把整关出怪窗口归一到 combat.stage_spawn_seconds（BOSS 关用 boss_spawn_seconds），
	# 保留各波原始 gap 的相对快慢；倍率只拉长窗口，不改变波次结构与怪量。
	var target_seconds: float = _boss_spawn_seconds if String(level.get("boss_id", "")) != "" else _stage_spawn_seconds
	var planned_seconds: float = 0.0
	for wave in level.get("waves", []):
		var planned_count: int = int(wave.get("count", 1)) * GameState.test_count_mult
		planned_seconds += maxf(0.0, float(wave.get("gap", 1.0))) * float(maxi(0, planned_count - 1))
	var gap_scale: float = 1.0
	if target_seconds > 0.0 and planned_seconds > 0.0:
		gap_scale = target_seconds / planned_seconds
	for wave in level.get("waves", []):
		var enemy_id: String = wave.get("enemy", "nian_shou")
		var count: int = int(wave.get("count", 1)) * GameState.test_count_mult
		var gap: float = float(wave.get("gap", 1.0)) * gap_scale
		# 关内爬坡：同一关的后段波次可以更肉（levels.json 的 wave.hp_mult，缺省 1.0）。
		var wave_hp: float = float(wave.get("hp_mult", 1.0))
		for i in count:
			spawn_queue.append({ "id": enemy_id, "hp_mult": wave_hp, "delay": 0.0 if i == 0 else gap })
	if String(level.get("boss_id", "")) != "":
		spawn_queue.append({ "id": level["boss_id"], "delay": 1.5 })

# ---------- 生命周期 ----------

func _exit_tree() -> void:
	# 出树即停进程并清空动态集合，避免场景切换后残留回调/引用触达已释放节点。
	_running = false
	set_process(false)
	enemies.clear()
	projectiles.clear()
	floats.clear()
	turrets.clear()
	spawn_queue.clear()

func _process(delta: float) -> void:
	if not _running:
		return
	var d := delta * speed_mult
	_battle_time += d
	if is_instance_valid(_time_label):
		var sec := int(_battle_time)
		_time_label.text = "%02d:%02d" % [sec / 60, sec % 60]
	_process_spawn(d)
	_process_enemies(d)
	_process_idle(_now_sec())
	_process_fire(d)
	_update_turret_energy_bars()
	_process_card_passives(d)
	_process_skills(d)
	_process_projectiles(d)
	_process_floats(delta)  # 飘字为表现层，独立于倍速，避免 2× 下被压缩一闪而过
	_check_end()

func _process_spawn(delta: float) -> void:
	if spawn_queue.is_empty():
		return
	var next: Dictionary = spawn_queue[0]
	next["delay"] = float(next["delay"]) - delta
	if float(next["delay"]) <= 0.0:
		spawn_queue.pop_front()
		_spawn_enemy(next["id"], float(next.get("hp_mult", 1.0)))

func _spawn_enemy(enemy_id: String, wave_hp_mult: float = 1.0) -> void:
	var data := DataRegistry.enemy(enemy_id)
	if data.is_empty():
		return
	var sz := float(data.get("size", 44))
	var boss: bool = bool(data.get("boss", false))
	var elite: bool = bool(data.get("elite", false))
	var node: Control = AvatarArt.build_enemy_avatar(data, Vector2(sz, sz))
	node.position = Vector2(randf_range(170.0, 550.0), -60.0)
	world.add_child(node)

	# 头顶血条：普通怪窄条，精英/BOSS 加宽（体积分级对齐参考做法）。
	var hp_w := sz * (1.0 if (boss or elite) else 0.8)
	var hp_bar := Control.new()
	var bar_slot := ColorRect.new()
	bar_slot.size = Vector2(hp_w, 5)
	bar_slot.color = Color(0, 0, 0, 0.55)
	var bar_fill := ColorRect.new()
	bar_fill.size = Vector2(hp_w, 5)
	bar_fill.color = Color(0.90, 0.30, 0.30)
	hp_bar.add_child(bar_slot)
	hp_bar.add_child(bar_fill)
	world.add_child(hp_bar)

	if boss and not perf_silent:
		# BOSS 入场：淡入 + 缩放登场（8.5：BOSS 出场样片）。
		node.modulate = Color(1, 1, 1, 0)
		node.scale = Vector2(0.6, 0.6)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(node, "modulate:a", 1.0, 0.4)
		tw.tween_property(node, "scale", Vector2.ONE, 0.4)

	# BOSS 只有 1 只，不吃「按怪量摊薄」的 hp_scale，否则 BOSS 会变成一刀秒；
	# 小怪（含波次里的精英）按 hp_scale 摊薄，保证关卡总血量守恒。
	var mob_hp_mult: float = 1.0 if boss else _level_hp_mult
	var hp := float(data.get("hp", 40)) * _stage_hp_mult * mob_hp_mult * wave_hp_mult * GameState.test_hp_mult * _mob_hp_mult
	var atk := float(data.get("atk", 6)) * _stage_atk_mult
	enemies.append({
		"node": node, "data": data, "boss": boss, "elite": elite,
		"hp": hp, "max_hp": hp,
		"atk": atk,
		"speed": float(data.get("speed", 50)) * _mob_speed_mult,
		"slow_pct": 0.0, "slow_until": 0.0,
		"stun_until": 0.0,
		"burn_until": 0.0, "burn_dps": 0.0,
		"bob_phase": randf() * TAU, "spawn_at": _now_sec(),
		"hp_bar": hp_bar, "hp_fill": bar_fill, "hp_w": hp_w,
		# 停止线随机错开几像素，避免多只怪完全叠成一坨。
		"stop_offset": randf_range(0.0, 26.0),
		"atk_timer": randf_range(0.2, 0.9),
		"dead": false
	})

func _process_enemies(delta: float) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for e in enemies:
		if e["dead"]:
			continue
		if now < float(e["burn_until"]):
			_apply_damage(e, float(e["burn_dps"]) * delta, true)
		else:
			e["dot_stacks"] = 0
		# 呼吸脉动：入场 0.45s 后接管（避免与 BOSS 入场缩放 tween 竞争）；精英/BOSS 幅度更小、节奏更稳。
		if now - float(e["spawn_at"]) > 0.45:
			var heavy: bool = bool(e["boss"]) or bool(e["elite"])
			var amp := 0.02 if heavy else 0.04
			var freq := 2.2 if heavy else 3.0
			var bob := sin(now * freq + float(e["bob_phase"]))
			e["node"].scale = Vector2.ONE * (1.0 + amp * bob)
		if now < float(e["stun_until"]):
			continue  # 被停顿，本帧既不前进也不出手
		# 5 人血量制：压到炮台前就停下，转为持续攻击最近的存活英雄（不再越界消失扣塔血）。
		var stop_y: float = ENEMY_STOP_Y + float(e.get("stop_offset", 0.0))
		if e["node"].position.y >= stop_y:
			e["node"].position.y = stop_y
			e["atk_timer"] = float(e.get("atk_timer", 0.0)) - delta
			if float(e["atk_timer"]) <= 0.0:
				var tgt = _nearest_alive_turret(Vector2(e["node"].position.x, stop_y))
				if tgt == null:
					continue
				if OS.is_debug_build() and not perf_silent and not bool(e.get("target_logged", false)):
					e["target_logged"] = true
					print("[enemy-target] enemy=%s target=%s row=%s" % [
						String(e["data"].get("id", "")), String(tgt["id"]), String(tgt.get("row", "back"))
					])
				e["atk_timer"] = maxf(0.35, float(e["data"].get("atk_interval", 1.2)))
				var eatk := float(e.get("atk", float(e["data"].get("atk", 6))))
				if now < float(e.get("atk_down_until", 0.0)):
					eatk *= (1.0 - clampf(float(e.get("atk_down_pct", 0.0)), 0.0, 0.80))
				_damage_turret(tgt, int(round(eatk)), e)
				_raise_hit_recoil(e)
		else:
			var spd: float = e["speed"]
			if now < float(e["slow_until"]):
				spd *= (1.0 - float(e["slow_pct"]))
			e["node"].position.y += spd * delta
		# 头顶血条跟随怪物体位并按剩余血量收窄。
		if is_instance_valid(e["hp_bar"]):
			var esz := float(e["data"].get("size", 44))
			var npos: Vector2 = e["node"].position
			e["hp_bar"].position = Vector2(npos.x + esz * 0.5 - float(e["hp_w"]) * 0.5, npos.y - 10.0)
			var ratio := clampf(float(e["hp"]) / float(e["max_hp"]), 0.0, 1.0)
			e["hp_fill"].size.x = float(e["hp_w"]) * ratio

## 怪物出手的小顿挫：横向顶一下再回弹（y 由停止线每帧写死，只能用 x 做冲撞表现）。
func _raise_hit_recoil(e: Dictionary) -> void:
	if perf_silent:
		return
	var node = e.get("node")
	if node == null or not is_instance_valid(node):
		return
	var base_x: float = float(e.get("base_x", node.position.x))
	e["base_x"] = base_x
	var tw := create_tween()
	tw.tween_property(node, "position:x", base_x + 8.0, 0.07)
	tw.tween_property(node, "position:x", base_x, 0.12)

## 炮台待机呼吸：轻微缩放脉动，相位错开避免齐步；不影响站位与开火逻辑。
func _process_idle(now: float) -> void:
	for t in turrets:
		var node = t.get("node")
		if node == null or not is_instance_valid(node):
			continue
		if bool(t.get("dead", false)):
			continue
		# 拆件小人由 AnimationPlayer 的 idle 负责呼吸，不能再用整体缩放（会覆盖 0.36 装配比例）。
		if _rig_of(t) != null:
			continue
		var bob := sin(now * 1.6 + float(t.get("idle_phase", 0.0)))
		node.scale = Vector2.ONE * (1.0 + 0.03 * bob)

## 兼容旧调用：塔血量已废弃，这里按「平摊到全队」的老口径处理，避免残留调用打空判负。
## 新逻辑一律走 _damage_turret(t, dmg)，由怪物指定打哪名英雄。
func _wall_hit(damage: int) -> void:
	var alive: Array = []
	for t in turrets:
		if not bool(t.get("dead", false)):
			alive.append(t)
	if alive.is_empty():
		_finish(false)
		return
	var share: int = maxi(1, int(round(float(damage) / float(alive.size()))))
	for t in alive:
		_damage_turret(t, share)

# ---------- 派生数值 ----------

func _now_sec() -> float:
	return Time.get_ticks_msec() / 1000.0

func _is_burst(t: Dictionary) -> bool:
	return _now_sec() < float(t["burst_until"])

func _atk_of(t: Dictionary) -> float:
	var mult := 1.0 + 0.10 * int(t["atk_stack"]) + _team_atk_mult
	mult += float(t.get("mstats", {}).get("atk_mult", 0.0))
	mult += float(t.get("card_stats", {}).get("atk_mult", 0.0))
	if _now_sec() < _team_buff_until:
		mult += _team_buff_atk
	if _is_burst(t):
		mult += float(t["burst_atk_mult"])
	return float(t["atk_base"]) * mult

func _interval_of(t: Dictionary) -> float:
	var speed_mult := _team_speed_mult
	speed_mult += float(t.get("mstats", {}).get("atk_speed", 0.0))
	speed_mult += float(t.get("card_stats", {}).get("atk_speed", 0.0))
	speed_mult += 0.06 * int(t.get("kill_haste_stack", 0))
	if String(t["data"].get("style_tag", "")) == "atk_speed":
		speed_mult += 0.05 * int(t["style_stack"])
	if _is_burst(t):
		speed_mult += float(t["burst_speed_mult"])
	return float(t["interval_base"]) / (1.0 + speed_mult)

## 汇总本人普攻/流派/已解锁技能提供的子弹参数（占位增量，后续调平衡）。
func _mods_of(t: Dictionary) -> Dictionary:
	var mods := {
		"crit_rate": 0.05, "crit_dmg_mult": 0.0,
		"pierce": 0, "explode_radius": 0.0, "explode_mult": 0.0,
		"chain": 0, "chain_radius": 90.0, "chain_mult": 0.55,
		"slow_pct": 0.0, "slow_duration": 0.0,
		"burn_dps": 0.0, "burn_duration": 0.0,
		"stun_chance": 0.0, "stun_duration": 0.0,
	}
	var tag := String(t["data"].get("style_tag", ""))
	var layers := int(t["style_stack"])
	match tag:
		"crit":
			mods["crit_rate"] += 0.04 * layers
			mods["crit_dmg_mult"] += 0.08 * layers
		"burn":
			mods["burn_dps"] += 0.15 * layers
			mods["burn_duration"] += 0.2 * layers
		"control":
			mods["stun_chance"] += 0.05 * layers
			mods["stun_duration"] += 0.1 * layers
		"explode":
			mods["explode_radius"] += 0.10 * layers
			mods["explode_mult"] += 0.08 * layers
		"pierce":
			mods["pierce"] += int(0.25 * layers)
			mods["crit_dmg_mult"] += 0.08 * layers
		"slow":
			mods["slow_pct"] += 0.05 * layers
			mods["slow_duration"] += 0.15 * layers
		"chain":
			mods["chain"] += int(0.1 * layers)
			mods["chain_mult"] += 0.05 * layers
	# 已解锁技能的常驻方向参数并入普攻子弹（技能主动效果另走冷却触发）。
	if bool(t["skill_unlocked"]):
		var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
		match String(eff.get("type", "")):
			"burn":
				mods["burn_dps"] += float(eff.get("burn_dps", 0.0))
				mods["burn_duration"] = max(float(mods["burn_duration"]), float(eff.get("burn_duration", 0.0)))
			"slow":
				mods["slow_pct"] += float(eff.get("slow_pct", 0.0))
				mods["slow_duration"] = max(float(mods["slow_duration"]), float(eff.get("slow_duration", 0.0)))
			"stun":
				mods["stun_chance"] += float(eff.get("stun_chance", 0.0))
				mods["stun_duration"] = max(float(mods["stun_duration"]), float(eff.get("stun_duration", 0.0)))
	# 六档里程碑：普攻 / 被动 / 技能三条线的常驻参数并进同一套子弹。
	var ms: Dictionary = t.get("mstats", {})
	mods["crit_rate"] += float(ms.get("crit_rate", 0.0))
	mods["crit_dmg_mult"] += float(ms.get("crit_dmg", 0.0))
	mods["pierce"] += int(ms.get("pierce", 0.0))
	mods["burn_dps"] += float(ms.get("dot_dps", 0.0))
	mods["stun_chance"] += float(ms.get("stun_chance", 0.0))
	mods["slow_pct"] += float(ms.get("slow_pct", 0.0))
	mods["radius_mult"] = 1.0 + float(ms.get("radius", 0.0))
	mods["passive_chance"] = float(ms.get("p_chance", 0.0))
	mods["passive_value"] = float(ms.get("p_value", 0.0))
	mods["milestone_shield"] = float(ms.get("shield", 0.0))
	# 专属三选一：每张卡只改本人普攻子弹的某一维，全部走真实结算通道。
	var cs: Dictionary = t.get("card_stats", {})
	mods["crit_rate"] += float(cs.get("crit_rate", 0.0))
	mods["crit_dmg_mult"] += float(cs.get("crit_dmg", 0.0))
	mods["pierce"] += int(cs.get("pierce", 0.0))
	mods["chain"] += int(cs.get("chain", 0.0))
	mods["chain_mult"] += float(cs.get("chain_mult", 0.0))
	mods["chain_radius"] *= (1.0 + float(cs.get("chain_radius", 0.0)))
	mods["explode_radius"] += float(cs.get("explode_radius", 0.0)) * float(mods.get("radius_mult", 1.0))
	mods["explode_mult"] += float(cs.get("explode_mult", 0.0))
	mods["burn_dps"] += float(cs.get("burn_dps", 0.0))
	mods["burn_duration"] = maxf(float(mods["burn_duration"]), float(cs.get("burn_duration", 0.0)))
	mods["slow_pct"] += float(cs.get("slow_pct", 0.0))
	mods["slow_duration"] = maxf(float(mods["slow_duration"]), float(cs.get("slow_duration", 0.0)))
	mods["stun_chance"] += float(cs.get("stun_chance", 0.0))
	mods["stun_duration"] = maxf(float(mods["stun_duration"]), float(cs.get("stun_duration", 0.0)))
	mods["slow_pct"] = maxf(float(mods["slow_pct"]), float(cs.get("slow_pct_set", 0.0)))
	mods["stun_chance"] = maxf(float(mods["stun_chance"]), float(cs.get("stun_chance_set", 0.0)))
	mods["cond_bonus"] = cs.get("cond_bonus", {})
	mods["vuln_on_hit"] = float(cs.get("vuln_on_hit", 0.0))
	mods["vuln_cap"] = 5 + int(cs.get("stone_cap", 0.0))
	mods["execute_bonus"] = float(cs.get("execute_bonus", 0.0))
	mods["dodge_counter"] = float(cs.get("dodge_counter", 0.0))
	return mods

# ---------- 普攻与灵力 ----------

func _process_fire(delta: float) -> void:
	for t in turrets:
		if bool(t.get("dead", false)):
			continue  # 阵亡即停火，等辅助复活
		# 灵力按格计数：打空后停火，冷却回满才恢复；普攻/流派牌不改灵力。
		_tick_turret_energy(t, delta)
		t["fire_timer"] = float(t["fire_timer"]) - delta
		if bool(t["exhausted"]) or float(t["fire_timer"]) > 0.0:
			continue
		if int(t.get("energy_cells", 0)) < int(t.get("energy_cost", ENERGY_COST_DEFAULT)):
			continue
		var target = _nearest_enemy()
		if target == null:
			continue
		t["fire_timer"] = _interval_of(t)
		# 里程碑 / 三选一提供的普攻形态：目标数（1→2→3）、段数、概率追加。
		var ms: Dictionary = t.get("mstats", {})
		var cs: Dictionary = t.get("card_stats", {})
		var n_targets := 1 + int(ms.get("targets", 0.0)) + int(t.get("bonus_targets", 0)) + int(cs.get("targets", 0.0))
		var n_hits := 1 + int(ms.get("hits", 0.0)) + int(cs.get("hits", 0.0))
		var picked := _nearest_enemies(n_targets)
		for tg in picked:
			for seg in n_hits:
				_shoot(t, tg, {}, 1.0 if seg == 0 else 0.85, false)
		var extra_chance := float(ms.get("p_chance", 0.0)) + float(cs.get("p_chance", 0.0))
		if extra_chance > 0.0 and randf() < extra_chance:
			_shoot(t, target, {}, 0.8, false)
		_hero_card_on_fire(t, target, cs)
		_consume_attack_energy(t)

## 灵力回复：只有打空（exhausted）后才开始读条；读满各自 cooldown 回满整条。
func _tick_turret_energy(t: Dictionary, delta: float) -> void:
	if not bool(t.get("exhausted", false)):
		return
	var regen_mult := 1.0 + float(t.get("card_stats", {}).get("energy_regen", 0.0))
	t["energy_reload_t"] = float(t.get("energy_reload_t", 0.0)) + delta * maxf(0.0, regen_mult)
	var cooldown := maxf(0.1, float(t.get("energy_cooldown", ENERGY_RELOAD_DEFAULT)))
	var max_cells := maxi(1, int(t.get("energy_max_cells", 1)))
	var progress := clampf(float(t["energy_reload_t"]) / cooldown, 0.0, 1.0)
	var visual_cells := int(floor(float(max_cells) * progress))
	t["energy_cells"] = maxi(int(t.get("energy_cells", 0)), mini(max_cells, visual_cells))
	t["energy"] = float(t["energy_cells"])
	if float(t["energy_reload_t"]) >= cooldown:
		_refill_turret_energy(t)

func _refill_turret_energy(t: Dictionary) -> void:
	var max_cells := maxi(1, int(t.get("energy_max_cells", 1)))
	t["energy_cells"] = max_cells
	t["energy"] = float(max_cells)
	t["energy_reload_t"] = 0.0
	t["exhausted"] = false

## 一次普攻消耗一格；打空后进入停火回满状态，返回是否成功扣格。
func _consume_attack_energy(t: Dictionary) -> bool:
	var cost := maxi(1, int(t.get("energy_cost", ENERGY_COST_DEFAULT)))
	var cells := int(t.get("energy_cells", 0))
	if cells < cost:
		t["energy_cells"] = 0
		t["energy"] = 0.0
		t["energy_reload_t"] = 0.0
		t["exhausted"] = true
		return false
	cells -= cost
	t["energy_cells"] = cells
	t["energy"] = float(cells)
	if cells <= 0:
		t["energy_reload_t"] = 0.0
		t["exhausted"] = true
	return true

## 卡牌/被动的回灵：按最大格数的百分比折算成格，至少回 1 格。
func _gain_energy(t: Dictionary, amount: float) -> void:
	if amount <= 0.0 or bool(t.get("dead", false)):
		return
	var max_cells := maxi(1, int(t.get("energy_max_cells", int(t.get("energy_max", 1)))))
	var add := maxi(1, int(ceil(float(amount) / 100.0 * float(max_cells))))
	var cells := mini(max_cells, int(t.get("energy_cells", 0)) + add)
	t["energy_cells"] = cells
	t["energy"] = float(cells)
	if cells >= max_cells:
		t["energy_reload_t"] = 0.0
		t["exhausted"] = false

## 专属词条里需要「按次攒触发」的被动：赫尔墨斯多段、荷鲁斯穿透、阿波罗日轮、托尔连锁、
## 湿婆轮回冷却；孙悟空的化身按概率走。计数器每人独立，卡没拿就不触发。
func _hero_card_on_fire(t: Dictionary, target, cs: Dictionary) -> void:
	if target == null:
		return
	var hid := String(t["id"])
	var clone_chance := maxf(float(t.get("base_clone_chance", 0.0)), maxf(float(cs.get("clone_chance", 0.0)), float(cs.get("clone_chance_set", 0.0))))
	if clone_chance > 0.0 and randf() < clone_chance:
		var extra_n := 1 + int(t.get("base_clone_extra", 0)) + int(cs.get("clone_extra", 0))
		var clone_mult := maxf(0.5, float(t.get("base_clone_mult", 0.0)) + float(cs.get("clone_damage", 0.0)))
		for tg in _nearest_enemies(1 + extra_n):
			if tg != target:
				_shoot(t, tg, {}, clone_mult, false)
	if float(cs.get("passive_multi", 0.0)) <= 0.0 and not cs.has("passive_multi_delta"):
		return
	var need := 0
	match hid:
		"hermes": need = 4
		"horus": need = 2
		"apollo": need = 4
		"thor": need = 5
		"shiva": need = 3
	if need <= 0:
		return
	need = maxi(1, need + int(cs.get("passive_multi_delta", 0)))
	t["passive_multi_counter"] = int(t.get("passive_multi_counter", 0)) + 1
	if int(t["passive_multi_counter"]) < need:
		return
	t["passive_multi_counter"] = 0
	var extra := int(cs.get("passive_multi_extra", 0))
	match hid:
		"hermes":
			for tg in _nearest_enemies(1 + extra):
				_shoot(t, tg, {}, 0.6, false)
		"horus":
			_shoot(t, target, {"pierce": 1 + extra}, 1.0, false)
		"apollo":
			_shoot(t, target, {"pierce": 1 + extra, "burn_dps": 0.10, "burn_duration": 1.5}, 1.0, false)
		"thor":
			_shoot(t, target, {"chain": 2 + extra, "chain_radius": 90.0, "chain_mult": 0.55}, 1.0, false)
		"shiva":
			t["skill_cd"] = maxf(0.0, float(t["skill_cd"]) - 2.0 - float(cs.get("kill_cd_bonus", 0.0)))

func _nearest_enemy():
	# 优先打最逼近墙的怪：敌人沿 y 递增向下压墙，y 越大越靠前，故取 y 最大者。
	var best = null
	var best_y := -INF
	for e in enemies:
		if e["dead"]:
			continue
		if e["node"].position.y > best_y:
			best_y = e["node"].position.y
			best = e
	return best

## 取最逼近防线的 N 个不同敌人（普攻目标数 > 1 时用；不足则按实际数量）。
func _nearest_enemies(count: int) -> Array:
	var alive: Array = []
	for e in enemies:
		if e["dead"]:
			continue
		alive.append(e)
	alive.sort_custom(func(a, b): return a["node"].position.y > b["node"].position.y)
	return alive.slice(0, mini(count, alive.size()))

## v2 条件增伤：目标/自身状态满足时追加倍率，多个条件可叠。
func _cond_bonus_of(t: Dictionary, e: Dictionary, cond: Dictionary) -> float:
	var total := 0.0
	var now := _now_sec()
	var hp_ratio := float(e.get("hp", 0)) / maxf(1.0, float(e.get("max_hp", 1)))
	var self_ratio := float(t.get("hp", 0)) / maxf(1.0, float(t.get("hp_max", 1)))
	for key in cond:
		var v := float(cond[key])
		match String(key):
			"low_hp":
				if hp_ratio < 0.5:
					total += v
			"high_hp":
				if hp_ratio > 0.7:
					total += v
			"boss":
				if bool(e["data"].get("boss", false)) or bool(e["data"].get("elite", false)):
					total += v
			"stunned", "taunted":
				if now < float(e.get("stun_until", 0.0)):
					total += v
			"slowed":
				if now < float(e.get("slow_until", 0.0)):
					total += v
			"burning":
				if now < float(e.get("burn_until", 0.0)):
					total += v
			"knocked":
				if now < float(e.get("knock_until", 0.0)):
					total += v
			"moving":
				if now >= float(e.get("stun_until", 0.0)):
					total += v
			"self_low_hp":
				if self_ratio < 0.5:
					total += v
			"self_shielded":
				if int(t.get("shield", 0)) > 0:
					total += v
	return total

func _shoot(t: Dictionary, target: Dictionary, over: Dictionary, damage_mult: float, force_crit: bool) -> void:
	var mods := _mods_of(t)
	for k in over:
		mods[k] = over[k]
	var damage := _atk_of(t) * damage_mult
	# 后羿「射日」类：打高血目标额外增伤（执行阈值 70%）。
	var exec_bonus := float(mods.get("execute_bonus", 0.0))
	if exec_bonus > 0.0 and target != null and not target["dead"]:
		var ratio := float(target["hp"]) / maxf(1.0, float(target.get("max_hp", 1.0)))
		if ratio > 0.7:
			damage *= (1.0 + exec_bonus)
	# 条件增伤（v2 专属卡）：按目标/自身状态追加倍率，统一走同一套真实伤害。
	var cond: Dictionary = mods.get("cond_bonus", {})
	if not cond.is_empty() and target != null and not target["dead"]:
		damage *= (1.0 + _cond_bonus_of(t, target, cond))
	var crit := force_crit or (randf() < float(mods.get("crit_rate", 0.05)))
	if crit:
		damage *= (1.5 + float(mods.get("crit_dmg_mult", 0.0)))
	var style_tag := String(t["data"].get("style_tag", ""))
	var eff_type := String(t["data"].get("skill", {}).get("effect", {}).get("type", ""))
	var proj_color := AvatarArt.projectile_color(style_tag, eff_type)
	var proj_size := _projectile_size(style_tag)
	_raise_muzzle(t, 6.0, 0.15)
	var node := _make_projectile(String(t["data"].get("class", "")), style_tag, proj_color, proj_size)
	var spawn_pos: Vector2 = t["pos"]
	var rig = _rig_of(t)
	if rig != null:
		spawn_pos = rig.fire_point_global()
	node.position = spawn_pos - proj_size * 0.5
	world.add_child(node)
	projectiles.append({
		"node": node, "target": target, "damage": damage,
		"spawn": spawn_pos,
		"proj_color": proj_color,
		"shooter_id": String(t.get("id", "")),
		"shooter_class": String(t["data"].get("class", "")),
		"crit": crit, "pierce": int(mods.get("pierce", 0)),
		"explode_radius": float(mods.get("explode_radius", 0.0)) * float(mods.get("radius_mult", 1.0)),
		"explode_mult": float(mods.get("explode_mult", 0.0)),
		"chain": int(mods.get("chain", 0)),
		"chain_radius": float(mods.get("chain_radius", 90.0)),
		"chain_mult": float(mods.get("chain_mult", 0.55)),
		"slow_pct": float(mods.get("slow_pct", 0.0)),
		"slow_duration": float(mods.get("slow_duration", 0.0)),
		"burn_dps": float(mods.get("burn_dps", 0.0)),
		"burn_duration": float(mods.get("burn_duration", 0.0)),
		"stun_chance": float(mods.get("stun_chance", 0.0)),
		"stun_duration": float(mods.get("stun_duration", 0.0)),
		"milestone_shield": float(mods.get("milestone_shield", 0.0)),
		"knock_chance": float(t.get("card_stats", {}).get("knock_chance", 0.0)),
		"knockback": float(t.get("card_stats", {}).get("knockback", 60.0)) * (1.0 + float(t.get("card_stats", {}).get("knockback_mult", 0.0))),
		"stun_on_knockback": float(t.get("card_stats", {}).get("stun_on_knockback", 0.0)),
		"shield_on_knockback": float(t.get("card_stats", {}).get("shield_on_knockback", 0.0)),
		"lifesteal": float(t.get("card_stats", {}).get("lifesteal", 0.0)),
		"energy_on_hit": float(t.get("card_stats", {}).get("energy_on_hit", 0.0)),
		"enemy_atk_down": float(t.get("card_stats", {}).get("enemy_atk_down", 0.0)),
		"dot_max_stacks": float(t.get("card_stats", {}).get("dot_max_stacks", 1.0)),
		"boss_vuln_mult": float(t.get("card_stats", {}).get("boss_vuln_mult", 1.0)),
	})

func _process_projectiles(delta: float) -> void:
	var speed := 620.0
	for p in projectiles:
		if not is_instance_valid(p["node"]):
			continue
		var target = p["target"]
		var dest: Vector2
		if target != null and not target["dead"] and is_instance_valid(target["node"]):
			dest = target["node"].position + target["node"].size * 0.5
		else:
			dest = p["node"].position + Vector2(0, -1)
		var dir: Vector2 = dest - p["node"].position
		if dir.length() < 14.0:
			_hit_projectile(p, target)
			p["node"].queue_free()
			continue
		p["node"].position += dir.normalized() * speed * delta
		p["node"].rotation = dir.angle() + PI / 2.0

func _hit_projectile(p: Dictionary, target: Dictionary) -> void:
	var hit_pos: Vector2
	if target != null and not target["dead"] and is_instance_valid(target["node"]):
		hit_pos = target["node"].position + target["node"].size * 0.5
	else:
		hit_pos = p["node"].position
	var flash_col: Color = p.get("proj_color", Color(1.0, 0.9, 0.5))
	if bool(p.get("crit", false)):
		flash_col = Color(1.0, 0.95, 0.6)
	_hit_flash(hit_pos, flash_col)
	if target != null and not target["dead"]:
		_apply_damage(target, float(p["damage"]), false, String(p.get("shooter_id", "")), String(p.get("shooter_class", "")), bool(p.get("crit", false)))
		_apply_debuff(target, p)
		# v2 击退：普攻有概率把怪物往回推，并给击退方附护盾/落地眩晕。
		var kc := float(p.get("knock_chance", 0.0))
		if kc > 0.0 and randf() < kc:
			_knockback(target, float(p.get("knockback", 60.0)), String(p.get("shooter_id", "")), float(p.get("shield_on_knockback", 0.0)), float(p.get("stun_on_knockback", 0.0)))
		# 里程碑护盾通道（辉夜姬 / 雅典娜）：命中时为最低血队友附加护盾。
		var msh := float(p.get("milestone_shield", 0.0))
		if msh > 0.0:
			var low = _lowest_hp_turret()
			if low != null:
				low["shield"] = int(low.get("shield", 0)) + int(msh)
				low["shield_until"] = maxf(float(low.get("shield_until", 0.0)), _now_sec() + 3.0)
				_sync_wall_view()
		if float(p["explode_radius"]) > 0.0:
			_explode(target, float(p["explode_radius"]), float(p["damage"]) * float(p["explode_mult"]), p)
		_chain(p, target)

## 连锁：在半径内就近跳跃，伤害逐跳衰减。
func _chain(p: Dictionary, first: Dictionary) -> void:
	var jumps := int(p["chain"])
	if jumps <= 0 or first == null:
		return
	var hit: Array = [first]
	var cur = first
	for j in jumps:
		var next = _nearest_in_radius(cur, float(p["chain_radius"]), hit)
		if next == null:
			break
		var mult: float = float(p["chain_mult"]) ** (j + 1)
		if OS.is_debug_build() and not perf_silent:
			print("[chain] from=%s to=%s radius=%.0f mult=%.2f damage=%.1f" % [
				String(cur["data"].get("id", "")), String(next["data"].get("id", "")),
				float(p["chain_radius"]), mult, float(p["damage"]) * mult
			])
		_apply_damage(next, float(p["damage"]) * mult, false, String(p.get("shooter_id", "")), String(p.get("shooter_class", "")), false)
		_apply_debuff(next, p)
		hit.append(next)
		cur = next

func _nearest_in_radius(from: Dictionary, radius: float, excluded: Array):
	var best = null
	var best_d := radius
	for e in enemies:
		if e["dead"] or excluded.has(e):
			continue
		var d: float = e["node"].position.distance_to(from["node"].position)
		if d <= best_d:
			best_d = d
			best = e
	return best

func _apply_debuff(e: Dictionary, p: Dictionary) -> void:
	var now: float = _now_sec()
	if float(p["slow_pct"]) > 0.0:
		e["slow_pct"] = float(p["slow_pct"])
		e["slow_until"] = now + float(p["slow_duration"])
	if float(p["burn_dps"]) > 0.0:
		var max_stacks := maxi(1, int(p.get("dot_max_stacks", 1.0)))
		e["dot_max_stacks"] = max_stacks
		e["dot_stacks"] = mini(max_stacks, int(e.get("dot_stacks", 0)) + 1)
		e["burn_dps"] = float(p["burn_dps"]) * int(e["dot_stacks"])
		e["burn_until"] = now + float(p["burn_duration"])
	if float(p.get("stun_chance", 0.0)) > 0.0 and randf() < float(p["stun_chance"]):
		e["stun_until"] = now + float(p["stun_duration"])
	var ead := float(p.get("enemy_atk_down", 0.0))
	if ead > 0.0:
		e["atk_down_pct"] = maxf(float(e.get("atk_down_pct", 0.0)), ead)
		e["atk_down_until"] = now + 3.0
	# 易伤 / 石痕：每次命中叠 1 层，上限 5（精卫卡可 +2），3 秒未命中即清空。
	var vuln := float(p.get("vuln_on_hit", 0.0))
	if vuln > 0.0:
		var cap := int(p.get("vuln_cap", 5))
		e["vuln_stacks"] = mini(cap, int(e.get("vuln_stacks", 0)) + 1)
		e["vuln_pct"] = vuln * int(e["vuln_stacks"])
		e["vuln_until"] = now + 3.0
	var bvm := float(p.get("boss_vuln_mult", 1.0))
	if bvm > 1.0:
		e["vuln_boss_mult"] = maxf(float(e.get("vuln_boss_mult", 1.0)), bvm)

## 击退：把怪物沿进攻方向往回推（y 减小），并标记 knock_until 供条件增伤读取。
func _knockback(e: Dictionary, distance: float, by_id: String, shield_pct: float, stun_dur: float) -> void:
	if e["dead"] or distance <= 0.0:
		return
	e["node"].position.y = maxf(-60.0, float(e["node"].position.y) - distance)
	e["knock_until"] = _now_sec() + 0.6
	if stun_dur > 0.0:
		e["stun_until"] = maxf(float(e.get("stun_until", 0.0)), _now_sec() + stun_dur)
		_spawn_float(e["node"].position + e["node"].size * 0.5, "震地", Color(1.0, 0.85, 0.4), 16)
	if shield_pct > 0.0 and by_id != "":
		var t = _turret_by_id(by_id)
		if t != null and not bool(t.get("dead", false)):
			var add := maxi(1, int(round(float(t.get("hp_max", 1)) * shield_pct)))
			t["shield"] = int(t.get("shield", 0)) + add
			t["shield_until"] = maxf(float(t.get("shield_until", 0.0)), _now_sec() + 4.0)
			_spawn_float(Vector2(t["pos"].x, t["pos"].y - 106.0), "🛡+%d" % add, Color(0.55, 0.85, 1.0), 15)
	_sync_wall_view()

func _explode(origin: Dictionary, radius: float, damage: float, p: Dictionary = {}) -> void:
	for e in enemies:
		if e["dead"] or e == origin:
			continue
		if e["node"].position.distance_to(origin["node"].position) <= radius:
			_apply_damage(e, damage, false, String(p.get("shooter_id", "")), String(p.get("shooter_class", "")), false)

## 职业克制系数：先读结构化 resist_class/weak_class，缺省回退旧 passive.tag 文本映射。
func _class_mult(attacker_class: String, data: Dictionary) -> float:
	var mult := 1.0
	var resist: Dictionary = data.get("resist_class", {})
	var weak: Dictionary = data.get("weak_class", {})
	if resist.has(attacker_class):
		mult *= float(resist[attacker_class])
	elif weak.has(attacker_class):
		mult *= float(weak[attacker_class])
	else:
		var resist_m := float(DataRegistry.balance_at("combat.resist_mult", 0.60))
		var weak_m := float(DataRegistry.balance_at("combat.weak_mult", 1.30))
		var tag := String(data.get("passive", {}).get("tag", ""))
		match tag:
			"御射甲":
				if attacker_class == "ranger": mult *= resist_m
				elif attacker_class == "mage": mult *= weak_m
			"御法障":
				if attacker_class == "mage": mult *= resist_m
				elif attacker_class == "warrior": mult *= weak_m
			"御战韧":
				if attacker_class == "warrior": mult *= resist_m
				elif attacker_class == "ranger": mult *= weak_m
			"御控咒":
				if attacker_class == "control": mult *= resist_m
				elif attacker_class == "support": mult *= weak_m
			"御召斥":
				if attacker_class == "warrior": mult *= resist_m
				elif attacker_class == "control": mult *= weak_m
			"御辅盾":
				if attacker_class == "support": mult *= resist_m
				elif attacker_class == "ranger": mult *= weak_m
	return mult

## 格挡：仅对指定职业按概率完全格挡。
func _is_blocked(attacker_class: String, data: Dictionary) -> bool:
	var block: Dictionary = data.get("block", {})
	if block.is_empty() or attacker_class == "":
		return false
	var classes: Array = block.get("classes", [])
	if not classes.has(attacker_class):
		return false
	return randf() < float(block.get("chance", 0.0))

func _apply_damage(e: Dictionary, amount: float, is_dot: bool, shooter_id: String = "", attacker_class: String = "", crit: bool = false) -> void:
	if e["dead"]:
		return
	var final := amount
	var blocked := false
	if not is_dot and attacker_class != "":
		if _is_blocked(attacker_class, e["data"]):
			blocked = true
			final = 0.0
		else:
			final *= _class_mult(attacker_class, e["data"])
	# 易伤 / 石痕层数：命中后按层放大后续非 DoT 伤害。
	if not is_dot and _now_sec() < float(e.get("vuln_until", 0.0)):
		var vp := float(e.get("vuln_pct", 0.0))
		if bool(e["data"].get("boss", false)) or bool(e["data"].get("elite", false)):
			vp *= float(e.get("vuln_boss_mult", 1.0))
		final *= (1.0 + vp)
	e["hp"] = float(e["hp"]) - final

	if final > 0.0:
		total_damage += final

	if not is_dot:
		stat_hits += 1
		if final > 0.0:
			_hit_shake(e)
			_hit_flash_white(e)
		var pos: Vector2 = e["node"].position + e["node"].size * 0.5
		if blocked:
			_spawn_float(pos, "格挡", Color(0.72, 0.72, 0.72), 20)
		elif crit:
			# 暴击：金白、放大字号并加 ✦ 标识，优先于克制配色。
			_spawn_float(pos, "✦" + _fmt_dmg(final), Color(1.0, 0.95, 0.6), 28)
		else:
			var color := Color.WHITE
			if final > amount * 1.01:
				color = Color(1.0, 0.85, 0.3)   # 弱点增伤（暖色）
			elif final < amount * 0.99:
				color = Color(0.6, 0.8, 1.0)    # 抗性减伤（冷色）
			_spawn_float(pos, _fmt_dmg(final), color, 22)

	if shooter_id != "":
		var t = _turret_by_id(shooter_id)
		if t != null:
			t["deal_damage"] = float(t["deal_damage"]) + final
			if final > 0.0 and not is_dot:
				var cs: Dictionary = t.get("card_stats", {})
				var ls := float(cs.get("lifesteal", 0.0))
				if ls > 0.0:
					_heal_turret(t, maxi(1, int(round(final * ls))))
				var eoh := float(cs.get("energy_on_hit", 0.0))
				if eoh > 0.0:
					_gain_energy(t, eoh)

	if e["hp"] <= 0.0:
		_kill_enemy(e, true, shooter_id)

func _fmt_dmg(v: float) -> String:
	if v >= 1000000.0:
		return "%.1fM" % (v / 1000000.0)
	if v >= 1000.0:
		return "%.1fK" % (v / 1000.0)
	return str(int(round(v)))

# ---------- 伤害飘字 ----------

func _spawn_float(pos: Vector2, text: String, color: Color, size: int = 22) -> void:
	if not show_floats:
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.position = pos + Vector2(randf_range(-14.0, 14.0), -10.0)
	l.modulate = color
	world.add_child(l)
	var life_max: float = 2.0 if _debug else 0.8
	floats.append({ "node": l, "life": life_max, "life_max": life_max, "vy": -46.0 })

func _process_floats(delta: float) -> void:
	for f in floats:
		if not is_instance_valid(f["node"]):
			continue
		f["life"] = float(f["life"]) - delta
		f["node"].position.y += float(f["vy"]) * delta
		var life_max := float(f.get("life_max", 0.8))
		f["node"].modulate.a = clampf(float(f["life"]) / life_max, 0.0, 1.0)
	for i in range(floats.size() - 1, -1, -1):
		var f = floats[i]
		if not is_instance_valid(f["node"]) or float(f["life"]) <= 0.0:
			if is_instance_valid(f["node"]):
				f["node"].queue_free()
			floats.remove_at(i)

func _kill_enemy(e: Dictionary, killed_by_player: bool, by_id: String = "") -> void:
	if e["dead"]:
		return
	e["dead"] = true
	if e.has("hp_bar") and is_instance_valid(e["hp_bar"]):
		e["hp_bar"].queue_free()
	var node: Control = e["node"]
	if is_instance_valid(node):
		if perf_silent:
			node.queue_free()
		else:
			# 击杀消散分层：先收缩停顿 0.12s，再上浮 + 透明 + 缩小，0.28s 后释放。
			var tw := create_tween()
			tw.tween_property(node, "scale", Vector2(0.85, 0.85), 0.12)
			tw.tween_property(node, "modulate:a", 0.0, 0.28)
			tw.parallel().tween_property(node, "position:y", node.position.y - 24.0, 0.28)
			tw.parallel().tween_property(node, "scale", Vector2(0.6, 0.6), 0.28)
			tw.chain().tween_callback(node.queue_free)
	if killed_by_player:
		kills += 1
		# 击杀类三选一词条：回血 / 全队回血 / 击杀加速（阿瑞斯、普罗米修斯）。
		if by_id != "":
			_hero_card_on_kill(by_id)
		# 单只金币按本关 gold_scale 等比压缩（怪量 200 只），累计后取整，保证总掉落不膨胀。
		_gold_acc += float(e["data"].get("coin", 8)) * _level_gold_mult
		gold = int(_gold_acc)
		energy_exp += energy_per_kill
		_update_hud()
		_check_level_up()
		# 精英 / BOSS 死亡独立额外触发一次三选一（与能量升级无关）。
		if bool(e["data"].get("elite", false)) or bool(e["data"].get("boss", false)):
			_trigger_extra_choice()

## 击杀时触发的专属词条：回血、全队回血、击杀叠攻速（阿瑞斯 / 普罗米修斯）。
func _hero_card_on_kill(by_id: String) -> void:
	var t = _turret_by_id(by_id)
	if t == null or bool(t.get("dead", false)):
		return
	var cs: Dictionary = t.get("card_stats", {})
	var kh := float(cs.get("kill_heal", 0.0))
	if kh > 0.0:
		_heal_turret(t, maxi(1, int(round(float(t.get("hp_max", 1)) * kh))))
	var th := float(cs.get("team_heal_on_kill", 0.0))
	if th > 0.0:
		for t2 in turrets:
			if not bool(t2.get("dead", false)):
				_heal_turret(t2, maxi(1, int(round(float(t2.get("hp_max", 1)) * th))))
	if float(cs.get("kill_haste", 0.0)) > 0.0:
		t["kill_haste_stack"] = mini(3, int(t.get("kill_haste_stack", 0)) + 1)
	var eok := float(cs.get("energy_on_kill", 0.0))
	if eok > 0.0:
		_gain_energy(t, eok)

## 每秒类词条：自身回复、天照全队缓回、护盾自动补充（因陀罗 / 辉夜姬 / 奥丁）。
func _process_card_passives(delta: float) -> void:
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		var cs: Dictionary = t.get("card_stats", {})
		if cs.is_empty():
			continue
		var regen := float(cs.get("hp_regen", 0.0))
		if regen > 0.0:
			t["regen_acc"] = float(t.get("regen_acc", 0.0)) + float(t.get("hp_max", 1)) * regen * delta
			if float(t["regen_acc"]) >= 1.0:
				var add := int(float(t["regen_acc"]))
				t["regen_acc"] = float(t["regen_acc"]) - add
				_heal_turret(t, add)
		var shield_cap := float(cs.get("shield_max", 0.0))
		if shield_cap > 0.0:
			var interval := maxf(3.0, 10.0 + float(cs.get("shield_regen", 0.0)))
			t["shield_regen_t"] = float(t.get("shield_regen_t", 0.0)) + delta
			if float(t["shield_regen_t"]) >= interval:
				t["shield_regen_t"] = 0.0
				if float(t.get("shield", 0)) < shield_cap:
					var gain := int(minf(shield_cap, shield_cap - float(t.get("shield", 0))))
					t["shield"] = int(t.get("shield", 0)) + gain
					t["shield_until"] = _now_sec() + 999.0
					_spawn_float(Vector2(t["pos"].x, t["pos"].y - 106.0), "🛡+%d" % gain, Color(0.55, 0.85, 1.0), 16)
		var team_regen := float(cs.get("team_regen_add", 0.0))
		if team_regen > 0.0:
			t["team_regen_t"] = float(t.get("team_regen_t", 0.0)) + delta
			if float(t["team_regen_t"]) >= 5.0:
				t["team_regen_t"] = 0.0
				for t2 in turrets:
					if not bool(t2.get("dead", false)):
						_heal_turret(t2, maxi(1, int(round(float(t2.get("hp_max", 1)) * (0.01 + team_regen)))))
	_sync_wall_view()
	_update_turret_hp_bars()

## 受击小幅左右抖动（8.5：受击小幅抖动并配飘字）。
func _hit_shake(e: Dictionary) -> void:
	if perf_silent:
		return
	var node: Control = e["node"]
	if not is_instance_valid(node):
		return
	var base_x: float = node.position.x
	var tw := create_tween()
	tw.tween_property(node, "position:x", base_x - 4.0, 0.05)
	tw.tween_property(node, "position:x", base_x + 4.0, 0.05)
	tw.tween_property(node, "position:x", base_x, 0.05)

## 受击瞬间闪白一帧（提亮后恢复原色），与抖动并行叠加。
func _hit_flash_white(e: Dictionary) -> void:
	if perf_silent:
		return
	var node: Control = e["node"]
	if not is_instance_valid(node):
		return
	var tw := create_tween()
	tw.tween_property(node, "modulate", Color(1, 1, 1, 1), 0.06)
	tw.tween_property(node, "modulate", Color.WHITE, 0.08)

## 命中点扁平闪光（8.5：扁平国风符光，半透明叠加，不堆写实粒子）。
func _hit_flash(pos: Vector2, color: Color) -> void:
	if perf_silent:
		return
	var f := ColorRect.new()
	f.size = Vector2(20, 20)
	f.position = pos - Vector2(10, 10)
	f.color = color
	world.add_child(f)
	var tw := create_tween()
	tw.tween_property(f, "modulate:a", 0.0, 0.15)
	tw.chain().tween_callback(f.queue_free)

## 技能起手→收招：炮台小幅上抬后回落（释放弹道紧随其后，构成三段表现）。
## 出手前摇：炮台小幅上抬后回落（普攻 / 技能共用）；拆件小人改由 AnimationPlayer 播 attack。
func _raise_muzzle(t: Dictionary, depth: float, dur: float) -> void:
	if perf_silent:
		return
	var rig = _rig_of(t)
	if rig != null:
		rig.play_attack()
		return
	var node = t.get("node")
	if node == null or not is_instance_valid(node):
		return
	var base_y: float = node.position.y
	var tw := create_tween()
	tw.tween_property(node, "position:y", base_y - depth, dur * 0.5)
	tw.tween_property(node, "position:y", base_y, dur * 0.5)

## 技能起手→收招：幅度更大的上抬回落（释放弹道紧随其后，构成三段表现）。
func _skill_raise(t: Dictionary) -> void:
	if perf_silent:
		return
	var rig = _rig_of(t)
	if rig != null:
		rig.play_skill()
		return
	_raise_muzzle(t, 10.0, 0.27)

## 取该炮台的拆件小人；未接入或已释放则返回 null，调用方回退到旧表现。
func _rig_of(t: Dictionary):
	var rig = t.get("rig", null)
	if rig != null and is_instance_valid(rig) and rig.is_available():
		return rig
	return null

## 技能释放帧的镜头微震（GDD 8.7.5，1~2px，仅表现层，不参与数值）。
func _on_rig_skill_frame(_t: Dictionary) -> void:
	if perf_silent or _shake_busy:
		return
	_shake_busy = true
	var base: Vector2 = world.position
	var tw := create_tween()
	tw.tween_property(world, "position", base + Vector2(1.5, -1.0), 0.05)
	tw.tween_property(world, "position", base + Vector2(-1.5, 1.0), 0.05)
	tw.tween_property(world, "position", base, 0.05)
	tw.chain().tween_callback(func(): _shake_busy = false)

## 按普攻流派定投射物形状尺寸：穿透细长、爆炸偏大、暴击稍大、连击偏小。
func _projectile_size(style_tag: String) -> Vector2:
	match style_tag:
		"pierce": return Vector2(16, 6)
		"explode": return Vector2(16, 16)
		"crit": return Vector2(13, 13)
		"multishot": return Vector2(10, 10)
		"chain": return Vector2(11, 11)
		_: return Vector2(12, 12)

## 投射物外形：按职业/流派程序化区分箭矢 / 法球 / 菱形飞镖 / 方块，配色沿用流派色板。
func _make_projectile(class_id: String, style_tag: String, color: Color, size: Vector2) -> Control:
	if class_id == "ranger" or style_tag == "pierce":
		var arrow := ColorRect.new()
		arrow.size = Vector2(4, maxf(size.y, 14.0))
		arrow.color = color
		return arrow
	if class_id == "mage" or style_tag in ["burn", "chain", "slow"]:
		var orb := Panel.new()
		var d := minf(size.x, 14.0)
		orb.size = Vector2(d, d)
		orb.custom_minimum_size = Vector2(d, d)
		var orb_sb := StyleBoxFlat.new()
		orb_sb.bg_color = color
		orb_sb.set_corner_radius_all(int(d / 2.0))
		orb.add_theme_stylebox_override("panel", orb_sb)
		return orb
	if class_id == "warrior":
		var dart := ColorRect.new()
		dart.size = Vector2(10, 10)
		dart.color = color
		dart.rotation = PI / 4.0
		return dart
	var box := ColorRect.new()
	box.size = size
	box.color = color
	return box

# ---------- 技能：独立固定冷却循环自动释放 ----------

func _process_skills(delta: float) -> void:
	# 雅典娜「战阵」类词条：全队技能冷却按所有人生效的减冷却词条求和。
	var team_cd := 0.0
	for tt in turrets:
		if not bool(tt.get("dead", false)):
			team_cd += float(tt.get("card_stats", {}).get("skill_cd", 0.0))
			if int(tt.get("shield", 0)) > 0:
				team_cd += float(tt.get("card_stats", {}).get("shield_charge", 0.0))
	team_cd = clampf(team_cd, 0.0, 0.6)
	for t in turrets:
		if bool(t.get("dead", false)):
			continue  # 阵亡后技能循环停止
		if not bool(t["skill_unlocked"]):
			continue
		var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
		if String(eff.get("type", "")) == "deferred":
			continue
		var cooldown: float = float(t["data"].get("skill", {}).get("cooldown", 8.0))
		# 三选一「技能冷却」类词条：全队减冷却统一折进每人的技能循环。
		cooldown = maxf(2.0, cooldown * (1.0 - team_cd))
		if cooldown <= 0.0:
			continue
		t["skill_cd"] = float(t["skill_cd"]) + delta
		if float(t["skill_cd"]) >= cooldown:
			t["skill_cd"] = 0.0
			_trigger_skill(t, eff)

func _trigger_skill(t: Dictionary, eff: Dictionary) -> void:
	_skill_raise(t)
	var target = _nearest_enemy()
	# 六档里程碑「技能强化」统一在这里放大：倍率 / 范围 / 额外段数。
	var ms: Dictionary = t.get("mstats", {})
	var cs: Dictionary = t.get("card_stats", {})
	var s_mult := 1.0 + float(ms.get("skill_mult", 0.0)) + float(cs.get("skill_mult", 0.0))
	var s_rad := 1.0 + float(ms.get("skill_radius", 0.0)) + float(cs.get("skill_radius", 0.0))
	var s_extra := int(ms.get("skill_extra", 0.0)) + int(cs.get("skill_extra", 0.0))
	# 治疗 / 护盾 / 复活类额外吃「技能治疗量」词条。
	var heal_mult := 1.0 + float(cs.get("skill_heal_mult", 0.0))
	# 三选一「技能持续时间」：护盾/嘲讽/爆发/全队增益统一延长。
	var duration_add := float(cs.get("skill_duration", 0.0))
	if duration_add > 0.0 and eff.has("duration"):
		eff = eff.duplicate(true)
		eff["duration"] = float(eff["duration"]) + duration_add
	match String(eff.get("type", "")):
		"crit":
			if target != null:
				_shoot(t, target, { "crit": true }, 1.6 * s_mult, true)
		"explode":
			if target != null:
				_explode(target, float(eff.get("radius", 80.0)) * s_rad, _atk_of(t) * float(eff.get("damage_mult", 0.8)) * s_mult)
		"chain":
			if target != null:
				_shoot(t, target, {
					"chain": int(eff.get("jump", 2)) + s_extra,
					"chain_radius": float(eff.get("radius", 90.0)) * s_rad,
					"chain_mult": float(eff.get("chain_mult", 0.55)),
					"stun_chance": float(eff.get("stun_chance", 0.0)),
					"stun_duration": float(eff.get("stun_duration", 0.0))
				}, s_mult, false)
		"burn":
			if target != null:
				_shoot(t, target, {
					"burn_dps": float(eff.get("burn_dps", 0.0)) * s_mult,
					"burn_duration": float(eff.get("burn_duration", 0.0))
				}, 1.0, false)
		"slow":
			if target != null:
				_shoot(t, target, {
					"slow_pct": minf(0.85, float(eff.get("slow_pct", 0.0)) * s_mult),
					"slow_duration": float(eff.get("slow_duration", 0.0))
				}, 1.0, false)
		"stun":
			if target != null:
				_shoot(t, target, {
					"stun_chance": minf(0.95, float(eff.get("stun_chance", 0.0)) * s_mult),
					"stun_duration": float(eff.get("stun_duration", 0.0)),
					"slow_pct": float(eff.get("slow_pct", 0.0)) * s_mult,
					"slow_duration": float(eff.get("slow_duration", 0.0))
				}, 1.0, false)
			# 姜子牙「打神鞭·定」：眩晕单体时顺带奶一口血量最低的队友。
			_heal_lowest(float(eff.get("heal_lowest", 0.0)) * s_mult)
		"pierce":
			if target != null:
				_shoot(t, target, { "pierce": int(eff.get("pierce_count", 1)) + s_extra }, float(eff.get("damage_mult", 1.15)) * s_mult, false)
		"multishot":
			if target != null:
				_shoot(t, target, {}, 1.0, false)
				var extra := int(eff.get("extra_projectiles", 1)) + s_extra
				for i in extra:
					_shoot(t, target, {}, float(eff.get("split_mult", 0.6)), false)
		"aura_atk", "aura_speed":
			pass  # 常驻光环在解锁时累加，冷却到点无需重复触发
		"shield", "team_shield":
			_apply_shield(_scaled_eff(eff, s_mult * heal_mult))
		"team_heal":
			var heal_eff := _scaled_eff(eff, s_mult * heal_mult)
			_apply_team_heal(heal_eff)
			# 天照治疗同时加攻：复用限时增益通道。
			if float(heal_eff.get("atk_mult", 0.0)) > 0.0:
				_apply_team_buff(heal_eff)
		"team_buff":
			_apply_team_buff(_scaled_eff(eff, s_mult))
		"revive":
			_apply_revive(t, _scaled_eff(eff, s_mult * heal_mult))
		"taunt":
			var taunt_eff: Dictionary = eff.duplicate(true)
			taunt_eff["radius"] = float(eff.get("radius", 120.0)) * s_rad
			_apply_taunt(t, taunt_eff)
		"burst":
			t["burst_until"] = _now_sec() + float(eff.get("duration", 4.0)) * s_mult
			t["burst_atk_mult"] = float(eff.get("atk_mult", 0.3))
			t["burst_speed_mult"] = float(eff.get("speed_mult", 0.2))
		_:
			pass

## 技能强化：按倍率复制一份 effect，避免改动原始数据表。
func _scaled_eff(eff: Dictionary, mult: float) -> Dictionary:
	var out: Dictionary = eff.duplicate(true)
	for k in ["shield", "heal_pct", "regen_pct", "atk_mult", "dmg_reduce", "burn_dps", "slow_pct", "hp_pct"]:
		if out.has(k):
			out[k] = float(out[k]) * mult
	if out.has("hp_pct"):
		out["hp_pct"] = minf(1.0, float(out["hp_pct"]))
	return out

## 护盾 / 治疗类技能统一作用在「人」身上（5 人血量制），不再补塔血。
## 支持 team_shield（全员护盾 + 持续秒数）、heal_pct / regen_pct（按各自上限回血）。
func _apply_shield(eff: Dictionary) -> void:
	var now := _now_sec()
	var shield_amt := int(eff.get("shield", 0))
	var heal_pct := float(eff.get("heal_pct", eff.get("regen_pct", 0.0)))
	var duration := float(eff.get("duration", 6.0))
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		if heal_pct > 0.0:
			_heal_turret(t, int(round(float(t.get("hp_max", 1)) * heal_pct)))
		if shield_amt > 0:
			t["shield"] = int(t.get("shield", 0)) + shield_amt
			t["shield_until"] = now + duration
	_sync_wall_view()
	_update_turret_hp_bars()
	_update_hud()

## 全队回血（天照）：按各自生命上限的百分比回复。
func _apply_team_heal(eff: Dictionary) -> void:
	var pct := float(eff.get("heal_pct", 0.2))
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		_heal_turret(t, int(round(float(t.get("hp_max", 1)) * pct)))
	_sync_wall_view()
	_update_turret_hp_bars()
	_update_hud()

## 全队限时增益（雅典娜）：攻击加成走 _team_buff_atk，减伤下放到每名英雄。
func _apply_team_buff(eff: Dictionary) -> void:
	var now := _now_sec()
	var dur := float(eff.get("duration", 5.0))
	_team_buff_atk = float(eff.get("atk_mult", 0.0))
	_team_buff_until = now + dur
	var reduce := float(eff.get("dmg_reduce", 0.0))
	if reduce > 0.0:
		for t in turrets:
			if bool(t.get("dead", false)):
				continue
			t["dmg_reduce"] = maxf(float(t.get("dmg_reduce", 0.0)), reduce)
			t["dmg_reduce_until"] = now + dur

## 复活（奥丁英灵殿）：拉起一名阵亡队友，按 charges 限次。
func _apply_revive(t: Dictionary, eff: Dictionary) -> void:
	if int(t.get("revive_charges", 0)) <= 0:
		return
	var cs: Dictionary = t.get("card_stats", {})
	if _revive_one(float(eff.get("hp_pct", 0.5)) + float(cs.get("revive_hp_add", 0.0))):
		t["revive_charges"] = int(t["revive_charges"]) - 1

## 治疗量最低的存活队友（姜子牙伴生奶）。
func _heal_lowest(pct: float) -> void:
	if pct <= 0.0:
		return
	var best = null
	var best_ratio := 1.01
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		var ratio := float(t.get("hp", 0)) / maxf(1.0, float(t.get("hp_max", 1)))
		if ratio < best_ratio:
			best_ratio = ratio
			best = t
	if best != null:
		_heal_turret(best, int(round(float(best.get("hp_max", 1)) * pct)))
		_sync_wall_view()
		_update_turret_hp_bars()
		_update_hud()

## 血量比例最低的存活英雄（治疗 / 护盾类效果统一用这个选靶）。
func _lowest_hp_turret():
	var best = null
	var best_ratio := 1.01
	for t in turrets:
		if bool(t.get("dead", false)):
			continue
		var ratio := float(t.get("hp", 0)) / maxf(1.0, float(t.get("hp_max", 1)))
		if ratio < best_ratio:
			best_ratio = ratio
			best = t
	return best

## 嘲讽（李靖宝塔）：半径内怪物改打这名英雄，并在持续时间内给他减伤。
func _apply_taunt(t: Dictionary, eff: Dictionary) -> void:
	var radius := float(eff.get("radius", 120.0))
	var dur := float(eff.get("duration", 3.0))
	var now := _now_sec()
	var cs: Dictionary = t.get("card_stats", {})
	var reduce := float(eff.get("tower_reduce", 0.0)) + float(cs.get("taunt_reduce", 0.0))
	if reduce > 0.0:
		t["dmg_reduce"] = maxf(float(t.get("dmg_reduce", 0.0)), minf(0.75, reduce))
		t["dmg_reduce_until"] = now + dur
	var center: Vector2 = t["pos"]
	var picked: Array = []
	for e in enemies:
		if e["dead"]:
			continue
		if e["node"].position.distance_to(center) <= radius:
			picked.append(e)
	picked.sort_custom(func(a, b): return a["node"].position.distance_to(center) < b["node"].position.distance_to(center))
	var max_count := 3 + int(cs.get("taunt_extra", 0))
	for i in mini(max_count, picked.size()):
		picked[i]["stun_until"] = maxf(float(picked[i].get("stun_until", 0.0)), now + dur)
	_spawn_float(Vector2(t["pos"].x, t["pos"].y - 132.0), "镇！", Color(1.0, 0.85, 0.35), 24)

# ---------- 三选一英雄牌 ----------

func _check_level_up() -> void:
	# 面板已弹出（战斗暂停）时，同帧后续击杀不再叠加弹窗；残余能量留待恢复后结算。
	if not _running:
		return
	while energy_level < _energy_level_cap:
		var need := energy_level + 1  # 线性递增阈值：第 level+1 级需 (level+1) 点能量
		if energy_exp < need:
			break
		energy_exp -= need
		energy_level += 1
		_open_skill_choice()
		return  # 弹一次，剩余能量待战斗恢复后继续结算

## 精英 / BOSS 死亡的额外三选一；面板已开着时记为待处理，恢复后再弹。
func _trigger_extra_choice() -> void:
	if not _running:
		_extra_choice_pending = true
		return
	_open_skill_choice()

## 候选池只从己方上阵英雄的专属卡池（hero_cards.json v2）派生：
## 每人 10 张（普攻增伤3/普攻形态3/流派专精3/主技能解锁1），共 250 张；
## 每张唯一，拿过不再出现；不设 tier 递进；技能解锁牌 5 级后可出、解锁后不再出。
func _roll_card_options() -> Array:
	var pool: Array = []
	for t in turrets:
		var hid := String(t["id"])
		var lv := GameState.hero_level(hid)
		var taken: Dictionary = t.get("taken_cards", {})
		for def in DataRegistry.hero_cards(hid):
			var cid := String(def.get("id", ""))
			if cid != "" and bool(taken.get(cid, false)):
				continue
			var line := String(def.get("line", ""))
			if line == "skill":
				if bool(t["skill_unlocked"]):
					continue
				if lv < int(GameState.HERO_SKILL_UNLOCK_LEVEL):
					continue
				var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
				if String(eff.get("type", "")) == "deferred":
					continue
			pool.append(_make_card(t, def))
	pool.shuffle()
	# 兜底：所有人都拿完卡时补通用普攻增幅，避免空面板卡住战斗。
	if turrets.size() > 0:
		while pool.size() < 3:
			pool.append(_fallback_card(turrets[0]))
	var opts: Array = pool.slice(0, mini(3, pool.size()))
	if OS.is_debug_build() and not perf_silent:
		var bits := PackedStringArray()
		for c in opts:
			bits.append("%s:%s" % [String(c.get("hero_id", "")), String(c.get("card_id", ""))])
		print("[cards] options ", " | ".join(bits))
	return opts

const CARD_LINE_LABEL := {
	"normal_damage": "普攻增伤", "normal_form": "普攻形态",
	"passive": "流派专精", "skill": "技能",
}
const CARD_RARITY_LABEL := {1: "蓝", 2: "紫", 3: "金", 4: "红"}

## 单张专属词条牌：只写该英雄自己的名字/描述/数值，不再跨人复用通用文案。
func _make_card(t: Dictionary, def: Dictionary) -> Dictionary:
	var data: Dictionary = t["data"]
	var line := String(def.get("line", "normal_damage"))
	var rarity := int(def.get("rarity", 1))
	var is_skill := line == "skill"
	var kind := "unlock" if is_skill else line
	var label := String(CARD_LINE_LABEL.get(line, "强化"))
	var desc := String(def.get("desc", ""))
	if is_skill:
		desc = "%s（仅此一次，选中后才能释放）" % desc
	return {
		"hero_id": String(t["id"]),
		"emoji": String(data.get("emoji", "⭐")),
		"name": String(data.get("name", "")),
		"rarity": rarity,
		"class": String(data.get("class", "")),
		"portrait": String(data.get("portrait", "")),
		"kind": kind,
		"kind_label": "技能·解锁" if is_skill else "%s·%s" % [label, String(CARD_RARITY_LABEL.get(rarity, ""))],
		"card_id": String(def.get("id", "")),
		"card_name": String(def.get("name", "")),
		"tag": String(def.get("name", "")),
		"desc": desc,
		"tier": 0,
		"effect": def.get("effect", {}),
	}

## 技能解锁牌：一次性，把该英雄的三技能槽真正点亮。
func _make_unlock_card(t: Dictionary) -> Dictionary:
	var data: Dictionary = t["data"]
	var skill: Dictionary = data.get("skill", {})
	return {
		"hero_id": String(t["id"]),
		"emoji": String(data.get("emoji", "⭐")),
		"name": String(data.get("name", "")),
		"rarity": 4,
		"class": String(data.get("class", "")),
		"portrait": String(data.get("portrait", "")),
		"kind": "unlock",
		"kind_label": "技能·解锁",
		"card_name": String(skill.get("name", "本命神通")),
		"tag": String(skill.get("tag", "技能")),
		"desc": "%s（仅此一次，选中后才能释放）" % String(skill.get("desc", "")),
		"tier": 0,
		"effect": {},
	}

func _fallback_card(t: Dictionary) -> Dictionary:
	var data: Dictionary = t["data"]
	return {
		"hero_id": String(t["id"]),
		"emoji": String(data.get("emoji", "⭐")),
		"name": String(data.get("name", "")),
		"rarity": 1,
		"class": String(data.get("class", "")),
		"portrait": String(data.get("portrait", "")),
		"kind": "normal",
		"kind_label": "普攻·蓝",
		"card_name": "勤修不辍",
		"tag": "勤修不辍",
		"desc": "普攻伤害 +15%（可叠加）",
		"tier": 0,
		"effect": {"atk_mult": 0.15},
	}

func _open_skill_choice() -> void:
	if not _running:
		return
	choice_count += 1
	choice_at_kills.append(kills)
	_running = false
	get_tree().paused = true
	var options := _roll_card_options()
	if options.is_empty():
		_on_skill_picked({})
		return
	if auto_replay:
		# 自动化复验：自动选第一张，不弹出选牌面板（仅无头压测/诊断开启，普通局正常弹三选一）。
		_on_skill_picked(options[0])
		return
	var scene := load("res://scenes/battle/skill_choice.tscn")
	if scene == null:
		_on_skill_picked({})
		return
	var panel: Node = scene.instantiate()
	add_child(panel)
	panel.setup(options, _on_skill_picked, self)

## 三选一刷新：整局共享次数；可刷新时扣 1 次并重洗三张。
func can_reroll() -> bool:
	return reroll_left > 0

func reroll_options() -> Array:
	if reroll_left > 0:
		reroll_left -= 1
	return _roll_card_options()

func _on_skill_picked(card: Dictionary) -> void:
	if not card.is_empty():
		_apply_card(card)
	get_tree().paused = false
	_running = true
	# 面板期间积压的精英/BOSS 额外触发，恢复后接着弹；额外牌选完回到本函数再续接能量升级。
	if _extra_choice_pending:
		_extra_choice_pending = false
		_open_skill_choice()
		return
	# 续接结算打断前积攒的残余能量：够下一级就接着弹升级牌，避免等级被节流成每杀一只一级、残余经验不兑现。
	_check_level_up()

func _apply_card(card: Dictionary) -> void:
	var t = _turret_by_id(String(card.get("hero_id", "")))
	if t == null:
		return
	var cid := String(card.get("card_id", ""))
	var taken: Dictionary = t.get("taken_cards", {})
	if cid != "" and bool(taken.get(cid, false)):
		return
	if OS.is_debug_build() and not perf_silent:
		print("[cards] pick ", cid, " hero=", String(card.get("hero_id", "")), " taken=", taken.size())
	var kind := String(card.get("kind", ""))
	if kind == "unlock":
		_unlock_skill(t)
		if cid != "":
			taken[cid] = true
			t["taken_cards"] = taken
		return
	var eff: Dictionary = card.get("effect", {})
	_apply_card_effect(t, eff)
	if cid != "":
		taken[cid] = true
		t["taken_cards"] = taken

## 把一张词条的效果累进该英雄自己的 card_stats；同一通道可叠，互不串人。
func _apply_card_effect(t: Dictionary, eff: Dictionary) -> void:
	var cs: Dictionary = t["card_stats"]
	for k in eff:
		var v = eff[k]
		if k == "hp":
			# 生命上限按比例加，当前血同步加上，避免拿卡瞬间变残血。
			var add := int(round(float(t["hp_max"]) * float(v)))
			t["hp_max"] = int(t["hp_max"]) + add
			t["hp"] = int(t["hp"]) + add
		elif k == "team_atk_add":
			_team_atk_mult += float(v)
		elif k == "team_speed_add":
			_team_speed_mult += float(v)
		elif k == "shield_regen":
			# 存的是「相对于 10 秒的间隔修正」（因陀罗 -4 秒 → 6 秒）。
			cs[k] = float(cs.get(k, 0.0)) + float(v)
		elif k == "skill_extra":
			cs[k] = float(cs.get(k, 0.0)) + float(v)
			# 奥丁「英灵殿」：额外段数在复活技上换算成额外复活次数。
			if String(t["data"].get("skill", {}).get("effect", {}).get("type", "")) == "revive":
				t["revive_charges"] = int(t.get("revive_charges", 0)) + int(v)
		elif k == "cond_bonus":
			var cb: Dictionary = cs.get("cond_bonus", {})
			for ck in v:
				cb[ck] = float(cb.get(ck, 0.0)) + float(v[ck])
			cs["cond_bonus"] = cb
		else:
			cs[k] = float(cs.get(k, 0.0)) + float(v)
	_sync_wall_view()
	_update_turret_hp_bars()

## 技能槽一次性点亮：光环类立即并入全队，其余走冷却循环自动释放。
func _unlock_skill(t: Dictionary) -> void:
	if bool(t.get("skill_unlocked", false)):
		return
	t["skill_unlocked"] = true
	t["skill_cd"] = 0.0
	var eff: Dictionary = t["data"].get("skill", {}).get("effect", {})
	match String(eff.get("type", "")):
		"aura_atk":
			_team_atk_mult += float(eff.get("atk_mult", 0.0))
		"aura_speed":
			_team_speed_mult += float(eff.get("speed_mult", 0.0))

func _turret_by_id(hero_id: String):
	for t in turrets:
		if String(t["id"]) == hero_id:
			return t
	return null

# ---------- 结算 ----------

func _check_end() -> void:
	if not _running:
		return
	# 5 人血量制：全队阵亡直接判负（不必等怪物清场）。
	if _all_turrets_dead():
		_finish(false)
		return
	if not spawn_queue.is_empty():
		return
	var any_alive := false
	for e in enemies:
		if not e["dead"]:
			any_alive = true
			break
	if not any_alive:
		_finish(true)

const MAIN_SCENE := "res://scenes/main/main.tscn"
const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

func _finish(victory: bool) -> void:
	if not _running:
		return
	_running = false
	var rewards := {
		"coin": gold if victory else int(gold * 0.3),
		"victory": victory
	}
	if victory:
		var mat := _stage_material_reward()
		rewards["essence"] = mat["essence"]
		rewards["ore"] = mat["ore"]
	else:
		# 失败不折算材料（对齐失败仅金币 30% 口径）。
		rewards["essence"] = 0
		rewards["ore"] = 0
	battle_finished.emit(victory, rewards)
	_show_result(victory, rewards)

## 关卡占位材料奖励：普通关仙元/陨铁各 1，BOSS 关各 +1；数值为占位初值，后续调平衡。
## 后续可下沉到 levels.json 的 reward_essence / reward_ore 字段按关配置。
func _stage_material_reward() -> Dictionary:
	var essence: int = int(level.get("reward_essence", 1))
	var ore: int = int(level.get("reward_ore", 1))
	if String(level.get("boss_id", "")) != "":
		essence += 1
		ore += 1
	return { "essence": essence, "ore": ore }

func _show_result(victory: bool, rewards: Dictionary) -> void:
	var layer := Control.new()
	add_child(layer)
	_make_fullscreen(layer)

	var mask := ColorRect.new()
	mask.color = Color(0.05, 0.05, 0.12, 0.8)
	layer.add_child(mask)
	_make_fullscreen(mask)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_stylebox())
	card.position = Vector2(100, 480)
	card.custom_minimum_size = Vector2(520, 300)
	layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 20)
	card.add_child(vb)

	var title := Label.new()
	title.text = "🎉 妖潮击退" if victory else "💔 全员阵亡"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.modulate = Color(1.0, 0.84, 0.20) if victory else Color(1.0, 0.6, 0.6)
	vb.add_child(title)

	var reward := Label.new()
	reward.text = "获得 🪙 %d" % int(rewards.get("coin", 0))
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward.add_theme_font_size_override("font_size", 22)
	reward.modulate = Color(0.9, 0.9, 0.95)
	vb.add_child(reward)

	var mat_parts: Array[String] = []
	var mat_essence := int(rewards.get("essence", 0))
	var mat_ore := int(rewards.get("ore", 0))
	if mat_essence > 0:
		mat_parts.append("🌀 仙元 +%d" % mat_essence)
	if mat_ore > 0:
		mat_parts.append("🪨 陨铁 +%d" % mat_ore)
	if not mat_parts.is_empty():
		var mat := Label.new()
		mat.text = "材料：" + "　".join(mat_parts)
		mat.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mat.add_theme_font_size_override("font_size", 18)
		mat.modulate = Color(0.82, 0.86, 0.95)
		vb.add_child(mat)

	var stats := Label.new()
	var stage_no := int(level.get("stage", _run_stage))
	stats.text = "第 %d 关 · 击杀 %d · 存活 %d/%d · 血量 %d/%d" % [
		stage_no, kills, _alive_count(), turrets.size(), wall_hp, wall_max
	]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_font_size_override("font_size", 18)
	stats.modulate = Color(0.75, 0.78, 0.85)
	vb.add_child(stats)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	vb.add_child(row)

	var max_stage := DataRegistry.levels().size()
	var is_last_stage: bool = GameState.stage_progress >= max_stage

	if victory and _run_stage >= GameState.stage_progress and not is_last_stage:
		var next := Button.new()
		next.text = "下一关"
		next.custom_minimum_size = Vector2(200, 72)
		next.add_theme_font_size_override("font_size", 24)
		next.modulate = Color(1.0, 0.84, 0.20)
		next.pressed.connect(_on_next.bind(rewards))
		row.add_child(next)
	elif not victory:
		var retry := Button.new()
		retry.text = "原地重试"
		retry.custom_minimum_size = Vector2(200, 72)
		retry.add_theme_font_size_override("font_size", 24)
		retry.pressed.connect(_on_retry)
		row.add_child(retry)

	var back := Button.new()
	back.text = "返回主城"
	back.custom_minimum_size = Vector2(200, 72)
	back.add_theme_font_size_override("font_size", 24)
	back.pressed.connect(_on_exit.bind(victory, rewards))
	row.add_child(back)

## 结算本局奖励：加币与材料；胜利且允许推进时 stage+1；存档。
func _settle(victory: bool, rewards: Dictionary, advance: bool) -> void:
	GameState.add_resource("coin", int(rewards.get("coin", 0)))
	GameState.add_resource("essence", int(rewards.get("essence", 0)))
	GameState.add_resource("ore", int(rewards.get("ore", 0)))
	if victory and advance and _run_stage >= GameState.stage_progress:
		var max_stage := DataRegistry.levels().size()
		if GameState.stage_progress < max_stage:
			GameState.stage_progress += 1
	SaveManager.save_game()

## 下一关：结算本局胜利奖励并推进进度，重开战斗进入下一关。
func _on_next(rewards: Dictionary) -> void:
	_settle(true, rewards, true)
	# 进度已推进，下一关按新进度关进入，不再沿用旧选关。
	GameState.pending_stage = 0
	get_tree().call_deferred("change_scene_to_file", BATTLE_SCENE)

## 原地重试：不发奖励、不推进度，直接重开本关，避免刷币。
func _on_retry() -> void:
	# 重开仍打本局同一关，把关卡号再带给新战斗场景。
	GameState.pending_stage = _run_stage
	get_tree().call_deferred("change_scene_to_file", BATTLE_SCENE)

func _on_exit(victory: bool, rewards: Dictionary) -> void:
	_settle(victory, rewards, victory)
	# 回主城后由主界面按进度关重置选关，清空临时选关。
	GameState.pending_stage = 0
	get_tree().call_deferred("change_scene_to_file", MAIN_SCENE)

# ---------- HUD ----------

func _build_hud() -> void:
	_wall_label = Label.new()
	_wall_label.position = Vector2(16, 16)
	_wall_label.add_theme_font_size_override("font_size", 20)
	hud.add_child(_wall_label)

	_wall_bar = ColorRect.new()
	_wall_bar.position = Vector2(16, 46)
	_wall_bar.size = Vector2(240, 16)
	_wall_bar.color = Color(0.3, 0.85, 0.4)
	hud.add_child(_wall_bar)

	_wave_label = Label.new()
	_wave_label.position = Vector2(260, 16)
	_wave_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(_wave_label)

	_gold_label = Label.new()
	_gold_label.position = Vector2(560, 16)
	_gold_label.add_theme_font_size_override("font_size", 18)
	hud.add_child(_gold_label)

	_time_label = Label.new()
	_time_label.position = Vector2(560, 46)
	_time_label.add_theme_font_size_override("font_size", 15)
	hud.add_child(_time_label)

	var pause_btn := Button.new()
	pause_btn.text = "⏸"
	pause_btn.position = Vector2(16, 74)
	pause_btn.size = Vector2(56, 44)
	pause_btn.add_theme_font_size_override("font_size", 22)
	pause_btn.pressed.connect(_open_pause)
	hud.add_child(pause_btn)

	_speed_btn = Button.new()
	_speed_btn.text = "x1"
	_speed_btn.position = Vector2(84, 74)
	_speed_btn.size = Vector2(64, 44)
	_speed_btn.add_theme_font_size_override("font_size", 20)
	_speed_btn.pressed.connect(_toggle_speed)
	hud.add_child(_speed_btn)

	var stats_btn := Button.new()
	stats_btn.text = "📊"
	stats_btn.position = Vector2(156, 74)
	stats_btn.size = Vector2(64, 44)
	stats_btn.add_theme_font_size_override("font_size", 22)
	stats_btn.pressed.connect(_toggle_stats_panel)
	hud.add_child(stats_btn)

	# 顶部“悟道”= 击杀累积的三选一升级条；英雄脚下的“灵力”= 普攻格数，两套独立。
	_energy_label = Label.new()
	_energy_label.position = Vector2(260, 46)
	_energy_label.add_theme_font_size_override("font_size", 16)
	hud.add_child(_energy_label)

	_energy_bar = ColorRect.new()
	_energy_bar.position = Vector2(360, 50)
	_energy_bar.size = Vector2(200, 12)
	_energy_bar.color = Color(0.5, 0.7, 1.0)
	hud.add_child(_energy_bar)

	_update_hud()

func _update_hud() -> void:
	if not is_instance_valid(_wall_label):
		return
	var shield_text := ("  🛡%d" % wall_shield) if wall_shield > 0 else ""
	_wall_label.text = "存活 %d/%d · 血量 %d/%d%s" % [_alive_count(), turrets.size(), wall_hp, wall_max, shield_text]
	_wave_label.text = "第 %d 关 · 妖 %d/%d" % [int(level.get("stage", _run_stage)), kills, _total_mobs]
	_gold_label.text = "🪙 %d" % gold
	if is_instance_valid(_wall_bar):
		var ratio := clampf(float(wall_hp) / float(maxi(1, wall_max)), 0.0, 1.0)
		_wall_bar.size.x = 240.0 * ratio
		_wall_bar.color = Color(0.3, 0.85, 0.4) if ratio > 0.4 else Color(0.9, 0.3, 0.3)
	_update_turret_hp_bars()
	if is_instance_valid(_energy_label):
		_energy_label.text = "悟道 Lv.%d/%d" % [energy_level, _energy_level_cap]
	if is_instance_valid(_energy_bar):
		var full := energy_level >= _energy_level_cap
		var need := float(energy_level + 1)
		var eratio := 1.0 if full else clampf(energy_exp / need, 0.0, 1.0)
		_energy_bar.size.x = 200.0 * eratio

# ---------- 倍速 ----------

func _toggle_speed() -> void:
	speed_mult = 2.0 if speed_mult < 1.5 else 1.0
	_apply_speed_btn_style()

func _apply_speed_btn_style() -> void:
	if not is_instance_valid(_speed_btn):
		return
	var fast := speed_mult > 1.5
	_speed_btn.text = "x2" if fast else "x1"
	if fast:
		# 2× 高亮：暖金底 + 圆角，提示当前处于双倍速。
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.84, 0.20, 0.92)
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_right = 10
		sb.corner_radius_bottom_left = 10
		_speed_btn.add_theme_stylebox_override("normal", sb)
		_speed_btn.add_theme_stylebox_override("hover", sb)
		_speed_btn.add_theme_stylebox_override("pressed", sb)
		_speed_btn.modulate = Color(1.0, 0.98, 0.9)
	else:
		_speed_btn.remove_theme_stylebox_override("normal")
		_speed_btn.remove_theme_stylebox_override("hover")
		_speed_btn.remove_theme_stylebox_override("pressed")
		_speed_btn.modulate = Color.WHITE

# ---------- 伤害统计面板 ----------

func _toggle_stats_panel() -> void:
	if _stats_panel != null and is_instance_valid(_stats_panel):
		_stats_panel.queue_free()
		_stats_panel = null
		return
	_build_stats_panel()

func _build_stats_panel() -> void:
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_make_fullscreen(panel)
	_stats_panel = panel

	var box := PanelContainer.new()
	box.position = Vector2(150, 190)
	box.custom_minimum_size = Vector2(420, 430)
	panel.add_child(box)
	# 美术定版 8.4：深靛蓝底、圆角、鎏金细边。
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.20, 0.96)
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_right = 16
	sb.corner_radius_bottom_left = 16
	sb.border_color = Color(1.0, 0.84, 0.20, 0.8)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	box.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)

	var title_row := HBoxContainer.new()
	vb.add_child(title_row)
	var title := Label.new()
	title.text = "📊 伤害统计"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.modulate = Color(1.0, 0.84, 0.20)
	title_row.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(48, 48)
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.pressed.connect(_toggle_stats_panel)
	title_row.add_child(close_btn)

	var overview := Label.new()
	overview.text = "总伤害 %s　击杀 %d　🪙 %d" % [_fmt_dmg(total_damage), kills, gold]
	overview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overview.add_theme_font_size_override("font_size", 18)
	vb.add_child(overview)

	var total := 0.0
	for t in turrets:
		total += float(t["deal_damage"])
	var max_dmg := 0.0
	for t in turrets:
		max_dmg = maxf(max_dmg, float(t["deal_damage"]))

	for t in turrets:
		var dmg := float(t["deal_damage"])
		var pct := (dmg / total * 100.0) if total > 0.0 else 0.0
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vb.add_child(row)

		var avatar := Label.new()
		avatar.text = String(t["data"].get("emoji", "⭐"))
		avatar.add_theme_font_size_override("font_size", 26)
		row.add_child(avatar)

		var info := VBoxContainer.new()
		row.add_child(info)
		var name_l := Label.new()
		name_l.text = "%s  Lv.%d" % [String(t["data"].get("name", "")), int(t["atk_stack"]) + 1]
		name_l.add_theme_font_size_override("font_size", 18)
		info.add_child(name_l)
		var bar_bg := ColorRect.new()
		bar_bg.size = Vector2(220, 14)
		bar_bg.color = Color(0.2, 0.2, 0.28)
		info.add_child(bar_bg)
		if max_dmg > 0.0:
			var bar := ColorRect.new()
			bar.size = Vector2(220.0 * dmg / max_dmg, 14)
			bar.color = Color(0.9, 0.35, 0.3)
			bar_bg.add_child(bar)

		var stat := Label.new()
		stat.text = "%.0f%%\n%s" % [pct, _fmt_dmg(dmg)]
		stat.custom_minimum_size = Vector2(90, 0)
		stat.add_theme_font_size_override("font_size", 16)
		row.add_child(stat)

# ---------- 暂停面板 ----------

func _open_pause() -> void:
	if not _running:
		return
	_running = false
	get_tree().paused = true
	_build_pause_panel()

func _resume_battle() -> void:
	if _pause_panel != null and is_instance_valid(_pause_panel):
		_pause_panel.queue_free()
		_pause_panel = null
	_exit_dlg = null
	get_tree().paused = false
	_running = true

## 全屏层统一入口：战斗根节点是 Node2D，顶级 Control 算不出父级锚点区尺寸，
## 只设 anchors 会得到 0×0 遮罩；这里直接按视口尺寸铺满。
func _make_fullscreen(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0
	c.position = Vector2.ZERO
	c.size = get_viewport_rect().size

func _card_stylebox() -> StyleBoxFlat:
	# 8.4 定版：深靛蓝底 + 鎏金细边 + 圆角。
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.20, 0.96)
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_right = 16
	sb.corner_radius_bottom_left = 16
	sb.border_color = Color(1.0, 0.84, 0.20, 0.8)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	return sb

func _build_pause_panel() -> void:
	var panel := Control.new()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(panel)
	_make_fullscreen(panel)
	_pause_panel = panel

	var mask := ColorRect.new()
	mask.color = Color(0.05, 0.05, 0.12, 0.7)
	panel.add_child(mask)
	_make_fullscreen(mask)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_stylebox())
	card.position = Vector2(100, 490)
	card.custom_minimum_size = Vector2(520, 300)
	panel.add_child(card)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 18)
	card.add_child(vb)

	var title := Label.new()
	title.text = "⏸ 暂停中"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Color(1.0, 0.84, 0.20)
	vb.add_child(title)

	var toggles := HBoxContainer.new()
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	toggles.add_theme_constant_override("separation", 12)
	vb.add_child(toggles)
	_add_toggle(toggles, "音效", AudioManager.sfx_on, func(on): AudioManager.set_sfx_enabled(on))
	_add_toggle(toggles, "音乐", AudioManager.bgm_on, func(on): AudioManager.set_bgm_enabled(on))
	_add_toggle(toggles, "飘字", show_floats, func(on): show_floats = on)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 24)
	vb.add_child(btns)

	var exit_btn := Button.new()
	exit_btn.text = "退出"
	exit_btn.custom_minimum_size = Vector2(180, 72)
	exit_btn.add_theme_font_size_override("font_size", 24)
	exit_btn.pressed.connect(_confirm_exit_dialog)
	btns.add_child(exit_btn)

	var resume_btn := Button.new()
	resume_btn.text = "继续"
	resume_btn.custom_minimum_size = Vector2(180, 72)
	resume_btn.add_theme_font_size_override("font_size", 24)
	resume_btn.pressed.connect(_resume_battle)
	btns.add_child(resume_btn)

func _add_toggle(parent: Container, label: String, on: bool, apply: Callable) -> void:
	var btn := Button.new()
	btn.text = "%s：%s" % [label, "开" if on else "关"]
	btn.custom_minimum_size = Vector2(92, 64)
	btn.add_theme_font_size_override("font_size", 16)
	var state := { "on": on }
	btn.pressed.connect(func():
		state["on"] = not bool(state["on"])
		apply.call(bool(state["on"]))
		btn.text = "%s：%s" % [label, "开" if state["on"] else "关"]
	)
	parent.add_child(btn)

func _confirm_exit_dialog() -> void:
	# 防重入：重复点「退出」不再叠第二层遮罩，否则上层 dim 会吃掉下层按钮的点击。
	if _exit_dlg != null and is_instance_valid(_exit_dlg):
		return
	var dlg := Control.new()
	dlg.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_panel.add_child(dlg)
	_make_fullscreen(dlg)
	_exit_dlg = dlg
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dlg.add_child(dim)
	_make_fullscreen(dim)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _card_stylebox())
	box.position = Vector2(120, 540)
	box.custom_minimum_size = Vector2(480, 200)
	dlg.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	box.add_child(vb)
	var msg := Label.new()
	msg.text = "退出本局？当前奖励将按失败结算。"
	msg.add_theme_font_size_override("font_size", 20)
	vb.add_child(msg)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	vb.add_child(row)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.custom_minimum_size = Vector2(150, 60)
	cancel.pressed.connect(dlg.queue_free)
	row.add_child(cancel)
	var ok := Button.new()
	ok.text = "确认退出"
	ok.custom_minimum_size = Vector2(150, 60)
	ok.pressed.connect(_confirm_exit)
	row.add_child(ok)

func _confirm_exit() -> void:
	get_tree().paused = false
	# 中途退出按失败结算：金币折算 30%，与 _finish(false) 失败口径一致。
	_on_exit(false, { "coin": int(gold * 0.3), "victory": false })
