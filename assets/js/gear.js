export const GEAR_ITEMS = Object.freeze([
  { key: "helmet", field: "gear_helmet_level", label: "Kask", weight: 5, prices: [0, 10000, 25000, 80000, 140000], folder: "kask", prefix: "kask" },
  { key: "goggles", field: "gear_goggles_level", label: "Gogle", weight: 5, prices: [0, 5000, 15000, 40000, 100000], folder: "gogle", prefix: "gogle" },
  { key: "suit", field: "gear_suit_level", label: "Kombinezon", weight: 30, prices: [0, 20000, 80000, 180000, 400000], folder: "kombinezon", prefix: "kombinezon" },
  { key: "pants", field: "gear_pants_level", label: "Spodnie", weight: 30, prices: [0, 20000, 80000, 180000, 400000], folder: "spodnie", prefix: "spodnie" },
  { key: "skis", field: "gear_skis_level", label: "Narty", weight: 30, prices: [0, 20000, 70000, 150000, 320000], folder: "narty", prefix: "narty" }
]);
export const GEAR_LEVEL_BONUSES = Object.freeze([0, 5, 10, 15, 25]);
export function gearImagePath(item, variant) {
  return `../assets/images/gear-new/${item.key}-level1.svg`;
}
export function gearColorFilter(variant) {
  const filters = ["none","hue-rotate(25deg) saturate(1.25)","hue-rotate(48deg) saturate(1.45) brightness(1.12)","hue-rotate(105deg) saturate(1.25)","hue-rotate(8deg) saturate(.72) brightness(.78)","hue-rotate(205deg) saturate(1.3)","hue-rotate(265deg) saturate(1.2)","hue-rotate(320deg) saturate(1.15) brightness(1.08)"];
  return filters[Math.max(1,Math.min(8,Number(variant)||1))-1];
}
export function calculateGearBonus(player) {
  return GEAR_ITEMS.reduce((total, item) => {
    const rawLevel = Number(player?.[item.field] ?? 0);
    const level = Number.isInteger(rawLevel) ? Math.min(4, Math.max(0, rawLevel)) : 0;
    return total + item.weight * GEAR_LEVEL_BONUSES[level] / 100;
  }, 0);
}