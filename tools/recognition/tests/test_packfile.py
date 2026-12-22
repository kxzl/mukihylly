"""The vectors are never built from the close-cut pack the app shows."""
import io
import json
import struct

import pytest
from PIL import Image

from recog.packfile import read_pack


def write(path, **extra):
    b = io.BytesIO()
    Image.new("RGBA", (8, 8), (1, 2, 3, 255)).save(b, "WEBP", lossless=True)
    data = b.getvalue()
    head = json.dumps({"entries": [{"name": "a.webp", "offset": 0, "length": len(data), "cutout": True, **extra}]}).encode()
    path.write_bytes(b"MKHP" + struct.pack(">I", len(head)) + head + data)
    return path


def test_paper_pack_is_read(tmp_path):
    assert read_pack(write(tmp_path / "p.pack"))["a"].shape == (8, 8, 4)


def test_close_cut_pack_is_refused(tmp_path):
    with pytest.raises(ValueError, match="master pack"):
        read_pack(write(tmp_path / "p.pack", foot=[1, 5, 8]))
