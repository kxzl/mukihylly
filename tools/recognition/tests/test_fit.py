import numpy as np

from recog import fit


def test_fit_picks_a_rule_with_no_wrong_auto_adds_and_prefers_safety():
    rng = np.random.default_rng(1)
    n = 400
    ok = np.ones(n, bool)
    s1 = np.where(ok, rng.uniform(0.85, 0.99, n), 0)
    mg = rng.uniform(0.06, 0.2, n)
    # 40 wrong queries with low score and low margin
    wrong = rng.choice(n, 40, replace=False)
    ok[wrong] = False
    s1[wrong] = rng.uniform(0.5, 0.8, 40)
    mg[wrong] = rng.uniform(0.0, 0.03, 40)
    w = np.full(n, 1 / n)
    t, m = fit.fit_rule(s1, mg, ok, w, np.ones(n, bool))
    sel = (s1 >= t) & (mg >= m)
    assert sel.sum() > 300 and (sel & ~ok).sum() == 0


def test_twin_top1_is_never_usable():
    s1 = np.array([0.99, 0.99])
    mg = np.array([0.2, 0.2])
    ok = np.array([True, False])
    usable = np.array([True, False])  # the wrong one is a twin: not auto-added, so it does not count against the rule
    t, m = fit.fit_rule(s1, mg, ok, np.array([0.5, 0.5]), usable)
    assert t is not None


def test_each_mug_counts_the_same_and_each_set_gets_half_of_it():
    truth = ["a"] * 6 + ["b"] * 1  # a has 5 synthetic + 1 cross query, b only a cross query
    sets = ["synth"] * 5 + ["cross", "cross"]
    w = fit.weights(truth, sets, np.zeros(7, bool))
    assert abs(w.sum() - 0.8) < 1e-9
    assert abs(w[:5].sum() - 0.2) < 1e-9 and abs(w[5] - 0.2) < 1e-9  # mug a: half synthetic, half cross
    assert abs(w[6] - 0.4) < 1e-9  # mug b: all of it on its one cross query


def test_open_rows_weigh_a_fifth():
    truth = ["a", "a"]
    w = fit.weights(truth, ["s", "s"], np.array([False, True]))
    assert abs(w[0] - 0.8) < 1e-9 and abs(w[1] - 0.2) < 1e-9
