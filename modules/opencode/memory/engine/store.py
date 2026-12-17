"""Immutable revisions, remove-wins forgetting and a disposable search view."""

import hashlib
import json
import re
import sqlite3
import time
import uuid

import anchors


def digest(text):
    return digest_bytes(text.encode())


def digest_bytes(data):
    return hashlib.sha256(data).hexdigest()


def terms(text):
    words = re.findall(r"[a-z0-9]+", text.lower())
    for word in re.findall(r"[一-鿿]+", text):
        words.extend(word[i : i + 2] for i in range(max(1, len(word) - 1)))
    return words


SECRET = re.compile(
    r"(?i)-----BEGIN .*PRIVATE|(?:password|token|secret|api[_ -]?key|密码|密钥)\s*[:=：]"
    r"|bearer\s+\S+|(?:sk-|gh[pousr]_|github_pat_|AKIA|xox[baprs]-|AGE-SECRET-KEY-)[\w-]{10,}"
    r"|(?:password|secret|token|api key|密码|密钥)(?:\s+is\s+|\s*是)|[A-Za-z0-9_+/=-]{48,}"
    r"|://[^/\s]+:[^/\s]+@|[\x00-\x1f\u200b-\u200f\u202a-\u202e\u2066-\u2069]"
)


def check_text(text):
    if not isinstance(text, str) or not 1 <= len(text.strip()) <= 400 or SECRET.search(text):
        raise ValueError("Expected one short, non-sensitive statement (1–400 characters)")


def connect(path):
    db = sqlite3.connect(path, timeout=3)
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA secure_delete=ON")
    db.execute("PRAGMA journal_mode=WAL")
    db.executescript("""
        CREATE TABLE IF NOT EXISTS events(
          id TEXT PRIMARY KEY, item TEXT NOT NULL, scope TEXT NOT NULL,
          data TEXT NOT NULL, local INTEGER NOT NULL, published INTEGER DEFAULT 0,
          acknowledged INTEGER DEFAULT 0);
        CREATE INDEX IF NOT EXISTS by_item ON events(item);
        CREATE TABLE IF NOT EXISTS operations(id TEXT PRIMARY KEY, revision TEXT, fingerprint TEXT);
        CREATE TABLE IF NOT EXISTS current(
          item TEXT PRIMARY KEY, scope TEXT, revision TEXT, state TEXT,
          data TEXT, updated INTEGER, expires INTEGER);
        CREATE INDEX IF NOT EXISTS by_scope ON current(scope, state);
        CREATE VIRTUAL TABLE IF NOT EXISTS search USING fts5(item UNINDEXED, words);
        CREATE TABLE IF NOT EXISTS origins(source TEXT PRIMARY KEY, session TEXT, message TEXT);
        CREATE TABLE IF NOT EXISTS check_origins(source TEXT PRIMARY KEY, check_id TEXT);
        CREATE TABLE IF NOT EXISTS anchors(source TEXT PRIMARY KEY, locator TEXT, digest TEXT);
        CREATE TABLE IF NOT EXISTS paused(session TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS received(file TEXT PRIMARY KEY, revision TEXT);
        CREATE TABLE IF NOT EXISTS receipts(id TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS candidates(
          scope TEXT, key TEXT, kind TEXT, text TEXT, session TEXT, message TEXT,
          created INTEGER, PRIMARY KEY(scope,key,session));
        CREATE TABLE IF NOT EXISTS processed(id TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS proposals(
          scope TEXT, key TEXT, session TEXT, quote TEXT, check_id TEXT, verbatim INTEGER,
          PRIMARY KEY(scope,key,session));
        CREATE TRIGGER IF NOT EXISTS cleanup_proposal AFTER DELETE ON candidates
          BEGIN DELETE FROM proposals
            WHERE scope=old.scope AND key=old.key AND session=old.session; END;
        CREATE TABLE IF NOT EXISTS maintenance(name TEXT PRIMARY KEY, at INTEGER);
        CREATE TABLE IF NOT EXISTS reports(name TEXT PRIMARY KEY, data TEXT);
        CREATE TABLE IF NOT EXISTS suggestions(scope TEXT, key TEXT, related TEXT, score INTEGER,
          PRIMARY KEY(scope,key));
        CREATE TRIGGER IF NOT EXISTS cleanup_suggestion AFTER DELETE ON candidates
          BEGIN DELETE FROM suggestions WHERE scope=old.scope AND (key=old.key OR related=old.key); END;
        CREATE TABLE IF NOT EXISTS links(parent TEXT, child TEXT, PRIMARY KEY(parent,child));
        CREATE TABLE IF NOT EXISTS candidate_sources(
          scope TEXT, key TEXT, session TEXT, refs TEXT, PRIMARY KEY(scope,key,session));
        CREATE TRIGGER IF NOT EXISTS cleanup_candidate AFTER DELETE ON candidates
          BEGIN DELETE FROM candidate_sources
            WHERE scope=old.scope AND key=old.key AND session=old.session; END;
    """)
    return db


