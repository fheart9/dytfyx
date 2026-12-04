extends Node
## 广告桥接（Autoload）：激励视频 / 插屏。
## 当前为本地 Mock：激励广告直接发放奖励，便于脱离平台调试；
## 阶段 D 接入 ttsdk 后替换为真实广告位创建与拉取。

# 是否处于真实广告环境（阶段 D 接通后置 true）
var _ads_enabled: bool = false

## 播放激励视频广告。
## on_success(granted: bool)：玩家是否看完并获得奖励。
func show_rewarded_ad(placement: String, on_success: Callable) -> void:
	if not _ads_enabled:
		# Mock：模拟看完广告，直接发奖
		print("[AdManager][Mock] 激励广告占位 -> ", placement)
		_on_mock_finished(on_success, true)
		return
	# TODO(阶段D): tt.createRewardedVideoAd -> show -> 回调 on_success

func show_interstitial() -> void:
	if not _ads_enabled:
		print("[AdManager][Mock] 插屏广告占位")
		return
	# TODO(阶段D): 插屏广告位

func _on_mock_finished(cb: Callable, granted: bool) -> void:
	# 模拟广告耗时，避免一帧内连发
	await get_tree().create_timer(0.3).timeout
	if cb.is_valid():
		cb.call(granted)
