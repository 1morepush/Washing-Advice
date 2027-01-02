"""Deciding whether an upload is a picture worth keeping.

Sync stores what it is given for an account nobody vouched for, so without this
it would be free storage for anything at all. An upload has to *be* one of the
three formats the app writes, whatever it says it is.
"""

from __future__ import annotations

import io
import re
import warnings

from PIL import Image

NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,199}")
"""What a picture may be called. The app derives names from a garment's id and
what the picture shows; anything that could mean something in a path is out."""

SHA256 = re.compile(r"[0-9a-f]{64}")

_CONTENT_TYPES = {"JPEG": "image/jpeg", "PNG": "image/png", "WEBP": "image/webp"}

MAX_PIXELS = 50_000_000
"""Far above what the app stores (1600 on the long edge). A small file can claim
enormous dimensions, and the phone that downloaded it would have to decode them."""


def content_type_of(data: bytes) -> str | None:
    """The MIME type of a picture, or None when it is not one.

    Read from the bytes and never from what the client declared. Nothing is
    decoded: the header is parsed and, for PNG, the checksums are verified.
    """
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(data), formats=list(_CONTENT_TYPES)) as image:
                width, height = image.size
                kind = image.format
                image.verify()
    except Exception:  # Pillow raises a wide variety for something malformed.
        return None
    if width * height > MAX_PIXELS:
        return None
    return _CONTENT_TYPES.get(kind or "")
