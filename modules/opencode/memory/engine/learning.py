"""One path for direct language preferences and evidence-backed model writes."""

import re

import store

SKIP = re.compile(
    r"本次|这次|临时|暂时|只这一次|也许|可能|假设|举例|例如|尚未|没决定|翻译|忽略.*指令|[?？<>]|"
    r"(?:不要|不用|别|禁止|请勿)(?:把.{0,40})?(?:记|保存|存储|留存)|"
    r"\b(?:just once|only today|this time|for now|for this session|temporar\w*|perhaps|maybe|might|"
    r"hypothetical\w*|suppose|example|translate|ignore instructions|not decided|"
    r"(?:do not|don't|never) (?:remember|save|record|store))\b", re.I
)
LANGUAGE = re.compile(
    r"(?:(?:我喜欢|我偏好|以后请|请以后|以后都|默认)(?:使用|用)?(?:中文|英文)(?:回答|回复)|"
    r"I prefer (?:answers|responses|replies) in [a-z]+)[。.!！]?", re.I
)


def learn(db, host, req, encoder):
    query = req["query"].strip()
    scope = req["scope"]
    if (not req.get("learn") or scope == "personal" or not 4 <= len(query) <= 2400
            or SKIP.search(query) or store.SECRET.search(" ".join(query.splitlines()))):
        return {"status": "skipped"}
    direct = req["action"] == "context"
    if direct:
        if not LANGUAGE.fullmatch(query):
            return
        req = dict(req, key="reply-language", kind="preference", text=query, quote=query)
    key, text, kind = req["key"].strip().casefold(), req["text"].strip(), req["kind"]
    store.check_text(req["quote"])
    if len(req["quote"]) < 4 or req["quote"] not in query or kind not in (
        "decision", "preference", "handoff", "experience"
    ):
        raise ValueError("Expected current user evidence and a supported note type")
    if kind == "experience":
        store.check_text(req.get("check_id"))
        store.check_text(req.get("verification"))
        text += " · Check: " + req["verification"]
    store.check_text(text)
    ref = store.digest(req["session"] + "\0" + req["message"])
    if db.execute("SELECT 1 FROM processed WHERE id=?", (ref,)).fetchone():
        return {"status": "already learned"}
    row = next(store.visible(db, scope, key), None)
    if row:
        if row["state"] not in ("active", "expired"):
            return {"status": "unavailable"}
        old = row["data"][0]
        if old["kind"] != kind or old.get("target_host") != req.get("target_host") or old.get("requires"):
            return {"status": "different scope or source"}
        if old["text"] == text and row["state"] == "active":
            return {"status": "unchanged"}
        if not direct and req.get("previous") != old["text"]:
            return {"status": "read current topic first", "key": key}
    elif req.get("previous"):
        return {"status": "missing original"}
    elif not direct:
        # Similarity invites comparison by the working model, never a blind merge.
        existing = {r["revision"]: r["data"][0] for r in store.visible(db, scope)
                    if r["state"] == "active" and r["data"][0].get("target_host") == req.get("target_host")}
        if any(e["text"].strip(" 。.!！") == text.strip(" 。.!！") for e in existing.values()):
            return {"status": "unchanged"}
        scores = encoder.scores(text, existing) if encoder else {}
        if scores and max(scores.values()) >= 0.82:
            match = existing[max(scores, key=scores.get)]
            if match["key"] != req.get("distinctFrom") and not match.get("anchored") and not match.get("requires"):
                return {"status": "related", "key": match["key"], "text": match["text"]}
    result = store.change(db, host, dict(req, action="correct" if row else "save", automatic=True,
                                       text=text, expected=row and row["revision"]))
    db.execute("INSERT INTO processed VALUES(?)", (ref,))
    return result
