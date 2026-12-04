extends Node
## 广告桥接（Autoload）：激励视频 / 插屏。
## 当前为本地 Mock：激励广告直接发放奖励，便于脱离平台调试；
## 阶段 D 接入 ttsdk 后替换为真实广告位创建、拉取与回调。
##
## 已核实的 ttsdk 广告 API（见 addons/ttsdk/api/）：
##   tt.create_rewarded_video_ad({ "adUnitId": id }) -> RewardedVideoAd
##     .load() / .show() / .destroy()
##     信号 on_close(arg: OnCloseArg{ is_ended, count })
##          on_error(arg: OnErrorArg)  on_load()
##   tt.create_interstitial_ad({ "adUnitId": id }) -> InterstitialAd
##     .load() / .show() / .destroy()
##     信号 on_close()  on_error(arg: OnErrorArg{ err_code, err_msg })  on_load()
##
## 平台前置约束：激励视频 / 插屏广告需游戏已上线且前一日 DAU > 50 才可在后台创建广告位。

# 真实广告环境开关（阶段 D 接通后置 true）；false 时走本地 Mock。
var _ads_enabled: bool = false

# 业务广告位 -> 平台 adUnitId 映射。阶段 D 在后台建位后填入。
var _ad_units: Dictionary = {
	"free_gold": "",
	"revive": "",
	"interstitial": "",
}

# 已创建的真实广告节点引用，按业务位缓存，避免重复创建。
var _rewarded_ad: RewardedVideoAd = null
var _interstitial_ad: InterstitialAd = null

## 播放激励视频广告。
## placement: 业务位标识（如 "free_gold" / "revive"）。
## on_success(granted: bool)：玩家是否看完并获得奖励。
func show_rewarded_ad(placement: String, on_success: Callable) -> void:
	if not _ads_enabled:
		print("[AdManager][Mock] 激励广告占位 -> ", placement)
		_on_mock_finished(on_success, true)
		return
	# TODO(阶段D): 真实激励视频流程
	#   var ad_unit := str(_ad_units.get(placement, ""))
	#   if _rewarded_ad == null:
	#       _rewarded_ad = tt.create_rewarded_video_ad({ "adUnitId": ad_unit })
	#       _rewarded_ad.on_close.connect(func(arg): on_success.call(bool(arg.is_ended)))
	#       _rewarded_ad.on_error.connect(func(_arg): on_success.call(false))
	#   _rewarded_ad.load()
	#   _rewarded_ad.show()
	on_success.call(false)

## 播放插屏广告。on_closed(ok: bool) 为结束回调，可缺省。
func show_interstitial(on_closed: Callable = Callable()) -> void:
	if not _ads_enabled:
		print("[AdManager][Mock] 插屏广告占位")
		if on_closed.is_valid():
			on_closed.call(true)
		return
	# TODO(阶段D): 真实插屏流程
	#   if _interstitial_ad == null:
	#       _interstitial_ad = tt.create_interstitial_ad({ "adUnitId": str(_ad_units.get("interstitial", "")) })
	#       _interstitial_ad.on_close.connect(func(): on_closed.call(true))
	#       _interstitial_ad.on_error.connect(func(_arg): on_closed.call(false))
	#   _interstitial_ad.load()
	#   _interstitial_ad.show()
	if on_closed.is_valid():
		on_closed.call(false)

func _on_mock_finished(cb: Callable, granted: bool) -> void:
	# 模拟广告耗时，避免一帧内连发
	await get_tree().create_timer(0.3).timeout
	if cb.is_valid():
		cb.call(granted)
