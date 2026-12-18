import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { treasuresFor, universeCfg, UNIVERSE_DEFAULTS } from "../world";

describe("universeCfg", () => {
  it("uses defaults", () => assert.deepEqual(universeCfg(undefined), UNIVERSE_DEFAULTS));
  it("clamps admin values to safe ranges", () => {
    const c = universeCfg({ reward_percent: 90, reward_cost: 1, daily_cap: 999999, points_treasure: -5, quests: false });
    assert.equal(c.reward_percent, 30);
    assert.equal(c.reward_cost, 50);
    assert.equal(c.daily_cap, 1000);
    assert.equal(c.points_treasure, 0);
    assert.equal(c.quests, false);
  });
  it("ignores junk", () => assert.equal(universeCfg({ reward_percent: "abc" }).reward_percent, 10));
});

describe("treasuresFor", () => {
  it("is stable for a day and differs between days", () => {
    assert.deepEqual(treasuresFor("2026-12-18"), treasuresFor("2026-12-18"));
    assert.notDeepEqual(treasuresFor("2026-12-18"), treasuresFor("2026-12-19"));
  });
  it("hides three stars inside the world", () => {
    const t = treasuresFor("2026-12-18");
    assert.equal(t.length, 3);
    for (const s of t) { assert.ok(Math.abs(s.x) <= 30); assert.ok(s.z >= -32 && s.z <= 8); }
  });
});
