import test from "node:test";
import assert from "node:assert/strict";
import {
  validateCompetitionRoster,
  rankJumpResults,
  selectQualificationAdvancers,
  selectFinalRoundAdvancers,
  awardCompetitionPoints
} from "../assets/js/competition-engine.mjs";

const makeResults = (count, points = () => 100) =>
  Array.from({ length: count }, (_, index) => ({
    startNumber: index + 1,
    totalPoints: points(index + 1)
  }));

test("accepts exactly 72 unique roster slots with one athlete per slot", () => {
  const roster = Array.from({ length: 72 }, (_, index) => ({
    slotNumber: index + 1,
    botId: index === 0 ? null : index + 100,
    playerId: index === 0 ? 500 : null
  }));
  assert.equal(validateCompetitionRoster(roster), true);
});

test("rejects roster with missing slot", () => {
  assert.throws(() => validateCompetitionRoster(makeResults(71)), /dokładnie 72/);
});

test("qualification advances everyone tied on the 50th place boundary", () => {
  const results = makeResults(72, (start) => start <= 49 ? 200 - start : start <= 53 ? 100 : 50);
  assert.equal(selectQualificationAdvancers(results).length, 53);
});

test("first series advances everyone tied on the 30th place boundary", () => {
  const results = makeResults(50, (start) => start <= 29 ? 200 - start : start <= 32 ? 100 : 50);
  assert.equal(selectFinalRoundAdvancers(results).length, 32);
});

test("after final round only the first 30 ranked athletes receive World Cup points", () => {
  const results = awardCompetitionPoints(makeResults(32, (start) => 100 - start));
  assert.equal(results[29].place, 30);
  assert.equal(results[29].worldCupPoints, 1);
  assert.equal(results[30].place, 31);
  assert.equal(results[30].worldCupPoints, 0);
  assert.equal(results[30].prize, 0);
});

test("equal scores are ordered deterministically by start number", () => {
  const ranked = rankJumpResults([
    { startNumber: 3, totalPoints: 120 },
    { startNumber: 1, totalPoints: 120 },
    { startNumber: 2, totalPoints: 110 }
  ]);
  assert.deepEqual(ranked.map((row) => row.startNumber), [1, 3, 2]);
});
