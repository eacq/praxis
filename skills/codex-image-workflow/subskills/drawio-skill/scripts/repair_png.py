#!/usr/bin/env python3
"""Validate a PNG or repair draw.io's known length-only IEND suffix.

A valid PNG is left byte-for-byte unchanged. Other formats and truncations
are rejected without changing the file. SVG/PDF are not handled here.
"""
import struct
import sys
import zlib

SIGNATURE = b"\x89PNG\r\n\x1a\n"
ZERO_LENGTH = b"\x00" * 4
IEND = b"\x00\x00\x00\x00IEND\xaeB\x60\x82"


def needs_repair(data: bytes) -> bool:
    if not data.startswith(SIGNATURE):
        raise ValueError("not a PNG")
    offset = len(SIGNATURE)
    seen_header = seen_image = False
    while offset < len(data):
        if len(data) - offset == 4 and data[offset:] == ZERO_LENGTH and seen_header and seen_image:
            return True
        if len(data) - offset < 12:
            break
        length, kind = struct.unpack_from(">I4s", data, offset)
        payload_end = offset + 8 + length
        if payload_end + 4 > len(data):
            break
        if zlib.crc32(memoryview(data)[offset + 4:payload_end]) != struct.unpack_from(">I", data, payload_end)[0]:
            raise ValueError("invalid PNG chunk checksum")
        if not seen_header:
            if kind != b"IHDR" or length != 13:
                raise ValueError("invalid PNG header")
            seen_header = True
        elif kind == b"IHDR":
            raise ValueError("duplicate PNG header")
        if kind == b"IDAT":
            seen_image = True
        elif kind == b"IEND":
            if seen_image and data[offset:] == IEND:
                return False
            raise ValueError("invalid PNG end chunk")
        offset = payload_end + 4
    raise ValueError("missing or unsupported truncated PNG end chunk")


def repair(path: str) -> bool:
    with open(path, "r+b") as f:
        if not needs_repair(f.read()):
            return False
        f.write(IEND[4:])
    return True


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("usage: repair_png.py <path>", file=sys.stderr)
        sys.exit(2)
    try:
        if repair(sys.argv[1]):
            print(f"repaired {sys.argv[1]}")
    except (ValueError, OSError) as exc:
        print(f"PNG not repaired: {exc}", file=sys.stderr)
        sys.exit(1)
