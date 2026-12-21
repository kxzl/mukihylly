import type { Entry } from "./types";
import { MARKETS } from "./types";

export const SHOP_HOST = "www.moominarabia.com";

export function decodeXml(s: string): string {
  return s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&");
}

/** The products sitemap URLs of the index, one list per market ("" is the default market). */
export function productSitemaps(indexXml: string): Record<string, string[]> {
  const out: Record<string, string[]> = {};
  for (const m of indexXml.matchAll(/<loc>([^<]+)<\/loc>/g)) {
    const url = decodeXml(m[1].trim());
    const mm = url.match(/^https:\/\/www\.moominarabia\.com\/(?:([a-z]{2}-[a-z]{2})\/)?sitemap_products_\d+\.xml(?:\?.*)?$/);
    if (!mm) continue;
    const market = mm[1] ?? "";
    if (!(MARKETS as readonly string[]).includes(market)) continue;
    (out[market] ??= []).push(url);
  }
  return out;
}

const MUG = /^moomin-(?:mug|mini-mug|minimug|tea-mug)-/;
const NOT_A_MUG = /(?:^|-)(?:set|2pc|2-pack|box|blindbox|keychain|charm|thermos)(?:-|$)/;

/** Cheap handle test. The strict identity gate (G1) comes with M2.3. */
export function isMugHandle(handle: string): boolean {
  return MUG.test(handle) && !NOT_A_MUG.test(handle);
}

const LOC = /<loc>https:\/\/www\.moominarabia\.com\/products\/([^<\/?]+)<\/loc>/g;

/** One regex pass over the handle list; the rest of the entry is read only for mugs. */
export function parseMugEntries(xml: string): { products: number; mugs: Entry[] } {
  let products = 0;
  const mugs: Entry[] = [];
  for (const m of xml.matchAll(LOC)) {
    products += 1;
    const handle = m[1];
    if (!isMugHandle(handle)) continue;
    const start = m.index! + m[0].length;
    const end = xml.indexOf("</url>", start);
    const block = xml.slice(start, end < 0 ? start + 2000 : end);
    const image = block.match(/<image:loc>([^<]+)<\/image:loc>/)?.[1];
    const title = block.match(/<image:title>([^<]*)<\/image:title>/)?.[1];
    const art = image?.match(/\/(\d{5,9})_[^\/]*$/)?.[1];
    mugs.push({
      handle,
      art,
      title: title ? decodeXml(title).slice(0, 120) : undefined,
      image: image ? decodeXml(image) : undefined,
    });
  }
  return { products, mugs };
}

/**
 * Which candidates a market sitemap lists. Localized sitemaps translate the handle (no-no, sv-se, fi-fi), but the image
 * file is the same in every market: its name starts with the article number. So the key is the article number, else
 * the image file name, else (last resort) the handle. Plain string search, no parsing.
 */
export function presentIn(xml: string, cands: { key: string; handle: string; art?: string; image?: string }[]): Set<string> {
  const out = new Set<string>();
  for (const c of cands) {
    const file = c.image?.split("?")[0].split("/").pop();
    const needle = c.art ? `/files/${c.art}_` : file ? `/${file}` : `/products/${c.handle}</loc>`;
    if (xml.includes(needle)) out.add(c.key);
  }
  return out;
}

export function ledgerKey(e: Entry): string {
  return e.art ?? `h:${e.handle}`;
}
