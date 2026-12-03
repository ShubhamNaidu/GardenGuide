"""Cleaning up uploaded plant photos before Claude sees them.

Phones send photos in many shapes: HEIC from iPhones, sideways pictures that only look upright
because of an EXIF "rotate me" tag, 12-megapixel files. We turn every photo into the same thing:

1. decode it (HEIC too, thanks to pillow-heif),
2. apply the EXIF rotation, so "up" really is up (Claude ignores EXIF tags),
3. shrink it so the long edge is at most 1568 px - bigger images cost more tokens without
   helping Claude see more (it scales them down itself),
4. save it as a JPEG at quality 80.

The app already shrinks photos to save upload time; doing it here too means the server never
depends on what the phone sent.
"""

import io
import uuid
from pathlib import Path

from PIL import Image, ImageOps, UnidentifiedImageError
from pillow_heif import register_heif_opener

from app.config import get_settings

register_heif_opener()  # teaches Pillow to open .heic files

MAX_EDGE_PX = 1568
JPEG_QUALITY = 80


class InvalidImageError(Exception):
    """The upload isn't a picture we can read."""


def normalize_photo(data: bytes) -> bytes:
    """Any supported image in, an upright JPEG of at most 1568 px out."""
    try:
        image = Image.open(io.BytesIO(data))
        image.load()
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as exc:
        raise InvalidImageError("That file isn't a photo we can read.") from exc

    image = ImageOps.exif_transpose(image)  # rotate according to the camera's EXIF tag
    image = image.convert("RGB")  # JPEG has no transparency; also flattens HEIC/PNG modes
    image.thumbnail((MAX_EDGE_PX, MAX_EDGE_PX))  # keeps the aspect ratio, never enlarges

    out = io.BytesIO()
    image.save(out, format="JPEG", quality=JPEG_QUALITY, optimize=True)
    return out.getvalue()


def upload_root() -> Path:
    return Path(get_settings().upload_dir)


def save_photo(user_id: int, jpeg: bytes) -> str:
    """Store the photo as uploads/<user id>/<random name>.jpg and return that relative path.

    A random name (not the original filename) means users can't guess or overwrite each
    other's files.
    """
    relative = Path(str(user_id)) / f"{uuid.uuid4().hex}.jpg"
    path = upload_root() / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(jpeg)
    return relative.as_posix()


def read_photo(relative_path: str) -> bytes:
    return (upload_root() / relative_path).read_bytes()


def delete_photo(relative_path: str | None) -> None:
    if relative_path:
        (upload_root() / relative_path).unlink(missing_ok=True)
