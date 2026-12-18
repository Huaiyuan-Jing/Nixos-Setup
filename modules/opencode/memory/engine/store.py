"""Immutable revisions, remove-wins forgetting and effective preferences."""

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
        CREATE TABLE IF NOT EXISTS current(
          item TEXT PRIMARY KEY, scope TEXT, revision TEXT, state TEXT,
          data TEXT, updated INTEGER, expires INTEGER);
        CREATE INDEX IF NOT EXISTS by_scope ON current(scope, state);
        DROP TABLE IF EXISTS search;
        CREATE TABLE IF NOT EXISTS origins(source TEXT PRIMARY KEY, session TEXT, message TEXT);
        CREATE TABLE IF NOT EXISTS check_origins(source TEXT PRIMARY KEY, check_id TEXT);
        CREATE TABLE IF NOT EXISTS anchors(source TEXT PRIMARY KEY, locator TEXT, digest TEXT);
        CREATE TABLE IF NOT EXISTS paused(session TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS received(file TEXT PRIMARY KEY, revision TEXT);
        CREATE TABLE IF NOT EXISTS receipts(id TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS processed(id TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS maintenance(name TEXT PRIMARY KEY, at INTEGER);
        CREATE TABLE IF NOT EXISTS links(parent TEXT, child TEXT, PRIMARY KEY(parent,child));
    """)
    # Old, local-only drafts are never published. Reproject any heads they suspended.
    with db:
        for row in db.execute("SELECT item FROM current WHERE state='disputed'").fetchall():
            project(db, row[0])
            refresh_dependents(db, row[0])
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
    if event["action"] == "forget" and db.execute(
        "SELECT 1 FROM sqlite_master WHERE name='candidates'"
    ).fetchone():
        # Honor withdrawals in pre-upgrade drafts, including their flattened dependencies.
        for row in db.execute("SELECT scope,key FROM candidates").fetchall():
            if digest(row["scope"] + "\0" + row["key"]) == item:
                db.execute("DELETE FROM candidates WHERE scope=? AND key=?", tuple(row))
        db.execute(
            """DELETE FROM candidates WHERE (scope,key,session) IN
            (SELECT c.scope,c.key,c.session FROM candidate_sources c, json_each(c.refs) dep WHERE dep.key=?)""",
            (item,),
        )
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
    head = heads[0] if heads else changes[0]
    revision = digest(",".join(sorted(revoked | {e["id"] for e in heads})))
    db.execute(
        "INSERT OR REPLACE INTO current VALUES(?,?,?,?,?,?,?)",
        (item, scope, revision, state, json.dumps(heads), head["time"], head.get("expires", 0)),
    )


def rebuild(db):
    """Rebuild from the revision journal, including tombstones, without replaying user input."""
    db.execute("DELETE FROM current")
    db.execute("DELETE FROM links")
    for row in db.execute("SELECT item,data FROM events"):
        for parent in json.loads(row["data"]).get("requires", {}):
            db.execute("INSERT OR IGNORE INTO links VALUES(?,?)", (parent, row["item"]))
    for row in db.execute("""SELECT e.item FROM (SELECT DISTINCT item FROM events) e
                             LEFT JOIN links ON child=e.item GROUP BY e.item ORDER BY count(parent)""").fetchall():
        project(db, row[0])


def promotable(row):
    return row["state"] == "active" and row.get("scope") not in (None, "personal") and all(
        e["kind"] in ("preference", "decision") and not (e.get("target_host") or e.get("anchored") or e.get("requires"))
        for e in row["data"]
    )


def change(db, host, req):
    action = req["action"]
    scope = req["scope"]
    key = req["key"].strip().casefold()
    if not re.fullmatch(r"[\w.:-]{1,64}", key) or SECRET.search(key):
        raise ValueError("Use a short topic key without spaces")
    if not re.fullmatch(r"personal|(?:repo|local):[a-f0-9]{64}", scope):
        raise ValueError("Expected personal or the exact scope from /memory status")
    item = digest(scope + "\0" + key)
    row = next(visible(db, scope, key, infer=action in ("forget", "correct")), None)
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
    heads = row["data"] if row else []
    base = heads[0] if heads else {}
    if action == "promote":
        if not promotable(row):
            raise ValueError("Only independent project preferences and decisions can be promoted")
        # Both writes share the request transaction. Never overwrite a Personal revision.
        change(db, host, dict(action="save", scope="personal", key=key, kind=base["kind"], text=base["text"]))
        action = "forget"
    if base.get("scope") == "derived":
        heads = []  # No persisted parents: pin the edit or write a standalone tombstone.
        action = "save" if action == "correct" else action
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
        refs = dependencies(db, scope, item, req.get("depends_on", []))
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
        if req.get("automatic"):
            event["automatic"] = True
            if req.get("check_id"):
                db.execute("INSERT INTO check_origins VALUES(?,?)", (event["source"], req["check_id"]))
    apply(db, event, True)
    return {"id": event["id"], "action": action, "local": True}


PORTABLE = re.compile(r"(?:reply-language=(?:zh-CN|zh-TW|en|ja|ko)|response-detail=(?:concise|detailed|balanced)"
                      r"|shell-preference=(?:zsh|bash|fish|pwsh)|vcs-tool=(?:git|jj))")


def derived(db, key=None):
    """Only fixed literals may leave a repository. One current item per repo/key."""
    votes = {}
    for row in db.execute("""SELECT data,revision FROM current WHERE scope LIKE 'repo:%'
            AND state='active' AND expires=0 AND json_extract(data,'$[0].kind')='preference'"""):
        heads = json.loads(row["data"])
        e = heads[0]
        topic = e["key"]
        if (key and key != topic) or not PORTABLE.fullmatch(e["text"]) or e["text"].split("=")[0] != topic:
            continue
        if not any(h.get("target_host") or h.get("anchored") or h.get("requires") for h in heads):
            votes.setdefault(topic, {}).setdefault(e["text"], []).append(row["revision"])
    for topic, choices in sorted(votes.items()):
        winners = [(text, refs) for text, refs in choices.items() if len(refs) >= 3]
        item = digest("personal\0" + topic)
        if len(winners) != 1 or db.execute("SELECT 1 FROM current WHERE item=?", (item,)).fetchone():
            continue
        text, refs = winners[0]
        event = dict(scope="derived", key=topic, kind="preference", text=text, time=0, projects=len(refs))
        yield dict(item=item, state="active", revision=digest("".join(sorted(refs))), data=[event])


def visible(db, scope, key=None, *, infer=False):
    key = key and key.strip().casefold()
    if key:
        rows = db.execute("SELECT * FROM current WHERE item=?", (digest(scope + "\0" + key),))
    else:
        rows = db.execute("SELECT * FROM current WHERE scope=? AND state!='forgotten' ORDER BY updated DESC,item", (scope,))
    for row in rows:
        state = row["state"]
        heads = json.loads(row["data"])
        if state == "active" and row["expires"] and row["expires"] <= time.time():
            state = "expired"
        if state == "active" and any(source_state(db, e.get("requires", {}))[0] != "active" for e in heads):
            state = "stale"
        yield dict(row, state=state, data=heads)
        if key:
            return
    if infer and scope == "personal":
        yield from derived(db, key)


def inspect(db, req):
    results = []
    for row in visible(db, req["scope"], req.get("key"), infer=True):
        state = row["state"]
        details = []
        for e in row["data"]:
            if state in ("withdrawn", "stale", "pending"):
                continue
            if e["scope"] == "derived":
                state, details = "derived", [e]
                break
            detail = {k: e[k] for k in ("key", "kind", "text", "host", "time", "expires", "source", "target_host") if k in e}
            if e.get("anchored"):
                detail["anchor"] = anchors.check(db, e, req.get("directory"))
            if e.get("requires") and not anchors.verified(db, e, req.get("directory")):
                detail["review_required"] = True
            if req.get("key"):
                detail["parents"] = e["parents"]
                detail["requires"] = [r["revision"] for r in e.get("requires", {}).values()]
                detail["automatic"] = e.get("automatic", False)
                origin = db.execute(
                    "SELECT session,message,check_id FROM origins LEFT JOIN check_origins USING(source) WHERE source=?",
                    (e["source"],),
                ).fetchone()
                if origin and origin["session"]:
                    detail.update(origin)
            details.append(detail)
        record = dict(revision=row["revision"], state=state, versions=details)
        if req.get("action") == "manage" and promotable(row):
            record["promotable"] = True
        results.append(record)
        if not req.get("all") and len(results) >= 20:
            break
    return results
