import {
  getPlacementPoints,
  getCompetitionPrize
} from "./competition-rules.mjs";

export const QUALIFICATION_CUTOFF = 50;
export const FINAL_ROUND_CUTOFF = 30;
export const COMPETITION_FIELD_SIZE = 72;

export function validateCompetitionRoster(entries) {
  if (!Array.isArray(entries) || entries.length !== COMPETITION_FIELD_SIZE) {
    throw new RangeError("Pula konkursowa musi zawierać dokładnie 72 zawodników.");
  }

  const slots = new Set();
  for (const entry of entries) {
    const slot = Number(entry.slotNumber ?? entry.slot_number);
    const botId = entry.botId ?? entry.bot_id ?? null;
    const playerId = entry.playerId ?? entry.player_id ?? null;

    if (!Number.isInteger(slot) || slot < 1 || slot > COMPETITION_FIELD_SIZE || slots.has(slot)) {
      throw new RangeError("Każdy zawodnik musi mieć unikalny numer slotu od 1 do 72.");
    }
    if ((botId == null) === (playerId == null)) {
      throw new TypeError("Slot musi zawierać dokładnie jednego zawodnika: bota albo gracza.");
    }
    slots.add(slot);
  }

  return true;
}

export function rankJumpResults(results) {
  if (!Array.isArray(results)) throw new TypeError("Wyniki muszą być tablicą.");
  const startNumbers = new Set();

  return results
    .map((result) => {
      const totalPoints = Number(result.totalPoints ?? result.total_points);
      const startNumber = Number(result.startNumber ?? result.start_number);
      if (!Number.isFinite(totalPoints)) throw new TypeError("Każdy skok musi mieć poprawną sumę punktów.");
      if (!Number.isInteger(startNumber) || startNumber < 1 || startNumbers.has(startNumber)) {
        throw new RangeError("Numery startowe muszą być dodatnimi, unikalnymi liczbami całkowitymi.");
      }
      startNumbers.add(startNumber);
      return { ...result, totalPoints, startNumber };
    })
    .sort((a, b) => b.totalPoints - a.totalPoints || a.startNumber - b.startNumber)
    .map((result, index) => ({ ...result, place: index + 1 }));
}

export function selectAdvancers(results, cutoff) {
  const limit = Number(cutoff);
  if (!Number.isInteger(limit) || limit < 1) throw new RangeError("Limit awansu musi być dodatnią liczbą całkowitą.");
  const ranked = rankJumpResults(results);
  if (ranked.length <= limit) return ranked;

  const cutoffPoints = ranked[limit - 1].totalPoints;
  return ranked.filter((result) => result.totalPoints >= cutoffPoints);
}

export function selectQualificationAdvancers(results) {
  return selectAdvancers(results, QUALIFICATION_CUTOFF);
}

export function selectFinalRoundAdvancers(results) {
  return selectAdvancers(results, FINAL_ROUND_CUTOFF);
}

export function awardCompetitionPoints(finalResults) {
  return rankJumpResults(finalResults).map((result) => ({
    ...result,
    worldCupPoints: result.place <= FINAL_ROUND_CUTOFF
      ? getPlacementPoints(result.place)
      : 0,
    prize: result.place <= FINAL_ROUND_CUTOFF
      ? getCompetitionPrize(result.place)
      : 0
  }));
}

export function generateWindSequence(count, options = {}) {
  const total = Number(count);
  if (!Number.isInteger(total) || total < 1) {
    throw new RangeError("Liczba skoczków musi być dodatnią liczbą całkowitą.");
  }

  const rng = options.rng ?? Math.random;
  if (typeof rng !== "function") throw new TypeError("Generator losowy musi być funkcją.");

  const toTenths = (value) => {
    const numeric = Number(value);
    if (!Number.isFinite(numeric) || numeric < -2 || numeric > 2 ||
        Math.abs(numeric * 10 - Math.round(numeric * 10)) > 1e-8) {
      throw new RangeError("Wiatr musi mieścić się w zakresie -2.0 do +2.0 m/s, co 0.1 m/s.");
    }
    return Math.round(numeric * 10);
  };

  const randomInteger = (min, max) => {
    const sample = Number(rng());
    if (!Number.isFinite(sample) || sample < 0 || sample >= 1) {
      throw new RangeError("Generator losowy musi zwracać wartości od 0 do mniej niż 1.");
    }
    return min + Math.floor(sample * (max - min + 1));
  };

  let current = options.initialWind == null
    ? randomInteger(-20, 20)
    : toTenths(options.initialWind);

  const sequence = [current / 10];
  for (let index = 1; index < total; index += 1) {
    current = Math.max(-20, Math.min(20, current + randomInteger(-4, 4)));
    sequence.push(current / 10);
  }

  return sequence;
}
