export const GEAR_ITEMS = Object.freeze([
  { key: "helmet", field: "gear_helmet_level", label: "Kask", weight: 5, prices: [0, 10000, 25000, 80000, 140000] },
  { key: "goggles", field: "gear_goggles_level", label: "Gogle", weight: 5, prices: [0, 5000, 15000, 40000, 100000] },
  { key: "suit", field: "gear_suit_level", label: "Kombinezon", weight: 30, prices: [0, 20000, 80000, 180000, 400000] },
  { key: "pants", field: "gear_pants_level", label: "Spodnie", weight: 30, prices: [0, 20000, 80000, 180000, 400000] },
  { key: "skis", field: "gear_skis_level", label: "Narty", weight: 30, prices: [0, 20000, 70000, 150000, 320000] }
]);

export const GEAR_LEVEL_BONUSES = Object.freeze([0, 5, 10, 15, 25]);

// Wynik to ważony bonus aerodynamiczny całego stroju: od 0% do +25%.
export function calculateGearBonus(player) {
  return GEAR_ITEMS.reduce((total, item) => {
    const rawLevel = Number(player?.[item.field] ?? 0);
    const level = Number.isInteger(rawLevel)
      ? Math.min(4, Math.max(0, rawLevel))
      : 0;
    return total + item.weight * GEAR_LEVEL_BONUSES[level] / 100;
  }, 0);
}
