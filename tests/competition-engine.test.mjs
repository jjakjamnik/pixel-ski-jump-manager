import test from "node:test";
import assert from "node:assert/strict";
import {
  validateCompetitionRoster,
  rankJumpResults,
  rankEventResults,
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

test("wind stays in the agreed range and changes by no more than 0.4 m/s per jumper", async () => {
  const { generateWindSequence } = await import("../assets/js/competition-engine.mjs");
  let seed = 41;
  const rng = () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  };
  const wind = generateWindSequence(72, { rng, initialWind: 0.7 });
  assert.equal(wind.length, 72);
  for (let index = 0; index < wind.length; index += 1) {
    assert.ok(wind[index] >= -2 && wind[index] <= 2);
    assert.ok(Math.abs(wind[index] * 10 - Math.round(wind[index] * 10)) < 1e-8);
    if (index > 0) assert.ok(Math.abs(wind[index] - wind[index - 1]) <= 0.4 + 1e-8);
  }
});

test("wind generator rejects invalid initial wind and invalid sample values", async () => {
  const { generateWindSequence } = await import("../assets/js/competition-engine.mjs");
  assert.throws(() => generateWindSequence(3, { initialWind: 2.1 }), /Wiatr musi/);
  assert.throws(() => generateWindSequence(3, { rng: () => 1 }), /Generator losowy/);
});

test("bot jump simulation uses skill average, 17.0 judge base and separate distance/wind points", async () => {
  const { simulateBotJump } = await import("../assets/js/competition-engine.mjs");
  const bot = {
    skill_technique: 10,
    skill_takeoff: 10,
    skill_landing: 10,
    skill_condition: 10
  };
  const jump = simulateBotJump(bot, { k_point: 120 }, 0, { rng: () => 0.5 });
  assert.equal(jump.distance, 120.2);
  assert.equal(jump.distancePoints, 60.4);
  assert.equal(jump.windPoints, 0);
  assert.deepEqual(jump.judgeScores, [17,17,17,17,17]);
  assert.equal(jump.judgeTotal, 51);
  assert.equal(jump.totalPoints, 111.4);
});

test("fall deducts 7.0 from each judge and wind remains a separate score component", async () => {
  const { simulateBotJump } = await import("../assets/js/competition-engine.mjs");
  const bot = {
    skill_technique: 10,
    skill_takeoff: 10,
    skill_landing: 10,
    skill_condition: 10
  };
  const jump = simulateBotJump(bot, { k_point: 120 }, 0.4, {
    rng: () => 0.5,
    fell: true
  });
  assert.deepEqual(jump.judgeScores, [10,10,10,10,10]);
  assert.equal(jump.judgeTotal, 30);
  assert.equal(jump.windPoints, 6);
  assert.equal(jump.totalPoints, 96.4);
});

test("bot jump simulation rejects invalid skill values", async () => {
  const { simulateBotJump } = await import("../assets/js/competition-engine.mjs");
  assert.throws(() => simulateBotJump({
    skill_technique: 21,
    skill_takeoff: 10,
    skill_landing: 10,
    skill_condition: 10
  }, { k_point: 120 }, 0), /Umiejętności zawodnika/);
});


test("końcowa klasyfikacja konkursu sumuje punkty z obu serii", () => {
  const ranked = rankEventResults(
    [
      { eventEntryId: "a", startNumber: 1, totalPoints: 100 },
      { eventEntryId: "b", startNumber: 2, totalPoints: 80 },
      { eventEntryId: "c", startNumber: 3, totalPoints: 70 }
    ],
    [
      { eventEntryId: "a", startNumber: 1, totalPoints: 50 },
      { eventEntryId: "b", startNumber: 2, totalPoints: 80 },
      { eventEntryId: "c", startNumber: 3, totalPoints: 90 }
    ]
  );
  assert.deepEqual(ranked.map((result) => [result.eventEntryId,result.eventTotalPoints,result.place]), [
    ["b",160,1],["c",160,2],["a",150,3]
  ]);
  assert.throws(() => rankEventResults(
    [{eventEntryId:"a",startNumber:1,totalPoints:100}],
    [{eventEntryId:"b",startNumber:2,totalPoints:90}]
  ), TypeError);
});
