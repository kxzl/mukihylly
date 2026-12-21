"""T1: device-made reference vectors (baked by the app's Dart code) vs the curated catalog.vec.
python -I evalt1.py SEG [SEG ...]  (env: REPLAY_WORK, LOCAL_CATALOG, QUERIES)   (SEG = a folder in work/baked; 'curated' = the curated rows themselves)"""
import json, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from recog import preprocess as P, rule as R, fit as F, vectors as V
from recog.augment import augment
from recog.embedder import Embedder

T = os.environ["REPLAY_WORK"]
H = os.environ["LOCAL_CATALOG"] + "/recognition"
QD = os.environ["QUERIES"]
vf = V.read(f"{H}/catalog.vec"); ids = list(vf.ids); idx = {i: n for n, i in enumerate(ids)}
owner = np.asarray(vf.owner); CV = vf.vectors.astype(np.float32)
twin = {}
for a, b in vf.twins: twin.setdefault(a, set()).add(b); twin.setdefault(b, set()).add(a)
emb = Embedder(f"{H}/model.tflite")
qs = F.load_queries(f"cross={QD}/cross,{QD}/cross.json") + F.load_queries(f"synth={QD}/synth,{QD}/synth.json")
Q = F.embed_queries(emb, qs, cache=__import__("pathlib").Path(f"{T}/q.npz"), model=__import__("pathlib").Path(f"{H}/model.tflite"))
qset = np.array([s for s, *_ in qs]); qtrue = [t for _, _, t, _ in qs]
meta = json.load(open(f"{T}/meta.json"))
def cat(i):
    if "mini" in i: return "mini"
    return "official" if meta.get(i, {}).get("source") in ("official", "retail") else "older"

def device_vectors(seg):
    cache = f"{T}/dev_{seg}.npz"
    if os.path.exists(cache):
        z = np.load(cache); return list(z["ids"]), z["v"]
    out_ids, vs = [], []
    for i in ids:
        p = f"{T}/baked/{seg}/{i}.png"
        if not os.path.exists(p): continue
        rgba = P.load_rgba(p); rgb = P.composite_white(rgba); m = P.mug_mask(rgba)
        v = [emb.vector(rgba)] + [emb.vector_of_copy(c, m) for c in augment(rgb, i)]
        out_ids.append(i); vs.append(np.stack(v))
    vs = np.stack(vs).astype(np.float32); np.savez(cache, ids=np.array(out_ids), v=vs); return out_ids, vs

S_cur = R.per_id_max(Q @ CV.T, owner, len(ids))  # queries x ids
def ok1(top, t): return top == t
def okt(top, t): return top == t or top in twin.get(t, ())

def score(S):
    r = {}
    for k in ("cross", "synth"):
        sel = [q for q in range(len(qs)) if qset[q] == k and qtrue[q] in idx]
        top = np.argsort(-S[sel], axis=1, kind="stable")[:, :5]
        t1 = [ids[top[n, 0]] == qtrue[q] for n, q in enumerate(sel)]
        t1t = [okt(ids[top[n, 0]], qtrue[q]) for n, q in enumerate(sel)]
        t5 = [qtrue[q] in [ids[j] for j in top[n]] for n, q in enumerate(sel)]
        r[k] = dict(n=len(sel), top1=float(np.mean(t1)), top1_twin=float(np.mean(t1t)), top5=float(np.mean(t5)))
    return r

def by_cat(S, which):
    """top-1/top-5 on the queries of mugs in `which` (per category)."""
    res = {}
    for c in ("official", "older", "mini", "all"):
        for k in ("cross", "synth"):
            sel = [q for q in range(len(qs)) if qset[q] == k and qtrue[q] in which and (c == "all" or cat(qtrue[q]) == c)]
            if not sel: continue
            top = np.argsort(-S[sel], axis=1, kind="stable")[:, :5]
            res[f"{c}/{k}"] = dict(n=len(sel),
                top1=round(100 * float(np.mean([ids[top[n, 0]] == qtrue[q] for n, q in enumerate(sel)])), 1),
                top1_twin=round(100 * float(np.mean([okt(ids[top[n, 0]], qtrue[q]) for n, q in enumerate(sel)])), 1),
                top5=round(100 * float(np.mean([qtrue[q] in [ids[j] for j in top[n]] for n, q in enumerate(sel)])), 1))
    return res

