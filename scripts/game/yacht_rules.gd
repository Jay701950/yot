class_name YachtRules
extends RefCounted

const CATEGORIES := ["ones", "twos", "threes", "fours", "fives", "sixes", "three_kind", "four_kind", "full_house", "small_straight", "large_straight", "yacht", "chance"]

static func score_category(dice: Array, category: String) -> int:
	if dice.size() != 5 or category not in CATEGORIES:
		return 0
	var counts := [0, 0, 0, 0, 0, 0, 0]
	var total := 0
	for value in dice:
		var face := int(value)
		if face < 1 or face > 6:
			return 0
		counts[face] += 1
		total += face
	match category:
		"ones", "twos", "threes", "fours", "fives", "sixes":
			var face_index := CATEGORIES.find(category) + 1
			return face_index * counts[face_index]
		"three_kind":
			return total if counts.max() >= 3 else 0
		"four_kind":
			return total if counts.max() >= 4 else 0
		"full_house":
			return 25 if counts.has(3) and counts.has(2) else 0
		"small_straight":
			var unique: Dictionary = {}
			for value in dice:
				unique[int(value)] = true
			for run in [[1, 2, 3, 4], [2, 3, 4, 5], [3, 4, 5, 6]]:
				var found := true
				for face in run:
					if not unique.has(face):
						found = false
				if found:
					return 30
			return 0
		"large_straight":
			return 40 if _is_run(counts, 1) or _is_run(counts, 2) else 0
		"yacht":
			return 50 if counts.max() == 5 else 0
		"chance":
			return total
	return 0

static func _is_run(counts: Array, first_face: int) -> bool:
	for face in range(first_face, first_face + 5):
		if counts[face] != 1:
			return false
	return true
