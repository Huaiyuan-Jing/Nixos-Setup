"""Exercise route, offline and transfer decisions without using the network."""

import json
from pathlib import Path
import sys
import tempfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "modules/zsh"))
import peer_cache as cache


lan = {"CurAddr": "192.168.1.42:41641", "Relay": "ord"}
interfaces = [{"ifname": "wlan0", "addr_info": [{"local": "192.168.1.10", "prefixlen": 24}]}]
with patch.object(cache, "command", return_value=json.dumps(interfaces)):
    assert cache.route(lan) == "lan"
    assert cache.route(dict(lan, PeerRelay="other")) == "relay"
    assert cache.route({"CurAddr": ""}) == "relay"
    assert cache.route({"CurAddr": "192.168.2.42:41641"}) == "direct"

with patch.object(Path, "read_text", return_value="framework-1:" + "a" * 43 + "="), \
        patch.object(cache, "command", return_value='{"BackendState":"Running","Peer":null}') as cmd:
    assert not cache.select("framework", "100.64.0.1", "5000")
    assert cmd.call_count == 1 and cmd.call_args.args[0] == "tailscale"

fast = dict(at=1, peer=0.1, official=0.2)
slow = dict(at=2, peer=0.5, official=0.2)
assert cache.priority("lan", [fast, fast, slow]) < 30
assert cache.priority("lan", [fast, slow, slow]) > 40
assert cache.priority("relay", [fast]) > 40
assert cache.priority("direct", []) > 40
with tempfile.TemporaryDirectory() as tmp:
    log = Path(tmp) / "samples"
    log.write_text(json.dumps([fast, slow]))
    assert cache.samples(log, 1 + 8 * cache.INTERVAL) == [slow]
    log.write_text("invalid")
    assert cache.samples(log, 1) == []
print("PASS: direct, relayed, offline, slow and stale peer cache decisions")
