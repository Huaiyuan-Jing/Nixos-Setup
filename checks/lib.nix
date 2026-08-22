{
  lib,
  pkgs,
}: {
  runCheck = name: ok: pkgs.runCommand "check-${name}" {inherit ok;} "touch $out";
  mkHostCheck = name: assertHost: hosts:
    pkgs.runCommand "check-${name}" {
      ok = builtins.foldl'
        (acc: host: acc && lib.assertMsg (assertHost host host.config.networking.hostName) "${host.config.networking.hostName} ${name} check failed")
        true
        hosts;
    } "touch $out";
}
