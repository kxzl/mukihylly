import { describe, expect, it } from "vitest";
import { parseRobots } from "../src/robots";
import { fixture } from "./helpers";

const TOKEN = "mukihylly-catalog-tool";

describe("robots", () => {
  const r = parseRobots(fixture("robots.txt"), TOKEN);
  it("allows the sitemaps and product pages", () => {
    expect(r.allowed("/sitemap.xml")).toBe(true);
    expect(r.allowed("/sitemap_products_1.xml?from=15153517560185&to=15493023170937")).toBe(true);
    expect(r.allowed("/no-no/sitemap_products_1.xml?from=1&to=2")).toBe(true);
    expect(r.allowed("/products/moomin-mug-0-3l-snufkin-blue")).toBe(true);
    expect(r.namesUs).toBe(false);
  });
  it("blocks cart, checkout, account and sorted collections", () => {
    expect(r.allowed("/cart/add")).toBe(false);
    expect(r.allowed("/no-no/checkout")).toBe(false);
    expect(r.allowed("/account")).toBe(false);
    expect(r.allowed("/collections/mugs?sort_by=price")).toBe(false);
  });
  it("lets a longer Allow beat a shorter Disallow, and Allow win a tie", () => {
    const x = parseRobots("User-agent: *\nDisallow: /a\nAllow: /a/b\nDisallow: /c\nAllow: /c\n", TOKEN);
    expect(x.allowed("/a/x")).toBe(false);
    expect(x.allowed("/a/b/x")).toBe(true);
    expect(x.allowed("/c")).toBe(true);
  });
  it("supports * and $", () => {
    const x = parseRobots("User-agent: *\nDisallow: /*.pdf$\nDisallow: /tmp*x\n", TOKEN);
    expect(x.allowed("/a/file.pdf")).toBe(false);
    expect(x.allowed("/a/file.pdf?x=1")).toBe(true);
    expect(x.allowed("/tmp-foo-x")).toBe(false);
  });
  it("uses the group that names us instead of *, and says so", () => {
    const x = parseRobots("User-agent: *\nAllow: /\n\nUser-agent: Mukihylly-Catalog-Tool\nDisallow: /\n", TOKEN);
    expect(x.namesUs).toBe(true);
    expect(x.allowed("/sitemap.xml")).toBe(false);
  });
  it("keeps several user-agent lines in one group", () => {
    const x = parseRobots("User-agent: foo\nUser-agent: mukihylly\nDisallow: /p\n\nUser-agent: *\nAllow: /\n", TOKEN);
    expect(x.allowed("/p/1")).toBe(false);
    expect(x.allowed("/q")).toBe(true);
  });
  it("allows everything when there is no matching group or no rules", () => {
    expect(parseRobots("", TOKEN).allowed("/x")).toBe(true);
    expect(parseRobots("User-agent: other\nDisallow: /\n", TOKEN).allowed("/x")).toBe(true);
  });
});
