export const POTENTIAL_WEIGHTS = Object.freeze({
  skills: 0.60,
  gear: 0.20,
  form: 0.15,
  morale: 0.05
});

export const GEAR_AERODYNAMICS_BY_LEVEL = Object.freeze([0, 5, 10, 15, 25]);
export const GEAR_ITEM_WEIGHTS = Object.freeze({
  helmet: 0.05,
  goggles: 0.05,
  suit: 0.30,
  pants: 0.30,
  skis: 0.30
});

export function calculateOverallPotential(athlete) {
  const readSkill = (camel, snake) => {
    const value = Number(athlete?.[camel] ?? athlete?.[snake]);
    if (!Number.isFinite(value) || value < 0 || value > 20) {
      throw new RangeError("Umiejętności zawodnika muszą mieścić się w zakresie 0–20.");
    }
    return value;
  };

  const skillsAverage = (
    readSkill("skillTechnique", "skill_technique") +
    readSkill("skillTakeoff", "skill_takeoff") +
    readSkill("skillLanding", "skill_landing") +
    readSkill("skillCondition", "skill_condition")
  ) / 4;

  const readGear = (camel, snake) => {
    const value = Number(athlete?.[camel] ?? athlete?.[snake] ?? 0);
    if (!Number.isInteger(value) || value < 0 || value > 4) {
      throw new RangeError("Poziom każdego elementu stroju musi mieścić się w zakresie 0–4.");
    }
    return GEAR_AERODYNAMICS_BY_LEVEL[value];
  };

  const gearBonusPercent =
    readGear("gearHelmetLevel", "gear_helmet_level") * GEAR_ITEM_WEIGHTS.helmet +
    readGear("gearGogglesLevel", "gear_goggles_level") * GEAR_ITEM_WEIGHTS.goggles +
    readGear("gearSuitLevel", "gear_suit_level") * GEAR_ITEM_WEIGHTS.suit +
    readGear("gearPantsLevel", "gear_pants_level") * GEAR_ITEM_WEIGHTS.pants +
    readGear("gearSkisLevel", "gear_skis_level") * GEAR_ITEM_WEIGHTS.skis;

  const formLevel = String(athlete?.formLevel ?? athlete?.form_level ?? "medium");
  const formScore = ({ low: 0, medium: 10, high: 20 })[formLevel];
  if (formScore == null) throw new RangeError("Nieznany poziom formy.");

  const morale = Number(athlete?.morale ?? 5);
  if (!Number.isInteger(morale) || morale < 1 || morale > 7) {
    throw new RangeError("Morale musi być liczbą całkowitą od 1 do 7.");
  }
  const moraleBonus = ({ 1: -10, 2: -5, 3: -3, 4: 0, 5: 3, 6: 5, 7: 10 })[morale];
  const moraleScore = moraleBonus + 10;
  const gearScore = 10 + gearBonusPercent * 0.4;

  const skillsContribution = skillsAverage * POTENTIAL_WEIGHTS.skills;
  const gearContribution = gearScore * POTENTIAL_WEIGHTS.gear;
  const formContribution = formScore * POTENTIAL_WEIGHTS.form;
  const moraleContribution = moraleScore * POTENTIAL_WEIGHTS.morale;
  const totalPotential = Number((
    skillsContribution + gearContribution + formContribution + moraleContribution
  ).toFixed(3));

  return {
    skillsAverage: Number(skillsAverage.toFixed(3)),
    gearBonusPercent: Number(gearBonusPercent.toFixed(3)),
    gearScore: Number(gearScore.toFixed(3)),
    formScore,
    moraleScore,
    skillsContribution: Number(skillsContribution.toFixed(3)),
    gearContribution: Number(gearContribution.toFixed(3)),
    formContribution: Number(formContribution.toFixed(3)),
    moraleContribution: Number(moraleContribution.toFixed(3)),
    totalPotential
  };
}

export const WEEKLY_GAME_SCHEDULE = Object.freeze([
  { day: "monday", time: "00:00", event: "weekly_update" },
  { day: "wednesday", time: "03:00", event: "training" },
  { day: "friday", time: "16:00", event: "qualifications" },
  { day: "saturday", time: "16:00", event: "saturday_competition" },
  { day: "sunday", time: "16:00", event: "sunday_competition" }
]);

export const COMPETITION_FORMAT = Object.freeze({
  rosterSize: 72,
  qualificationAdvances: 50,
  saturdayStartingField: 50,
  saturdayFinalRound: 30,
  sundayStartingField: 50,
  sundayFinalRound: 30
});

export const SEASON_LENGTH_WEEKS = 15;
export const OFFSEASON_LENGTH_WEEKS = 2;
export const SEASON_START_DATE = "2026-12-18";
export const COMPETITION_START_TIME = "16:00";

