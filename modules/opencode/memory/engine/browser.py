"""Native management views. Scope comes from the server plugin, not the UI."""

import json
import time

import learning
import store


def dashboard(db, scope, status, paused):
    counts = dict(
        db.execute(
            """SELECT scope,count(*) FROM current WHERE scope IN (?, 'personal')
        AND state='active' AND (expires=0 OR expires>?) GROUP BY scope""",
            (scope, time.time()),
        )
    )
    report = db.execute("SELECT data FROM reports WHERE name='dream'").fetchone()
    receipt = db.execute("SELECT at FROM maintenance WHERE name='receipt'").fetchone()
    return {
        **{k: status[k] for k in ("embedding", "paired", "host", "lastDream", "unconfirmed")},
        "paused": paused,
        "project": counts.get(scope, 0),
        "personal": counts.get("personal", 0),
        "local": scope.startswith("local:"),
        "receipt": receipt[0] if receipt else None,
        "dream": json.loads(report[0]) if report else None,
        "conflicts": db.execute(
            """SELECT count(*) FROM current WHERE state IN ('conflict','disputed')
            AND scope IN (?, 'personal')""",
            (scope,),
        ).fetchone()[0]
        + len(competing(db, scope)),
        "candidates": db.execute(
            """SELECT count(DISTINCT scope||':'||key) FROM candidates
            WHERE scope IN (?, 'personal')""",
            (scope,),
        ).fetchone()[0],
    }


def competing(db, scope):
    return {
        r[0]
        for r in db.execute(
            """SELECT key FROM candidates WHERE scope=?
        GROUP BY key HAVING count(DISTINCT text)>1""",
            (scope,),
        )
        if not next(store.visible(db, scope, r[0]), None)
    }


def browse(db, req):
    scope = req["scope"]
    query = req.get("query", "").strip().casefold()
    view = req.get("view", "all")
    skip = max(0, req.get("offset", 0))
    rows = []
    for area in dict.fromkeys((scope, "personal")):
        personal = area == "personal"
        if view in ("personal", "project") and personal != (view == "personal"):
            continue
        pending = {
            r["key"]: r
            for r in db.execute(
                "SELECT key,kind,text FROM candidates WHERE scope=? ORDER BY created", (area,)
            )
        }
        for row in store.visible(db, area):
            head = row["data"][0]
            if "key" not in head:
                continue
            key = head["key"]
            candidate = pending.pop(key, None)
            if view == "recalled" and (
                row["state"] != "active" or head["source"] not in req.get("sources", [])
            ):
                continue
            if view == "conflicts" and row["state"] not in ("conflict", "disputed"):
                continue
            if view == "pending" and not candidate:
                continue
            text = head["text"] if row["state"] not in ("withdrawn", "stale", "pending") else ""
            if (
                query
                and query
                not in (key + " " + text + " " + (candidate["text"] if candidate else "")).casefold()
            ):
                continue
            rows.append(
                {
                    "key": key,
                    "personal": personal,
                    "state": row["state"],
                    "kind": head["kind"],
                    "text": text[:90],
                }
            )
        if view != "recalled":
            conflicts = competing(db, area)
            for key, c in pending.items():
                if view == "conflicts" and key not in conflicts:
                    continue
                if query in (key + " " + c["text"]).casefold():
                    rows.append(
                        {
                            "key": key,
                            "personal": personal,
                            "state": "conflict" if key in conflicts else "candidate",
                            "kind": c["kind"],
                            "text": c["text"][:90],
                        }
                    )
    return {"rows": rows[skip : skip + 40], "more": len(rows) > skip + 40}


def candidates(db, scope, key):
    return [
        dict(row)
        for row in db.execute(
            """SELECT text,kind,created,session,message,quote,check_id,verbatim
            FROM candidates LEFT JOIN proposals USING(scope,key,session)
            WHERE scope=? AND key=? ORDER BY created,session""",
            (scope, key),
        )
    ]


def detail(db, req):
    scope, key = req["scope"], req["key"]
    notes = store.inspect(db, req)
    pending = candidates(db, scope, key)
    if not notes and not pending:
        raise ValueError("Note no longer available")
    if notes and notes[0]["state"] == "forgotten":
        raise ValueError("Note was forgotten. Use explicit restore with new evidence.")
    result = notes[0] if notes else {"state": "candidate", "versions": []}
    result["candidates"] = pending
    result["ticket"] = store.digest(json.dumps(pending))
    item = store.digest(scope + "\0" + key)
    result["history"] = [
        {k: e[k] for k in ("action", "time", "host", "id", "parents")} for e in store.history(db, item)
    ]
    result["linked"] = db.execute("SELECT count(*) FROM links WHERE parent=?", (item,)).fetchone()[0]
    related = db.execute(
        """SELECT s.score,c.text FROM suggestions s JOIN candidates c
        ON c.scope=s.scope AND c.key=s.related WHERE s.scope=? AND s.key=? LIMIT 1""",
        (scope, key),
    ).fetchone()
    if related:
        result["similar"] = dict(related)
    return result


def review(db, host, req):
    scope, key = req["scope"], req["key"]
    current = detail(db, req)
    if current["ticket"] != req.get("ticket") or current.get("revision") != req.get("expected"):
        raise ValueError("Memory changed. Reopen it before editing.")
    action = req["action"]
    if action in ("correct", "forget"):
        if action == "correct" and req.get("chosen"):
            versions = {v["source"]: v for v in current["versions"]}
            chosen = versions.get(req["chosen"])
            if not chosen or chosen["text"] != req["text"]:
                raise ValueError("This version is no longer available")
            req = dict(
                req,
                session=chosen.get("session"),
                message=chosen.get("message"),
                target_host=chosen.get("target_host"),
            )
        elif action == "correct":
            # Preserve the original local locator when a reviewer adopts the
            # exact proposal. Never accept a source locator from the RPC client.
            proposal = next((v for v in current["candidates"] if v["text"] == req["text"]), None)
            if proposal:
                req = dict(
                    req,
                    session=proposal["session"],
                    message=proposal["message"],
                    agent_reviewed=bool(proposal["quote"]),
                    check_id=proposal["check_id"],
                )
        return store.change(db, host, req)
    if current["state"] != "candidate":
        raise ValueError("Review the existing versions first")
    if action == "approve":
        if not learning.promote(db, host, scope, key, approved=True, selected=req.get("text")):
            raise ValueError("Evidence is no longer valid")
    elif action == "dismiss":
        db.execute("DELETE FROM candidates WHERE scope=? AND key=?", (scope, key))
    return {"action": action}
