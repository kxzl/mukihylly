import numpy as np

from recog import vectors

# The same bytes `test/data/vector_file_test.dart` parses.
GOLDEN = (
    "4d4b56430200010074d2040000010203040506070802000004000000030000000000003f0000803e0100610100620100630000"
    "0100020002000100000000000100000000000000000000803f00000000000000000000803f000080bf0000000000000000000000bf"
)
GOLDEN_F16 = (
    "4d4b56430200010074d2040000010203040506070802000104000000030000000000003f0000803e0100610100620100630000"
    "010002000200010000000000010000000000000000003c00000000003c00bc0000000000b8"
)
GOLDEN_INT8 = (
    "4d4b56430200010074d2040000010203040506070802000204000000030000000000003f0000803e0100610100620100630000"
    "0100020002000100000000000100000000000000000402013c0402013c0402013c0402813b7f00007f81000081"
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


def test_golden_bytes_other_dtypes(tmp_path):
    p = tmp_path / "x.vec"
    for dtype, golden in ((vectors.FLOAT16, GOLDEN_F16), (vectors.INT8, GOLDEN_INT8)):
        vectors.write(p, sample(), dtype)
        assert p.read_bytes().hex() == golden
        back = vectors.read(p)
        assert np.allclose(back.vectors, sample().vectors, atol=1e-6)


def test_int8_error_is_small_and_matches_what_quantize_promises(tmp_path):
    rng = np.random.default_rng(1)
    v = rng.normal(size=(40, 576)).astype(np.float32)
    v /= np.linalg.norm(v, axis=1, keepdims=True)
    vf = vectors.VectorFile("t", ["a"], np.zeros(40, int), v, 0.5, 0.1)
    p = tmp_path / "x.vec"
    vectors.write(p, vf, vectors.INT8)
    back = vectors.read(p).vectors
    assert np.array_equal(back, vectors.quantize(v, vectors.INT8)[1])
    assert (np.abs(back - v).max(axis=1) <= 0.5 * np.abs(v).max(axis=1) / 127 + 1e-6).all()
    # a quarter of the size of float32 (plus 4 bytes of scale per row)
    assert p.stat().st_size < 40 * 576 * 4 // 3


def test_int8_zero_row_stays_zero(tmp_path):
    vf = sample()
    vf.vectors = np.zeros((4, 2), np.float32)
    p = tmp_path / "x.vec"
    vectors.write(p, vf, vectors.INT8)
    assert not vectors.read(p).vectors.any()


def test_unknown_dtype_is_refused(tmp_path):
    p = tmp_path / "x.vec"
    vectors.write(p, sample())
    b = bytearray(p.read_bytes())
    b[23] = 3  # dtype byte (4 magic + 2 version + 2 id length + 1 id + 4 + 8 + 2 dims)
    p.write_bytes(bytes(b))
    try:
        vectors.read(p)
    except ValueError:
        return
    raise AssertionError("dtype 3 not refused")


def test_quantize_refuses_nan_and_inf():
    for bad in (np.nan, np.inf, -np.inf):
        v = np.array([[1, 0], [0, bad]], np.float32)
        for dtype in (vectors.FLOAT32, vectors.FLOAT16, vectors.INT8):
            try:
                vectors.quantize(v, dtype)
            except ValueError:
                continue
            raise AssertionError(f"{bad} not refused for dtype {dtype}")
