import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { cleanAvatar, cleanText, DEFAULT_AVATAR, HANDLE_RE, pairId } from "../social";

describe("social helpers", () => {
  it("pair id is order-independent", () => assert.equal(pairId("b", "a"), pairId("a", "b")));
  it("cleanText trims, limits and masks abuse", () => {
    assert.equal(cleanText("  hello   there ", 50), "hello there");
    assert.throws(() => cleanText("   ", 50), /EMPTY/);
    assert.throws(() => cleanText("x".repeat(51), 50), /TOO_LONG/);
    assert.equal(cleanText("you bastard", 50), "you b******");
  });
  it("avatar keeps only allowed values", () => {
    assert.deepEqual(cleanAvatar({ body: "owl", hair: "<script>", color: "#e53935", extra: 1 }), { ...DEFAULT_AVATAR, body: "owl", color: "#e53935" });
    assert.deepEqual(cleanAvatar(null), DEFAULT_AVATAR);
  });
  it("handles", () => { assert.ok(HANDLE_RE.test("ali_99")); assert.ok(!HANDLE_RE.test("Ali Khan")); assert.ok(!HANDLE_RE.test("ab")); });
});
