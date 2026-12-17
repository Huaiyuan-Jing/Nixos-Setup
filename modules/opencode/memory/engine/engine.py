"""One JSON line per Unix connection; systemd owns the listening socket."""

import json
import os
import socket
import socketserver
import sqlite3
import sys
from pathlib import Path

import browser
import learning
import retrieval
import store

ROOT = Path(os.getenv("XDG_STATE_HOME", Path.home() / ".local/state")) / "opencode-memory"
SOCKET = Path(os.environ["XDG_RUNTIME_DIR"]) / "opencode-memory/engine.sock"
HOST = socket.gethostname()


def route(db, req, encoder=None):
    action = req["action"]
    session = req.get("session", "")
    if action == "status":
        pending = db.execute("""SELECT count(*) FROM events WHERE local=1 AND acknowledged=0
                              AND (scope='personal' OR scope LIKE 'repo:%')""").fetchone()[0]
        dream = db.execute("SELECT at FROM maintenance WHERE name='dream'").fetchone()
        return {
            "host": HOST,
            "paired": (ROOT / "peer").exists(),
            "unconfirmed": pending,
            "embedding": encoder.state if encoder else "lexical",
            "candidates": db.execute("SELECT count(*) FROM candidates").fetchone()[0],
            "lastDream": dream[0] if dream else None,
            "states": dict(db.execute("SELECT state,count(*) FROM current GROUP BY state")),
        }
    if action in ("pause", "resume") and session:
        db.execute(
            "INSERT OR IGNORE INTO paused VALUES(?)"
            if action == "pause"
            else "DELETE FROM paused WHERE session=?",
            (session,),
        )
        return {"paused": action == "pause"}
    paused = bool(session and db.execute("SELECT 1 FROM paused WHERE session=?", (session,)).fetchone())
    if action == "dashboard":
        return browser.dashboard(db, req["scope"], route(db, {"action": "status"}, encoder), paused)
    if paused:
        return {"paused": True}
    if action == "propose":
        return learning.propose(db, req)
    if action == "browse":
        return browser.browse(db, req)
    if action == "detail":
        return browser.detail(db, req)
    if action in ("approve", "dismiss") or (req.get("ticket") and action in ("correct", "forget")):
        return browser.review(db, HOST, req)
    if action in ("save", "correct", "restore", "forget"):
        return store.change(db, HOST, req)
    if action == "show" and not req.get("key"):
        raise ValueError("Specify the key to inspect")
    if action in ("list", "show"):
        return store.inspect(db, req)
    if action == "dream":
        suggestions = learning.related(db, encoder) if encoder and encoder.state == "ready" else None
        return learning.dream(db, HOST, force=True, suggestions=suggestions)
    if action in ("recall", "search", "context"):
        activity = None
        if action != "search" and req.get("learn") and session:
            activity = learning.observe(db, HOST, req)
        if action == "context":
            return {
                "notes": retrieval.recall(db, req, encoder, explain=True),
                "activity": activity,
                "can_propose": bool(req.get("learn") and not activity and learning.eligible(req["query"])),
            }
        return retrieval.recall(db, req, encoder)
    raise ValueError("Unknown action")


class Handler(socketserver.StreamRequestHandler):
    timeout = 2

    def handle(self):
        try:
            request = json.loads(self.rfile.readline(16385))
            with self.server.db as db:
                before = db.total_changes
                if request["action"] in (
                    "save",
                    "correct",
                    "forget",
                    "restore",
                    "recall",
                    "context",
                    "dream",
                    "approve",
                    "propose",
                    "dismiss",
                    "pause",
                    "resume",
                ):
                    db.execute("BEGIN IMMEDIATE")
                elif request["action"] in ("browse", "detail", "dashboard"):
                    db.execute("BEGIN")
                result = route(db, request, self.server.encoder)
            if db.total_changes != before:
                if request["action"] == "approve":
                    self.server.encoder.prime_approval(db, request)
                self.server.encoder.refresh.set()
            response = {"result": result}
        except sqlite3.Error:
            response = {"error": "Memory database unavailable"}
        except (ValueError, KeyError, TypeError) as exc:
            response = {"error": str(exc) if type(exc) is ValueError else "Invalid request"}
        try:
            self.wfile.write(json.dumps(response, ensure_ascii=False).encode() + b"\n")
        except BrokenPipeError:
            pass


