import numpy as np

from recog import vectors

# The same bytes `test/data/vector_file_test.dart` parses.
GOLDEN = (
    "4d4b56430200010074d2040000010203040506070802000004000000030000000000003f0000803e0100610100620100630000"
    "0100020002000100000000000100000000000000000000803f00000000000000000000803f000080bf0000000000000000000000bf"
)


def sample() -> vectors.VectorFile:
    return vectors.VectorFile(
        "t", ["a", "b", "c"], np.array([0, 1, 2, 2]),
        np.array([[1, 0], [0, 1], [-1, 0], [0, -0.5]], np.float32), 0.5, 0.25, [("a", "b")], 1234, bytes(range(1, 9)),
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
    assert back.model_bytes == 1234 and back.model_sha8 == bytes(range(1, 9))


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


def test_refuses_to_write_numbers_that_would_auto_add_everything(tmp_path):
    for t, m in ((float("nan"), 0.1), (-1.0, 0.1), (0.0, 0.1), (0.5, float("nan")), (0.5, -0.1), (1.5, 0.1)):
        vf = sample()
        vf.T, vf.M = t, m
        try:
            vectors.write(tmp_path / "x.vec", vf)
        except ValueError:
            continue
        raise AssertionError(f"wrote T {t} M {m}")


def test_model_fingerprint(tmp_path):
    p = tmp_path / "m.bin"
    p.write_bytes(b"abc")
    size, sha8 = vectors.model_fingerprint(p)
    assert size == 3 and sha8.hex() == "ba7816bf8f01cfea"
