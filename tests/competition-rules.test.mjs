import test from "node:test";
import assert from "node:assert/strict";
import {
  calculateDistancePoints,
  calculateWindPoints,
  getPlacementPoints,
  getCompetitionPrize,
  getFormBonusPercent,
  getMoraleBonusPercent,
  getVisibleLiveFields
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
