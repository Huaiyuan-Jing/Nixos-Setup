"""Search only eligible heads. Keep inference and reindexing off the socket's cold path."""

import json
import os
import re
import threading
import time

import anchors
import store

# High similarity to the *subject* is not evidence for a requested property.
# These conservative checks affect unsolicited recall only, never manual search.
FIELDS = [
    (
        r"\b(?:compression|quality|debug|log(?:ging)?) level\b|(?:压缩|质量|日志)(?:等级|级别)",
        r"\blevel\s*[:=]?\s*(?:\d+|low|medium|high|debug|info|warn|error)\b|(?:等级|级别)[为是:： ]*\w+|-\d+\b",
    ),
    (
        r"\b(?:how often|interval|cadence|every (?:\d+ )?(?:second|minute|hour|day|week)s?|sampling rate)\b|多久一次|每(?:隔|秒|分钟|小时|天|周)|采样率|间隔",
        r"\b(?:every|per|interval|hourly|daily|weekly|monthly|cadence)\b|\d\s*(?:hz|/s)\b|每(?:隔|秒|分钟|小时|天|周)|采样率|间隔",
    ),
    (
        r"\b(?:what time|time of day|start time|at what hour)\b|几点|开始时间",
        r"\b(?:[01]?\d|2[0-3]):[0-5]\d\b|\d+\s*(?:am|pm|点|时)|\b(?:noon|midnight)\b|午夜|中午",
    ),
    (
        r"\b(?:resolution|pixel dimensions)\b|分辨率|解析度",
        r"\d{3,5}\s*[x×]\s*\d{3,5}|\b(?:[248]k|uhd|fhd|720p|1080p|1440p|2160p)\b",
    ),
    (
        r"\b(?:user ?name|login name|account name)\b|用户名|账号名|登录名",
        r"\b(?:user ?name|login name|account name|user)\s*(?:[:=]|\bis\b)\s*\S+|用户名|账号名|登录名|[\w-]+@[\w.-]+",
    ),
    (
        r"\b(?:disk space|storage size|file size|memory size)\b|磁盘空间|内存大小|文件大小",
        r"\d(?:\.\d+)?\s*(?:[kmgt]i?b|bytes?|字节|兆|吉)\b",
    ),
    (
        r"\b(?:name of|what is .+ named)\b|名称|叫什么",
        r"\b(?:named|called|name[:=])\s*\S+|名称[是为:：]|名为|[\"“‘'][^\"”’']+[\"”’']|(?-i:\b[A-Z][a-z]+[A-Z]\w+\b)",
    ),
    (r"\b(?:who|owns|owner)\b|谁|负责人|归属", r"\b(?:by|owner|author|maintainer)\b|负责|作者|维护者|由|@\w"),
    (r"\b(?:signed|signature)\b|签名|验签", r"\b(?:sign(?:ed|ing)?|signature|ed25519|gpg)\b|签名|验签"),
    (
        r"\b(?:frequency|refresh rate|clock speed)\b|频率|刷新率|主频",
        r"\d\s*[kmg]?hz\b|频率|刷新率|主频|赫兹",
    ),
    (r"\bhostname\b|主机名", r"\bhostname\b|主机名|[\w-]+\.[a-z]{2,}\b"),
    (r"\bport\b|端口", r"\bport\b|端口|:\d{2,5}\b"),
    (r"\bversion\b|版本号", r"\bversion\b|版本号|\d+\.\d+"),
    (r"\b(?:which|what)\b.{0,30}\bmodel\b|型号", r"\bmodel[:= ]+\S+[-0-9]|型号|[a-z]+[- ]?\d{2,}"),
    (r"\bprotocol\b|协议", r"\b(?:protocol|tcp|udp|quic|https?|ssh|tls)\b|协议"),
    (r"\b(?:encryption|cipher)\b|加密", r"\b(?:encrypt\w*|cipher|aes|rsa|age|gpg|tls)\b|加密"),
    (r"\b(?:price|cost)\b|多少钱|价格", r"\b(?:price|cost|free|usd|eur)\b|免费|价格|[$€¥]|\d+元"),
    (r"\b(?:date|deadline)\b|日期|截止时间", r"\d{4}|\d+月|\b(?:deadline|date)\b|日期|截止"),
    (
        r"\b(?:how many|how much|percentage|capacity|quantity)\b|几个|几年|多少岁|多大",
        r"\d|[一二三四五六七八九十百千万]|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|hundred|thirty|twenty)\b",
    ),
]