def serve():
    ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)
    with socketserver.UnixStreamServer(str(SOCKET), Handler, bind_and_activate=False) as server:
        server.socket.close()
        server.socket = socket.socket(fileno=3)
        server.db = store.connect(ROOT / "memory.sqlite")
        server.encoder = retrieval.Encoder(ROOT / "memory.sqlite")
        server.serve_forever()


def call(req):
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(10)
        client.connect(str(SOCKET))
        client.sendall(json.dumps(req).encode() + b"\n")
        response = json.loads(client.makefile().readline())
        if "error" in response:
            raise SystemExit(response["error"])
        return response["result"]


def cli():
    import argparse

    parser = argparse.ArgumentParser(description="Manage local OpenCode memory")
    parser.add_argument(
        "action",
        choices=[
            "status",
            "list",
            "show",
            "search",
            "save",
            "correct",
            "forget",
            "restore",
            "identity",
            "pair",
            "sync",
            "maintain",
            "rebuild",
            "dream",
        ],
    )
    parser.add_argument("key", nargs="?")
    parser.add_argument("text", nargs="*")
    parser.add_argument("--scope", default="personal", help="personal or project scope from /memory status")
    parser.add_argument("--kind", choices=["preference", "decision", "fact", "handoff", "experience"])
    parser.add_argument("--target-host", help="Host the note describes, distinct from the writer")
    parser.add_argument("--anchor", help="Project-relative file:start-end to recheck before recall")
    parser.add_argument(
        "--depends-on",
        action="append",
        default=[],
        metavar="KEY",
        help="Bind a derived note to a source in this scope (repeatable)",
    )
    args = parser.parse_args()
    if args.action in ("identity", "pair", "sync", "maintain", "rebuild"):
        import replica

        ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)
        if args.action == "identity":
            print(replica.identity(ROOT, create=True)[1])
        elif args.action == "pair":
            replica.pair(ROOT, args.key or "")
        else:
            db = store.connect(ROOT / "memory.sqlite")
            if args.action == "rebuild":
                with db:
                    db.execute("BEGIN IMMEDIATE")
                    store.rebuild(db)
                return
            if args.action == "maintain":
                suggestions = None
                if (
                    learning.due(db)
                    and db.execute("SELECT count(*) FROM candidates WHERE kind='experience'").fetchone()[0]
                    >= 2
                ):
                    encoder = retrieval.Encoder(ROOT / "memory.sqlite")
                    if encoder.state != "lexical" and encoder.ready.wait(10):
                        suggestions = learning.related(db, encoder)
                with db:
                    db.execute("BEGIN IMMEDIATE")
                    learning.dream(db, HOST, suggestions=suggestions)
            result = replica.sync(db, ROOT, Path.home() / "Documents")
            if args.action == "sync" or result.get("rejected"):
                print(json.dumps(result))
        return
    req = {"action": args.action, "scope": args.scope, "key": args.key, "text": " ".join(args.text)}
    if args.kind:
        req["kind"] = args.kind
    req["depends_on"] = args.depends_on
    req["target_host"] = args.target_host
    req.update(anchor=args.anchor, directory=os.getcwd())
    if args.action not in ("status", "list", "dream") and not args.key:
        parser.error("supply a key or search query")
    if args.action == "search":
        req["query"] = " ".join([args.key, *args.text])
    if args.action in ("correct", "forget", "restore"):
        rows = call(dict(req, action="show"))
        if not rows:
            parser.error("unknown key")
        req["expected"] = rows[0]["revision"]
    print(json.dumps(call(req), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    os.umask(0o077)
    if sys.argv[1:] == ["serve"]:
        serve()
    else:
        cli()
