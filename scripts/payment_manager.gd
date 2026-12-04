extends Node
## 内购桥接（Autoload）：充值变强商品框架预留。
## 当前不开通真实支付；商品目录先读 items.json 的 payment_reserved。
## 阶段 E 资质与服务端就绪后，再接 tt.requestGamePayment + 服务端下单/回调/签名校验。

var _payment_enabled: bool = false

func list_reserved_products() -> Array:
	return DataRegistry.items().get("payment_reserved", [])

func product_by_id(product_id: String) -> Dictionary:
	for p in list_reserved_products():
		if p.get("id", "") == product_id:
			return p
	return {}

## 发起购买（占位）。on_result(success: bool, message: String)
func purchase(_product_id: String, on_result: Callable) -> void:
	if not _payment_enabled:
		# Mock：内购未开通，直接拒绝，不走真实扣款
		if on_result.is_valid():
			on_result.call(false, "内购未开通（资质与服务端就绪后开放）")
		return
	# TODO(阶段E): 服务端创建订单 -> tt.requestGamePayment -> 回调验发到账
