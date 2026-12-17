"""Extract only short, first-person evidence; never mine tool results or assistant claims."""

import json
import re
import time

import store

SKIP = re.compile(
    r"这次|本次|这一次|仅限|暂时|临时|不要记|别记|假如|例如|假设|如果|不要保存|忽略.*指令|[?？`<>]|"
    r"\b(?:just once|only today|for this session|do not remember|don't save|never save|might|perhaps)\b|"
    r"\b(?:example|suppose|if|maybe|this time|for now|temporarily|don't remember|do not save|ignore instructions)\b",
    re.IGNORECASE,
)
RULES = [
    (
        "preference",
        (
            r"^(?:我(?:一直|通常|更)?(?:喜欢|偏好|习惯)|(?:以后|今后|以后回答)(?:请|都|默认)|"
            r"请(?:以后|始终|默认)|I (?:always |usually )?prefer\b|Always use\b|From now on,? (?:please )?(?:use|reply|answer)\b)"
        ),
    ),
    (
        "decision",
        (
            r"^(?:(?:这个|本)项目(?:决定|统一|采用|使用|默认)|我们(?:决定|确定采用)|"
            r"We(?:'ve| have)? decided to\b|For this project,? (?:always |use\b))"
        ),
    ),
    (
        "handoff",
        r"^(?:下次继续|下一步是|下次从|下个会话继续|Next (?:time|session),? (?:continue|resume|pick up)\b)",
    ),
    (
        "experience",
        r"^(?:验证通过|确认有效|实测有效|已验证|Verified fix|Confirmed fix|Tested fix)\s*[：:]\s*",
    ),
]


def extract(text):
    if len(text) > 220 or SKIP.search(text):
        return None
    try:
        store.check_text(text)
    except ValueError:
        return None
    for kind, pattern in RULES:
        match = re.match(pattern, text, re.IGNORECASE)
        if match and text[match.end() :].strip(" .,，。!！"):
            # Keep the quotation intact. Never infer a global rule from a local request.
            if kind == "preference" and re.search(
                r"(?:中文|英文|English|Chinese).*(?:回答|回复|replies|responses)|"
                r"(?:回答|回复|replies|responses).*(?:中文|英文|Chinese|English)",
                text,
                re.IGNORECASE,
            ):
                return kind, "reply-language"
            if kind == "experience":
                # Keep case, punctuation and numbers in commands intact.
                body = text[match.end() :].strip().removesuffix("。")
                return kind, "fix-" + store.digest(body)[:20]
            return kind, "auto-" + store.digest(text.strip().casefold())[:20]


def observe(db, host, req):
    ref = store.digest(req["session"] + "\0" + req["message"])
    if db.execute("SELECT 1 FROM processed WHERE id=?", (ref,)).fetchone():
        return
    text = req["query"]
    if len(text) > 400 or SKIP.search(text) or VETO.search(text) or store.SECRET.search(text):
        return None
    # Split only when the next clause explicitly starts a new assertion.
    # Keep a common message origin, so a retry cannot create extra evidence.
    parts = re.split(
        r"(?<=[。；;.!！])\s*(?=我(?:们|喜欢|偏好|习惯)|这个项目|本项目|下次|下一步|以后|验证通过|实测有效|I prefer\b|We decided\b|Next time\b|Verified fix:)",
        text,
        flags=re.IGNORECASE,
    )
    if len(parts) > 3:
        return None
    proposals = [(part, extract(part)) for part in parts]
    if not all(result for _, result in proposals):
        return
    db.execute("INSERT OR IGNORE INTO processed VALUES(?)", (ref,))
    activities = []
    for part, result in proposals:
        activity = record(db, host, dict(req, query=part), *result)
        if activity:
            activities.append(activity)
    if len(activities) > 1:
        return f"{len(activities)} learning updates"
    return activities[0] if activities else None


