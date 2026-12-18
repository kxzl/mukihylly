"""The ranking and the auto-add rule. `lib/logic/mug_matcher.dart` has the same rule; keep them equal.

autoAdd = s1 >= T and s1 - s2 >= M and the best mug is in no twin pair.
s1, s2 = the best and second best score (best cosine over the copies of a mug). A twin pair is two mugs that look
too alike to tell apart by picture (same print in another size or colour, or the very same source photo).
"""
from __future__ import annotations

import numpy as np

TOP = 5


def rank(scores: np.ndarray, ids: list[str], k: int = TOP) -> list[tuple[str, float]]:
    """Best k (id, score), best first. Ties keep catalog order."""
    order = np.argsort(-scores, kind="stable")[:k]
    return [(ids[i], float(scores[i])) for i in order]


def decide(top: list[tuple[str, float]], twin_of: dict[str, str], T: float, M: float) -> tuple[bool, str | None]:
    """-> (auto-add, reason it was refused). `twin_of`: id -> one twin of it, for every id that is in a pair."""
    if not top:
        return False, "no candidates"
    best, s1 = top[0]
    if best in twin_of:
        return False, f"twin of {twin_of[best]}"
    if s1 < T:
        return False, f"score {s1:.3f} < {T:.3f}"
    s2 = top[1][1] if len(top) > 1 else -1.0
    if s1 - s2 < M:
        return False, f"margin {s1 - s2:.3f} < {M:.3f}"
    return True, None


def twin_map(pairs: list[tuple[str, str]]) -> dict[str, str]:
    out: dict[str, str] = {}
    for a, b in pairs:
        out.setdefault(a, b)
        out.setdefault(b, a)
    return out


def per_id_max(sim: np.ndarray, owner: np.ndarray, n_ids: int) -> np.ndarray:
    """(queries, copies) cosine -> (queries, ids): the best copy of each mug."""
    out = np.full((sim.shape[0], n_ids), -2.0, np.float32)
    for j in range(sim.shape[1]):
        np.maximum(out[:, owner[j]], sim[:, j], out=out[:, owner[j]])
    return out


def find_twins(vectors: np.ndarray, owner: np.ndarray, ids: list[str], cutoff: float) -> list[tuple[str, float, str]]:
    """Mug pairs whose best cross cosine (any copy against any copy) is above [cutoff]."""
    g = vectors @ vectors.T
    n = len(ids)
    best = per_id_max(g, owner, n)  # (copies, ids): best copy of mug j for each copy
    pair = per_id_max(best.T, owner, n)  # (ids, ids)
    out = []
    for a in range(n):
        for b in range(a + 1, n):
            if pair[a, b] > cutoff:
                out.append((ids[a], float(pair[a, b]), ids[b]))
    return sorted(out, key=lambda t: -t[1])