def history(db, item):
    return [json.loads(row[0]) for row in db.execute("SELECT data FROM events WHERE item=?", (item,))]


def dependencies(db, scope, item, keys):
    """Bind to the exact reviewed versions. Flatten ancestry for out-of-order revocations."""
    refs = {}
    for key in keys:
        if not isinstance(key, str) or not key.strip():
            raise ValueError("Expected a source key")
        row = next(visible(db, scope, key), None)
        if not row or row["state"] != "active":
            raise ValueError("Missing, stale or disputed source")
        for e in row["data"]:
            refs.update(e.get("requires", {}))
        refs[row["item"]] = {"revision": row["revision"], "after": row["data"][0]["after"]}
    if item in refs or len(refs) > 16:
        raise ValueError("Cyclic or oversized dependency chain")
    return refs


def source_state(db, refs):
    stale = False
    for item, ref in refs.items():
        for event in history(db, item):
            if event["action"] == "forget" and event["id"] not in ref["after"]:
                return "withdrawn", event["id"]
        row = db.execute("SELECT revision,state,expires FROM current WHERE item=?", (item,)).fetchone()
        if (
            not row
            or row["state"] != "active"
            or row["revision"] != ref["revision"]
            or (row["expires"] and row["expires"] <= time.time())
        ):
            stale = True
    return ("stale" if stale else "active"), None


def apply(db, event, local):
    """Recompute just this item. Arrival order and host clock never break ties."""
    item = event["item"]
    if not db.execute(
        "INSERT OR IGNORE INTO events(id,item,scope,data,local) VALUES(?,?,?,?,?)",
        (event["id"], item, event["scope"], json.dumps(event), local),
    ).rowcount:
        return
    db.executemany(
        "INSERT OR IGNORE INTO links VALUES(?,?)", [(parent, item) for parent in event.get("requires", {})]
    )
    if event["action"] == "correct":
        db.execute("DELETE FROM candidates WHERE scope=? AND key=?", (event["scope"], event["key"]))
    project(db, item)
    refresh_dependents(db, item)


def refresh_dependents(db, item):
    # A grandchild also has a direct link to every ancestor, even if the intermediate
    # revision has not arrived. Re-evaluate in dependency order for late imports.
    children = [r[0] for r in db.execute("SELECT child FROM links WHERE parent=?", (item,))]
    for child in sorted(
        children, key=lambda c: db.execute("SELECT count(*) FROM links WHERE child=?", (c,)).fetchone()[0]
    ):
        project(db, child)
    # Check queued work in the same transaction as a correction/forget, not just
    # at the next Dream tick. The trigger removes the source metadata as well.
    for row in db.execute("SELECT * FROM candidate_sources").fetchall():
        refs = json.loads(row["refs"])
        if item in refs and source_state(db, refs)[0] != "active":
            db.execute(
                "DELETE FROM candidates WHERE scope=? AND key=? AND session=?",
                (row["scope"], row["key"], row["session"]),
            )


