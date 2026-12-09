extends Node2D
## GDD 8.7 剪纸拆件战斗小人（Sprite2D + AnimationPlayer）· 孙悟空试点
## 节点层级：HeroRoot → Body → Head / Arm → Weapon → FirePoint
## 三段动画：idle（2.0s 循环）/ attack（0.30s 单次）/ skill_cast（0.60s 单次，末帧回待机）
## 约束：所有动作用旋转 + 位移，不缩放整体；轴心与 assets/heroes/sunwukong 生成脚本一致。

## 挥棒到最前（命中帧）时抛出；战斗层可挂镜头微震 / 命中特效，不承载数值结算。
signal attack_frame
## 技能推到最前（释放帧）时抛出；战斗层用于镜头微震（GDD 8.7.5）。
signal skill_frame

const ART_DIR := "res://assets/heroes/sunwukong/"
## 设计稿 122 单位高（脚底到头顶，不含翎子）→ 按 GDD 12.1「屏高 8%」：1280×0.08/122 ≈ 0.84。
const RIG_SCALE := 0.955
## 头部整体缩放：对标实测头身比 ≈ 2 头身（头高约占身高 45%），原稿 92 设计太高，缩到 0.78。
## 以 head 轴心（脖根）为缩放中心，缩完头顶下降、脖子接口不位移。
const HEAD_SCALE := 0.78
## 部件轴心（图像素坐标，与生成脚本一致）。
const PIVOT_BODY := Vector2(42, 98)
const PIVOT_HEAD := Vector2(46, 84)
const PIVOT_ARM := Vector2(6, 13)
const PIVOT_WEAPON := Vector2(34, 11)
const PIVOT_FIST := Vector2(13, 13)
## 远侧手（左手）轴心：拳心落在图内 (34,13)。
const PIVOT_ARM_B := Vector2(34, 13)
## 装配锚点（身体节点局部坐标 = 图像素 − 身体轴心(42,98)，y 向上为负）。
const NECK := Vector2(0, -68)
## 肩点右移到躯干右上角，手臂朝左下斜垂，拳落在腰右侧 (26,-44)。
const SHOULDER := Vector2(38, -64)
## 拳心距肩轴心 24.4 设计单位（arm.png 已缩短：拳心 x=30.4、轴心 x=6）。
const GRIP_IN_ARM := Vector2(24.4, 0)
## 棒尖相对握点（武器图 132 宽、轴心 34 → 棒尖 +98）。
## 对标口径：棒总长 = 132×0.84 ≈ 111px ≈ 1.08 倍身高；握点距棒尾 34（26%）、距棒尖 98（74%）。
const TIP_IN_WEAPON := Vector2(98, 0)
## 远侧手握点：沿棒身向棒尾方向偏 26 设计单位（两手分开约 22px，不叠成一坨）。
const GRIP_B_IN_WEAPON := Vector2(10, 0)
## 远侧手臂朝身体方向横搭回来（负角），避免袖口顺着棒身往下糊成一道红箍。
const GRIP_B_ROT := 1.15

## 待机基姿：手臂朝左下斜垂（+135°），棒回折 −3.718 → 棒身世界角约 −78°，
## 即相对竖直右倾 12°（对标实测 ≤12°）。棒尾落在地面上方 9px、棒尖高出头顶约 15px，
## 且棒身随倾斜从脸侧掠过、不再压在五官上；横向只比肩宽出 4px，五人并排不打架。
const ARM_BASE := 1.735
const WEAPON_BASE := -3.096

var body: Sprite2D
var head: Sprite2D
var arm: Sprite2D
var weapon: Sprite2D
var fist: Sprite2D
var arm_b: Sprite2D
var fire_point: Node2D
var anim: AnimationPlayer

var _built: bool = false
## 每次实例化的待机幅度系数（0.7~1.3），做出"每个人呼吸不一样"的随机化（GDD 8.7.5）。
var _idle_amp: float = 1.0
var _cur: String = ""

## 资源是否齐全；作战层据此决定是否回退到程序化底板。
func is_available() -> bool:
	return _built

func _ready() -> void:
	_build()

