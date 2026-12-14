import test from "node:test";
import { generateLiveCommentary, LIVE_COMMENTARY_TEMPLATE_COUNTS } from "../assets/js/live-commentary.mjs";
import assert from "node:assert/strict";
import {
  calculateDistancePoints,
  calculateWindPoints,
  getPlacementPoints,
  getCompetitionPrize,
  getFormBonusPercent,
  getMoraleBonusPercent,
  getVisibleLiveFields,
  RANDOM_EVENT_RULES,
  MORALE_EVENTS,
  WEEKLY_GAME_SCHEDULE,
  COMPETITION_FORMAT,
  SEASON_LENGTH_WEEKS,
  OFFSEASON_LENGTH_WEEKS,
  CAREER_START_AGE,
  AGE_INCREMENT_PER_SEASON,
  SEASON_START_DATE,
  generateSeasonCalendar,
  calculateFormLevel,
  calculateOverallPotential,
  FORM_RULES
} from "../assets/js/competition-rules.mjs";

test("punkty za odległość używają stawek przypisanych do punktu K", () => {
  assert.equal(calculateDistancePoints(100, 100), 60);
  assert.equal(calculateDistancePoints(100, 101), 62);
  assert.equal(calculateDistancePoints(120, 121), 61.8);
  assert.equal(calculateDistancePoints(200, 201), 61.2);
  assert.throws(() => calculateDistancePoints(105, 105), RangeError);
});

test("punkty za wiatr obejmują zakres -2.0 do +2.0 co 0.1", () => {
  assert.equal(calculateWindPoints(0), 0);
  assert.equal(calculateWindPoints(0.1), 1.5);
  assert.equal(calculateWindPoints(2), 30);
  assert.equal(calculateWindPoints(-2), -30);
  assert.throws(() => calculateWindPoints(2.1), RangeError);
  assert.throws(() => calculateWindPoints(0.15), RangeError);
});

test("tabela punktów i nagród obejmuje miejsca 1-30", () => {
  assert.equal(getPlacementPoints(1), 100);
  assert.equal(getPlacementPoints(30), 1);
  assert.equal(getPlacementPoints(31), 0);
  assert.equal(getCompetitionPrize(1), 20000);
  assert.equal(getCompetitionPrize(30), 500);
  assert.equal(getCompetitionPrize(0), 0);
});

test("bonusy formy i morale odpowiadają tabeli", () => {
  assert.equal(getFormBonusPercent("high"), 10);
  assert.equal(getFormBonusPercent("medium"), 5);
  assert.equal(getFormBonusPercent("low"), 0);
  assert.equal(getMoraleBonusPercent(7), 10);
  assert.equal(getMoraleBonusPercent(4), 0);
  assert.equal(getMoraleBonusPercent(1), -10);
  assert.throws(() => getMoraleBonusPercent(8), RangeError);
});

test("transmisja ujawnia kolejne dane w określonych sekundach", () => {
  assert.deepEqual(getVisibleLiveFields(9), ["startNumber", "name", "nationality"]);
  assert.ok(!getVisibleLiveFields(14).includes("windPoints"));
  assert.ok(getVisibleLiveFields(15).includes("windPoints"));
  assert.ok(!getVisibleLiveFields(49).includes("nextAthlete"));
  assert.ok(getVisibleLiveFields(50).includes("nextAthlete"));
});


test("częstotliwość i skutki zdarzeń losowych odpowiadają ustalonym regułom", () => {
  assert.equal(RANDOM_EVENT_RULES.ankle_sprain.targetOccurrences, 2);
  assert.equal(RANDOM_EVENT_RULES.ankle_sprain.withinSeasons, 3);
  assert.equal(RANDOM_EVENT_RULES.ankle_sprain.moraleChange, -1);
  assert.equal(RANDOM_EVENT_RULES.ankle_sprain.formChange, -1);
  assert.equal(RANDOM_EVENT_RULES.quadriceps_strain.absenceWeekends, 2);
  assert.equal(RANDOM_EVENT_RULES.acl_tear.minOccurrences, 1);
  assert.equal(RANDOM_EVENT_RULES.acl_tear.maxOccurrences, 2);
  assert.equal(RANDOM_EVENT_RULES.trainer_argument.moraleChange, -1.5);
  assert.equal(RANDOM_EVENT_RULES.trainer_argument.formChange, -1.5);
  assert.equal(RANDOM_EVENT_RULES.sponsor_payment.balanceChange, 25000);
  assert.equal(MORALE_EVENTS.qualification_missed, -0.75);
});


test("harmonogram tygodnia, format konkursu i wiek kariery są zgodne ze specyfikacją", () => {
  assert.deepEqual(WEEKLY_GAME_SCHEDULE.map((entry) => [entry.day, entry.time]), [
    ["monday", "00:00"],
    ["wednesday", "03:00"],
    ["friday", "16:00"],
    ["saturday", "16:00"],
    ["sunday", "16:00"]
  ]);
  assert.equal(COMPETITION_FORMAT.rosterSize, 72);
  assert.equal(COMPETITION_FORMAT.qualificationAdvances, 50);
  assert.equal(COMPETITION_FORMAT.saturdayFinalRound, 30);
  assert.equal(COMPETITION_FORMAT.sundayFinalRound, 30);
  assert.equal(SEASON_LENGTH_WEEKS, 15);
  assert.equal(OFFSEASON_LENGTH_WEEKS, 2);
  assert.equal(CAREER_START_AGE, 16);
  assert.equal(AGE_INCREMENT_PER_SEASON, 1);
});


