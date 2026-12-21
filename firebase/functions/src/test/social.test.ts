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

import { renderEmail } from "../lib/email";
describe("social emails", () => {
  it("escape reader-chosen names", () => {
    const { subject, html } = renderEmail("friend_request", { from_name: '<img src=x onerror=alert(1)>', customer_name: "Ali" }, "https://bookverse-books.web.app");
    assert.match(subject, /wants to be your reading friend/);
    assert.doesNotMatch(html, /<img src=x/);
    assert.match(html, /&lt;img src=x/);
  });
  it("all four new templates exist", () => {
    for (const k of ["friend_request", "friend_accepted", "club_new_member", "epub_added"]) assert.ok(renderEmail(k, { title: "T", club_name: "C", from_name: "F" }, "u").html.includes("BookVerse"));
  });
});
