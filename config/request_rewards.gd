extends RefCounted

const FEAST_DELIVERY := "feast_deliver_lettuce"
const LEGACY_FEAST_PREPARATION := "feast_prepare_lettuce"

# 납품 보상은 품질별 판매가를 모두 합산한 뒤 한 번만 5원 단위로 올린다.
const UNIT := 5

static func round_up(amount: int) -> int:
	return ceili(amount / float(UNIT)) * UNIT

static func delivery_price(sale_total: int) -> int:
	return round_up(ceili(sale_total * 1.5))
