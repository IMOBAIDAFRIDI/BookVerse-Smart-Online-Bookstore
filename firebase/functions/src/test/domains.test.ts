import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { normaliseAddress, slugCandidates } from "../domains";

describe("normaliseAddress", () => {
  it("accepts a free web.app name and builds the host", () => {
    assert.deepEqual(normaliseAddress("firebase", "KitabGhar"), { kind: "firebase", name: "kitabghar", host: "kitabghar.web.app" });
    assert.equal(normaliseAddress("firebase", "https://kitab-ghar.web.app/").host, "kitab-ghar.web.app");
  });
  it("rejects bad web.app names", () => {
    for (const n of ["abc", "-kitab", "kitab-", "kitab_ghar", "a".repeat(31), "kitab ghar", "kit--ab"]) assert.throws(() => normaliseAddress("firebase", n));
  });
  it("accepts a custom domain and strips scheme / path", () => {
    assert.equal(normaliseAddress("custom", "https://KitabGhar.example.com/books").host, "kitabghar.example.com");
    assert.equal(normaliseAddress("custom", "shop.kitabghar.pk").host, "shop.kitabghar.pk");
  });
  it("rejects invalid or Google-owned custom domains", () => {
    for (const n of ["localhost", "kitab..com", "-a.com", "a.b.c.1", "kitab.web.app", "x.firebaseapp.com", "has space.com", "a.c"]) assert.throws(() => normaliseAddress("custom", n));
  });
  it("rejects unknown kinds", () => {
    assert.throws(() => normaliseAddress("ftp", "kitabghar"));
  });
});

describe("slugCandidates", () => {
  it("builds .web.app names from a store title", () => {
    const c = slugCandidates("Kitab Ghar");
    assert.equal(c[0], "kitabghar");
    assert.ok(c.includes("kitab-ghar"));
    assert.ok(c.includes("kitabghar-store"));
    for (const x of c) assert.doesNotThrow(() => normaliseAddress("firebase", x));
  });
  it("pads short names and drops symbols", () => {
    const c = slugCandidates("B&V");
    assert.ok(c.length > 0);
    assert.ok(c.every((x) => x.length >= 6));
  });
  it("returns nothing for names without latin letters", () => {
    assert.deepEqual(slugCandidates("کتاب گھر"), []);
  });
});
