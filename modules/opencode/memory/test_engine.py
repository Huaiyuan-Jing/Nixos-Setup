"""Isolated event journals, real age transport and optional pinned MiniLM."""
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

sys.path.insert(0, str(Path(__file__).parent / "engine"))
import replica
import retrieval
import store
from engine import route


class Memory(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.nodes = {}
        for name in "AB":
            root = Path(temp.name) / name
            docs = root / "Documents"
            (docs / ".stfolder").mkdir(parents=True)
            db = store.connect(root / "state")
            self.addCleanup(db.close)
            self.nodes[name] = db, root, docs
        self.db, self.root, self.docs = self.nodes["A"]
        self.topic = dict(scope="repo:" + "f" * 64, key="color")

    def write(self, text, action="save", node="A", **kwargs):
        db = self.nodes[node][0]
        req = dict(self.topic, action=action, text=text, **kwargs)
        if action != "save":
            req["expected"] = store.inspect(db, req)[0]["revision"]
        with db:
            store.change(db, node, req)

    def context(self, query, **kwargs):
        req = dict(self.topic, action="context", session="a", message=query, query=query, learn=True)
        return route(self.db, {**req, **kwargs})

    def learn(self, text, **kwargs):
        return self.context(text, action="learn", kind="decision", text=text, quote=text, **kwargs)

    def pair(self):
        a, b = [self.nodes[n][1] for n in "AB"]
        own, peer = [replica.identity(p, True)[1] for p in (a, b)]
        replica.pair(a, peer)
        replica.pair(b, own)

    def transfer(self, src="A", dst="B"):
        replica.sync(*self.nodes[src])
        shutil.copytree(self.nodes[src][2], self.nodes[dst][2], dirs_exist_ok=True)
        return replica.sync(*self.nodes[dst])

    def test_learning_and_exceptions(self):
        pref = dict(action="learn", key="reply-language", kind="preference", personal=True)
        old = None
        for query in ["我喜欢用中文回答", "这次用英文回答", "以后请用英文回答"]:
            if "action" in self.context(query, text=query, quote=query, previous=old, **pref):
                old = query
        self.assertEqual([n["text"] for n in self.context("hi")["notes"]], ["以后请用英文回答"])
        for query in ["也许改用 Docker", "这次使用 Docker", "不要记录 Docker", "password=fixture", "Maybe use Docker?"]:
            self.assertEqual(self.learn(query)["status"], "skipped")
        self.assertEqual(self.learn("Prefer ochre")["action"], "save")
        self.assertEqual(self.learn("Prefer ochre", message="again", key="palette")["status"], "unchanged")
        self.assertNotIn("action", self.learn("Prefer violet", previous="stale"))
        self.assertEqual(self.learn("Prefer violet", previous="Prefer ochre")["action"], "correct")
        self.assertNotIn("action", self.learn("Prefer ochre"))
        self.assertEqual(len(self.db.execute("SELECT * FROM events").fetchall()), 4)

    def test_controls_and_late_edits(self):
        for off, on in [("pause", "resume"), ("disable", "enable")]:
            self.context("", action=off)
            self.assertFalse(self.context("我喜欢用中文回答").get("notes"))
            self.assertNotIn("action", self.learn("Use blue"))
            self.assertNotIn("action", self.context("Prefer blue", action="learn", personal=True,
                                                    kind="preference", text="Prefer blue", quote="Prefer blue"))
            self.context("", action=on)
        self.assertEqual(self.context("", action="manage")["notes"], [])
        self.write("violet", kind="preference", scope="personal")
        self.learn("Use blue")
        notes = self.context("", action="manage")["notes"]
        self.assertEqual([n["personal"] for n in notes], [False, True])
        self.assertEqual(len(self.context("color")["notes"]), 1)
        self.write("red", "correct")
        with self.assertRaises(ValueError):
            route(self.db, dict(self.topic, action="forget", expected=notes[0]["revision"]))

    def test_promote(self):
        self.write("Prefer blue", kind="preference")
        self.write("Use short titles", key="policy", kind="decision")
        self.write("Project only", key="machine", target_host="A")
        notes = route(self.db, dict(scope=self.topic["scope"], action="manage"))["notes"]
        eligible = {n["versions"][0]["key"]: n["revision"] for n in notes if n.get("promotable")}
        self.assertEqual(set(eligible), {"policy", "color"})
        with self.db:
            route(self.db, dict(self.topic, key="policy", action="promote", expected=eligible["policy"]))
        policy = store.inspect(self.db, dict(scope="personal", key="policy"))[0]["versions"][0]
        self.assertEqual((policy["kind"], policy["text"]), ("decision", "Use short titles"))
        move = dict(self.topic, action="promote", expected=eligible["color"])
        with self.db:
            route(self.db, move)
        self.assertEqual(store.inspect(self.db, self.topic)[0]["state"], "forgotten")
        self.assertEqual(self.context("hello", scope="repo:" + "a"*64)["notes"][0]["text"], "Prefer blue")
        self.write("Prefer green", "restore", kind="preference")
        move["expected"] = store.inspect(self.db, self.topic)[0]["revision"]
        with self.assertRaises(ValueError), self.db:
            route(self.db, move)
        self.assertEqual(self.context("hello")["notes"][0]["text"], "Prefer green")
        self.assertEqual(store.inspect(self.db, dict(scope="personal", key="color"))[0]["versions"][0]["text"], "Prefer blue")

    def test_personal_policy(self):
        for bad in [dict(kind="decision"), dict(target_host="A"), dict(depends_on=["repo-note"])]:
            req = dict(action="learn", personal=True, kind="preference", text="concise", quote="keep it short")
            self.assertEqual(self.context("keep it short", **(req | bad))["status"], "skipped")
        self.write("Use English", scope="personal", kind="preference")
        self.write("Use Danish", kind="preference", target_host="elsewhere")
        self.assertEqual(self.context("hello")["notes"][0]["text"], "Use English")
        self.assertEqual(self.context("hello elsewhere")["notes"][0]["text"], "Use Danish")

    def test_inference_sync_and_suppression(self):
        self.pair()
        key = "shell-preference"
        pref = dict(scope="personal", key=key)
        scopes = ["repo:" + c * 64 for c in "abcdef"]
        for scope in scopes[:2]:
            self.write(key + "=zsh", key=key, kind="preference", scope=scope)
        for scope, extra in [(scopes[3], {"target_host": "A"}), ("local:" + "a"*64, {})]:
            self.write(key + "=zsh", key=key, kind="preference", scope=scope, **extra)
        self.write(key + "=zsh; unrelated detail", key=key, kind="preference", scope=scopes[4])
        self.assertEqual(self.context("hello")["notes"], [])
        self.write(key + "=zsh", key=key, kind="preference", scope=scopes[2])
        self.transfer()
        inferred = store.inspect(self.db, pref)[0]
        self.assertEqual(inferred, store.inspect(self.nodes["B"][0], pref)[0])
        self.assertEqual(inferred["versions"][0]["projects"], 3)
        self.assertEqual(self.context("hello")["notes"][0]["scope"], "derived")
        self.assertEqual(self.context("hello", scope=scopes[0])["notes"][0]["scope"], "project")
        self.write("", "forget", key=key, scope=scopes[2])
        self.assertFalse(store.inspect(self.db, pref))
        with self.assertRaises(ValueError):
            route(self.db, dict(pref, action="forget", expected=inferred["revision"]))
        self.write(key + "=zsh", "restore", key=key, kind="preference", scope=scopes[2])
        self.write("", "forget", **pref)
        self.transfer()
        for db, *_ in self.nodes.values():
            store.rebuild(db)
            self.assertEqual(store.inspect(db, pref)[0]["state"], "forgotten")
            self.assertFalse(route(db, dict(self.topic, action="context", query="hello"))["notes"])
        self.write(key + "=bash", "restore", kind="preference", **pref)
        self.assertEqual(self.context("hello")["notes"][0]["scope"], "personal")

    def test_competing_defaults_and_pin(self):
        key = "response-detail"
        for c in "abcdef":
            value = "concise" if c < "d" else "detailed"
            self.write(f"{key}={value}", scope="repo:" + c*64, kind="preference", key=key)
        self.assertFalse(store.inspect(self.db, {"scope": "personal"}))
        self.write("", "forget", key=key, scope="repo:" + "d"*64)
        self.write("Prefer short replies", "correct", scope="personal", key=key)
        note = self.context("hello", scope="repo:" + "d"*64)["notes"][0]
        self.assertEqual((note["scope"], note["text"]), ("personal", "Prefer short replies"))

    def test_evidence_and_tombstone(self):
        req = dict(self.topic, action="learn", session="a", message="u", learn=True, query="Importer dropped first row",
                   kind="experience", text="Check header flag", quote="Importer", verification="Fixtures passed")
        for change in [{}, {"quote": "wrong", "check_id": "read:1"}, {"check_id": "read:1", "text": "token=xx"}]:
            with self.assertRaises(ValueError):
                route(self.db, dict(req, **change))
        self.pair()
        with self.db:
            route(self.db, dict(req, check_id="read:1"))
        self.assertEqual(store.inspect(self.db, self.topic)[0]["versions"][0]["check_id"], "read:1")
        self.transfer()
        peer = store.inspect(self.nodes["B"][0], self.topic)[0]["versions"][0]
        self.assertTrue(peer["automatic"])
        self.assertNotIn("session", peer)
        self.assertNotIn("Importer", str(peer))
        self.write("", "forget")
        self.assertNotIn("action", self.learn("Use blue"))
        self.assertNotIn("header flag", str(list(self.db.iterdump())))

    def test_offline_writers(self):
        self.pair()
        self.write("orchid")
        self.transfer()
        self.write("purple", "correct")
        self.write("green", "correct", "B")
        self.transfer("B", "A")
        self.transfer()
        self.assertEqual(store.inspect(self.db, self.topic)[0]["state"], "conflict")
        self.write("default color", scope="personal", kind="preference")
        self.assertFalse(self.context("color")["notes"])
        self.write("yellow", "correct")
        self.transfer()
        self.write("blue", "correct", "B")
        self.write("", "forget")
        self.transfer()
        self.transfer("B", "A")
        for db, _, docs in self.nodes.values():
            self.assertEqual(store.inspect(db, self.topic)[0]["state"], "forgotten")
            self.assertNotIn("orchid", str(list(db.iterdump())))
            self.assertFalse(any(b"orchid" in p.read_bytes() for p in docs.rglob("*.age")))
        self.write("white", "restore", "B")
        self.transfer("B", "A")
        self.transfer()
        self.assertEqual(store.inspect(self.db, self.topic), store.inspect(self.nodes["B"][0], self.topic))

    def test_untrusted_signer_and_missing_key(self):
        self.pair()
        outsider = self.root / "other"
        outsider.mkdir()
        keys = [replica.identity(n[1])[1].split(".")[0] for n in self.nodes.values()]
        blob = replica.encode(replica.identity(outsider, True)[0], keys, {"ack": "a" * 32})
        folder = self.docs / "OpenCode/memory/v1/ff"
        folder.mkdir(parents=True)
        (folder / (store.digest_bytes(blob) + ".age")).write_bytes(blob)
        self.assertEqual(replica.sync(*self.nodes["A"])["rejected"], 1)
        self.write("orchid")
        (self.root / "identity.agekey").unlink()
        with self.assertRaises(subprocess.CalledProcessError):
            replica.sync(*self.nodes["A"])
        self.assertEqual(self.db.execute("SELECT published FROM events").fetchone()[0], 0)

    def test_reordered_replay_and_dependencies(self):
        self.write("orchid")
        self.write("orchid plan", key="brief", depends_on=["color"])
        self.write("orchid plan revised", "correct", key="brief")
        self.write("", "forget")
        tomb = json.loads(self.db.execute("SELECT data FROM events ORDER BY rowid DESC LIMIT 1").fetchone()[0])
        self.assertNotIn("orchid", str(list(self.db.iterdump())))
        self.write("lily", "restore")
        self.assertEqual(store.inspect(self.db, dict(self.topic, key="brief"))[0]["state"], "withdrawn")
        self.assertEqual(tomb["action"], "forget")

    def test_late_parents(self):
        self.write("orchid")
        self.write("orchid plan", key="brief", depends_on=["color"])
        self.write("orchid summary", key="summary", depends_on=["brief"])
        events = [json.loads(r[0]) for r in self.db.execute("SELECT data FROM events ORDER BY rowid")]
        self.write("", "forget")
        events.append(json.loads(self.db.execute("SELECT data FROM events ORDER BY rowid DESC LIMIT 1").fetchone()[0]))
        for order in itertools.permutations(events):
            db = store.connect(":memory:")
            for event in order + (events[0],):
                store.apply(db, event, False)
                store.rebuild(db)
            self.assertNotIn("orchid", str(list(db.iterdump())))
            db.close()

    def test_anchor_and_expiry(self):
        path = self.root / "schema"
        path.write_text("header\nschema v1")
        self.write("schema v1", kind="fact", directory=self.root, anchor="schema:2")
        self.write("schema summary", key="summary", depends_on=["color"])
        self.assertEqual(len(self.context("schema", directory=self.root)["notes"]), 2)
        path.write_text("header\nschema v2")
        self.assertFalse(self.context("schema", directory=self.root)["notes"])
        self.write("migration", key="next", kind="handoff")
        self.assertFalse(self.context("migration")["notes"])
        self.assertTrue(self.context("继续")["notes"])
        with patch("time.time", return_value=time.time() + 8 * 86400):
            self.assertFalse(self.context("继续")["notes"])

    def test_precision(self):
        self.write("backup uses SSH")
        for q in ("backup port", "backup version", "current backup"):
            self.assertFalse(self.context(q)["notes"])
        self.write("Monitor runs at 144 Hz", key="monitor")
        self.assertTrue(self.context("monitor refresh rate")["notes"])
        self.assertFalse(self.context("desktop monitor refresh rate")["notes"])
        self.write("Release titles use NOVA:", key="titles")
        for i in range(4):
            self.write("Preference " + str(i), key=f"style-{i}", kind="preference")
        notes = self.context("release titles")["notes"]
        self.assertEqual(notes[0]["key"], "titles")
        self.assertLessEqual(len(notes), 3)

    @unittest.skipUnless(os.getenv("MEMORY_MODEL"), "requires pinned MiniLM")
    def test_semantic_and_revocation(self):
        self.write("Backup retention is thirty days")
        encoder = retrieval.Encoder(self.root / "state")
        self.assertTrue(encoder.ready.wait(15))
        req = dict(self.topic, query="备份保留多久", action="context")
        self.assertFalse(route(self.db, req)["notes"])
        self.assertTrue(route(self.db, req, encoder)["notes"])
        text = "Backup retention is thirty days for this project"
        related = route(self.db, dict(req, action="learn", key="retention", query=text, text=text, quote=text,
                                      kind="decision", session="two", message="b", learn=True), encoder)
        self.assertEqual(related["status"], "related")
        self.assertEqual(len(store.inspect(self.db, {"scope": self.topic["scope"]})), 1)
        self.write("", "forget")
        self.assertFalse(route(self.db, req, encoder)["notes"])


if __name__ == "__main__":
    unittest.main()