# Do not transpose a measurement from one machine/resource to another.
SUBJECTS = [
    r"\bstaging\b|预发布|预生产",
    r"\bproduction\b|生产环境",
    r"\b(?:build (?:host|server|machine)|builder|ci runner)\b|构建机|构建服务器|编译机",
    r"\bserver\b|服务器|服务端",
    r"\b(?:notebook|laptop)\b|笔记本|便携电脑",
    r"\bdesktop\b|台式机",
    r"\bssh\b|远程登录",
    r"\bgpu\b|显卡|图形处理器",
]


class Encoder:
    def __init__(self, database):
        self.database = database
        self.state = "lexical"
        self.vectors = {}
        self.approved = {}
        self.refresh = threading.Event()
        self.ready = threading.Event()
        if os.getenv("MEMORY_MODEL"):
            self.state = "loading"
            threading.Thread(target=self.worker, daemon=True).start()

    def worker(self):
        try:
            import numpy as np
            import onnxruntime as ort
            from tokenizers import Tokenizer

            self.np = np
            self.tokenizer = Tokenizer.from_file(os.environ["MEMORY_TOKENIZER"])
            options = ort.SessionOptions()
            options.intra_op_num_threads = 2
            self.net = ort.InferenceSession(
                os.environ["MEMORY_MODEL"], options, providers=["CPUExecutionProvider"]
            )
            db = store.connect(self.database)
            while True:
                self.refresh.clear()
                active = db.execute(
                    """SELECT revision,data FROM current WHERE state='active'
                                    AND (expires=0 OR expires>?)""",
                    (time.time(),),
                ).fetchall()
                vectors = {}
                for revision, data in active:
                    if revision in self.vectors:
                        vectors[revision] = self.vectors[revision]
                    else:
                        vectors[revision] = self.encode(json.loads(data)[0]["text"])
                self.vectors = vectors
                self.state = "ready"
                self.ready.set()
                self.refresh.wait(60)
        except Exception:  # noqa: BLE001 - tokenizer, ORT and numpy have separate exception types
            # Avoid logging user text or native runtime diagnostics containing paths.
            self.state = "unavailable"

    def encode(self, text):
        tokens = self.tokenizer.encode(text)
        fields = {
            "input_ids": tokens.ids,
            "attention_mask": tokens.attention_mask,
            "token_type_ids": tokens.type_ids,
        }
        feeds = {
            arg.name: self.np.array([fields[arg.name]], dtype=self.np.int64) for arg in self.net.get_inputs()
        }
        vector = self.net.run(None, feeds)[0][0].mean(axis=0)
        return vector / self.np.linalg.norm(vector)

    def prime_approval(self, db, req):
        """Bridge the worker snapshot gap without delaying ordinary recall."""
        if self.state != "ready":
            return
        row = next(store.visible(db, req["scope"], req["key"]), None)
        if row and row["state"] == "active":
            try:
                vector = self.encode(row["data"][0]["text"])
            except Exception:  # noqa: BLE001 - optional indexing cannot undo a committed approval
                return
            # Only the socket thread writes this bounded overlay. Never retain
            # text; scores still require the current, eligible revision.
            if len(self.approved) >= 8:
                self.approved.pop(next(iter(self.approved)))
            self.approved[row["revision"]] = vector

    def scores(self, query, allowed):
        if self.state != "ready":
            return {}
        vectors = self.vectors
        ids = [key for key in allowed if key in vectors or key in self.approved]
        if not ids:
            return {}
        result = self.np.stack([vectors.get(key, self.approved.get(key)) for key in ids]) @ self.encode(query)
        return dict(zip(ids, result, strict=True))


