"""Evaluate the matcher on query cut-outs and fit the auto-add rule (T, M).

Queries: a folder of 512x512 RGBA cut-outs `<qid>.png` and a JSON `{"queries": {"<qid>": {"id": "<true mug id>"}}}`.
Closed set: the true mug is among the references. Open set: the same queries with the true mug removed, so every
auto-add is wrong ("a mug that is not in the catalog"). Fit: closed 80 % of the weight, open 20 %; wrong auto-adds at
most 1 % of the auto-adds (weighted); then the most auto-adds. The twin rule is part of the decision, so twins never
count as auto-added.
"""
from __future__ import annotations

import itertools
import json
import zlib
from pathlib import Path

import numpy as np

from . import preprocess as P
from . import rule as R
from .embedder import Embedder


def load_queries(spec: str) -> list[tuple[str, str, str, Path]]:
    """'name=DIR,JSON' -> [(set name, qid, true id, png path)]. Queries the JSON does not list are skipped."""
    name, rest = spec.split("=", 1)
    folder, js = rest.split(",", 1)
    meta = json.load(open(js))["queries"]
    return [(name, q, m["id"], Path(folder) / f"{q}.png") for q, m in sorted(meta.items()) if (Path(folder) / f"{q}.png").exists()]


def embed_queries(emb: Embedder, queries, cache: Path | None = None) -> np.ndarray:
    key = [f"{s}/{q}" for s, q, _, _ in queries]
    if cache and cache.exists():
        z = np.load(cache, allow_pickle=False)
        if list(z["keys"]) == key:
            return z["q"]
    q = np.stack([emb.vector(P.load_rgba(p)) for *_, p in queries])
    if cache:
        np.savez(cache, keys=np.array(key), q=q)
    return q


def table(Q, truth, sets, vf, T: float | None = None, M: float | None = None):
    """Per-query numbers for the closed and the open set: arrays s1, margin, twin, ok, open, set index, truth id."""
    owner = np.asarray(vf.owner)
    ids = vf.ids
    index = {i: n for n, i in enumerate(ids)}
    twin = R.twin_map(vf.twins)
    S = R.per_id_max(Q @ vf.vectors.T, owner, len(ids))
    rows = []
    for is_open in (False, True):
        for qi, t in enumerate(truth):
            if t not in index:
                continue
            row = S[qi].copy()
            if is_open:
                row[index[t]] = -9.0
            top = R.rank(row, ids)
            rows.append((top[0][1], top[0][1] - top[1][1], top[0][0] in twin, (not is_open) and top[0][0] == t,
                         is_open, sets[qi], t, [i for i, _ in top], top))
    return rows


def fit_rule(s1, mg, ok, w, usable, max_wrong=0.01, slack=0.01):
    """Most auto-adds with at most [max_wrong] wrong (weighted). Rules within [slack] of the most auto-adds count as
    equal, and of those the one with the fewest weighted wrong auto-adds wins, then the highest T, then the highest M:
    the in-sample optimum sits on the edge of the data, a rule a little stricter than it costs little."""
    ts = np.unique(np.round(np.quantile(s1, np.linspace(0, 1, 80)), 4))
    ms = np.unique(np.round(np.concatenate([[0], np.quantile(mg, np.linspace(0, 1, 50))]), 4))
    found = []
    for t, m in itertools.product(ts, ms):
        sel = (s1 >= t) & (mg >= m) & usable
        a = w[sel].sum()
        if a == 0:
            continue
        wrong = w[sel & ~ok].sum()
        if wrong / a <= max_wrong:
            found.append((a / w.sum(), wrong, float(t), float(m)))
    if not found:
        return None
    top = max(f[0] for f in found)
    near = [f for f in found if f[0] >= top - slack]
    best = min(near, key=lambda f: (f[1], -f[2], -f[3]))
    return best[2], best[3]


def run(rows, set_names):
    s1 = np.array([r[0] for r in rows]); mg = np.array([r[1] for r in rows])
    twin = np.array([r[2] for r in rows]); ok = np.array([r[3] for r in rows]); is_open = np.array([r[4] for r in rows])
    sets = np.array([r[5] for r in rows]); truth = [r[6] for r in rows]
    usable = ~twin
    w = np.where(is_open, 0.2 / max(is_open.sum(), 1), 0.8 / max((~is_open).sum(), 1))
    rule = fit_rule(s1, mg, ok, w, usable)
    par = np.array([zlib.crc32(t.encode()) % 2 for t in truth])
    ho = {"closed_auto": 0, "closed_n": 0, "closed_wrong": 0, "open_auto": 0, "open_n": 0}
    for fold in (0, 1):
        tr = par == fold
        r = fit_rule(s1[tr], mg[tr], ok[tr], w[tr], usable[tr])
        if r is None:
            continue
        te = ~tr
        sel = (s1 >= r[0]) & (mg >= r[1]) & usable
        ho["closed_auto"] += int((sel & te & ~is_open).sum()); ho["closed_wrong"] += int((sel & te & ~is_open & ~ok).sum())
        ho["closed_n"] += int((te & ~is_open).sum()); ho["open_auto"] += int((sel & te & is_open).sum()); ho["open_n"] += int((te & is_open).sum())
    out = {"T": rule[0] if rule else None, "M": rule[1] if rule else None, "holdout": ho, "sets": {}}
    for name in set_names:
        sel_set = (sets == name) & ~is_open
        top1 = float(ok[sel_set].mean()) if sel_set.any() else None
        top5 = float(np.mean([truth[i] in rows[i][7] for i in np.flatnonzero(sel_set)])) if sel_set.any() else None
        info = {"n": int(sel_set.sum()), "top1": top1, "top5": top5}
        if rule:
            sel = (s1 >= rule[0]) & (mg >= rule[1]) & usable & sel_set
            info.update(auto=int(sel.sum()), auto_wrong=int((sel & ~ok).sum()))
        out["sets"][name] = info
    if rule:
        sel = (s1 >= rule[0]) & (mg >= rule[1]) & usable & is_open
        out["open"] = {"n": int(is_open.sum()), "auto": int(sel.sum())}
    return out
