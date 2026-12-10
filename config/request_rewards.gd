extends RefCounted

const FEAST_DELIVERY := "feast_deliver_lettuce"
const LEGACY_FEAST_PREPARATION := "feast_prepare_lettuce"

enum Difficulty { VERY_EASY = 1, EASY, NORMAL, HARD, VERY_HARD }

# 의뢰 보상은 5원 단위로 준다. 계산으로 나오는 보상은 5원 단위로 올린다.
const UNIT := 5

static func round_up(amount: int) -> int:
	return ceili(amount / float(UNIT)) * UNIT

const PAYOUT: Dictionary[Difficulty, int] = {
	Difficulty.VERY_EASY: 5,
	Difficulty.EASY: 10,
	Difficulty.NORMAL: 25,
	Difficulty.HARD: 40,
	Difficulty.VERY_HARD: 60,
}
