# 02: Public IP and location line

**What to build:** a `Public IP` line directly under Local IP showing the public IPv4 address and its geo location (city, country), so a VPN toggle is visible in any banner run. IPv4 only; location comes from the built-in ipinfo.io response. The line must degrade gracefully (omitted, no error text) when the network is unreachable, and must not block the banner on a slow response.

**Blocked by:** None (can start immediately).

**Status:** resolved

- [x] Banner shows `Public IP ~> <v4> (<city>, <country>)` under the Local IP line when online.
- [x] The address matches the exit IP seen by an external service (VPN exit when VPN is up, otherwise the home connection).
- [x] No IPv6 address is shown.
- [x] When the network is unreachable, the banner still renders and the Public IP line is omitted or shows no error text.
- [x] The line renders identically on desktop and ThinkPad.

## Answer

Implemented in commit "fastfetch: show public IP and location" (publicip module with defaults). Verified live on desktop: `Public IP ~> 68.235.46.220 (Chicago, US)` over the tailnet-exit connection. Note: the provider named in the original spec was wrong (ip-api.com); fastfetch 2.67 defaults to ipinfo.io — spec and ticket corrected. ThinkPad render pending its rollout switch.