export function generateSeasonCalendar(startDate = SEASON_START_DATE) {
  if (typeof startDate !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(startDate)) {
    throw new TypeError("Data startu sezonu musi mieć format YYYY-MM-DD.");
  }

  const [year, month, day] = startDate.split("-").map(Number);
  const start = new Date(Date.UTC(year, month - 1, day));
  if (
    start.getUTCFullYear() !== year ||
    start.getUTCMonth() !== month - 1 ||
    start.getUTCDate() !== day
  ) {
    throw new RangeError("Podano nieprawidłową datę startu sezonu.");
  }
  if (start.getUTCDay() !== 5) {
    throw new RangeError("Sezon musi rozpoczynać się w piątek, w dniu kwalifikacji.");
  }

  const events = [];
  const schedule = [
    { eventType: "qualification", dayOffset: 0 },
    { eventType: "saturday", dayOffset: 1 },
    { eventType: "sunday", dayOffset: 2 }
  ];

  for (let weekNumber = 1; weekNumber <= SEASON_LENGTH_WEEKS; weekNumber += 1) {
    for (const event of schedule) {
      const eventDate = new Date(start);
      eventDate.setUTCDate(start.getUTCDate() + (weekNumber - 1) * 7 + event.dayOffset);
      const date = [
        eventDate.getUTCFullYear(),
        String(eventDate.getUTCMonth() + 1).padStart(2, "0"),
        String(eventDate.getUTCDate()).padStart(2, "0")
      ].join("-");

      events.push({
        weekNumber,
        eventType: event.eventType,
        date,
        startTime: COMPETITION_START_TIME
      });
    }
  }

  return events;
}
export const CAREER_START_AGE = 16;
export const AGE_INCREMENT_PER_SEASON = 1;

export const SKILL_WEIGHTS = Object.freeze({
  technique: 0.15,
  takeoff: 0.15,
  landing: 0.15,
  condition: 0.15
});

export const FORM_BONUS_PERCENT = Object.freeze({
  high: 10,
  medium: 5,
  low: 0
});

export const MORALE_BONUS_PERCENT = Object.freeze({
  7: 10,
  6: 5,
  5: 3,
  4: 0,
  3: -3,
  2: -5,
  1: -10
});

export const MORALE_EVENTS = Object.freeze({
  competition_win: 1.00,
  qualification_win: 0.50,
  each_place_improved: 0.25,
  home_country_start: 0.25,
  each_place_dropped: -0.25,
  qualification_missed: -0.75,
  competition_top_30_missed: -0.50
});

export const DISTANCE_POINT_RATES = Object.freeze([
  { minK: 90, maxK: 100, pointsPerMeter: 2.0 },
  { minK: 110, maxK: 140, pointsPerMeter: 1.8 },
  { minK: 180, maxK: 250, pointsPerMeter: 1.2 }
]);

export const WIND_POINTS_PER_METER_PER_SECOND = 15;

export const PLACEMENT_POINTS = Object.freeze([
  100, 80, 60, 50, 45, 40, 36, 32, 29, 26,
  24, 22, 20, 18, 16, 15, 14, 13, 12, 11,
  10, 9, 8, 7, 6, 5, 4, 3, 2, 1
]);

export const COMPETITION_PRIZES = Object.freeze([
  20000, 18000, 15000, 12000, 10000, 9000, 8600, 8200, 7800, 7400,
  7000, 6700, 6400, 6100, 5800, 5500, 5200, 4900, 4600, 4300,
  4000, 3600, 3200, 2800, 2400, 2000, 1500, 1200, 1000, 500
]);

export const LIVE_TIMELINE = Object.freeze([
  { at: 0, fields: ["startNumber", "name", "nationality"] },
  { at: 10, fields: ["wind"] },
  { at: 15, fields: ["windPoints"] },
  { at: 20, fields: ["distance"] },
  { at: 25, fields: ["distancePoints"] },
  { at: 32, fields: ["judgeA"] },
  { at: 34, fields: ["judgeB"] },
  { at: 36, fields: ["judgeC"] },
  { at: 38, fields: ["judgeD"] },
  { at: 40, fields: ["judgeE"] },
  { at: 45, fields: ["judgeTotal"] },
  { at: 50, fields: ["totalPoints", "rank", "commentary", "nextAthlete"] }
]);

export const RANDOM_EVENT_RULES = Object.freeze({
  ankle_sprain: {
    targetOccurrences: 2, withinSeasons: 3, absenceWeekends: 1,
    moraleChange: -1.00, formChange: -1.00
  },
  quadriceps_strain: {
    targetOccurrences: 1, withinSeasons: 3, absenceWeekends: 2,
    moraleChange: -2.00, formChange: -2.00
  },
  acl_tear: {
    minOccurrences: 1, maxOccurrences: 2, withinCareer: true,
    absenceWeekends: 4, moraleChange: -3.00, formChange: -3.00
  },
  trainer_argument: {
    targetOccurrences: 1, withinSeasons: 2,
    moraleChange: -1.50, formChange: -1.50
  },
  lost_equipment: {
    targetOccurrences: 1, withinSeasons: 3, formChange: -1.00
  },
  sponsor_payment: {
    targetOccurrences: 1, withinSeasons: 2,
    balanceChange: 25000, moraleChange: 2.00
  }
});