func _build() -> void:
	var tex_body := _tex("body.png")
	var tex_head := _tex("head.png")
	var tex_arm := _tex("arm.png")
	var tex_weapon := _tex("weapon.png")
	if tex_body == null or tex_head == null or tex_arm == null or tex_weapon == null:
		return
	scale = Vector2(RIG_SCALE, RIG_SCALE)
	_idle_amp = randf_range(0.7, 1.3)

	body = _sprite(tex_body, PIVOT_BODY, Vector2.ZERO, "Body")
	add_child(body)
	head = _sprite(tex_head, PIVOT_HEAD, NECK, "Head")
	head.scale = Vector2(HEAD_SCALE, HEAD_SCALE)
	body.add_child(head)
	arm = _sprite(tex_arm, PIVOT_ARM, SHOULDER, "Arm")
	body.add_child(arm)
	weapon = _sprite(tex_weapon, PIVOT_WEAPON, GRIP_IN_ARM, "Weapon")
	weapon.rotation = WEAPON_BASE
	arm.add_child(weapon)
	# 握拳压在棒上：先画棒再画拳，拳心落在握点，遮住棒身做出"手握"的层次（缺失不阻塞，作可选件）。
	var tex_fist := _tex("fist.png")
	if tex_fist != null:
		fist = _sprite(tex_fist, PIVOT_FIST, GRIP_IN_ARM, "Fist")
		arm.add_child(fist)
	# 远侧手：挂在武器下，随棒一起挥，双手始终握在棒身上（缺件不阻塞）。
	var tex_arm_b := _tex("arm_b.png")
	if tex_arm_b != null:
		arm_b = _sprite(tex_arm_b, PIVOT_ARM_B, GRIP_B_IN_WEAPON, "ArmB")
		arm_b.rotation = GRIP_B_ROT
		weapon.add_child(arm_b)
	fire_point = Node2D.new()
	fire_point.name = "FirePoint"
	fire_point.position = TIP_IN_WEAPON
	weapon.add_child(fire_point)

	anim = AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	add_child(anim)
	var lib := AnimationLibrary.new()
	lib.add_animation("idle", _make_idle())
	lib.add_animation("attack", _make_attack())
	lib.add_animation("skill_cast", _make_skill())
	anim.add_animation_library("", lib)
	anim.animation_finished.connect(_on_anim_finished)

	arm.rotation = ARM_BASE
	_built = true
	anim.play("idle")
	anim.seek(randf() * 2.0, true)
	_cur = "idle"

func _tex(file: String) -> Texture2D:
	var path := ART_DIR + file
	if not ResourceLoader.exists(path):
		push_warning("[hero_rig] 缺少拆件素材：" + path)
		return null
	return load(path) as Texture2D

