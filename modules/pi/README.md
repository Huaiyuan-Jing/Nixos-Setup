# Pi

Pi is installed next to [OpenCode](../opencode/README.md) for a trial. OpenCode
stays the default and is unchanged. `pi.nix` installs Pi, the two instruction
files, the skills OpenCode also uses, and one extension for the plan models.
Pi owns `auth.json`, `settings.json` and its sessions in `~/.pi/agent`.

## Login

Run `pi`, enter `/login`, choose **Sign in with an API key** and pick
**OpenCode Go**, **OpenDesign GO Plus** or **Command Code**. Then run `/reload`
so the extension can list the new models. Log in separately on each host.
OpenCode logins are not shared.

OpenDesign also needs `vela login` and the workspace ID in
`~/.config/opencode/opendesign-workspace`, the same file OpenCode reads.
Without the file, the provider is not registered.

## Model discovery

OpenCode Go is built into Pi. `plans.ts` lists the other two plans:

- **OpenDesign:** takes the chat models from the service itself and keeps those
  Vela confirms as covered by Plus with `coding_plan` funding. New models need
  no entry in any other catalog. Preflight is advisory, not a spending cap.
- **Command Code:** lists every model the plan's endpoint offers. Pi's own
  catalog supplies output limits, image support and reasoning when it knows the
  model. Otherwise the model is listed as text-only, without reasoning.

Lists are kept in `~/.cache/pi-plans` for 6 hours, or 24 when the service is
unreachable. Coverage is not rechecked in between, so delete that directory and
run `/reload` after a plan change. A long session keeps the list it started with
until `/reload`. `pi update --models` does not refresh these lists.

The extension fetches while it loads, as Pi documents for asynchronous
extensions, because `refreshModels` has no network at startup. A start without
a fresh list waits for the services, for at most about 12 seconds. When updating
Pi, check that `pi --list-models` still shows all three plans.

Run `./scripts/check.sh pi` from the repository root for the discovery tests.
