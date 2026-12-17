"""Local-only evidence. Never send a source path, file bytes or digest to a peer."""

import hashlib
import json
import os
import re
import stat
from pathlib import Path


def fingerprint(directory, locator):
    try:
        return read_fragment(directory, locator)
    except (OSError, RuntimeError) as exc:
        raise ValueError("Cannot read file evidence in this checkout") from exc


def read_fragment(directory, locator):
    match = re.fullmatch(r"([^:\n]+):([1-9]\d{0,6})(?:-([1-9]\d{0,6}))?", locator)
    if not match or not directory:
        raise ValueError("Expected a project-relative file:start-end")
    name, first, last = match.groups()
    start, end = int(first), int(last or first)
    root = Path(directory).resolve(strict=True)
    path = (root / name).resolve(strict=True)
    if Path(name).is_absolute() or not path.is_relative_to(root) or not 0 <= end - start < 100:
        raise ValueError("Expected up to 100 lines inside the project")
    # Reject pipes, devices, and unbounded input on the synchronous recall path.
    if not path.is_file():
        raise ValueError("Expected a regular file")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as file:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise ValueError("Expected a regular file")
        data = file.read(1024 * 1024 + 1)
    if len(data) > 1024 * 1024 or b"\0" in data:
        raise ValueError("Expected a text file up to 1 MiB")
    lines = data.splitlines()
    fragment = b"\n".join(lines[start - 1 : end])
    if end > len(lines) or not fragment.strip():
        raise ValueError("Missing or blank fragment")
    return hashlib.sha256(fragment).hexdigest()


def check(db, event, directory):
    row = db.execute("SELECT locator,digest FROM anchors WHERE source=?", (event["source"],)).fetchone()
    if not row:
        return {"status": "unverified"}
    try:
        status = "verified" if fingerprint(directory, row[0]) == row[1] else "changed"
    except ValueError:
        status = "unavailable"
    return {"location": row[0], "status": status}


def verified(db, event, directory):
    # requires is already flattened, including indirect ancestors.
    sources = [event]
    for item in event.get("requires", {}):
        row = db.execute("SELECT data FROM current WHERE item=?", (item,)).fetchone()
        if not row:
            return False
        sources.extend(json.loads(row[0]))
    return all(check(db, e, directory)["status"] == "verified" for e in sources if e.get("anchored"))