## centered=false + offset=-pivot：让"轴心"落在节点原点上，旋转即绕轴心转。
func _sprite(tex: Texture2D, pivot: Vector2, pos: Vector2, node_name: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = node_name
	s.texture = tex
	s.centered = false
	s.offset = -pivot
	s.position = pos
	return s

# ---------------- 动画构建 ----------------

func _make_idle() -> Animation:
	var a := Animation.new()
	a.length = 2.0
	a.loop_mode = Animation.LOOP_LINEAR
	_add_track(a, "Body:position:y", [
		[0.0, 0.0], [1.0, -1.6 * _idle_amp], [2.0, 0.0],
	])
	_add_track(a, "Body/Head:rotation", [
		[0.0, deg_to_rad(-2.0) * _idle_amp], [1.0, deg_to_rad(2.0) * _idle_amp],
		[2.0, deg_to_rad(-2.0) * _idle_amp],
	])
	_add_track(a, "Body/Arm:rotation", [
		[0.0, ARM_BASE + deg_to_rad(3.0) * _idle_amp],
		[1.0, ARM_BASE - deg_to_rad(3.0) * _idle_amp],
		[2.0, ARM_BASE + deg_to_rad(3.0) * _idle_amp],
	])
	# 竖握时棒随呼吸微摆 ±2°，避免整根棒僵成一根棍子。
	_add_track(a, "Body/Arm/Weapon:rotation", [
		[0.0, WEAPON_BASE + deg_to_rad(2.0) * _idle_amp],
		[1.0, WEAPON_BASE - deg_to_rad(2.0) * _idle_amp],
		[2.0, WEAPON_BASE + deg_to_rad(2.0) * _idle_amp],
	])
	return a

## 普攻 0.3s：起手回抽 → 0.08s 沿棒身直刺（棒身只倾 5°+7°，不做横挥）→ 收势。
## 直刺靠 Weapon 的 position 沿棒轴位移实现（x/y 分量由 WEAPON_BASE 三角函数给出）。
func _make_attack() -> Animation:
	var a := Animation.new()
	a.length = 0.3
	a.loop_mode = Animation.LOOP_NONE
	_add_track(a, "Body/Arm:rotation", [
		[0.0, ARM_BASE - deg_to_rad(4.0)],
		[0.08, ARM_BASE + deg_to_rad(4.0)],
		[0.18, ARM_BASE + deg_to_rad(3.0)],
		[0.3, ARM_BASE],
	])
	# 棒：竖直基姿 ±，先向后仰 5°，前劈 +7°（合计最大偏转约 17°，远低于横挥观感）。
	_add_track(a, "Body/Arm/Weapon:rotation", [
		[0.0, WEAPON_BASE - deg_to_rad(5.0)],
		[0.08, WEAPON_BASE + deg_to_rad(5.0)],
		[0.18, WEAPON_BASE + deg_to_rad(3.0)],
		[0.3, WEAPON_BASE],
	])
	_thrust_track(a, 9.0, 0.08)
	_add_track(a, "Body:rotation", [
		[0.0, 0.0], [0.08, deg_to_rad(-2.0)], [0.16, deg_to_rad(2.0)], [0.3, 0.0],
	])
	_add_track(a, "Body:position:x", [[0.0, 0.0], [0.08, 1.6], [0.3, 0.0]])
	_add_track(a, "Body:position:y", [[0.0, 0.0], [0.08, -2.4], [0.3, 0.0]])
	_add_method(a, 0.08, "_on_attack_release")
	return a

## 技能 0.6s：0 帧待机 → 0.2s 回抽后仰 → 0.3s 沿棒轴长刺（释放帧埋事件）→ 0.6s 回待机。
func _make_skill() -> Animation:
	var a := Animation.new()
	a.length = 0.6
	a.loop_mode = Animation.LOOP_NONE
	_add_track(a, "Body/Arm:rotation", [
		[0.0, ARM_BASE],
		[0.2, ARM_BASE - deg_to_rad(8.0)],
		[0.3, ARM_BASE + deg_to_rad(6.0)],
		[0.45, ARM_BASE + deg_to_rad(4.0)],
		[0.6, ARM_BASE],
	])
	_add_track(a, "Body/Arm/Weapon:rotation", [
		[0.0, WEAPON_BASE], [0.2, WEAPON_BASE - deg_to_rad(8.0)],
		[0.3, WEAPON_BASE + deg_to_rad(6.0)], [0.45, WEAPON_BASE + deg_to_rad(4.0)],
		[0.6, WEAPON_BASE],
	])
	_thrust_track(a, 14.0, 0.3)
	_add_track(a, "Body:rotation", [
		[0.0, 0.0], [0.2, deg_to_rad(-4.0)], [0.3, deg_to_rad(3.0)], [0.6, 0.0],
	])
	_add_track(a, "Body:position:y", [[0.0, 0.0], [0.2, -2.0], [0.3, -3.6], [0.6, 0.0]])
	_add_track(a, "Body:position:x", [[0.0, 0.0], [0.3, 3.0], [0.6, 0.0]])
	_add_track(a, "Body/Head:rotation", [
		[0.0, 0.0], [0.2, deg_to_rad(-2.0)], [0.3, deg_to_rad(2.0)], [0.6, 0.0],
	])
	_add_method(a, 0.3, "_on_skill_release")
	return a

## 沿棒轴直刺：x/y 同时偏移，位移方向 = 棒身方向（WEAPON_BASE 单位向量）。
## 峰值在 peak 秒，回 0 在 end 秒。
func _thrust_track(a: Animation, dist: float, peak: float) -> void:
	var ax := cos(WEAPON_BASE)
	var ay := sin(WEAPON_BASE)
	var end_t := a.length
	_add_track(a, "Body/Arm/Weapon:position:x", [
		[0.0, GRIP_IN_ARM.x], [peak, GRIP_IN_ARM.x + dist * ax], [end_t, GRIP_IN_ARM.x],
	])
	_add_track(a, "Body/Arm/Weapon:position:y", [
		[0.0, GRIP_IN_ARM.y], [peak, GRIP_IN_ARM.y + dist * ay], [end_t, GRIP_IN_ARM.y],
	])

## 值轨道：CUBIC 插值 → 自然 Ease In/Out，不用逐帧手调。
func _add_track(a: Animation, path: String, keys: Array) -> void:
	var t := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t, NodePath(path))
	a.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
	for k in keys:
		a.track_insert_key(t, float(k[0]), k[1])

## 方法轨道：挂在 AnimationPlayer 的 root_node（本小人根节点）上。
func _add_method(a: Animation, time: float, method: String) -> void:
	var t := a.add_track(Animation.TYPE_METHOD)
	a.track_set_path(t, NodePath("."))
	a.track_insert_key(t, time, { "method": method, "args": [] })

# ---------------- 对外接口 ----------------

func play_attack() -> void:
	if not _built:
		return
	# 技能 0.6s 的挥棒过程不被打断（技能触发时同帧会打多发子弹，不能把技能动画顶掉）。
	# 只在技能动画确实还在播时让路，避免动画被暂停/外部清空后普攻永久哑火。
	if _cur == "skill_cast" and anim.is_playing() and anim.current_animation == "skill_cast":
		return
	anim.play("attack", 0.05)
	_cur = "attack"

func play_skill() -> void:
	if not _built:
		return
	anim.play("skill_cast", 0.08)
	_cur = "skill_cast"

## 棒尖世界坐标：投射物从这里出发（GDD 8.7.5 的 FirePoint 用途）。
func fire_point_global() -> Vector2:
	if not _built or fire_point == null:
		return global_position
	return fire_point.global_position

func _on_anim_finished(name: String) -> void:
	if name == "idle":
		return
	anim.play("idle")
	_cur = "idle"

func _on_attack_release() -> void:
	attack_frame.emit()

func _on_skill_release() -> void:
	skill_frame.emit()