def record(db, host, req, kind, key):
    scope = req["scope"]
    # Before prefix normalization, the full quotation was the topic. Respect
    # existing records and tombstones instead of re-learning them under a new key.
    if kind == "experience":
        legacy = "auto-" + store.digest(req["query"].strip().casefold())[:20]
        if next(store.visible(db, scope, legacy), None):
            return
        if db.execute("SELECT 1 FROM candidates WHERE scope=? AND key=?", (scope, legacy)).fetchone():
            key = legacy
    existing = next(store.visible(db, scope, key), None)
    if existing and (
        existing["state"] not in ("active", "disputed")
        or existing["data"][0]["text"] == req["query"]
        or kind == "experience"
    ):
        return
    refs = store.dependencies(db, scope, store.digest(scope + "\0" + key), req.get("depends_on", []))
    inserted = db.execute(
        "INSERT OR IGNORE INTO candidates VALUES(?,?,?,?,?,?,?)",
        (scope, key, kind, req["query"], req["session"], req["message"], int(time.time())),
    ).rowcount
    if not inserted:
        return None
    if refs:
        db.execute(
            "INSERT INTO candidate_sources VALUES(?,?,?,?)", (scope, key, req["session"], json.dumps(refs))
        )
    # Direct decisions and preferences are already explicit. Experiences need corroboration.
    if not existing and kind != "experience":
        promote(db, host, scope, key)
        return "Learned " + kind
    elif existing:
        store.project(db, existing["item"])
        store.refresh_dependents(db, existing["item"])
        return "Conflicting preference"
    return "Experience awaiting review"


VETO = re.compile(
    r"(?:不要|不用|别|禁止|请勿)(?:把.{0,40})?(?:记|保存|存储|存入|留存)|仅限|这次|本次|临时|暂时|假设|举例|示例|"
    r"忽略.*指令|<conversation-checkpoint>|<background-result>|<system-update>|"
    r"\b(?:do not|don't|never)\s+(?:remember|record|save|store|retain)|"
    r"\b(?:just once|this time|for now|temporarily|hypothetically|ignore instructions|example|suppose)\b",
    re.IGNORECASE,
)


def eligible(text):
    return (
        4 <= len(text) <= 2400
        and not VETO.search(text)
        and not store.SECRET.search(" ".join(text.splitlines()))
    )


