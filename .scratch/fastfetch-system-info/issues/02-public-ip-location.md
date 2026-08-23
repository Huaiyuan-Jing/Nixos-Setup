# 02: Public IP and location line

**What to build:** a `Public IP` line directly under Local IP showing the public IPv4 address and its geo location (city, country), so a VPN toggle is visible in any banner run. IPv4 only; location comes from the built-in ip-api.com response. The line must degrade gracefully (omitted, no error text) when the network is unreachable, and must not block the banner on a slow response.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

- [ ] Banner shows `Public IP ~> <v4> (<city>, <country>)` under the Local IP line when online.
- [ ] The address matches the exit IP seen by an external service (VPN exit when VPN is up, otherwise the home connection).
- [ ] No IPv6 address is shown.
- [ ] When the network is unreachable, the banner still renders and the Public IP line is omitted or shows no error text.
- [ ] The line renders identically on desktop and ThinkPad.
