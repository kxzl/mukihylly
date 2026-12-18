import numpy as np

from recog import vectors

# The same bytes `test/data/vector_file_test.dart` parses.
GOLDEN = (
    "4d4b5643010001007402000004000000030000000000003f0000803e010061010062010063000001000200020001000000000001"
    "000000000000803f00000000000000000000803f000080bf0000000000000000000000bf"
)


def sample() -> vectors.VectorFile:
    return vectors.VectorFile(
        "t", ["a", "b", "c"], np.array([0, 1, 2, 2]),
        np.array([[1, 0], [0, 1], [-1, 0], [0, -0.5]], np.float32), 0.5, 0.25, [("a", "b")],
    )


def test_golden_bytes(tmp_path):
    p = tmp_path / "x.vec"
    vectors.write(p, sample())
    assert p.read_bytes().hex() == GOLDEN


def test_round_trip(tmp_path):
    p = tmp_path / "x.vec"
    vectors.write(p, sample())
    back = vectors.read(p)
    assert back.model_id == "t" and back.ids == ["a", "b", "c"] and back.twins == [("a", "b")]
    assert back.owner.tolist() == [0, 1, 2, 2]
    assert back.vectors.tolist() == sample().vectors.tolist()
    assert (back.T, back.M) == (0.5, 0.25)


def test_vectors_start_on_an_8_byte_boundary(tmp_path):
    p = tmp_path / "x.vec"
    vf = sample()
    vf.model_id = "a-longer-model-id"
    vectors.write(p, vf)
    assert (p.stat().st_size - vf.vectors.nbytes) % 8 == 0


def test_rejects_other_files(tmp_path):
    p = tmp_path / "x.vec"
    p.write_bytes(b"nope")
    try:
        vectors.read(p)
    except ValueError:
        return
    raise AssertionError("not refused")
