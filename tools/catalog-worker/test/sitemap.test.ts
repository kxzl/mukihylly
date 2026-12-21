import { describe, expect, it } from "vitest";
import { isMugHandle, parseMugEntries, presentIn, productSitemaps } from "../src/sitemap";
import { fixture, MARKET_URL } from "./helpers";

describe("sitemap", () => {
  it("reads the product sitemap of each market from the index and decodes &amp;", () => {
    const m = productSitemaps(fixture("index.xml"));
    expect(Object.keys(m).sort()).toEqual(["", "en-gb", "fi-fi", "no-no", "sv-se"]);
    for (const [k, v] of Object.entries(MARKET_URL)) expect(m[k]).toEqual([v]);
  });
  it("tells mugs from sets, boxes, keychains and thermos mugs", () => {
    for (const h of ["moomin-mug-0-3l-snufkin-blue", "moomin-mini-mug-sniff", "moomin-minimug-love", "moomin-tea-mug-26cl-haru"])
      expect(isMugHandle(h)).toBe(true);
    for (const h of [
      "moomin-set-mug-plate-friends-forever",
      "moomin-mug-0-3l-sweethearts-loving-care-2pc",
      "moomin-mini-mug-loving-care-box",
      "moomin-keychain-love-mug",
      "moomin-3d-charm-love-mug",
      "moomin-thermos-mug-0-35l-haru",
      "moomin-bowl-15cm-adventure-move",
      "moomin-mini-mug-blindbox-classics-1st",
    ])
      expect(isMugHandle(h)).toBe(false);
  });
  it("lists the mugs of the default sitemap with article number, title and image", () => {
    const { products, mugs } = parseMugEntries(fixture("products-default.xml"));
    expect(products).toBeGreaterThan(50);
    const adv = mugs.find((m) => m.handle === "moomin-mug-0-3l-adventure-move")!;
    expect(adv.art).toBe("1006331");
    expect(adv.title).toBe("Mug 0,3l Adventure Move");
    expect(adv.image).toMatch(/^https:\/\/cdn\.shopify\.com\/.*1006331_/);
    expect(mugs.every((m) => isMugHandle(m.handle))).toBe(true);
    expect(mugs.filter((m) => !m.art).map((m) => m.handle)).toEqual(["moomin-mug-0-3l-friends-forever"]);
  });
  it("finds a mug in a localized sitemap by article number, although the handle is translated", () => {
    const no = fixture("products-no-no.xml");
    const c = { key: "1006331", handle: "moomin-mug-0-3l-adventure-move", art: "1006331" };
    expect(no.includes(c.handle)).toBe(false);
    expect([...presentIn(no, [c])]).toEqual(["1006331"]);
    expect([...presentIn(no, [{ key: "9999999", handle: "x", art: "9999999" }])]).toEqual([]);
  });
  it("uses the image file name when the image has no article number", () => {
    const no = fixture("products-no-no.xml");
    const mugs = parseMugEntries(fixture("products-default.xml")).mugs;
    const e = mugs.find((m) => !m.art)!;
    expect([...presentIn(no, [{ key: `h:${e.handle}`, handle: e.handle, image: e.image }])]).toEqual([`h:${e.handle}`]);
  });
  it("falls back to the handle when there is no article number", () => {
    const en = fixture("products-en-gb.xml");
    expect(presentIn(en, [{ key: "h:moomin-mug-0-3l-adventure-move", handle: "moomin-mug-0-3l-adventure-move" }]).size).toBe(1);
    expect(presentIn(en, [{ key: "h:moomin-mug-0-3l", handle: "moomin-mug-0-3l" }]).size).toBe(0);
  });
});