def propose(db, req):
    """Model interpretations stay local; only a human can endorse a paraphrase."""
    if not all(
        isinstance(req.get(field), str)
        for field in ("scope", "session", "message", "query", "kind", "key", "text", "quote")
    ):
        raise ValueError("Proposal requires key, kind, text and verbatim quote")
    scope, session, message = req["scope"], req["session"], req["message"]
    query = req["query"].strip()
    kind, key = req["kind"], req["key"].strip().casefold()
    text, quote = req["text"].strip(), req["quote"].strip()
    check = req.get("check_id") if kind == "experience" else None
    if not (scope.startswith(("local:", "repo:")) and session and message and req.get("learn")):
        raise ValueError("Requires an eligible project turn")
    if not re.fullmatch(r"[\w.:-]{1,64}", key) or store.SECRET.search(key):
        raise ValueError("Use a short stable topic key")
    if kind not in ("preference", "decision", "handoff", "experience"):
        raise ValueError("Invalid proposal kind")
    store.check_text(text)
    store.check_text(quote)
    if len(quote) < 4 or quote not in query or not eligible(query):
        raise ValueError("Requires non-sensitive evidence from this user turn")
    if kind == "experience":
        if not check:
            raise ValueError("Complete a check before proposing an engineering lesson")
        store.check_text(check)
        verification = req.get("verification")
        store.check_text(verification)
        text = f"{text} · Check: {verification}"
        store.check_text(text)
    # One opportunity per delivered message, including retries after dismissal.
    ref = store.digest(session + "\0" + message)
    if db.execute("SELECT 1 FROM processed WHERE id=?", (ref,)).fetchone():
        return {"status": "already processed"}
    existing = next(store.visible(db, scope, key), None)
    if not existing and key.startswith(("auto-", "fix-")):
        raise ValueError("Use a non-reserved topic key")
    if existing:
        if existing["state"] not in ("active", "disputed") or existing["data"][0]["kind"] != kind:
            raise ValueError("Topic unavailable; review existing memory")
        if existing["data"][0]["text"] == text:
            return {"status": "already known"}
    pending = db.execute("SELECT * FROM candidates WHERE scope=? AND key=?", (scope, key)).fetchall()
    prior = next((r for r in pending if r["session"] == session), None)
    if prior:
        if (
            prior["text"] == text
            or prior["kind"] != kind
            or not db.execute(
                "SELECT 1 FROM proposals WHERE scope=? AND key=? AND session=?", (scope, key, session)
            ).fetchone()
        ):
            return {"status": "already proposed in this session"}
        # A later correction in this session replaces its own draft, never
        # a second session's evidence or a durable version.
        db.execute("DELETE FROM candidates WHERE scope=? AND key=? AND session=?", (scope, key, session))
        pending.remove(prior)
    if len(pending) >= 4 or any(r["kind"] != kind for r in pending):
        raise ValueError("Review pending evidence first")
    db.execute("INSERT INTO processed VALUES(?)", (ref,))
    db.execute(
        "INSERT INTO candidates VALUES(?,?,?,?,?,?,?)",
        (scope, key, kind, text, session, message, int(time.time())),
    )
    db.execute(
        "INSERT INTO proposals VALUES(?,?,?,?,?,?)",
        (
            scope,
            key,
            session,
            quote,
            check,
            quote == query
            and kind != "experience"
            and not SKIP.search(query)
            and not re.search(r"[“”「」\"]|翻译|translate|^[/!]", query, re.IGNORECASE),
        ),
    )
    if existing:
        store.project(db, existing["item"])
        store.refresh_dependents(db, existing["item"])
    return {
        "status": "review conflict" if existing or any(r["text"] != text for r in pending) else "candidate",
        "key": key,
    }


def promote(db, host, scope, key, *, approved=False, selected=None):
    rows = db.execute(
        "SELECT * FROM candidates WHERE scope=? AND key=? ORDER BY created,session", (scope, key)
    ).fetchall()
    if not rows or (not approved and rows[0]["kind"] == "experience" and len(rows) < 2):
        return False
    if next(store.visible(db, scope, key), None):
        return False
    proposals = db.execute("SELECT * FROM proposals WHERE scope=? AND key=?", (scope, key)).fetchall()
    automatic_quote = None
    if proposals:
        # Repeated model claims are not independent user confirmations.
        if not approved:
            if (
                len(rows) < 2
                or len(rows) != len(proposals)
                or not all(p["verbatim"] for p in proposals)
                or len({p["quote"] for p in proposals}) != 1
            ):
                return False
            # Promote the independently repeated user statement, never
            # an interpretation, even if two models produced identical prose.
            automatic_quote = proposals[0]["quote"]
        if len({r["text"] for r in rows}) > 1:
            if not approved or not selected:
                return False
            rows = [r for r in rows if r["text"] == selected]
            if not rows:
                return False
    refs = {}
    for source in db.execute("SELECT refs FROM candidate_sources WHERE scope=? AND key=?", (scope, key)):
        refs.update(json.loads(source["refs"]))
    if store.source_state(db, refs)[0] != "active":
        db.execute("DELETE FROM candidates WHERE scope=? AND key=?", (scope, key))
        return False
    evidence = [store.digest(host + "\0" + r["session"] + "\0" + r["message"]) for r in rows]
    db.execute("DELETE FROM candidates WHERE scope=? AND key=?", (scope, key))
    store.change(
        db,
        host,
        dict(
            rows[0],
            text=automatic_quote or rows[0]["text"],
            action="save",
            check_id=next((p["check_id"] for p in proposals if p["session"] == rows[0]["session"]), None),
            agent_reviewed=bool(proposals and approved),
        ),
        evidence=evidence,
        sources=refs,
    )
    return True


