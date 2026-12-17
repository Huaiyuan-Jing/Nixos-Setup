"""Two paired writers, independent signed envelopes. Never sync the SQLite files."""

import fcntl
import json
import os
import re
import subprocess
import tempfile
import time

import store
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)


def age(args, data=b""):
    return subprocess.run(args, input=data, capture_output=True, check=True, timeout=8).stdout


def identity(root, create=False):
    key = root / "identity.agekey"
    sign = root / "sign.key"
    if create and not key.exists() and not sign.exists():
        age(["age-keygen", "-o", key])
        with sign.open("xb") as out:
            out.write(Ed25519PrivateKey.generate().private_bytes_raw())
    signer = Ed25519PrivateKey.from_private_bytes(sign.read_bytes())
    recipient = age(["age-keygen", "-y", key]).decode().strip()
    return signer, recipient + "." + signer.public_key().public_bytes_raw().hex()


def pair(root, peer):
    _, own = identity(root)
    if (
        not re.fullmatch(r"age1[a-z0-9]{58,2048}\.[0-9a-f]{64}", peer)
        or peer.split(".")[0] == own.split(".")[0]
    ):
        raise ValueError("Expected the other workstation's public identity")
    age(["age", "-r", peer.split(".")[0]])
    with (root / "peer").open("x") as out:
        out.write(peer)


def encode(signer, recipients, message):
    raw = json.dumps(message, separators=(",", ":"), ensure_ascii=False).encode()
    return age(["age", "-r", recipients[0], "-r", recipients[1]], signer.sign(raw) + raw)


def decode(root, keys, blob):
    raw = age(["age", "-d", "-i", root / "identity.agekey"], blob)
    signature, payload = raw[:64], raw[64:]
    for author, key in enumerate(keys):
        try:
            key.verify(signature, payload)
        except InvalidSignature:
            continue
        return author, json.loads(payload)
    raise ValueError("Unpaired sender")


def transportable(scope):
    return scope == "personal" or re.fullmatch(r"repo:[0-9a-f]{64}", scope)


def validate(event):
    if not transportable(event["scope"]) or event["action"] not in ("save", "correct", "restore", "forget"):
        raise ValueError("Invalid scope or action")
    for ref in [event["id"], *event["parents"], *event["after"]]:
        if not re.fullmatch("[0-9a-f]{32}", ref):
            raise ValueError("Invalid reference")
    if event["action"] != "forget":
        store.check_text(event["text"])
        if event["item"] != store.digest(event["scope"] + "\0" + event["key"]):
            raise ValueError("Invalid topic")
        refs = event.get("requires", {})
        if not isinstance(refs, dict) or len(refs) > 16 or event["item"] in refs:
            raise ValueError("Invalid dependencies")
        for item, ref in refs.items():
            if not re.fullmatch("[0-9a-f]{64}", item) or not re.fullmatch("[0-9a-f]{64}", ref["revision"]):
                raise ValueError("Invalid source")
            if not isinstance(ref["after"], list):
                raise TypeError("Invalid generation")


def atomic_write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, suffix=".tmp", delete=False) as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name, path)


def sync(db, root, documents):
    if not (root / "peer").is_file():
        return {"paired": False}
    if not (documents / ".stfolder").is_dir():
        raise ValueError("Documents is not a Syncthing folder")
    with (root / "sync.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return exchange(db, root, documents / "OpenCode/memory/v1")


def exchange(db, root, folder):
    signer, own = identity(root)
    peers = [own, (root / "peer").read_text().strip()]
    keys = [Ed25519PublicKey.from_public_bytes(bytes.fromhex(p.split(".")[1])) for p in peers]
    recipients = [p.split(".")[0] for p in peers]
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    rejected = 0
    incoming = []
    for path in folder.glob("*/*.age"):
        if db.execute("SELECT 1 FROM received WHERE file=?", (path.name,)).fetchone():
            continue
        try:
            if (
                path.is_symlink()
                or path.parent.is_symlink()
                or not path.is_file()
                or path.stat().st_size > 65536
            ):
                raise ValueError("Invalid file")
            blob = path.read_bytes()
            if store.digest_bytes(blob) != path.stem:
                raise ValueError("Unexpected file digest")
            sender, message = decode(root, keys, blob)
            if "event" in message:
                validate(message["event"])
            elif not re.fullmatch("[0-9a-f]{32}", message["ack"]):
                raise ValueError("Invalid receipt")
            incoming.append((path, sender, message))
        except (KeyError, TypeError, ValueError, OSError, subprocess.SubprocessError):
            rejected += 1
    # Make a batch visible in one commit, including all its tombstones.
    with db:
        db.execute("BEGIN IMMEDIATE")
        for path, sender, message in incoming:
            if "event" in message:
                event = message["event"]
                store.apply(db, event, sender == 0)
                db.execute("UPDATE events SET published=1 WHERE id=?", (event["id"],))
                if sender:
                    db.execute("INSERT OR IGNORE INTO receipts VALUES(?)", (event["id"],))
            elif (
                sender
                and db.execute(
                    "UPDATE events SET acknowledged=1 WHERE id=? AND local=1 AND acknowledged=0",
                    (message["ack"],),
                ).rowcount
            ):
                db.execute("INSERT OR REPLACE INTO maintenance VALUES('receipt',?)", (int(time.time()),))
            db.execute(
                "INSERT OR IGNORE INTO received VALUES(?,?)", (path.name, message.get("event", {}).get("id"))
            )

    def publish(message):
        data = encode(signer, recipients, message)
        name = store.digest_bytes(data)
        directory = folder / name[:2]
        directory.mkdir(exist_ok=True)
        atomic_write(directory / (name + ".age"), data)
        db.execute(
            "INSERT OR IGNORE INTO received VALUES(?,?)", (name + ".age", message.get("event", {}).get("id"))
        )

    for row in db.execute("SELECT * FROM events WHERE local=1 AND published=0").fetchall():
        if not transportable(row["scope"]):
            continue
        event = json.loads(row["data"])
        validate(event)
        with db:
            # A simultaneous forget may have cancelled this pending write.
            if db.execute("UPDATE events SET published=1 WHERE id=? AND published=0", (row["id"],)).rowcount:
                publish({"event": event})
    for row in db.execute("SELECT id FROM receipts").fetchall():
        with db:
            publish({"ack": row[0]})
            db.execute("DELETE FROM receipts WHERE id=?", (row[0],))
    # Only the author of a peer-confirmed tombstone prunes old ciphertext.
    # Preserve the tombstone itself, including on a full replay from an empty database.
    for row in db.execute("""SELECT file FROM received JOIN events e ON e.id=received.revision
         WHERE json_extract(e.data,'$.action')!='forget' AND json_type(e.data,'$.text') IS NULL
         AND EXISTS(SELECT 1 FROM events t WHERE t.id=json_extract(e.data,'$.redacted')
                    AND t.local AND t.acknowledged AND json_extract(t.data,'$.action')='forget')"""):
        name = row[0]
        (folder / name[:2] / name).unlink(missing_ok=True)
    return {"paired": True, "received": len(incoming), "rejected": rejected}