report = {"baseline": by_cat(S_cur, set(ids))}
for seg in sys.argv[1:]:
    dids, DV = device_vectors(seg)
    kinds = json.load(open(f"{T}/baked/{seg}.json"))
    S_dev = np.full_like(S_cur, -2.0)
    for n, i in enumerate(dids):
        S_dev[:, idx[i]] = (Q @ DV[n].T).max(axis=1)
    r = {}
    # (a) cosine of the device picture vector vs the curated picture vector (row 0) of the same mug; and best of 4x4
    a = {}
    for n, i in enumerate(dids):
        rows = CV[owner == idx[i]]
        a[i] = dict(c0=float(DV[n][0] @ rows[0]), best=float((DV[n] @ rows.T).max()), kind=kinds[i]["kind"], why=kinds[i]["why"], cat=cat(i))
    r["a"] = {c: dict(n=len(v), median=round(float(np.median(v)), 3), p10=round(float(np.percentile(v, 10)), 3), min=round(float(np.min(v)), 3))
              for c in ("official", "older", "mini", "all")
              for v in [[x["c0"] for x in a.values() if c == "all" or x["cat"] == c]] if v}
    from collections import Counter
    r["kinds"] = {c: dict(Counter(x["kind"] for x in a.values() if c == "all" or x["cat"] == c)) for c in ("official", "older", "mini", "all")}
    r["why"] = dict(Counter(x["why"] for x in a.values() if x["why"]))
    # (b1) one new mug at a time: its curated rows replaced by device rows, every other mug curated
    oneat = np.zeros(len(qs), bool); oneat5 = np.zeros(len(qs), bool); oneat_t = np.zeros(len(qs), bool)
    for q in range(len(qs)):
        t = qtrue[q]
        if t not in idx: continue
        row = S_cur[q].copy(); row[idx[t]] = S_dev[q, idx[t]]
        top = np.argsort(-row, kind="stable")[:5]
        oneat[q] = ids[top[0]] == t; oneat_t[q] = okt(ids[top[0]], t); oneat5[q] = t in [ids[j] for j in top]
    b1 = {}
    for c in ("official", "older", "mini", "all"):
        for k in ("cross", "synth"):
            sel = [q for q in range(len(qs)) if qset[q] == k and qtrue[q] in idx and (c == "all" or cat(qtrue[q]) == c)]
            if sel: b1[f"{c}/{k}"] = dict(n=len(sel), top1=round(100 * oneat[sel].mean(), 1), top1_twin=round(100 * oneat_t[sel].mean(), 1), top5=round(100 * oneat5[sel].mean(), 1))
    r["b_one_at_a_time"] = b1
    # (b2) the plan's swap: 30 random mugs at once, 20 draws; top-1/5 over all queries, delta to baseline
    rng = np.random.default_rng(7); base = score(S_cur); d = {"cross": [], "synth": []}; d5 = {"cross": [], "synth": []}
    for _ in range(20):
        pick = rng.choice(len(dids), 30, replace=False)
        S2 = S_cur.copy()
        for n in pick: S2[:, idx[dids[n]]] = S_dev[:, idx[dids[n]]]
        s = score(S2)
        for k in d: d[k].append(100 * (s[k]["top1"] - base[k]["top1"])); d5[k].append(100 * (s[k]["top5"] - base[k]["top5"]))
    r["b_swap30"] = {k: dict(top1_delta_mean=round(float(np.mean(d[k])), 2), top1_delta_worst=round(float(np.min(d[k])), 2),
                             top5_delta_mean=round(float(np.mean(d5[k])), 2)) for k in d}
    # (c) steal: add 30 random device mugs as extra ids next to their curated rows; other mugs' queries losing top-1
    rng = np.random.default_rng(11); lost = {"cross": [], "synth": []}; lost_twin = {"cross": [], "synth": []}
    for _ in range(20):
        pick = [dids[n] for n in rng.choice(len(dids), 30, replace=False)]
        extra = np.stack([S_dev[:, idx[i]] for i in pick], axis=1)
        for k in lost:
            sel = [q for q in range(len(qs)) if qset[q] == k and qtrue[q] in idx and qtrue[q] not in pick]
            was = np.array([ids[int(np.argmax(S_cur[q]))] == qtrue[q] for q in sel])
            stolen = np.array([extra[q].max() > S_cur[q].max() for q in sel])
            # a steal by the device copy of a true twin of the query's mug is allowed
            tw = np.array([pick[int(np.argmax(extra[q]))] in twin.get(qtrue[q], ()) for q in sel])
            lost[k].append(100 * float(np.mean(was & stolen)))
            lost_twin[k].append(100 * float(np.mean(was & stolen & ~tw)))
    r["c_steal30"] = {k: dict(points_lost_mean=round(float(np.mean(lost[k])), 2), points_lost_excl_twins=round(float(np.mean(lost_twin[k])), 2),
                              worst=round(float(np.max(lost_twin[k])), 2)) for k in lost}
    # phone twin check: device vectors vs every other curated mug, >= 0.92
    tw = []
    for n, i in enumerate(dids):
        g = R.per_id_max(DV[n] @ CV.T, owner, len(ids)).max(axis=0); g[idx[i]] = -1
        j = int(np.argmax(g))
        if g[j] >= 0.92: tw.append((i, ids[j], round(float(g[j]), 3), ids[j] in twin.get(i, ())))
    r["phone_twins"] = dict(n=len(tw), known_twin=sum(x[3] for x in tw), pairs=tw)
    r["per_mug"] = a
    report[seg] = r
    print(seg, json.dumps({k: r[k] for k in ("a", "kinds", "b_one_at_a_time", "b_swap30", "c_steal30")}, indent=None)[:3000], flush=True)
json.dump(report, open(f"{T}/t1-report.json", "w"), indent=1)
print("baseline", json.dumps(report["baseline"]))
