import numpy as np

from recog import rule as R


def test_rank_orders_and_keeps_catalog_order_on_ties():
    top = R.rank(np.array([0.5, 0.9, 0.9, 0.1]), ["a", "b", "c", "d"], k=3)
    assert [i for i, _ in top] == ["b", "c", "a"]


def test_per_id_max_takes_best_copy():
    sim = np.array([[0.1, 0.8, 0.3, 0.2]])
    out = R.per_id_max(sim, np.array([0, 0, 1, 1]), 2)
    assert out.tolist() == [[np.float32(0.8), np.float32(0.3)]]


T, M = 0.864, 0.048


def test_decide_cases_match_the_dart_tests():
    twin = R.twin_map([("a", "z")])
    assert R.decide([("a", 0.95), ("b", 0.80)], {}, T, M) == (True, None)
    assert R.decide([("a", T), ("b", T - M - 1e-9)], {}, T, M)[0] is True
    assert R.decide([("a", 0.86), ("b", 0.5)], {}, T, M) == (False, "score 0.860 < 0.864")
    assert R.decide([("a", 0.95), ("b", 0.93)], {}, T, M) == (False, "margin 0.020 < 0.048")
    assert R.decide([("a", 0.99), ("b", 0.1)], twin, T, M) == (False, "twin of z")
    assert R.decide([("a", 0.9)], {}, T, M)[0] is True
    assert R.decide([], {}, T, M)[0] is False


def test_find_twins_uses_every_copy_of_both_mugs():
    v = np.array([[1, 0], [0, 1], [0.99, 0.14], [-1, 0]], np.float32)
    v = v / np.linalg.norm(v, axis=1, keepdims=True)
    owner = np.array([0, 0, 1, 2])  # mug a has copies 0 and 1; copy 1 is far from b's copy, copy 0 is close
    pairs = R.find_twins(v, owner, ["a", "b", "c"], 0.95)
    assert [(x, y) for x, _, y in pairs] == [("a", "b")]
