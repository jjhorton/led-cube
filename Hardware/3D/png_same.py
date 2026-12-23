"""Exit 0 if two PNG files have the same size and pixels, 1 otherwise.

FreeCAD writes metadata (such as a timestamp) into its PNGs, so two renders
of an unchanged model are never byte-identical. The workflow uses this to
commit the preview only when the picture itself has changed.

    python3 Hardware/3D/png_same.py old.png new.png
"""

import struct
import sys
import zlib


def image_data(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("%s is not a PNG" % path)
    pos, header, idat = 8, None, []
    while pos < len(data):
        (length,) = struct.unpack(">I", data[pos:pos + 4])
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            header = body
        elif kind == b"IDAT":
            idat.append(body)
        pos += 12 + length
    return header, zlib.decompress(b"".join(idat))


def main(old, new):
    try:
        return 0 if image_data(old) == image_data(new) else 1
    except (OSError, ValueError, zlib.error):
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
