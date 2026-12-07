extends RefCounted

const FEAST_DELIVERY := "feast_deliver_lettuce"
const LEGACY_FEAST_PREPARATION := "feast_prepare_lettuce"

enum Difficulty { VERY_EASY = 1, EASY, NORMAL, HARD, VERY_HARD }

const PAYOUT: Dictionary[Difficulty, int] = {
	Difficulty.VERY_EASY: 5,
	Difficulty.EASY: 12,
	Difficulty.NORMAL: 24,
	Difficulty.HARD: 40,
	Difficulty.VERY_HARD: 60,
}
