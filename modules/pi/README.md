# Pi

`pi.nix` installs Pi, its instruction files and skills, `vela`, `plan-usage` and
one extension that lists the plan models. Pi owns `auth.json`, `settings.json`
and its sessions in `~/.pi/agent`.

## Login

Run `pi`, enter `/login`, choose **Sign in with an API key** and pick
**OpenCode Go**, **OpenDesign GO Plus** or **Command Code**. Then run `/reload`
so the extension can list the new models. Log in separately on each host.

OpenDesign also needs `vela login` and the Go Plus workspace ID from the
[dashboard](https://open-design.ai/cloud/dashboard) in
`~/.config/opendesign/workspace`. Without that file the provider is not
registered. The first switch copies the ID from the old OpenCode path.

Pi also enables pay-per-use providers when it finds their API key in the
environment, so do not export one.

## Default model

The first switch writes `settings.json` with DeepSeek V4.1 Flash on OpenCode Go
if the file does not exist. Otherwise Pi would start on a Kimi model. To change
it later, edit `defaultProvider` and `defaultModel` there or save a choice in
`/model` with `Ctrl+S`. Name a model when dispatching from Orca.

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

## Plan usage

`plan-usage` takes no arguments and prints one JSON object with an entry per
plan. Orca's dispatch check reads it, so keep the format stable:

```json
{
  "commandcode": {
    "status": "ready",
    "readAt": 1893456000000,
    "cached": false,
    "windows": [
      { "label": "5h", "usedPercent": 25, "resetsAt": 1893470400000, "estimated": false },
      { "label": "monthly", "usedPercent": 40, "resetsAt": null, "estimated": true }
    ],
    "connection": "0123456789abcdef01234567"
  },
  "opendesign": {
    "status": "unsupported",
    "readAt": 1893456000000,
    "cached": false,
    "windows": [],
    "connection": "89abcdef0123456789abcdef",
    "workspace": "example-team"
  }
}
```

- `status` is `ready`, `login` (no login, or the service rejected it),
  `unavailable` (the read failed) or `unsupported`. OpenDesign is always
  `unsupported` once logged in: read its quotas with `vela billing`.
- `resetsAt` is in milliseconds, or null when the service gives no time.
- `connection` is a one-way digest of the login. It is null without a login and
  changes when the key does.
- `workspace` is the ID the extension sends to OpenDesign, or null when unset.

It exits with 0 whenever it prints JSON, even if a plan failed, with 1 when
`auth.json` cannot be read and with 2 when given arguments.

Run `./scripts/check.sh pi` from the repository root for the tests.