def project(db, item):
    changes = history(db, item)
    scope = changes[0]["scope"]
    revoked = {e["id"] for e in changes if e["action"] == "forget"}
    versions = []
    blocked = {}
    for e in changes:
        if e["action"] == "forget":
            continue
        # A new generation must explicitly acknowledge every known tombstone.
        unseen = revoked - set(e["after"])
        status, forgotten = source_state(db, e.get("requires", {}))
        if unseen or forgotten or e.get("redacted"):
            if "text" in e:
                e["redacted"] = forgotten or min(unseen)
                db.execute("DELETE FROM anchors WHERE source=?", (e["source"],))
                db.execute("DELETE FROM check_origins WHERE source=?", (e["source"],))
                db.execute("DELETE FROM origins WHERE source=?", (e["source"],))
                for field in ("text", "key", "source", "evidence"):
                    e.pop(field, None)
                db.execute(
                    "UPDATE events SET data=?, published=1, acknowledged=1 WHERE id=?",
                    (json.dumps(e), e["id"]),
                )
            if unseen:
                continue
            status = "withdrawn"
        blocked[e["id"]] = status
        versions.append(e)
    replaced = {parent for e in versions for parent in e["parents"]}
    heads = sorted((e for e in versions if e["id"] not in replaced), key=lambda e: e["id"])
    known = {e["id"] for e in changes}
    if not heads:
        state = "forgotten"
    elif any(blocked[e["id"]] == "withdrawn" for e in heads):
        state = "withdrawn"
    elif any(blocked[e["id"]] == "stale" for e in heads):
        state = "stale"
    elif any(set(e["parents"] + e["after"]) - known for e in versions):
        state = "pending"
    elif len({(e["text"], e["kind"], e.get("target_host")) for e in heads}) > 1:
        state = "conflict"
    else:
        state = "active"
    db.execute("DELETE FROM search WHERE item=?", (item,))
    if state in ("forgotten", "withdrawn"):
        for candidate in db.execute("SELECT DISTINCT key FROM candidates WHERE scope=?", (scope,)).fetchall():
            if digest(scope + "\0" + candidate[0]) == item:
                db.execute("DELETE FROM candidates WHERE scope=? AND key=?", (scope, candidate[0]))
    db.execute("DELETE FROM current WHERE item=?", (item,))
    head = heads[0] if heads else changes[0]
    if (
        state == "active"
        and db.execute("SELECT 1 FROM candidates WHERE scope=? AND key=?", (scope, head["key"])).fetchone()
    ):
        state = "disputed"
    revision = digest(",".join(sorted(revoked | {e["id"] for e in heads})))
    db.execute(
        "INSERT INTO current VALUES(?,?,?,?,?,?,?)",
        (item, scope, revision, state, json.dumps(heads), head["time"], head.get("expires", 0)),
    )
    if state == "active":
        words = terms(head["key"] + " " + head["text"])
        db.execute("INSERT INTO search VALUES(?,?)", (item, " ".join(words)))


def rebuild(db):
    """Rebuild from the revision journal, including tombstones, without replaying user input."""
    db.execute("DELETE FROM current")
    db.execute("DELETE FROM search")
    db.execute("DELETE FROM links")
    for row in db.execute("SELECT item,data FROM events"):
        for parent in json.loads(row["data"]).get("requires", {}):
            db.execute("INSERT OR IGNORE INTO links VALUES(?,?)", (parent, row["item"]))
    for row in db.execute("""SELECT e.item FROM (SELECT DISTINCT item FROM events) e
                             LEFT JOIN links ON child=e.item GROUP BY e.item ORDER BY count(parent)""").fetchall():
        project(db, row[0])


