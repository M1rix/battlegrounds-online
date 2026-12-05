"""Strict fixed-width little-endian WDBC reader for selected 3.3.5a tables."""
from dataclasses import dataclass
from pathlib import Path
import math
import struct

class DataError(ValueError):
    pass

@dataclass(frozen=True)
class Row:
    words: bytes
    strings: bytes

    def u(self, i):
        return struct.unpack_from("<I", self.words, i * 4)[0]

    def i(self, i):
        return struct.unpack_from("<i", self.words, i * 4)[0]

    def f(self, i):
        v = struct.unpack_from("<f", self.words, i * 4)[0]
        if not math.isfinite(v):
            raise DataError("Non-finite float")
        return v

    def s(self, i):
        offset = self.u(i)
        if offset >= len(self.strings):
            raise DataError(f"Invalid string offset {offset}")
        end = self.strings.find(b"\x00", offset)
        if end < 0:
            raise DataError("Unterminated string")
        try:
            return self.strings[offset:end].decode("utf-8")
        except UnicodeDecodeError as exc:
            raise DataError("Invalid UTF-8 string") from exc

class WDBC:
    def __init__(self, data, fields=None, name="<memory>"):
        self.name = name
        if len(data) < 20:
            raise DataError(f"{name}: truncated header")
        magic, count, cols, width, size = struct.unpack_from("<4s4I", data)
        if magic != b"WDBC" or not 0 < cols <= 512 or width != cols * 4:
            raise DataError(f"{name}: invalid fixed-width WDBC")
        if fields is not None and fields != cols:
            raise DataError(f"{name}: expected {fields} fields, got {cols}")
        if count > 2_000_000 or len(data) != 20 + count * width + size:
            raise DataError(f"{name}: invalid size")
        strings = data[20 + count * width:]
        if not strings or strings[0] != 0 or strings[-1] != 0:
            raise DataError(f"{name}: invalid string block")
        self.fields = cols
        self.rows = {}
        for n in range(count):
            start = 20 + n * width
            row = Row(data[start:start + width], strings)
            key = row.u(0)
            if key in self.rows:
                raise DataError(f"{name}: duplicate ID {key}")
            self.rows[key] = row

    @classmethod
    def load(cls, path, fields=None):
        path = Path(path)
        if path.stat().st_size > 128 * 1024 * 1024:
            raise DataError(f"{path}: file too large")
        return cls(path.read_bytes(), fields, path.name)

    def require(self, key):
        if key not in self.rows:
            raise DataError(f"{self.name}: missing ID {key}")
        return self.rows[key]

    def optional(self, key):
        return self.require(key) if key else None
