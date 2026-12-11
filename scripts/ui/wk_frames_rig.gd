extends Node2D
## 孙悟空 · 7 帧序列帧战斗小人（Sprite2D 换图，不做拆件）
## 素材：assets/heroes/wukong_frames/wk_00..06.png（1024² 透明底，脚底统一对齐）
## 帧序：00 站桩 / 01 起手 / 02 蓄力 / 03 横扫（金光+火星）/ 04 推棒（尾焰）/ 05 收势 / 06 站定
## 播放：6 fps（用户指定）；普攻播 01→06 后回 00 站桩；每发普攻重新起手
## 对外接口与 hero_rig.gd 一致：is_available / play_attack / play_skill / fire_point_global / attack_frame / skill_frame

signal attack_frame
signal skill_frame

const ART_DIR := "res://assets/heroes/wukong_frames/"
const FRAME_COUNT := 7
## 用户指定 6 fps
const FPS := 6.0
## 贴图内角色高度（含翎子）与锚点：脚底 = 法阵圆心
const ART_H := 620.0
const ART_CX := 512.0
const ART_FEET := 880.0
## 战斗中目标身高：1280 × 8.4% ≈ 108px，略放大到 116 保证辨识度
const CHAR_H := 116.0
## 横扫帧（金光那一下）下标，用来抛 attack_frame / 镜头微震
const HIT_INDEX := 3
const IDLE_INDEX := 0

var _tex: Array = []
var _sprite: Sprite2D
var _fire: Node2D
var _built := false

var _t := 0.0
var _idx := IDLE_INDEX
var _prev_idx := IDLE_INDEX
var _mode := "idle"          # idle / attack / skill
var _pulse := 0.0


func is_available() -> bool:
	return _built


func _ready() -> void:
	for i in FRAME_COUNT:
		var p := "%swk_%02d.png" % [ART_DIR, i]
		if not ResourceLoader.exists(p):
			push_warning("[wk_frames] 缺少序列帧：" + p)
			return
		_tex.append(load(p))
	if _tex.size() < FRAME_COUNT:
		return

	var s := CHAR_H / ART_H
	_sprite = Sprite2D.new()
	_sprite.name = "Art"
	_sprite.centered = false
	# offset 用像素写死轴心：贴图的脚底点 (512,880) 对齐节点原点，缩放后依然踩在炮台位
	_sprite.offset = Vector2(-ART_CX, -ART_FEET)
	_sprite.scale = Vector2(s, s)
	_sprite.texture = _tex[IDLE_INDEX]
	add_child(_sprite)

	_fire = Node2D.new()
	_fire.name = "FirePoint"
	_fire.position = Vector2(46, -62)
	add_child(_fire)

	_built = true
	set_process(true)


func _process(delta: float) -> void:
	if not _built:
		return
	_t += delta

	if _mode == "idle":
		# 站桩只有极轻的上下浮动，避免整张图僵死；技能余温的金光脉冲在这里衰减
		_sprite.position.y = sin(_t * 1.7) * 1.2
		_pulse = maxf(0.0, _pulse - delta * 2.5)
		_sprite.modulate = Color.WHITE.lerp(Color(1.30, 1.22, 1.02), _pulse)
		return

	var step := floorf(_t * FPS)
	if step >= 6.0:
		_mode = "idle"
		_idx = IDLE_INDEX
		_prev_idx = IDLE_INDEX
		_sprite.texture = _tex[IDLE_INDEX]
		_sprite.position.y = 0.0
		_t = 0.0
		return

	_idx = mini(1 + int(step), FRAME_COUNT - 1)
	_sprite.texture = _tex[_idx]
	_sprite.position.y = 0.0

	# 跨过横扫帧那一下抛信号（只抛一次，不影响数值结算）
	if _prev_idx < HIT_INDEX and _idx >= HIT_INDEX:
		if _mode == "skill":
			skill_frame.emit()
		else:
			attack_frame.emit()
	_prev_idx = _idx


func play_attack() -> void:
	if not _built:
		return
	# 技能 0.6s 内的挥棒不让路，避免同帧多弹把技能动画顶掉
	if _mode == "skill" and _t < 0.55:
		return
	_mode = "attack"
	_t = 0.0
	_prev_idx = 0
	_idx = 1
	_sprite.texture = _tex[1]
	_sprite.position.y = 0.0


func play_skill() -> void:
	if not _built:
		return
	_mode = "skill"
	_t = 0.0
	_prev_idx = 0
	_idx = 1
	_pulse = 1.0
	_sprite.texture = _tex[1]


## 出弹点固定在胸前棒身高度，避免子弹随横扫帧忽左忽右
func fire_point_global() -> Vector2:
	if not _built:
		return global_position
	return _fire.global_position