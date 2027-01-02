"""Odock 1.41 widget producer. No external dependencies."""
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.parse import urlsplit
import json
import os


def publish(destination, title, value, *, progress=None, link=None):
    """Atomically publish one display-only widget to a user-selected JSON path."""
    path = Path(destination).expanduser()
    if not isinstance(title, str) or not isinstance(value, str):
        raise TypeError("Title and value must be strings")
    if len(title) > 64 or len(value) > 512:
        raise ValueError("Title or value is too long")
    if progress is not None and (type(progress) not in (int, float) or not 0 <= progress <= 1):
        raise ValueError("Progress must be between zero and one")
    if link is not None:
        url = urlsplit(link)
        if url.scheme != "https" or not url.hostname or url.username is not None:
            raise ValueError("Use an HTTPS link without credentials")
    payload = dict(version=1, title=title, value=value, progress=progress, link=link)
    data = json.dumps(payload, ensure_ascii=False, allow_nan=False)
    if len(data.encode()) > 65536:
        raise ValueError("Widget is larger than 64 KiB")
    if path.suffix != ".json":
        raise ValueError("Use a dedicated .json file")
    with NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf8") as tmp:
        tmp.write(data)
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)
