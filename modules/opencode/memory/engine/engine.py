"""Local, socket-activated memory. One transaction per request."""

import argparse
import json
import os
import socket
import socketserver
import sqlite3
import sys
from pathlib import Path

import learning
import retrieval
import store

HOST = socket.gethostname()
ROOT = Path(os.getenv("XDG_STATE_HOME", Path.home() / ".local/state")) / "opencode-memory"
SOCKET = Path(os.environ["XDG_RUNTIME_DIR"]) / "opencode-memory/engine.sock"
DATABASE = ROOT / "memory.sqlite"


def route(db, req, encoder=None):
    action, scope = req["action"], req.get("scope", "personal")
    if action == "status":
        pending = db.execute("""SELECT count(*) FROM events WHERE local AND NOT acknowledged
            AND (scope='personal' OR scope LIKE 'repo:%')""").fetchone()[0]
        return dict(host=HOST, paired=(ROOT / "peer").exists(), unconfirmed=pending,
                    embedding=encoder.state if encoder else "lexical",
                    states=dict(db.execute("SELECT state,count(*) FROM current GROUP BY state")))
    # Project setting is device-local. Session pauses also block model tool reads.
    session = req.get("session", "")
    if action in ("enable", "disable", "pause", "resume"):
        target = scope if action in ("enable", "disable") else session
        if not target:
            raise ValueError("Missing session")
        sql = "INSERT OR IGNORE INTO paused VALUES(?)" if action in ("disable", "pause") else "DELETE FROM paused WHERE session=?"
        db.execute(sql, (target,))
        return {"local": True}
    if session and db.execute("SELECT 1 FROM paused WHERE session=?", (session,)).fetchone():
        return {"paused": True}
    enabled = not db.execute("SELECT 1 FROM paused WHERE session=?", (scope,)).fetchone()
    if action == "manage":
        notes = []
        for area in (scope, "personal"):
            for row in store.inspect(db, dict(req, scope=area, all=True)):
                if row["versions"]:
                    notes.append(dict(row, personal=area == "personal"))
        return {"enabled": enabled, "notes": notes}
    if action in ("context", "learn"):
        if not enabled:
            return {"notes": [], "status": "disabled"}
        result = learning.learn(db, HOST, req, encoder) if req.get("learn") else None
        if action == "learn":
            return result or {"status": "skipped"}
        return {"notes": retrieval.recall(db, dict(req, host=HOST), encoder)}
    if action == "search":
        return retrieval.recall(db, req, encoder)
    if action in ("show", "list"):
        return store.inspect(db, req)
    if action in ("save", "correct", "forget", "restore"):
        return store.change(db, HOST, req)
    raise ValueError("Unknown memory action")


class Handler(socketserver.StreamRequestHandler):
    timeout = 2

    def handle(self):
        try:
            req = json.loads(self.rfile.readline(16385))
            with self.server.db as db:
                before = db.total_changes
                db.execute("BEGIN IMMEDIATE")
                response = {"result": route(db, req, self.server.encoder)}
            if db.total_changes != before:
                self.server.encoder.refresh.set()
        except (sqlite3.Error, ValueError, KeyError, TypeError, AttributeError) as exc:
            response = {"error": str(exc) if type(exc) is ValueError else "Invalid memory request"}
        try:
            self.wfile.write(json.dumps(response, ensure_ascii=False).encode() + b"\n")
        except BrokenPipeError:
            pass


def call(req):
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(10)
        client.connect(str(SOCKET))
        client.sendall(json.dumps(req, ensure_ascii=False).encode() + b"\n")
        response = json.loads(client.makefile().readline())
        if "error" in response:
            raise SystemExit(response["error"])
        return response["result"]


def main():
    os.umask(0o077)
    ROOT.mkdir(parents=True, exist_ok=True, mode=0o700)
    if sys.argv[1:] == ["serve"]:
        with socketserver.UnixStreamServer(str(SOCKET), Handler, bind_and_activate=False) as server:
            server.socket.close()
            server.socket = socket.socket(fileno=3)
            server.db = store.connect(DATABASE)
            server.encoder = retrieval.Encoder(DATABASE)
            server.serve_forever()
    parser = argparse.ArgumentParser(description="Manage local OpenCode memory")
    parser.add_argument("action", choices="status list show search save correct forget restore identity pair sync rebuild".split())
    parser.add_argument("key", nargs="?")
    parser.add_argument("text", nargs="*")
    parser.add_argument("--scope", default="personal")
    parser.add_argument("--kind", default="decision")
    parser.add_argument("--anchor")
    parser.add_argument("--target-host")
    parser.add_argument("--depends-on", action="append", default=[])
    args = parser.parse_args()
    if args.action in ("identity", "pair", "sync", "rebuild"):
        import replica

        if args.action == "identity":
            print(replica.identity(ROOT, create=True)[1])
        elif args.action == "pair":
            replica.pair(ROOT, args.key or "")
        else:
            with store.connect(DATABASE) as db:
                if args.action == "rebuild":
                    db.execute("BEGIN IMMEDIATE")
                    store.rebuild(db)
                else:
                    db.execute("DELETE FROM search WHERE item IN (SELECT item FROM current WHERE expires BETWEEN 1 AND unixepoch())")
                    db.commit()
                    result = replica.sync(db, ROOT, Path.home() / "Documents")
                    if result.get("received") or result.get("rejected") or sys.stdout.isatty():
                        print(json.dumps(result))
        return
    if args.action not in ("status", "list") and not args.key:
        parser.error("supply a key or query")
    req = dict(vars(args), directory=os.getcwd(), text=" ".join(args.text))
    if args.action == "search":
        req["query"] = " ".join([args.key, *args.text])
    if args.action in ("correct", "forget", "restore"):
        rows = call(dict(req, action="show"))
        if not rows:
            parser.error("unknown key")
        req["expected"] = rows[0]["revision"]
    print(json.dumps(call(req), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
