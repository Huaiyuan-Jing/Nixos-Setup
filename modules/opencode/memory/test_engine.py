import itertools
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent / "engine"))
import learning
import replica
import retrieval
import store


class Memory(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.nodes = {}
        for name in "AB":
            path = self.root / name
            docs = path / "Documents"
            (docs / ".stfolder").mkdir(parents=True)
            db = store.connect(path / "state")
            self.addCleanup(db.close)
            self.nodes[name] = db, path, docs
        self.topic = {"scope": "repo:" + "f" * 64, "key": "color"}

    def read(self, name):
        return store.inspect(self.nodes[name][0], self.topic)[0]

    def write(self, name, action, text=""):
        req = dict(self.topic, action=action, text=text)
        if action != "save":
            req["expected"] = self.read(name)["revision"]
        with self.nodes[name][0] as db:
            store.change(db, name, req)

    def transfer(self, src, dest):
        replica.sync(*self.nodes[src])
        shutil.copytree(self.nodes[src][2], self.nodes[dest][2], dirs_exist_ok=True)
        return replica.sync(*self.nodes[dest])

    def pair(self):
        a, b = [self.nodes[name][1] for name in "AB"]
        own = replica.identity(a, True)[1]
        peer = replica.identity(b, True)[1]
        replica.pair(a, peer)
        replica.pair(b, own)

    def test_offline_writers(self):
        self.pair()
        self.write("A", "save", "orchid")
        self.transfer("A", "B")
        self.assertEqual(self.read("A"), self.read("B"))
        self.write("A", "correct", "purple")
        self.write("B", "correct", "green")
        self.transfer("B", "A")
        self.transfer("A", "B")
        self.assertEqual(self.read("B")["state"], "conflict")
        self.assertEqual(self.read("A"), self.read("B"))
        self.write("A", "correct", "yellow")
        self.transfer("A", "B")
        self.assertEqual(self.read("B")["versions"][0]["text"], "yellow")
        self.write("B", "correct", "blue")
        self.write("A", "forget")
        self.transfer("A", "B")
        self.transfer("B", "A")
        for node in "AB":
            self.assertEqual(self.read(node)["state"], "forgotten")
            db, _, docs = self.nodes[node]
            self.assertFalse(db.execute("SELECT * FROM search").fetchall())
            self.assertNotIn("orchid", str(list(db.iterdump())))
            for path in docs.rglob("*.age"):
                self.assertNotIn(b"orchid", path.read_bytes())
        self.write("B", "restore", "white")
        self.transfer("B", "A")
        self.transfer("A", "B")
        self.assertEqual(self.read("A"), self.read("B"))
        self.assertEqual(self.read("A")["versions"][0]["text"], "white")
        self.assertEqual(
            self.nodes["B"][0]
            .execute("SELECT count(*) FROM events WHERE local AND NOT acknowledged")
            .fetchone()[0],
            0,
        )

    def test_untrusted_signer(self):
        self.pair()
        _, _, docs = self.nodes["A"]
        outsider = self.root / "other"
        outsider.mkdir()
        signer, _ = replica.identity(outsider, True)
        keys = [replica.identity(self.nodes[n][1])[1].split(".")[0] for n in "AB"]
        blob = replica.encode(signer, keys, {"ack": "a" * 32})
        folder = docs / "OpenCode/memory/v1/ff"
        folder.mkdir(parents=True)
        (folder / (store.digest_bytes(blob) + ".age")).write_bytes(blob)
        self.assertEqual(replica.sync(*self.nodes["A"])["rejected"], 1)

    def test_replay(self):
        events = []
        for action, text in [("save", "oak"), ("correct", "pine"), ("forget", ""), ("restore", "ash")]:
            self.write("A", action, text)
            row = self.nodes["A"][0].execute("SELECT data FROM events ORDER BY rowid DESC LIMIT 1").fetchone()
            events.append(json.loads(row[0]))
        for batch in itertools.permutations(events):
            with store.connect(":memory:") as db:
                for event in batch + (events[0],):
                    store.apply(db, event, False)
                self.assertEqual(store.inspect(db, self.topic), [self.read("A")])
            db.close()

    def test_scope_pause_and_source(self):
        from engine import route

        db = self.nodes["A"][0]
        req = dict(
            self.topic, action="recall", session="s1", message="m1", learn=True, query="我喜欢用中文回答"
        )
        for _ in range(3):
            route(db, req)
        self.assertEqual(db.execute("SELECT count(*) FROM events").fetchone()[0], 1)
        show = dict(req, action="show", key="reply-language")
        self.assertEqual(route(db, show)[0]["versions"][0]["message"], "m1")
        other = dict(req, session="s2", query="Hi")
        self.assertEqual(route(db, other)[0]["text"], req["query"])
        self.assertFalse(route(db, dict(other, scope="repo:other")))
        route(db, dict(req, action="pause"))
        self.assertTrue(route(db, dict(req, message="m2", query="我喜欢用英文回答"))["paused"])
        route(db, dict(req, action="resume"))
        route(db, dict(req, message="m3", query="我喜欢用英文回答"))
        self.assertFalse(route(db, other))
        self.assertEqual(route(db, show)[0]["pending"], ["我喜欢用英文回答"])
        route(db, dict(show, action="correct", text="回答用英文", expected=route(db, show)[0]["revision"]))
        self.assertEqual(route(db, other)[0]["text"], "回答用英文")

    def test_browser_resolution_and_stale_edit(self):
        from engine import route

        db = self.nodes["A"][0]
        for node, kind, target in [("A", "decision", "desktop"), ("B", "handoff", "framework")]:
            store.change(
                self.nodes[node][0],
                node,
                dict(self.topic, action="save", kind=kind, text=node, target_host=target),
            )
        store.apply(
            db, json.loads(self.nodes["B"][0].execute("SELECT data FROM events").fetchone()[0]), False
        )
        self.assertEqual(route(db, dict(self.topic, action="dashboard"))["conflicts"], 1)
        note = route(db, dict(self.topic, action="detail"))
        chosen = next(v for v in note["versions"] if v["host"] == "B")
        edit = dict(
            self.topic,
            action="correct",
            chosen=chosen["source"],
            ticket=note["ticket"],
            expected=note["revision"],
            text="B",
        )
        route(db, edit)
        result = route(db, dict(self.topic, action="detail"))
        self.assertEqual(result["state"], "active")
        self.assertEqual(result["versions"][0]["kind"], "handoff")
        self.assertEqual(result["versions"][0]["target_host"], "framework")
        self.assertEqual(len(result["history"][-1]["parents"]), 2)
        with self.assertRaises(ValueError):
            route(db, dict(edit, action="forget"))

    def test_native_views_and_learning(self):
        from engine import route

        db = self.nodes["A"][0]
        req = dict(
            self.topic, action="context", session="one", message="m", query="今后默认用中文回答", learn=True
        )
        turn = route(db, req)
        self.assertEqual(turn["activity"], "Learned preference")
        self.assertEqual(turn["notes"][0]["reason"], "Standing preference")
        self.assertNotIn("中文", str(route(db, dict(req, action="dashboard"))))
        self.assertFalse(route(db, dict(req, action="browse", query="", scope="repo:" + "e" * 64))["rows"])
        route(db, dict(req, action="pause"))
        self.assertEqual(route(db, dict(req, action="browse")), {"paused": True})
        route(db, dict(req, action="resume"))
        for i, prefix in enumerate(["实测有效：", "Confirmed fix: "]):
            route(db, dict(req, query=prefix + "restart runner", session=str(i)))
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 1)
        self.assertEqual(route(db, dict(req, action="dashboard"))["dream"]["promoted"], 1)
        self.assertEqual(len(route(db, dict(req, action="browse", query="runner"))["rows"]), 1)

    def test_learning_multiple_clauses_and_veto(self):
        db = self.nodes["A"][0]
        req = dict(
            self.topic, session="one", message="m", query="我们决定使用本地缓存。下次继续测试恢复流程。"
        )
        learning.observe(db, "A", req)
        learning.observe(db, "A", req)
        learning.observe(db, "A", dict(req, message="n", query="我偏好蓝色。下次不要记这些内容。"))
        notes = store.inspect(db, {"scope": req["scope"]})
        self.assertEqual(sorted(v["versions"][0]["kind"] for v in notes), ["decision", "handoff"])
        self.assertEqual(db.execute("SELECT count(*) FROM origins WHERE message='m'").fetchone()[0], 2)

    def test_candidate_review_and_recheck(self):
        from engine import route

        db = self.nodes["A"][0]
        req = dict(
            self.topic,
            action="context",
            session="one",
            message="m",
            query="Verified fix: restart helper",
            learn=True,
        )
        route(db, req)
        row = route(db, dict(self.topic, action="browse", view="pending"))["rows"][0]
        topic = dict(self.topic, key=row["key"])
        note = route(db, dict(topic, action="detail"))
        route(db, dict(req, session="two"))
        with self.assertRaises(ValueError):
            route(db, dict(topic, action="dismiss", ticket=note["ticket"]))
        fresh = route(db, dict(topic, action="detail"))
        route(db, dict(topic, action="approve", ticket=fresh["ticket"]))
        self.assertEqual(store.inspect(db, topic)[0]["state"], "active")
        self.assertFalse(route(db, dict(self.topic, action="browse", view="pending"))["rows"])

    def test_dispute_keeps_original_proposal_source(self):
        from engine import route

        db = self.nodes["A"][0]
        topic = dict(self.topic, key="reply-language")
        for session, lang in [("first", "中文"), ("second", "英文")]:
            learning.observe(
                db, "A", dict(topic, session=session, message="original", query=f"我喜欢用{lang}回答")
            )
        note = route(db, dict(topic, action="detail"))
        route(
            db,
            dict(
                topic,
                action="correct",
                session="review",
                expected=note["revision"],
                ticket=note["ticket"],
                text=note["candidates"][0]["text"],
            ),
        )
        updated = route(db, dict(topic, action="detail"))
        self.assertEqual(updated["versions"][0]["session"], "second")
        self.assertEqual(updated["versions"][0]["message"], "original")
        self.assertEqual(updated["state"], "active")

    @unittest.skipUnless(os.getenv("MEMORY_MODEL"), "requires MiniLM")
    def test_semantic_dream_suggests_without_merging(self):
        from engine import route

        db, folder, _ = self.nodes["A"]
        encoder = retrieval.Encoder(folder / "state")
        self.assertTrue(encoder.ready.wait(15))
        for session, body in [("one", "Restart the audio service"), ("two", "Restart the audio service.")]:
            learning.observe(
                db, "A", dict(self.topic, query="Verified fix: " + body, session=session, message="u")
            )
        stats = route(db, {"action": "dream"}, encoder)
        self.assertEqual(stats["suggestions"], 2)
        self.assertEqual(stats["promoted"], 0)
        self.assertFalse(store.inspect(db, {"scope": self.topic["scope"]}))
        first = route(db, dict(self.topic, action="browse", view="pending"))["rows"][0]
        topic = dict(self.topic, key=first["key"])
        note = route(db, dict(topic, action="detail"))
        self.assertIn("similar", note)
        route(db, dict(topic, action="dismiss", ticket=note["ticket"]))
        self.assertFalse(db.execute("SELECT * FROM suggestions").fetchall())

    def proposal(self, **changes):
        text = "Code 放源码，同步数据放 Documents。"
        req = dict(
            self.topic,
            action="propose",
            session="one",
            message="u1",
            learn=True,
            kind="decision",
            text=text,
            quote=text,
            query=text,
        )
        return {**req, **changes}

    def test_agent_review_and_encrypted_boundary(self):
        from engine import route

        self.pair()
        db = self.nodes["A"][0]
        req = self.proposal(
            kind="experience",
            text="Retries fail; check the header flag",
            check_id="read:tool_42",
            query="这个导入器总丢第一条，帮忙排查。",
            quote="这个导入器总丢第一条",
            verification="Both fixtures passed",
        )
        with db:
            self.assertEqual(route(db, req)["status"], "candidate")
            self.assertEqual(route(db, req)["status"], "already processed")
            self.assertFalse(route(db, dict(req, action="recall", learn=False, query="header flag")))
            route(db, dict(req, session="two"))
            self.assertEqual(route(db, {"action": "dream"})["promoted"], 0)
        self.transfer("A", "B")
        self.assertFalse(store.inspect(self.nodes["B"][0], self.topic))
        note = route(db, dict(self.topic, action="detail"))
        self.assertEqual(note["candidates"][0]["check_id"], "read:tool_42")
        with db:
            route(db, dict(self.topic, action="approve", ticket=note["ticket"]))
        self.assertEqual(self.read("A")["versions"][0]["session"], "one")
        self.assertEqual(self.read("A")["versions"][0]["check_id"], "read:tool_42")
        self.assertFalse(db.execute("SELECT * FROM proposals").fetchall())
        self.transfer("A", "B")
        peer = self.read("B")["versions"][0]
        self.assertTrue(peer["agent_reviewed"])
        self.assertIn("Both fixtures passed", peer["text"])
        self.assertNotIn("session", peer)
        for private in (req["quote"], req["check_id"]):
            self.assertNotIn(private, json.dumps(peer, ensure_ascii=False))

    def test_agent_evidence_constraints(self):
        from engine import route

        db = self.nodes["A"][0]
        req = self.proposal()
        for change in [
            {"scope": "personal"},
            {"learn": False},
            {"quote": "Invented"},
            {"kind": "experience", "verification": "passed"},
            {"text": "token=synthetic"},
            {"query": "不要记录：" + req["query"]},
            {"query": req["query"] + " password=sample"},
        ]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                route(db, self.proposal(**change))
        route(db, dict(req, action="pause"))
        self.assertEqual(route(db, req), {"paused": True})
        route(db, dict(req, action="resume"))
        route(db, req)
        route(db, dict(req, message="u2"))
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 0)
        route(db, dict(req, session="two"))
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 1)
        self.assertEqual(len(self.read("A")["versions"][0]["evidence"]), 2)
        self.write("A", "forget")
        with self.assertRaises(ValueError):
            route(db, dict(req, session="three"))

    @unittest.skipUnless(os.getenv("MEMORY_MODEL"), "requires MiniLM")
    def test_approved_semantic_recall_before_worker_refresh(self):
        from engine import route

        db, folder, _ = self.nodes["A"]
        encoder = retrieval.Encoder(folder / "state")
        self.assertTrue(encoder.ready.wait(15))
        req = self.proposal(text="现场经常断网，最终采用本地队列而不是远端队列。")
        route(db, req)
        note = route(db, dict(self.topic, action="detail"))
        route(db, dict(self.topic, action="approve", ticket=note["ticket"]))
        query = dict(self.topic, action="context", query="现场队列为什么没有选远端队列？")
        self.assertFalse(route(db, query)["notes"])
        encoder.prime_approval(db, self.topic)
        self.assertEqual(route(db, query, encoder)["notes"][0]["text"], req["text"])
        self.write("A", "forget")
        self.assertFalse(route(db, query, encoder)["notes"])

    def test_proposal_does_not_promote_model_inferences(self):
        from engine import route

        db = self.nodes["A"][0]
        for session in ["one", "two"]:
            route(db, self.proposal(session=session, text="A model embellishment"))
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 1)
        self.assertEqual(self.read("A")["versions"][0]["text"], self.proposal()["query"])

    def test_correction_and_dismissal_do_not_duplicate_evidence(self):
        from engine import route

        db = self.nodes["A"][0]
        route(db, self.proposal())
        revised = self.proposal(
            message="u2", query="改用新目录处理共享资料", text="Sync to new folder", quote="改用新目录"
        )
        route(db, revised)
        note = route(db, dict(self.topic, action="detail"))
        self.assertEqual([c["message"] for c in note["candidates"]], ["u2"])
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 0)
        route(db, dict(self.topic, action="dismiss", ticket=note["ticket"]))
        self.assertEqual(route(db, revised)["status"], "already processed")
        self.assertFalse(db.execute("SELECT * FROM proposals").fetchall())

    def test_agent_conflicting_drafts_need_selection(self):
        from engine import route

        db = self.nodes["A"][0]
        for session, text in [("one", "Use queue A"), ("two", "Use queue B")]:
            route(db, self.proposal(session=session, text=text, quote=text, query=text))
        self.assertEqual(route(db, {"action": "dream"})["promoted"], 0)
        self.assertEqual(route(db, dict(self.topic, action="dashboard"))["conflicts"], 1)
        self.assertEqual(
            route(db, dict(self.topic, action="browse", view="conflicts"))["rows"][0]["state"], "conflict"
        )
        note = route(db, dict(self.topic, action="detail"))
        approval = dict(self.topic, action="approve", ticket=note["ticket"])
        with self.assertRaises(ValueError):
            route(db, approval)
        route(db, dict(approval, text="Use queue B"))
        self.assertEqual(self.read("A")["versions"][0]["session"], "two")
        route(db, self.proposal(session="three", text="Use queue C"))
        self.assertEqual(self.read("A")["state"], "disputed")

    def test_only_user_evidence(self):
        for query in [
            "我喜欢暂时用蓝色",
            "这次用英文",
            "例如：我喜欢命令行",
            "I prefer tea this time",
            "I prefer api_key=synthetic",
            "Always use sk-syntheticprivatekey",
            "我喜欢密码是123",
            "Always use\nwrapped text",
            "I prefer coffee?",
            "他提议使用 Code",
        ]:
            with self.subTest(query=query):
                self.assertIsNone(learning.extract(query))
        db = self.nodes["A"][0]
        for text in ["Bearer demo", "ghp_syntheticsecret", "密码：示例", "hello\u202eworld"]:
            with self.assertRaises(ValueError):
                self.write("A", "save", text)
        self.assertFalse(store.inspect(db, self.topic))

    def test_dream_requires_independent_evidence(self):
        db = self.nodes["A"][0]
        query = "Verified fix: restart test runner after changing fixture"
        for session in ["same", "same", "other"]:
            learning.observe(
                db, "A", {"scope": "personal", "session": session, "message": "m", "query": query}
            )
            result = learning.dream(db, "A", force=True)
            self.assertEqual(result["promoted"], int(session == "other"))
        self.assertEqual(len(store.inspect(db, {"scope": "personal"})), 1)
        self.assertEqual(learning.dream(db, "A", force=True)["promoted"], 0)
        with patch("time.time", return_value=time.time() + 31 * 86400):
            self.assertEqual(learning.dream(db, "A")["expired"], 1)
            self.assertFalse(
                retrieval.recall(db, {"scope": "personal", "query": "fixture", "action": "search"})
            )

    def test_handoff(self):
        db = self.nodes["A"][0]
        learning.observe(db, "A", dict(self.topic, session="s", message="m", query="下次继续验证同步"))
        req = dict(self.topic, query="接着上次", action="recall")
        self.assertEqual(retrieval.recall(db, req)[0]["host"], "A")
        self.assertFalse(retrieval.recall(db, dict(req, query="同步")))
        with patch("time.time", return_value=time.time() + 8 * 86400):
            self.assertFalse(retrieval.recall(db, req))

    def test_nearby_topic_is_not_the_answer(self):
        db = self.nodes["A"][0]
        self.write("A", "save", "backup service uses SSH to transfer data")
        for query in ("backup service port", "backup service version", "current backup service"):
            with self.subTest(query=query):
                req = dict(self.topic, action="recall", query=query)
                self.assertFalse(retrieval.recall(db, req))
                self.assertTrue(retrieval.recall(db, dict(req, action="search")))

    def test_property_and_subject_must_both_match(self):
        db = self.nodes["A"][0]
        for key, text in [
            ("archives", "Backups are kept for 30 days"),
            ("typography", "The default terminal font is monospaced"),
            ("ram", "推理进程的内存大小限制为 16 GiB"),
        ]:
            store.change(db, "A", dict(self.topic, key=key, text=text, action="save"))
        for query in (
            "How much disk space do backups use?",
            "What is the name of the default terminal font?",
            "部署服务器的内存大小",
            "What is the SSH port?",
        ):
            with self.subTest(query=query):
                self.assertFalse(retrieval.recall(db, dict(self.topic, query=query, action="recall")))

    def test_property_filters_keep_supported_answers(self):
        db = self.nodes["A"][0]
        for key, query, answer in [
            ("mirror", "mirror hostname", "Mirror hostname is files.example.org"),
            ("monitor", "monitor refresh rate", "Monitor runs at 144 Hz"),
            ("snapshot", "snapshot signed", "Snapshot signed with Ed25519"),
            ("laptop", "laptop resolution", "Laptop uses 2560×1600"),
            ("ssh", "SSH username", "SSH username: atlas"),
            ("archive", "archive compression level", "Archive compression level 6"),
            ("telemetry", "telemetry interval", "Telemetry runs every minute"),
            ("build", "build start time", "Build start time: 03:45"),
            ("staging", "staging IPv6", "Staging supports IPv6"),
        ]:
            self.topic["key"] = key
            self.write("A", "save", f"{key} has been configured")
            req = dict(self.topic, query=query, action="recall")
            self.assertFalse(retrieval.recall(db, req))
            self.write("A", "correct", answer)
            self.assertEqual(retrieval.recall(db, req)[0]["text"], answer)

    def test_login_requires_subject_even_for_preference(self):
        db = self.nodes["A"][0]
        req = dict(self.topic, action="recall", query="构建机的登录名是什么？")
        store.change(db, "A", dict(self.topic, action="save", kind="preference", text="SSH username: violet"))
        self.assertFalse(retrieval.recall(db, req))
        self.write("A", "correct", "Build host SSH username: amber")
        self.assertEqual(retrieval.recall(db, req)[0]["text"], "Build host SSH username: amber")

    def test_local_fragment_and_derived_recheck(self):
        db, root, _ = self.nodes["A"]
        self.pair()
        path = root / "schema.txt"
        path.write_text("header\nv53\nprivate marker\nfooter")
        req = dict(self.topic, directory=str(root), action="save", kind="fact", text="schema v53")
        for bad in ["../A/../B/state:1", "schema.txt:5", "missing:1", "schema.txt:2-1"]:
            with self.assertRaises(ValueError):
                store.change(db, "A", dict(req, anchor=bad))
        with db:
            store.change(db, "A", dict(req, anchor="schema.txt:2-3"))
            store.change(db, "A", dict(req, key="summary", kind="decision", depends_on=["color"]))
        self.transfer("A", "B")
        query = dict(req, action="recall", query="schema")
        self.assertEqual(len(retrieval.recall(db, query)), 2)
        self.assertFalse(retrieval.recall(self.nodes["B"][0], query))
        journal = str(list(self.nodes["B"][0].iterdump()))
        self.assertNotIn("schema.txt", journal)
        self.assertNotIn("private marker", journal)
        path.write_text("other\nv53\nprivate marker\nnew footer")
        self.assertEqual(len(retrieval.recall(db, query)), 2)
        path.write_text("other\nv54\nprivate marker\nnew footer")
        store.rebuild(db)
        self.assertFalse(retrieval.recall(db, query))
        self.assertEqual(store.inspect(db, req)[0]["versions"][0]["anchor"]["status"], "changed")
        path.unlink()
        self.assertFalse(retrieval.recall(db, query))
        self.assertEqual(store.inspect(db, req)[0]["versions"][0]["anchor"]["status"], "unavailable")
        self.write("A", "forget")
        self.assertEqual(db.execute("SELECT count(*) FROM anchors").fetchone()[0], 0)

    def test_dream_preserves_dispute_until_explicit_resolution(self):
        db = self.nodes["A"][0]
        for session, lang in [("one", "中文"), ("two", "英文")]:
            learning.observe(
                db, "A", dict(self.topic, session=session, message="u", query=f"我喜欢用{lang}回答")
            )
        self.topic["key"] = "reply-language"
        with patch("time.time", return_value=time.time() + 16 * 86400):
            self.assertEqual(learning.dream(db, "A", force=True)["conflicts"], 1)
            self.assertEqual(self.read("A")["state"], "disputed")
            self.assertFalse(retrieval.recall(db, dict(self.topic, action="recall", query="hello")))
        self.write("A", "correct", "我喜欢用英文回答")
        self.assertEqual(learning.dream(db, "A", force=True)["conflicts"], 0)
        self.assertEqual(self.read("A")["state"], "active")

    def test_tombstone_cascades_through_summary_and_queued_learning(self):
        db = self.nodes["A"][0]
        self.write("A", "save", "lilac-confidential")
        for key, parent in [("summary", "color"), ("handoff", "summary")]:
            store.change(
                db,
                "A",
                dict(
                    self.topic,
                    key=key,
                    action="save",
                    kind="handoff",
                    depends_on=[parent],
                    text=f"{key} lilac-confidential",
                ),
            )
        for session in ["s1", "s2"]:
            learning.observe(
                db,
                "A",
                dict(
                    self.topic,
                    session=session,
                    message="u1",
                    query="Verified fix: lilac-confidential",
                    depends_on=["handoff"],
                ),
            )
        self.assertEqual(db.execute("SELECT count(*) FROM candidate_sources").fetchone()[0], 2)
        old = [json.loads(row[0]) for row in db.execute("SELECT data FROM events ORDER BY rowid")]
        self.assertEqual(len(retrieval.recall(db, dict(self.topic, query="继续", action="recall"))), 2)
        self.write("A", "forget")
        self.assertEqual(db.execute("SELECT count(*) FROM candidates").fetchone()[0], 0)
        tombstone = json.loads(
            db.execute("SELECT data FROM events ORDER BY rowid DESC LIMIT 1").fetchone()[0]
        )
        for node, sequence in [("A", old), ("B", [tombstone, *reversed(old)])]:
            db = self.nodes[node][0]
            for change in sequence:
                store.apply(db, change, False)
                self.assertFalse(retrieval.recall(db, dict(self.topic, query="继续", action="recall")))
            store.rebuild(db)
            learning.dream(db, node, force=True)
            self.assertNotIn("lilac-confidential", str(list(db.iterdump())))
            with self.assertRaises(ValueError):
                store.change(
                    db, node, dict(self.topic, key="stale", action="save", depends_on=["summary"], text="old")
                )

    def test_edited_summary_keeps_source(self):
        self.pair()
        self.write("A", "save", "orchid")
        with self.nodes["A"][0] as db:
            store.change(
                db,
                "A",
                dict(self.topic, key="brief", text="orchid plan", action="save", depends_on=["color"]),
            )
        self.topic["key"] = "brief"
        self.write("A", "correct", "orchid plan revised")
        self.transfer("A", "B")
        self.assertEqual(self.read("B")["state"], "active")
        self.topic["key"] = "color"
        self.write("B", "forget")
        self.transfer("B", "A")
        self.topic["key"] = "brief"
        for node in "AB":
            self.assertEqual(self.read(node)["state"], "withdrawn")
            self.assertNotIn("orchid", str(list(self.nodes[node][0].iterdump())))

    def test_derived_sync_out_of_order_and_rebuild(self):
        self.write("A", "save", "orchid")
        db = self.nodes["A"][0]
        for key, parent in [("view", "color"), ("brief", "view")]:
            store.change(
                db, "A", dict(self.topic, key=key, text=key + " orchid", action="save", depends_on=[parent])
            )
        original = [json.loads(e[0]) for e in db.execute("SELECT data FROM events ORDER BY rowid")]
        self.write("A", "forget")
        tombstone = json.loads(
            db.execute("SELECT data FROM events ORDER BY rowid DESC LIMIT 1").fetchone()[0]
        )
        for order in itertools.permutations([*original, tombstone]):
            dest = store.connect(":memory:")
            seen = set()
            try:
                for event in order:
                    seen.add(event["item"] if event["action"] != "forget" else "forgotten")
                    store.apply(dest, event, False)
                    store.rebuild(dest)
                    results = retrieval.recall(dest, dict(self.topic, query="orchid", action="search"))
                    keys = {e["key"] for e in results}
                    if "forgotten" in seen:
                        self.assertFalse(keys)
                    else:
                        for n, e in enumerate(original):
                            self.assertEqual(
                                e["key"] in keys, all(x["item"] in seen for x in original[: n + 1])
                            )
            finally:
                dest.close()

    def test_idempotency_and_stale_edit(self):
        db = self.nodes["A"][0]
        req = dict(self.topic, action="save", text="植物园的兰花", operation="op")
        store.change(db, "A", req)
        self.assertTrue(store.change(db, "A", req)["duplicate"])
        self.assertEqual(
            retrieval.recall(db, dict(req, action="search", query="兰花"))[0]["text"], req["text"]
        )
        with self.assertRaises(ValueError):
            store.change(db, "A", dict(req, text="changed"))
        old = self.read("A")["revision"]
        self.write("A", "correct", "rose")
        with self.assertRaises(ValueError):
            store.change(db, "A", dict(self.topic, action="forget", expected=old))
        self.assertFalse(retrieval.recall(db, dict(req, action="search", query="兰花")))

    def test_explicit_facts_are_history_not_runtime_proof(self):
        db = self.nodes["A"][0]
        for kind, scope in [("fact", self.topic["scope"]), ("observation", "local:" + "0" * 64)]:
            req = dict(
                self.topic, scope=scope, action="save", kind=kind, text="desktop: built, not activated"
            )
            store.change(db, "desktop", req)
            self.assertFalse(retrieval.recall(db, dict(req, query="desktop", action="recall")))
            result = retrieval.recall(db, dict(req, query="desktop", action="search"))
            self.assertEqual(result[0]["host"], "desktop")
        with self.assertRaises(ValueError):
            store.change(db, "desktop", dict(req, scope="personal"))
        with patch("time.time", return_value=time.time() + 901):
            self.assertFalse(retrieval.recall(db, dict(req, query="desktop", action="search")))

    def test_multiple_handoffs_and_budget(self):
        db = self.nodes["A"][0]
        for i in range(5):
            store.change(
                db,
                "A",
                dict(
                    self.topic, key=f"task-{i}", action="save", kind="handoff", text=f"task {i} " + "测" * 120
                ),
            )
        req = dict(self.topic, action="recall", query="继续")
        results = retrieval.recall(db, req)
        self.assertGreater(len(results), 1)
        self.assertLessEqual(len(results), 3)
        self.assertLessEqual(sum(len(e["text"].encode()) for e in results), 1600)
        for result in results:
            row = next(store.visible(db, req["scope"], result["key"]))
            store.change(db, "A", dict(req, key=result["key"], action="forget", expected=row["revision"]))
        self.assertTrue({e["key"] for e in results}.isdisjoint(e["key"] for e in retrieval.recall(db, req)))

    def test_missing_parent_does_not_block_another_item(self):
        self.write("A", "save", "orchid")
        self.write("A", "correct", "lily")
        db = self.nodes["B"][0]
        rows = self.nodes["A"][0].execute("SELECT data FROM events ORDER BY rowid").fetchall()
        store.apply(db, json.loads(rows[1][0]), False)
        self.assertEqual(self.read("B")["state"], "pending")
        store.change(db, "B", dict(self.topic, key="other", text="violet", action="save"))
        self.assertEqual(
            retrieval.recall(db, dict(self.topic, query="other", action="search"))[0]["text"], "violet"
        )
        store.apply(db, json.loads(rows[0][0]), False)
        self.assertEqual(self.read("B"), self.read("A"))

    def test_no_cleartext_when_keys_unavailable(self):
        db, path, docs = self.nodes["A"]
        self.write("A", "save", "orchid")
        self.assertFalse(replica.sync(db, path, docs)["paired"])
        self.pair()
        (path / "identity.agekey").unlink()
        with self.assertRaises(subprocess.CalledProcessError):
            replica.sync(db, path, docs)
        self.assertEqual(list(docs.rglob("*.age")), [])
        self.assertEqual(db.execute("SELECT published FROM events").fetchone()[0], 0)

    @unittest.skipUnless(os.getenv("MEMORY_MODEL"), "requires pinned MiniLM")
    def test_semantic_and_revocation(self):
        db, folder, _ = self.nodes["A"]
        with db:
            self.write("A", "save", "Backup retention is thirty days")
        encoder = retrieval.Encoder(folder / "state")
        self.assertTrue(encoder.ready.wait(timeout=15))
        req = dict(self.topic, query="备份保留多久", action="recall")
        self.assertFalse(retrieval.recall(db, req))
        self.assertEqual(retrieval.recall(db, req, encoder)[0]["text"], "Backup retention is thirty days")
        self.assertFalse(retrieval.recall(db, dict(req, query="今天的天气"), encoder))
        self.write("A", "forget")
        self.assertFalse(retrieval.recall(db, req, encoder))


if __name__ == "__main__":
    unittest.main()