def recall(db, req, encoder=None, *, explain=False):
    query = req["query"][:1200]
    manual = req["action"] == "search"
    words = set(store.terms(query)[:64])
    scopes = {req["scope"], "personal"}
    disputed = {
        tuple(r)
        for r in db.execute(
            "SELECT scope,key FROM candidates WHERE scope IN (?,?)", (req["scope"], "personal")
        )
    }
    rows = [row for scope in scopes for row in store.visible(db, scope) if row["state"] == "active"]
    if not rows:
        return []
    hits = set()
    if words:
        hits = {
            r[0]
            for r in db.execute(
                """SELECT search.item FROM search JOIN current USING(item)
                     WHERE search MATCH ? AND scope IN (?,?)""",
                (" OR ".join(sorted(words)), req["scope"], "personal"),
            )
        }
    scores = encoder.scores(query, [r["revision"] for r in rows]) if encoder else {}
    resume = re.search(r"上次|接着|继续|resume|continue|left off", query, re.IGNORECASE)
    live = re.search(r"\b(?:right now|current|currently|at present)\b|当前|现在|实时", query, re.IGNORECASE)
    fields = (
        [] if manual else [answer for question, answer in FIELDS if re.search(question, query, re.IGNORECASE)]
    )
    property_requested = bool(fields)
    # A weak topic match can help with a task but is risky for a direct
    # factual question. Require stronger evidence for an unspecified field.
    direct_question = re.search(
        r"\b(?:what (?:is|was|are|were)|which|who|when|does|did|is the)\b|是否|是什么|哪个|哪台|几时|何时",
        query,
        re.IGNORECASE,
    )
    procedural = re.search(
        r"\b(?:needs?|required|should|use|opens?)\b|如何|怎么|用于|应该|用.{0,5}(?:工具|程序|命令|软件)",
        query,
        re.IGNORECASE,
    )
    threshold = 0.30 if manual else (0.55 if direct_question and not fields and not procedural else 0.35)
    subjects = [] if manual else [s for s in SUBJECTS if re.search(s, query, re.IGNORECASE)]
    # A named capability must itself be supported by the note. A related
    # service or port is not evidence that a particular protocol is enabled.
    if not manual:
        subjects.extend(
            rf"\b{re.escape(name)}\b"
            for name in re.findall(
                r"\b(?:ipv[46]|http[23]|tls|quic|udp|tcp|dnssec|mtls)\b", query, re.IGNORECASE
            )
        )
    ranked = []
    for row in rows:
        e = row["data"][0]
        if (e["scope"], e["key"]) in disputed:
            continue
        if e["kind"] == "handoff" and not (manual or resume):
            continue
        if not manual and (e["kind"] == "observation" or (e["kind"] == "fact" and not e.get("anchored"))):
            # A historical observation is never evidence of current branch or host state.
            continue
        if live and not manual and e["kind"] not in ("preference", "handoff"):
            continue
        lexical = 0
        if row["item"] in hits:
            lexical = len(words.intersection(store.terms(e["key"] + " " + e["text"]))) / len(words)
        semantic = float(scores.get(row["revision"], 0))
        priority = not manual and (e["kind"] == "preference" or (e["kind"] == "handoff" and resume))
        if subjects:
            evidence = e["text"] + " " + e.get("target_host", "")
            if any(not re.search(subject, evidence, re.IGNORECASE) for subject in subjects):
                continue
        if any(not re.search(field, e["text"], re.IGNORECASE) for field in fields):
            continue
        # A precise topic key plus the requested property is usable even
        # before the encoder starts (e.g. "monitor refresh rate" -> 144 Hz).
        keyed_property = property_requested and e["key"] in words
        if not priority and not (
            keyed_property or lexical >= (0.01 if manual else 0.5) or semantic >= threshold
        ):
            continue
        score = (bool(priority), lexical == 1, semantic, lexical, e["time"])
        ranked.append((score, row))
    budget = 6000 if manual else 1600
    results = []
    for score, row in sorted(ranked, key=lambda pair: pair[0], reverse=True):
        e = row["data"][0]
        priority, exact, similarity, coverage, _ = score
        if not manual and results and not priority and not exact and similarity < 0.54 and coverage < 0.5:
            continue
        size = len(e["text"].encode()) + len(e["key"].encode()) + 100
        if size <= budget:
            if not all(anchors.verified(db, head, req.get("directory")) for head in row["data"]):
                continue
            results.append(
                {
                    k: e[k]
                    for k in ("key", "kind", "text", "scope", "host", "time", "source", "target_host")
                    if k in e
                }
            )
            if explain:
                results[-1]["reason"] = (
                    "Session continuation"
                    if priority and e["kind"] == "handoff"
                    else "Standing preference"
                    if priority
                    else "All search terms matched"
                    if exact
                    else f"Keyword coverage {coverage:.0%}"
                    if coverage >= 0.5
                    else f"Semantic similarity {similarity:.2f}"
                    if similarity >= threshold
                    else "Topic and requested property"
                )
            budget -= size
        if len(results) == (10 if manual else 3):
            break
    return results
