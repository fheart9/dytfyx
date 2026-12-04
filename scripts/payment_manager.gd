extends Node
## 内购桥接（Autoload）：充值变强商品框架预留。
## 当前不开通真实支付；商品目录先读 items.json 的 payment_reserved。
##
## 说明（事实核对）：当前 ttsdk 1.0.3 的 GDScript 封装层未暴露支付 / 下单接口
## （已核对 addons/ttsdk/api/ 目录，无 payment / order / purchase 相关类）。
## 真实内购需在阶段 E 满足平台资质后，经服务端下单与回调验发链路接入，
## 业务侧仍只调用本桥接接口，不直接耦合平台支付 API。
##
## 平台前置要求：主体认证 + 游戏资质（含版号等）+ 收款商户 + 结算账户
##   + 游戏币汇率配置 + 服务端下单 / 回调 / 签名校验。

var _payment_enabled: bool = false

func is_payment_enabled() -> bool:
	return _payment_enabled

func list_reserved_products() -> Array:
	return DataRegistry.items().get("payment_reserved", [])

func product_by_id(product_id: String) -> Dictionary:
	for p in list_reserved_products():
		if str(p.get("id", "")) == product_id:
			return p
	return {}

## 发起购买。on_result(success: bool, message: String)
func purchase(product_id: String, on_result: Callable) -> void:
	if not _payment_enabled:
		# Mock：内购未开通，直接拒绝，不走真实扣款
		if on_result.is_valid():
			on_result.call(false, "内购未开通（资质与服务端就绪后开放）")
		return
	# TODO(阶段E): 真实内购链路（平台支付接口以后续 SDK / 平台文档为准）
	#   1. 客户端请求自有服务端创建订单；
	#   2. 服务端返回支付参数后调起平台支付；
	#   3. 支付结果由服务端回调验发，客户端轮询 / 接收发放入账；
	#   4. 全程以服务端签名校验为准，客户端结果不可信。
	if on_result.is_valid():
		on_result.call(false, "支付链路尚未接入")
