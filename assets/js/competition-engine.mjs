import {
  getPlacementPoints,
  getCompetitionPrize,
  calculateDistancePoints,
  calculateWindPoints,
  calculateOverallPotential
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

export function rankEventResults(roundOneResults, roundTwoResults) {
  if (!Array.isArray(roundOneResults) || !Array.isArray(roundTwoResults)) {
    throw new TypeError("Obie serie muszą być tablicami wyników.");
  }
  const firstRound = new Map();
  for (const result of roundOneResults) {
    const entryId = result.eventEntryId ?? result.event_entry_id;
    const startNumber = Number(result.startNumber ?? result.start_number);
    const totalPoints = Number(result.totalPoints ?? result.total_points);
    if (entryId == null || !Number.isInteger(startNumber) || startNumber < 1 || !Number.isFinite(totalPoints)) {
      throw new TypeError("Pierwsza seria zawiera niekompletny wynik.");
    }
    if (firstRound.has(String(entryId))) throw new RangeError("Zawodnik ma więcej niż jeden wynik pierwszej serii.");
    firstRound.set(String(entryId), { startNumber, totalPoints });
  }

  const finalEntries = new Set();
  const ranked = roundTwoResults.map((result) => {
    const entryId = result.eventEntryId ?? result.event_entry_id;
    const key = String(entryId);
    const first = firstRound.get(key);
    const startNumber = Number(result.startNumber ?? result.start_number);
    const secondRoundPoints = Number(result.totalPoints ?? result.total_points);
    if (entryId == null || !first || !Number.isFinite(secondRoundPoints)) {
      throw new TypeError("Druga seria zawiera zawodnika bez wyniku pierwszej serii.");
    }
    if (startNumber !== first.startNumber || finalEntries.has(key)) {
      throw new RangeError("Numery startowe muszą się zgadzać, a zawodnik może wystąpić tylko raz w finale.");
    }
    finalEntries.add(key);
    const eventTotalPoints = Number((first.totalPoints + secondRoundPoints).toFixed(1));
    return { ...result, startNumber, roundOnePoints:first.totalPoints,
      roundTwoPoints:secondRoundPoints, eventTotalPoints, totalPoints:eventTotalPoints };
  });

  return ranked
    .sort((a,b)=>b.eventTotalPoints-a.eventTotalPoints||a.startNumber-b.startNumber)
    .map((result,index)=>({...result,place:index+1}));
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

export const BOT_JUMP_MODEL = Object.freeze({
  skillReference: 10,
  metersPerSkillPoint: 1,
  distanceNoiseMeters: 6,
  judgeBaseNote: 17,
  judgeSkillInfluence: 0.15,
  judgeNoiseHalfPoints: 2,
  fallDeduction: 7
});

function randomInteger(rng, min, max) {
  const sample = Number(rng());
  if (!Number.isFinite(sample) || sample < 0 || sample >= 1) {
    throw new RangeError("Generator losowy musi zwracać wartości od 0 do mniej niż 1.");
  }
  return min + Math.floor(sample * (max - min + 1));
}

function roundToHalf(value) {
  return Math.round(value * 2) / 2;
}

export function simulateBotJump(bot, hill, wind, options = {}) {
  const rng = options.rng ?? Math.random;
  if (typeof rng !== "function") throw new TypeError("Generator losowy musi być funkcją.");

  const skill = (camel, snake) => {
    const value = Number(bot?.[camel] ?? bot?.[snake]);
    if (!Number.isFinite(value) || value < 0 || value > 20) {
      throw new RangeError("Umiejętności zawodnika muszą mieścić się w zakresie 0–20.");
    }
    return value;
  };

  const technique = skill("skillTechnique", "skill_technique");
  const takeoff = skill("skillTakeoff", "skill_takeoff");
  const landing = skill("skillLanding", "skill_landing");
  const condition = skill("skillCondition", "skill_condition");
  const potential = calculateOverallPotential(bot).totalPotential;

  const hillK = Number(hill?.kPoint ?? hill?.k_point);
  const distanceNoise = (rng() * 2 - 1) * BOT_JUMP_MODEL.distanceNoiseMeters;
  const distance = Number((
    hillK +
    (potential - BOT_JUMP_MODEL.skillReference) * BOT_JUMP_MODEL.metersPerSkillPoint +
    distanceNoise
  ).toFixed(1));

  const distancePoints = calculateDistancePoints(hillK, distance);
  const windValue = Number(wind);
  const windPoints = calculateWindPoints(windValue);

  const judgeBase = BOT_JUMP_MODEL.judgeBaseNote +
    (potential - BOT_JUMP_MODEL.skillReference) * BOT_JUMP_MODEL.judgeSkillInfluence;
  const fell = options.fell === true;
  const judgeScores = Array.from({ length: 5 }, () => {
    const variation = randomInteger(rng, -BOT_JUMP_MODEL.judgeNoiseHalfPoints, BOT_JUMP_MODEL.judgeNoiseHalfPoints) / 2;
    const note = Math.max(0, Math.min(20, roundToHalf(judgeBase + variation - (fell ? BOT_JUMP_MODEL.fallDeduction : 0))));
    return note;
  });

  const sortedJudges = [...judgeScores].sort((a, b) => a - b);
  const judgeTotal = Number(sortedJudges.slice(1, 4).reduce((sum, note) => sum + note, 0).toFixed(1));
  const totalPoints = Number((distancePoints + windPoints + judgeTotal).toFixed(1));

  return {
    distance,
    distancePoints,
    wind: windValue,
    windPoints,
    judgeScores,
    judgeTotal,
    totalPoints,
    fell
  };
}
