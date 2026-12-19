"""Validate the XAR/PBZX extraction primitives independently of the network."""
import importlib.util
import io
import lzma
from pathlib import Path
import struct
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "extract_macos", ROOT / "actions/prepare-macos-gstreamer/extract.py")
extract_macos = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(extract_macos)


class MacSdkTests(unittest.TestCase):
    def test_mixed_compressed_and_raw_pbzx_blocks(self):
        first = b"c" * 1024
        second = b"uncompressed tail"
        packed = lzma.compress(first)
        payload = (b"pbzx" + struct.pack(">Q", 1024)
                   + struct.pack(">QQ", len(first), len(packed)) + packed
                   + struct.pack(">QQ", len(second), len(second)) + second)
        result = io.BytesIO()
        extract_macos.unpack_pbzx(io.BytesIO(payload), result)
        self.assertEqual(result.getvalue(), first + second)

    def test_rejects_truncated_or_invalid_pbzx(self):
        header = b"pbzx" + struct.pack(">Q", 1024)
        for payload in (b"gzip", header + b"a", header + struct.pack(">QQ", 3, 3) + b"ab",
                        header + struct.pack(">QQ", 2048, 1) + b"x"):
            with self.subTest(payload=payload), self.assertRaises(ValueError):
                extract_macos.unpack_pbzx(io.BytesIO(payload), io.BytesIO())

    def test_xar_member_uses_heap_relative_offset(self):
        payload = b"member contents"
        xml = (b'<xar><toc><file><name>core.pkg</name><file><name>Payload</name>'
               b'<data><offset>20</offset><length>' + str(len(payload)).encode()
               + b'</length><encoding style="application/octet-stream"/></data>'
               b'</file></file></toc></xar>')
        toc_data = zlib.compress(xml)
        stream = io.BytesIO(struct.pack(">4sHHQQI", b"xar!", 28, 1,
                                        len(toc_data), len(xml), 1)
                            + toc_data + b"x" * 20 + payload)
        toc, base = extract_macos.xar_toc(stream)
        length = extract_macos.xar_member(stream, toc, base, "core.pkg",
                                          "Payload", "application/octet-stream")
        self.assertEqual(stream.read(length), payload)

    def test_bounded_pbzx_cannot_read_next_xar_member(self):
        data = b"abc"
        payload = (b"pbzx" + struct.pack(">Q", 1024)
                   + struct.pack(">QQ", len(data), len(data)) + data)
        stream = io.BytesIO(payload + b"not part of payload")
        result = io.BytesIO()
        extract_macos.unpack_pbzx(stream, result, len(payload))
        self.assertEqual(result.getvalue(), data)
        self.assertEqual(stream.read(), b"not part of payload")
        with self.assertRaises(ValueError):
            extract_macos.unpack_pbzx(io.BytesIO(payload), io.BytesIO(), len(payload)-1)


if __name__ == "__main__":
    unittest.main()