def change(db, host, req, *, evidence=None, sources=None):
    action = req["action"]
    scope = req["scope"]
    key = req["key"].strip().casefold()
    if not re.fullmatch(r"[\w.:-]{1,64}", key) or SECRET.search(key):
        raise ValueError("Use a short topic key without spaces")
    if not re.fullmatch(r"personal|(?:repo|local):[a-f0-9]{64}", scope):
        raise ValueError("Expected personal or the exact scope from /memory status")
    item = digest(scope + "\0" + key)
    op = req.get("operation") or uuid.uuid4().hex
    fingerprint = digest(
        json.dumps(
            [
                action,
                item,
                req.get("text"),
                req.get("kind"),
                req.get("depends_on"),
                req.get("target_host"),
                req.get("anchor"),
            ]
        )
    )
    prior = db.execute("SELECT revision,fingerprint FROM operations WHERE id=?", (op,)).fetchone()
    if prior:
        if fingerprint != prior["fingerprint"]:
            raise ValueError("Operation already used for different content")
        return {"id": prior[0], "duplicate": True}
    row = db.execute("SELECT * FROM current WHERE item=?", (item,)).fetchone()
    if req.get("expected") != (row["revision"] if row else None):
        raise ValueError("Revision changed; inspect current memory before editing")
    if action == "save" and row:
        raise ValueError("Already exists; use correct or restore")
    if action != "save" and not row:
        raise ValueError("No such memory")
    if row and (row["state"] == "forgotten") != (action == "restore"):
        raise ValueError("Only explicit restore can reopen forgotten memory")
    if row and row["state"] == "pending" and action != "forget":
        raise ValueError("Waiting for earlier revisions")
    heads = json.loads(row["data"]) if row else []
    selected = next((e for e in heads if e.get("source") and e["source"] == req.get("chosen")), None)
    base = selected or (heads[0] if heads else {})
    kind = base.get("kind", req.get("kind", "decision"))
    if kind not in ("decision", "preference", "handoff", "experience", "fact", "observation"):
        raise ValueError("Invalid memory kind")
    if kind == "observation" and not scope.startswith("local:"):
        raise ValueError("Running state observations are host-local")
    now = int(time.time())
    event = {
        "id": uuid.uuid4().hex,
        "item": item,
        "scope": scope,
        "action": action,
        "host": host,
        "time": now,
        "parents": [e["id"] for e in heads],
        "after": [e["id"] for e in history(db, item) if e["action"] == "forget"],
    }
    if action != "forget":
        check_text(req["text"])
        target = req.get("target_host") or base.get("target_host")
        if target:
            if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9.-]{0,62}", target):
                raise ValueError("Expected one target hostname")
            event["target_host"] = target
        refs = sources if sources is not None else dependencies(db, scope, item, req.get("depends_on", []))
        # Editing the wording must not silently sever the revocation chain.
        if action == "correct":
            for head in heads:
                for parent, ref in head.get("requires", {}).items():
                    refs.setdefault(parent, ref)
        if len(refs) > 16 or item in refs:
            raise ValueError("Cyclic or oversized dependency chain")
        if source_state(db, refs)[0] != "active":
            raise ValueError("Source changed while preparing memory")
        if refs:
            event["requires"] = refs
        ttl = {"handoff": 7 * 86400, "observation": 900, "experience": 30 * 86400}.get(kind)
        event.update(
            key=key,
            text=req["text"].strip(),
            kind=kind,
            expires=now + ttl if ttl else 0,
            source=uuid.uuid4().hex,
        )
        locator = req.get("anchor")
        if locator:
            if scope == "personal":
                raise ValueError("File evidence needs a project scope")
            check_text(locator)
            checksum = anchors.fingerprint(req.get("directory"), locator)
            db.execute("INSERT INTO anchors VALUES(?,?,?)", (event["source"], locator, checksum))
            event["anchored"] = True
        elif any(e.get("anchored") for e in heads):
            raise ValueError("Review the source and provide its current file:start-end")
        db.execute(
            "INSERT INTO origins VALUES(?,?,?)", (event["source"], req.get("session"), req.get("message"))
        )
        if evidence:
            event["evidence"] = evidence
        if req.get("agent_reviewed"):
            event["agent_reviewed"] = True
            if req.get("check_id"):
                db.execute("INSERT INTO check_origins VALUES(?,?)", (event["source"], req["check_id"]))
    apply(db, event, True)
    db.execute("INSERT INTO operations VALUES(?,?,?)", (op, event["id"], fingerprint))
    return {"id": event["id"], "action": action, "local": True}


def visible(db, scope, key=None):
    sql = "SELECT * FROM current WHERE scope=?"
    args = [scope]
    if key:
        sql += " AND item=?"
        args.append(digest(scope + "\0" + key.strip().casefold()))
    else:
        sql += " AND state!='forgotten'"
    for row in db.execute(sql + " ORDER BY updated DESC,item", args):
        state = row["state"]
        heads = json.loads(row["data"])
        if state == "active" and row["expires"] and row["expires"] <= time.time():
            state = "expired"
        if state == "active" and any(source_state(db, e.get("requires", {}))[0] != "active" for e in heads):
            state = "stale"
        yield dict(row, state=state, data=heads)


def inspect(db, req):
    results = []
    for row in visible(db, req["scope"], req.get("key")):
        details = []
        for e in row["data"]:
            if row["state"] in ("withdrawn", "stale", "pending"):
                continue
            detail = {k: e[k] for k in ("key", "kind", "text", "host", "time", "expires", "source")}
            if e.get("target_host"):
                detail["target_host"] = e["target_host"]
            if e.get("anchored"):
                detail["anchor"] = anchors.check(db, e, req.get("directory"))
            if e.get("requires") and not anchors.verified(db, e, req.get("directory")):
                detail["review_required"] = True
            if req.get("key"):
                detail["parents"] = e["parents"]
                detail["requires"] = [r["revision"] for r in e.get("requires", {}).values()]
                detail["evidence"] = e.get("evidence", [])
                if e.get("agent_reviewed"):
                    detail["agent_reviewed"] = True
                origin = db.execute(
                    "SELECT session,message,check_id FROM origins LEFT JOIN check_origins USING(source) WHERE source=?",
                    (e["source"],),
                ).fetchone()
                if origin and origin["session"]:
                    detail.update(origin)
            details.append(detail)
        record = {"revision": row["revision"], "state": row["state"], "versions": details}
        if req.get("key"):
            record["pending"] = [
                r[0]
                for r in db.execute(
                    "SELECT DISTINCT text FROM candidates WHERE scope=? AND key=? LIMIT 3",
                    (req["scope"], req["key"]),
                )
            ]
        results.append(record)
        if len(results) >= 20:
            break
    return results
