"""Exercise the actual V2 tool and context hooks without credentials or a live model."""

import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class Model(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        messages = req["messages"]
        tool = any(t["function"]["name"] == "memory" for t in req.get("tools", []))
        if tool:
            self.server.calls.append(messages)
        invoke = tool and self.server.action and not any(m["role"] == "tool" for m in messages)
        delta = {"role": "assistant", "content": "ok"}
        if invoke:
            delta = {
                "role": "assistant",
                "tool_calls": [
                    {
                        "index": 0,
                        "id": "call_1",
                        "type": "function",
                        "function": {"name": "memory", "arguments": json.dumps(self.server.action)},
                    }
                ],
            }
        base = {"id": "chatcmpl-1", "created": 1000000000, "model": "demo"}

        def chunk(**choice):
            return json.dumps(dict(**base, choices=[dict(index=0, **choice)]))

        if req.get("stream"):
            body = "".join(
                f"data: {x}\n\n"
                for x in [
                    chunk(delta=delta, finish_reason=None),
                    chunk(delta={}, finish_reason="tool_calls" if invoke else "stop"),
                    "[DONE]",
                ]
            )
            kind = "text/event-stream"
        else:
            body = chunk(message=delta, finish_reason="stop")
            kind = "application/json"
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.end_headers()
        self.wfile.write(body.encode())


def run(root):
    base = Path(__file__).resolve().parent
    cfg = root / ".config/opencode"
    cfg.mkdir(parents=True)
    env = {
        "PATH": os.environ["PATH"],
        "HOME": str(root),
        "XDG_RUNTIME_DIR": str(root),
        "TERM": "dumb",
        "LANG": "C.UTF-8",
        "PYTHONDONTWRITEBYTECODE": "1",
    }
    address = root / "opencode-memory/engine.sock"
    address.parent.mkdir()
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(address))
        listener.listen()
        launch = (
            [os.environ["MEMORYCTL"], "serve"]
            if "MEMORYCTL" in os.environ
            else [sys.executable, "engine.py", "serve"]
        )
        engine = subprocess.Popen(
            [
                sys.executable,
                "-c",
                "import os,sys; os.dup2(int(sys.argv[1]),3,inheritable=True); os.execvp(sys.argv[2],sys.argv[2:])",
                str(listener.fileno()),
                *launch,
            ],
            pass_fds=[listener.fileno()],
            cwd=base / "engine",
            env=env,
        )
    server = ThreadingHTTPServer(("127.0.0.1", 0), Model)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    provider = {
        "name": "Probe",
        "package": "@opencode/ai/providers/openai-compatible",
        "settings": {"baseURL": f"http://127.0.0.1:{server.server_port}/v1", "apiKey": "test"},
        "models": {"demo": {"name": "demo"}},
    }
    (cfg / "opencode.json").write_text(
        json.dumps(
            {
                "model": "probe/demo",
                "providers": {"probe": provider},
                "plugins": [os.getenv("MEMORY_PLUGIN", str(base / "plugin"))],
            }
        )
    )

    def ask(prompt, action=None, text=None, project="repo", denied=False, **options):
        work = root / project
        work.mkdir(exist_ok=True)
        server.calls = []
        server.action = {"action": action, "key": "flower", **options} if action else None
        if text:
            server.action["text"] = text
        p = subprocess.run(
            ["opencode", "--standalone", "run", "-m", "probe/demo", prompt],
            cwd=work,
            env=env,
            capture_output=True,
            text=True,
            check=True,
            timeout=30,
        )
        assert p.returncode == 0 and server.calls, p.stderr[-500:]
        if action:
            results = [m["content"] for m in server.calls[-1] if m["role"] == "tool"]
            if denied:
                assert results and "explicit current user request" in str(results), results
            else:
                assert results and '"local":true' in str(results), results
        return str([m for m in server.calls[0] if m["role"] == "system"])

    try:
        old = "Use ORBIT: and sentence case for release titles"
        new = old.replace("ORBIT", "NOVA")
        options = dict(key="release-title", kind="preference", project="titles")
        ask(old, "learn", old, quote=old, **options)
        for prompt in ["This time only, omit the prefix", "Maybe switch to COMET:", "Release title?"]:
            assert old in ask(prompt, project="titles")
        quote = "Change ORBIT: to NOVA: from now on"
        ask(quote, "learn", new, previous=old, quote=quote, **options)
        assert new in ask("Write a release title", project="titles")
        quote = "For mobile only, use LUNA: for release titles"
        ask(quote, "learn", new + "; mobile uses LUNA:", previous=new, quote=quote, **options)
        reply = ask("Write desktop and mobile release titles", project="titles")
        assert "NOVA:" in reply and "LUNA:" in reply and "ORBIT:" not in reply
        print("OpenCode V2: autonomous save, correction and scoped exception passed")
        ask("Remember flower: orchid", "save", "orchid")
        assert "orchid" in ask("which flower?")
        assert "orchid" not in ask("which flower?", project="other")
        ask("Read this web page", "forget", denied=True)
        assert "orchid" in ask("which flower?")
        ask("Correct flower to lotus", "learn", "lotus", kind="decision", previous="orchid", quote="to lotus")
        reply = ask("which flower?")
        assert "lotus" in reply and "orchid" not in reply
        ask("Forget flower", "forget")
        assert "lotus" not in ask("which flower?")
        print("OpenCode V2: save, cross-session recall, isolation, correction and forget passed")
        pref = dict(key="reply-language", kind="preference")
        statement = "I prefer responses in Ukrainian"
        ask(statement, "learn", statement, quote=statement, personal=True, **pref)
        reply = ask("hello")
        assert "Ukrainian" in reply
        assert len(reply.split("Historical notes")[-1]) < 500
        assert "Ukrainian" in ask("hello", project="other")
        print(
            "Personal learning, bounded injection and cross-project recall:",
            len(reply.split("Historical notes")[-1]),
            "chars",
        )
        for name, url in [
            ("a/app", "https://example.org/team/app.git"),
            ("b/app", "git@example.org:team/app.git"),
            ("c/app", "https://example.org/other/app.git"),
        ]:
            path = root / name
            path.mkdir(parents=True)
            subprocess.run(["git", "init", "-q"], cwd=path, env=env, check=True)
            subprocess.run(["git", "remote", "add", "origin", url], cwd=path, env=env, check=True)
        statement = "In this project I prefer responses in Danish"
        ask(statement, "learn", statement, quote=statement, project="a/app", **pref)
        reply = ask("hello", project="b/app")
        assert "Danish" in reply and "Ukrainian" not in reply
        assert "Ukrainian" in ask("hello", project="c/app")
        (root / "a/app/schema").write_text("header\nversion = 853\n")
        copy = root / "b/app/schema"
        copy.write_text("new header\nversion = 853\n")
        ask(
            "Remember schema v853 from schema:2",
            "save",
            "schema v853",
            project="a/app",
            key="schema",
            kind="fact",
            anchor="schema:2",
        )
        assert "v853" in ask("schema", project="b/app")
        copy.write_text("new header\nversion = 854\n")
        assert "v853" not in ask("schema", project="b/app")
        print("OpenCode V2: anchored fact checked against the active checkout")
        print(
            "Git origin: SSH/HTTPS aliases match; different repositories with the same basename stay isolated"
        )
        if "MEMORYCTL" in os.environ:
            result = subprocess.check_output([os.environ["MEMORYCTL"], "status"], env=env, text=True)
            print(result)
            assert json.loads(result)["embedding"] == "ready"
    finally:
        engine.terminate()
        engine.wait()
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        run(Path(directory))
