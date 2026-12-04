extends Node
## 平台桥接（Autoload）：把抖音平台能力收敛到一层。
## 编辑器 / Mock 环境走本地占位；阶段 D 接入 ttsdk 后，在本节点内替换为 tt.* 调用，
## 业务代码只调用本桥接接口，不直接依赖平台 API。

# 阶段 D 接入 ttsdk 后置为 true；当前默认本地 Mock。
var _in_tt_runtime: bool = false

func is_tt_runtime() -> bool:
	return _in_tt_runtime

## 登录授权（占位）。阶段 D: tt.login_async()
func login() -> Dictionary:
	if _in_tt_runtime:
		# TODO(阶段D): 调用 ttsdk 登录并返回用户信息
		pass
	return { "is_success": true, "user_id": "local_mock", "nickname": "梦境护卫" }

## 社交分享（占位）。阶段 D: tt.share 对应接口
func share(_title: String, _desc: String) -> void:
	if _in_tt_runtime:
		# TODO(阶段D): 调起抖音分享
		pass

## 云存档写入（占位）。本地阶段用 SaveManager 本地存档替代。
func save_cloud(_key: String, _value: String) -> void:
	if _in_tt_runtime:
		# TODO(阶段D): 平台云存储 / 抖音云
		pass

func load_cloud(_key: String) -> String:
	if _in_tt_runtime:
		# TODO(阶段D): 读取平台云存储
		return ""
	return ""