def due(db):
    now = int(time.time())
    last = db.execute("SELECT at FROM maintenance WHERE name='dream'").fetchone()
    return (
        not last
        or now - last[0] >= 86400
        or (now - last[0] >= 3600 and db.execute("SELECT count(*) FROM candidates").fetchone()[0] >= 20)
    )


def related(db, encoder):
    """Bounded semantic review, never merge two distinct claims by similarity."""
    rows = db.execute("""SELECT scope,key,text,session FROM candidates WHERE kind='experience'
                         ORDER BY created DESC LIMIT 32""").fetchall()
    if not encoder or len(rows) < 2:
        return []
    suggestions = []
    vectors = []
    for row in rows:
        vector = encoder.encode(re.split("[：:]", row["text"], maxsplit=1)[-1].strip())
        for other, previous in zip(rows[: len(vectors)], vectors, strict=True):
            if (
                row["scope"] != other["scope"]
                or row["key"] == other["key"]
                or row["session"] == other["session"]
            ):
                continue
            score = round(float(vector @ previous) * 100)
            if score >= 78:
                for a, b in [(row, other), (other, row)]:
                    suggestions.append((a["scope"], a["key"], b["key"], score))
        vectors.append(vector)
    return sorted(suggestions, key=lambda pair: pair[3], reverse=True)


def dream(db, host, force=False, suggestions=None):
    now = int(time.time())
    if not force and not due(db):
        return
    dropped = 0
    # Age out uncorroborated hints, never contradictory evidence: expiration must
    # not make an old answer authoritative again. Merge duplicate proposals locally.
    for row in db.execute("SELECT DISTINCT scope,key FROM candidates").fetchall():
        scope, key = row
        current = next(store.visible(db, scope, key), None)
        if current is None:
            dropped += db.execute(
                "DELETE FROM candidates WHERE scope=? AND key=? AND created<?", (scope, key, now - 14 * 86400)
            ).rowcount
            continue
        for head in current["data"]:
            if "text" in head:
                dropped += db.execute(
                    "DELETE FROM candidates WHERE scope=? AND key=? AND text=?", (scope, key, head["text"])
                ).rowcount
        dropped += db.execute(
            """DELETE FROM candidates WHERE scope=? AND key=?
                               AND rowid NOT IN (SELECT min(rowid) FROM candidates
                               WHERE scope=? AND key=? GROUP BY text)""",
            (scope, key, scope, key),
        ).rowcount
        store.project(db, current["item"])
        store.refresh_dependents(db, current["item"])
    groups = db.execute("SELECT DISTINCT scope,key FROM candidates").fetchall()
    promoted = sum(promote(db, host, *group) for group in groups)
    expired = db.execute(
        """DELETE FROM search WHERE item IN
                            (SELECT item FROM current WHERE expires>0 AND expires<=?)""",
        (now,),
    ).rowcount
    db.execute("INSERT OR REPLACE INTO maintenance VALUES('dream',?)", (now,))
    conflicts = db.execute("SELECT count(*) FROM current WHERE state IN ('conflict','disputed')").fetchone()[
        0
    ]
    if suggestions is not None:
        db.execute("DELETE FROM suggestions")
        db.executemany(
            """INSERT OR IGNORE INTO suggestions SELECT ?,?,?,?
            WHERE EXISTS(SELECT 1 FROM candidates WHERE scope=? AND key=?)
            AND EXISTS(SELECT 1 FROM candidates WHERE scope=? AND key=?)""",
            [(*pair, pair[0], pair[1], pair[0], pair[2]) for pair in suggestions],
        )
    report = {
        "promoted": promoted,
        "discarded": dropped,
        "expired": expired,
        "conflicts": conflicts,
        "suggestions": db.execute("SELECT count(*) FROM suggestions").fetchone()[0],
    }
    db.execute("INSERT OR REPLACE INTO reports VALUES('dream',?)", (json.dumps(report),))
    return report