test("kalendarz sezonu rozpoczyna się 18.12.2026 i obejmuje 15 weekendów", () => {
  const calendar = generateSeasonCalendar();
  assert.equal(SEASON_START_DATE, "2026-12-18");
  assert.equal(calendar.length, 45);
  assert.deepEqual(calendar.slice(0, 3).map((event) => [event.date, event.eventType]), [
    ["2026-12-18", "qualification"],
    ["2026-12-19", "saturday"],
    ["2026-12-20", "sunday"]
  ]);
  assert.deepEqual(calendar.slice(-3).map((event) => [event.date, event.eventType]), [
    ["2027-03-26", "qualification"],
    ["2027-03-27", "saturday"],
    ["2027-03-28", "sunday"]
  ]);
  assert.ok(calendar.every((event) => event.startTime === "16:00"));
  assert.throws(() => generateSeasonCalendar("2026-12-19"), RangeError);
  assert.throws(() => generateSeasonCalendar("2026-02-30"), RangeError);
});


test("forma korzysta z pięciu ostatnich konkursów i startuje ze średniego poziomu", () => {
  assert.deepEqual(calculateFormLevel([]), {
    level: "medium", trend: "stable", averagePlace: null, resultsUsed: 0
  });
  assert.equal(calculateFormLevel([10, 12, 14, 11, 13]).level, "high");
  assert.equal(calculateFormLevel([22, 24, 26, 25, 23]).level, "medium");
  assert.equal(calculateFormLevel([38, 40, 36, 39, 37]).level, "low");
  assert.equal(FORM_RULES.recentResults, 5);
});

test("seria czterech kolejnych poprawiających lub pogarszających miejsc zmienia formę o jeden poziom", () => {
  assert.deepEqual(calculateFormLevel([45, 43, 41, 39]), {
    level: "medium", trend: "up", averagePlace: 42, resultsUsed: 4
  });
  assert.deepEqual(calculateFormLevel([5, 7, 9, 11]), {
    level: "medium", trend: "down", averagePlace: 8, resultsUsed: 4
  });
  assert.equal(calculateFormLevel([10, 8, 11, 7]).trend, "stable");
  assert.throws(() => calculateFormLevel([1, 2, 3, 4, 5, 6]), TypeError);
  assert.throws(() => calculateFormLevel([0, 51]), RangeError);
});


test("komentator LIVE wstawia dane zawodnika, wiatr, wynik i historię", () => {
  const commentary = generateLiveCommentary({
    firstName: "Jan",
    lastName: "Chochołek",
    age: 24,
    nationality: "Polska",
    wind: -0.4,
    distance: 134.5,
    totalPoints: 278.6,
    place: 2,
    lastPlace: 7,
    worldCupWins: 3
  }, { rng: () => 0 });

  assert.match(commentary, /Jan Chochołek/);
  assert.match(commentary, /24 lata/);
  assert.match(commentary, /Polska/);
  assert.match(commentary, /-0.4 m\/s/);
  assert.match(commentary, /134.5 m/);
  assert.match(commentary, /278.6 punktów/);
  assert.match(commentary, /2\. miejsce/);
  assert.match(commentary, /3 zwycięstwa w Pucharze Świata/);
  assert.match(commentary, /7\. miejsce/);
  assert.equal(LIVE_COMMENTARY_TEMPLATE_COUNTS.opening, 4);
});

test("komentator LIVE ma bezpieczne wartości zastępcze i waliduje generator losowy", () => {
  const commentary = generateLiveCommentary({}, { rng: () => 0 });
  assert.ok(!commentary.includes("undefined"));
  assert.ok(!commentary.includes("NaN"));
  assert.throws(() => generateLiveCommentary({}, { rng: () => 1 }), RangeError);
});


test("komentator poprawnie odmienia liczbę zwycięstw", () => {
  const two = generateLiveCommentary({ worldCupWins: 2 }, { rng: () => 0 });
  const twelve = generateLiveCommentary({ worldCupWins: 12 }, { rng: () => 0 });
  assert.ok(two.includes("2 zwycięstwa"));
  assert.ok(twelve.includes("12 zwycięstw"));
});


test("potencjał całkowity waży umiejętności, strój, formę i morale 60/20/15/5", () => {
  const baseline = calculateOverallPotential({
    skill_technique: 10, skill_takeoff: 10, skill_landing: 10, skill_condition: 10,
    form_level: "medium", morale: 5
  });
  assert.equal(baseline.totalPotential, 10.15);
  assert.equal(baseline.gearBonusPercent, 0);
  assert.equal(baseline.skillsContribution, 6);
  assert.equal(baseline.gearContribution, 2);
  assert.equal(baseline.formContribution, 1.5);
  assert.equal(baseline.moraleContribution, 0.65);

  const maximum = calculateOverallPotential({
    skill_technique: 20, skill_takeoff: 20, skill_landing: 20, skill_condition: 20,
    gear_helmet_level: 4, gear_goggles_level: 4, gear_suit_level: 4,
    gear_pants_level: 4, gear_skis_level: 4,
    form_level: "high", morale: 7
  });
  assert.equal(maximum.totalPotential, 20);
  assert.throws(() => calculateOverallPotential({
    skill_technique: 10, skill_takeoff: 10, skill_landing: 10, skill_condition: 10,
    gear_helmet_level: 5
  }), RangeError);
});
