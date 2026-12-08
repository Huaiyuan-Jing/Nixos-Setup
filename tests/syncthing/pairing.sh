#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/../.."
scratch=$(mktemp -d)
trap 'rm -r -- "$scratch"' EXIT
mkdir -p "$scratch/modules/"{mesh,syncthing}
cp modules/mesh/mesh.nix "$scratch/modules/mesh/"
cp modules/syncthing/{pairing,ignores}.nix "$scratch/modules/syncthing/"
export FIXTURE="$scratch"
export TEST_NIXPKGS
TEST_NIXPKGS=$(nix eval --no-write-lock-file --raw .#nixosConfigurations.desktop.pkgs.path)

evaluate() {
  nix eval --impure --json --expr "let
    fixture = builtins.toPath (builtins.getEnv \"FIXTURE\");
    lib = import (builtins.toPath (builtins.getEnv \"TEST_NIXPKGS\" + \"/lib\"));
    pairing = host: import (fixture + \"/modules/syncthing/pairing.nix\") {
      inherit lib;
      config.networking.hostName = host;
      pkgs = {
        coreutils = \"/test\";
        writeText = name: text: \"/seed/\${name}-\${builtins.hashString \"sha256\" text}\";
      };
    };
    settings = host: (pairing host).config.services.syncthing.settings;
  in $1"
}

export SOURCE_MESH="$PWD/modules/mesh/mesh.json"
python3 - <<'PY'
import json, os
from pathlib import Path

mesh = json.loads(Path(os.environ["SOURCE_MESH"]).read_text())
mesh["externalDevices"]["newPeer"] = {"syncthingId": "NEW-EXTERNAL-ID"}
(Path(os.environ["FIXTURE"]) / "modules/mesh/mesh.json").write_text(json.dumps(mesh))
PY

evaluate '
  assert (settings "desktop").folders.Code.devices == ["framework" "truenas"];
  assert (settings "framework").folders.Code.devices == ["desktop" "truenas"];
  assert (settings "desktop").folders.Documents.devices == ["framework" "newPeer" "phone" "truenas"];
  assert (settings "desktop").folders.CalibreLib.devices == ["framework" "newPeer" "phone" "truenas"];
  let
    desktop = pairing "desktop";
    seed = desktop.config.system.activationScripts.syncthing-ignores.text;
    folders = desktop.config.services.syncthing.settings.folders;
    seeded = name: folder: lib.hasInfix
      ("/seed/stignore-" + name + "-" + builtins.hashString "sha256"
        (lib.concatStringsSep "\n" folder.ignorePatterns + "\n")) seed
      && lib.hasInfix (folder.path + "/.stignore") seed;
  in assert lib.all (x: x) (lib.mapAttrsToList seeded folders); true
' >/dev/null
echo 'PASS: folder scope and first-scan seeds match the configured folders'

python3 - <<'PY'
import json, os
from pathlib import Path

path = Path(os.environ["FIXTURE"]) / "modules/mesh/mesh.json"
mesh = json.loads(path.read_text())
mesh["externalDevices"]["framework"] = {"syncthingId": "COLLIDING-EXTERNAL-ID"}
path.write_text(json.dumps(mesh))
PY

if evaluate '(settings "desktop").devices.framework.id' >"$scratch/result" 2>&1; then
  echo "FAIL: external device replaced a Host identity: $(cat "$scratch/result")" >&2
  exit 1
fi
grep -F 'Host and external device names overlap: framework' "$scratch/result"
echo 'PASS: colliding peer identity is rejected'
