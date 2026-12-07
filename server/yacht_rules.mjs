export const CATEGORIES = [
  'ones', 'twos', 'threes', 'fours', 'fives', 'sixes',
  'three_kind', 'four_kind', 'full_house', 'small_straight', 'large_straight', 'yacht', 'chance',
];
const UPPER_CATEGORIES = ['ones', 'twos', 'threes', 'fours', 'fives', 'sixes'];

export function scoreCategory(dice, category) {
  if (!Array.isArray(dice) || dice.length !== 5 || dice.some(value => !Number.isInteger(value) || value < 1 || value > 6)) return null;
  if (!CATEGORIES.includes(category)) return null;
  const counts = Array(7).fill(0);
  for (const value of dice) counts[value] += 1;
  const sum = dice.reduce((total, value) => total + value, 0);
  if (category === 'chance') return sum;
  if (['ones', 'twos', 'threes', 'fours', 'fives', 'sixes'].includes(category)) {
    const face = CATEGORIES.indexOf(category) + 1;
    return face * counts[face];
  }
  if (category === 'three_kind') return Math.max(...counts) >= 3 ? sum : 0;
  if (category === 'four_kind') return Math.max(...counts) >= 4 ? sum : 0;
  if (category === 'full_house') return counts.includes(3) && counts.includes(2) ? 25 : 0;
  if (category === 'yacht') return counts.includes(5) ? 50 : 0;
  if (category === 'small_straight') {
    const faces = new Set(dice);
    return [[1, 2, 3, 4], [2, 3, 4, 5], [3, 4, 5, 6]].some(run => run.every(face => faces.has(face))) ? 30 : 0;
  }
  if (category === 'large_straight') {
    return [[1, 2, 3, 4, 5], [2, 3, 4, 5, 6]].some(run => run.every(face => counts[face] === 1)) ? 40 : 0;
  }
  return null;
}

export function totalScore(scores) {
  const subtotal = CATEGORIES.reduce((total, category) => total + (Number.isInteger(scores?.[category]) ? scores[category] : 0), 0);
  const upperSubtotal = UPPER_CATEGORIES.reduce((total, category) => total + (Number.isInteger(scores?.[category]) ? scores[category] : 0), 0);
  return subtotal + (upperSubtotal >= 63 ? 35 : 0);
}