export function getDistancePointsPerMeter(kPoint) {
  const k = Number(kPoint);
  const rule = DISTANCE_POINT_RATES.find((entry) => k >= entry.minK && k <= entry.maxK);
  if (!rule) throw new RangeError("Punkt K nie należy do obsługiwanego zakresu skoczni.");
  return rule.pointsPerMeter;
}

export function calculateDistancePoints(kPoint, distance) {
  const k = Number(kPoint);
  const meters = Number(distance);
  if (!Number.isFinite(meters) || meters < 0) {
    throw new RangeError("Odległość musi być nieujemną liczbą.");
  }
  return Number((60 + (meters - k) * getDistancePointsPerMeter(k)).toFixed(1));
}

export function calculateWindPoints(wind) {
  const value = Number(wind);
  if (!Number.isFinite(value) || value < -2 || value > 2) {
    throw new RangeError("Wiatr musi mieścić się w zakresie od -2.0 do +2.0 m/s.");
  }
  if (Math.abs(value * 10 - Math.round(value * 10)) > 1e-8) {
    throw new RangeError("Wiatr musi być podany z dokładnością do 0.1 m/s.");
  }
  return Number((value * WIND_POINTS_PER_METER_PER_SECOND).toFixed(1));
}

export function getPlacementPoints(position) {
  const place = Number(position);
  if (!Number.isInteger(place) || place < 1 || place > PLACEMENT_POINTS.length) return 0;
  return PLACEMENT_POINTS[place - 1];
}

export function getCompetitionPrize(position) {
  const place = Number(position);
  if (!Number.isInteger(place) || place < 1 || place > COMPETITION_PRIZES.length) return 0;
  return COMPETITION_PRIZES[place - 1];
}

export function getFormBonusPercent(level) {
  if (!(level in FORM_BONUS_PERCENT)) throw new RangeError("Nieznany poziom formy.");
  return FORM_BONUS_PERCENT[level];
}

export function getMoraleBonusPercent(level) {
  const value = Number(level);
  if (!Number.isInteger(value) || !(value in MORALE_BONUS_PERCENT)) {
    throw new RangeError("Morale musi być jednym z poziomów od 1 do 7.");
  }
  return MORALE_BONUS_PERCENT[value];
}

export function getVisibleLiveFields(elapsedSeconds) {
  const seconds = Math.max(0, Math.min(60, Number(elapsedSeconds) || 0));
  return LIVE_TIMELINE
    .filter((entry) => entry.at <= seconds)
    .flatMap((entry) => entry.fields);
}


export const FORM_RULES = Object.freeze({
  recentResults: 5,
  fieldSize: 50,
  highAveragePlaceMax: 17,
  lowAveragePlaceMin: 34,
  streakLength: 4
});

const FORM_LEVEL_ORDER = Object.freeze(["low", "medium", "high"]);

export function calculateFormLevel(placements) {
  if (!Array.isArray(placements) || placements.length > FORM_RULES.recentResults) {
    throw new TypeError("Forma wymaga tablicy maksymalnie pięciu ostatnich miejsc.");
  }

  const values = placements.map(Number);
  if (values.some((place) => !Number.isInteger(place) || place < 1 || place > FORM_RULES.fieldSize)) {
    throw new RangeError("Miejsca konkursowe muszą mieścić się w zakresie 1–50.");
  }

  if (values.length === 0) {
    return { level: "medium", trend: "stable", averagePlace: null, resultsUsed: 0 };
  }

  const averagePlace = values.reduce((sum, place) => sum + place, 0) / values.length;
  let baseLevel = "medium";
  if (averagePlace <= FORM_RULES.highAveragePlaceMax) baseLevel = "high";
  else if (averagePlace >= FORM_RULES.lowAveragePlaceMin) baseLevel = "low";

  const recent = values.slice(-FORM_RULES.streakLength);
  let trend = "stable";
  if (recent.length === FORM_RULES.streakLength) {
    if (recent.every((place, index) => index === 0 || place < recent[index - 1])) trend = "up";
    else if (recent.every((place, index) => index === 0 || place > recent[index - 1])) trend = "down";
  }

  let levelIndex = FORM_LEVEL_ORDER.indexOf(baseLevel);
  if (trend === "up") levelIndex = Math.min(FORM_LEVEL_ORDER.length - 1, levelIndex + 1);
  if (trend === "down") levelIndex = Math.max(0, levelIndex - 1);

  return {
    level: FORM_LEVEL_ORDER[levelIndex],
    trend,
    averagePlace: Number(averagePlace.toFixed(2)),
    resultsUsed: values.length
  };
}
