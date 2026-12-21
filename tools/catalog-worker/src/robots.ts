/** Minimal robots.txt reader: groups, Allow/Disallow with * and $, longest match wins, Allow wins a tie. */

interface Rule {
  allow: boolean;
  re: RegExp;
  len: number;
}

export interface Robots {
  /** True when a group names our user-agent token (the plan stops the host then). */
  namesUs: boolean;
  allowed(pathAndQuery: string): boolean;
}

function rulePattern(p: string): RegExp {
  const esc = p.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*");
  return new RegExp("^" + esc.replace(/\\\$$/, "$"));
}

export function parseRobots(text: string, token: string): Robots {
  const tok = token.toLowerCase();
  const groups: { agents: string[]; rules: Rule[] }[] = [];
  let cur: { agents: string[]; rules: Rule[] } | null = null;
  let inAgents = false;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/#.*/, "").trim();
    const i = line.indexOf(":");
    if (i < 0) continue;
    const field = line.slice(0, i).trim().toLowerCase();
    const value = line.slice(i + 1).trim();
    if (field === "user-agent") {
      if (!cur || !inAgents) {
        cur = { agents: [], rules: [] };
        groups.push(cur);
      }
      cur.agents.push(value.toLowerCase());
      inAgents = true;
    } else if (field === "allow" || field === "disallow") {
      inAgents = false;
      if (cur && value !== "") cur.rules.push({ allow: field === "allow", re: rulePattern(value), len: value.length });
    } else {
      inAgents = false;
    }
  }
  const mine = groups.filter((g) => g.agents.some((a) => a !== "*" && a !== "" && tok.includes(a)));
  const chosen = mine.length ? mine : groups.filter((g) => g.agents.includes("*"));
  const rules = chosen.flatMap((g) => g.rules);
  return {
    namesUs: mine.length > 0,
    allowed(path: string): boolean {
      let best: Rule | null = null;
      for (const r of rules) {
        if (!r.re.test(path)) continue;
        if (!best || r.len > best.len || (r.len === best.len && r.allow)) best = r;
      }
      return best ? best.allow : true;
    },
  };
}
