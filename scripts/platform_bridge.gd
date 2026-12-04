extends Node
## 平台桥接（Autoload）：把抖音平台能力收敛到一层。
## 业务代码只调用本桥接接口，不直接依赖 ttsdk（全局 `tt`）。
##
## 运行时切换：
##   _runtime = "mock" 本地编辑器/桌面调试，走占位返回；
##   _runtime = "tt"   抖音小游戏真机/开发者工具，走 ttsdk 分支。
## 阶段 D 接通时，在 _detect_runtime() 内按环境判定并置为 "tt"。

# 占位：阶段 D 接通后改为依据平台环境自动判定。
var _runtime: String = "mock"

func _ready() -> void:
	_detect_runtime()

func _detect_runtime() -> void:
	# TODO(阶段D): 抖音环境探测（如读取启动参数 / 环境变量 / ttsdk 运行时信息），
	# 命中平台环境时置 _runtime = "tt"。当前默认本地 Mock。
	_runtime = "mock"

func is_tt_runtime() -> bool:
	return _runtime == "tt"

## 登录授权。on_result(result: Dictionary)
## result: { "ok": bool, "code": String, "user_id": String, "nickname": String }
func login(on_result: Callable) -> void:
	if is_tt_runtime():
		# TODO(阶段D): ttsdk 登录映射（已核实 API，见 addons/ttsdk/api/tt.gd）
		#   var task := tt.login_async()
		#   task.success.connect(func(res): on_result.call({
		#       "ok": true, "code": res.code, "user_id": res.anonymous_code,
		#       "nickname": "" }))
		#   task.fail.connect(func(_res): on_result.call({ "ok": false, "code": "", "user_id": "", "nickname": "" }))
		#   task.invoke()
		on_result.call({ "ok": false, "code": "", "user_id": "", "nickname": "" })
		return
	# Mock：本地直接返回占位用户
	on_result.call({
		"ok": true, "code": "local_mock", "user_id": "local_mock", "nickname": "梦境护卫"
	})

## 社交分享。on_result(ok: bool, message: String)
func share(title: String, desc: String, on_result: Callable) -> void:
	if is_tt_runtime():
		# TODO(阶段D): ttsdk 分享映射（已核实 API）
		#   var task := tt.share_app_message()
		#   task.title = title
		#   task.desc = desc
		#   task.success.connect(func(_res): on_result.call(true, "分享成功"))
		#   task.fail.connect(func(res): on_result.call(false, res.err_msg))
		#   task.invoke()
		on_result.call(false, "分享未接通")
		return
	print("[PlatformBridge][Mock] 分享占位 -> ", title)
	on_result.call(true, "本地 Mock 分享")

## 云存档写入。
## 说明：当前 ttsdk 1.0.3 的 GDScript 封装层未暴露云存储接口（已核对 api/ 目录），
## 本地阶段沿用 SaveManager 本地 JSON 存档；平台云存档待抖音云开发或后续 SDK 版本接入。
func save_cloud(_key: String, _value: String) -> void:
	if is_tt_runtime():
		# TODO(阶段D/E): 平台云存储 / 抖音云数据库，需服务端配套。
		return
	# Mock 阶段不落云，仅本地存档由 SaveManager 负责。

func load_cloud(_key: String) -> String:
	if is_tt_runtime():
		# TODO(阶段D/E): 读取平台云存储。
		return ""
	return ""
