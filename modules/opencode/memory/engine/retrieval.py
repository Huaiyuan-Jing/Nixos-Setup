"""Search only eligible heads. Keep inference and reindexing off the socket's cold path."""

import json
import os
import re
import threading

import anchors
import store

# A subject match alone cannot answer a property question. Most fields can
# use the same aliases on both sides; also accept literal values in answers.
FIELDS = [
    (r"\blevel\b|等级|级别", r"\blevel\b|等级|级别|-\d+\b"),
    (r"how often|interval|cadence|sampling rate|多久一次|每隔|采样率|间隔", r"every|interval|hourly|daily|weekly|monthly|cadence|hz|/s|每|采样率|间隔"),
    (r"what time|time of day|start time|at what hour|几点|开始时间", r"\d:\d\d|\d\s*(?:am|pm|点|时)|noon|midnight|午夜|中午"),
    (r"resolution|pixel dimensions|分辨率|解析度", r"\d\s*[x×]\s*\d|\b(?:[248]k|uhd|fhd|\d{3,4}p)\b"),
    (r"user ?name|login name|account name|用户名|账号名|登录名", r"user|login name|account name|用户名|账号名|登录名|@"),
    (r"disk space|(?:storage|file|memory) size|磁盘空间|内存大小|文件大小", r"\d\s*(?:[kmgt]i?b|bytes?|字节|兆|吉)"),
    (r"name of|what is .+ named|名称|叫什么", r"named|called|name[:=]|名称|名为|[\"“‘']|(?-i:\b[A-Z][a-z]+[A-Z]\w+)"),
    (r"\b(?:who|owns|owner)\b|谁|负责人|归属", r"\b(?:by|owner|author|maintainer)\b|负责|作者|维护者|由|@\w"),
    (r"\b(?:signed|signature)\b|签名|验签", r"\b(?:sign(?:ed|ing)?|signature|ed25519|gpg)\b|签名|验签"),
    (r"frequency|refresh rate|clock speed|频率|刷新率|主频", r"\d\s*[kmg]?hz\b|频率|刷新率|主频|赫兹"),
    (r"\bhostname\b|主机名", r"\bhostname\b|主机名|[\w-]+\.[a-z]{2,}\b"),
    (r"\bport\b|端口", r"\bport\b|端口|:\d{2,5}\b"),
    (r"\bversion\b|版本号", r"\bversion\b|版本号|\d+\.\d+"),
    (r"\b(?:which|what)\b.{0,30}\bmodel\b|型号", r"\bmodel[:= ]+\S+[-0-9]|型号|[a-z]+[- ]?\d{2,}"),
    (r"\bprotocol\b|协议", r"\b(?:protocol|tcp|udp|quic|https?|ssh|tls)\b|协议"),
    (r"\b(?:encryption|cipher)\b|加密", r"\b(?:encrypt\w*|cipher|aes|rsa|age|gpg|tls)\b|加密"),
    (r"\b(?:price|cost)\b|多少钱|价格", r"\b(?:price|cost|free|usd|eur)\b|免费|价格|[$€¥]|\d+元"),
    (r"\b(?:date|deadline)\b|日期|截止时间", r"\d{4}|\d+月|\b(?:deadline|date)\b|日期|截止"),
    (r"how many|how much|percentage|capacity|quantity|几个|几年|多少岁|多大", r"\d|[一二三四五六七八九十百千万]|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|hundred|thirty|twenty)\b"),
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
                active = db.execute("""SELECT revision, json_extract(data,'$[0].text') FROM current
                                      WHERE state='active' AND (expires=0 OR expires>unixepoch())""").fetchall()
                self.vectors = {rev: self.vectors[rev] if rev in self.vectors else self.encode(text)
                                for rev, text in active}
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

    def scores(self, query, allowed):
        if self.state != "ready":
            return {}
        vectors = self.vectors
        ids = [key for key in allowed if key in vectors]
        if not ids:
            return {}
        result = self.np.stack([vectors[key] for key in ids]) @ self.encode(query)
        return dict(zip(ids, result, strict=True))


def recall(db, req, encoder=None):
    query = req["query"][:1200]
    manual = req["action"] == "search"
    words = set(store.terms(query)[:64])
    scopes = [req["scope"]] if manual or req["scope"] == "personal" else [req["scope"], "personal"]
    # Reserve a conflicted project key too: silently falling back would pick a side.
    selected = {}
    for scope in scopes:
        for row in store.visible(db, scope, infer=True):
            if row["state"] not in ("active", "conflict"):
                continue
            for e in row["data"]:
                target = e.get("target_host")
                if manual or not target or target == req.get("host") or target.casefold() in query.casefold():
                    selected.setdefault(e["key"], row)
                    break
    rows = [r for r in selected.values() if r["state"] == "active"]
    if not rows:
        return []
    scores = encoder.scores(query, [r["revision"] for r in rows]) if encoder else {}
    resume = re.search(r"上次|接着|继续|resume|continue|left off", query, re.IGNORECASE)
    live = re.search(r"\b(?:right now|current|currently|at present)\b|当前|现在|实时", query, re.IGNORECASE)
    fields = [] if manual else [a for q, a in FIELDS if re.search(q, query, re.I)]
    direct = re.search(r"\b(what|which|who|when|does|did|is the)\b|是否|是什么|哪个|哪台|何时", query, re.I)
    threshold = 0.30 if manual else (0.55 if direct and not fields else 0.35)
    subjects = [s for s in SUBJECTS if fields and re.search(s, query, re.I)]
    if not manual:
        subjects += re.findall(r"\b(?:ipv[46]|http[23]|tls|quic|udp|tcp|dnssec|mtls)\b", query, re.I)
    ranked = []
    for row in rows:
        e = row["data"][0]
        if e["kind"] == "handoff" and not (manual or resume):
            continue
        if not manual and (e["kind"] == "observation" or (e["kind"] == "fact" and not e.get("anchored"))):
            # A historical observation is never evidence of current branch or host state.
            continue
        if live and not manual and e["kind"] not in ("preference", "handoff"):
            continue
        lexical = len(words.intersection(store.terms(e["key"] + " " + e["text"]))) / max(1, len(words))
        semantic = float(scores.get(row["revision"], 0))
        standing = not manual and e["kind"] in ("preference", "handoff")
        if not standing and any(not re.search(s, e["text"] + " " + e.get("target_host", ""), re.I) for s in subjects + fields):
            continue
        relevant = bool(fields and e["key"] in words) or lexical >= (0.01 if manual else 0.5) or semantic >= threshold
        if relevant or standing:
            ranked.append(((relevant, lexical == 1, semantic, lexical, e["time"]), row))
    budget = 6000 if manual else 1600
    results = []
    for score, row in sorted(ranked, key=lambda pair: pair[0], reverse=True):
        e = row["data"][0]
        if not manual and results and e["kind"] not in ("handoff", "preference") and max(score[2:4]) < 0.5:
            continue
        note = {k: e[k] for k in ("key", "kind", "text", "host", "time", "target_host") if k in e}
        note["scope"] = "project" if ":" in e["scope"] else e["scope"]
        size = len(json.dumps(note, ensure_ascii=False).encode()) + 1
        if size <= budget and all(anchors.verified(db, h, req.get("directory")) for h in row["data"]):
            results.append(note)
            budget -= size
        if len(results) == (10 if manual else 3):
            break
    return results
