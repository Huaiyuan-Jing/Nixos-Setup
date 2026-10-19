---
status: accepted
---

# Security threat model: network attackers and secret leakage only

The 2026 hardening pass defends against two attacker classes: network attackers (anything reachable from the LAN or the tailnet probing or abusing open services) and secret leakage (credentials and private keys ending up where they don't belong — public git history, plaintext files, unencrypted sync). Physical theft and malicious local code are out of scope, and so is the OS hardening that only those classes justify.

This is why several hardening opportunities found in the audit were deliberately declined: removing `hyjing` from nix trusted-users (a malicious-local-code defense that would also complicate store operations), kernel lockdown (outside the malicious-local-code scope), userns restrictions, and a broad sysctl/sandbox sweep beyond the network-facing baseline (kptr_restrict, dmesg_restrict, SYN cookies, redirect/source-route hardening, strict reverse-path filtering on physical interfaces, unprivileged BPF disabled). The original kernel-signing rationale referred to ADR 0001's local builds; [ADR 0017](0017-cached-cachyos-kernel.md) replaces those with cached kernels while retaining signed boot generations and CPU mitigations.

Considered options: full OS hardening (breaks the kernel build workflow for marginal gains against threats nobody is modeling); hardening nothing (leaves the two real, demonstrated exposures open). The chosen scope fixes every demonstrated exposure — public credential history, an unauthenticated Ollama on all interfaces, a firewall bypass for the whole tailnet, a LAN-reachable unauthenticated Syncthing GUI — without touching the parts of the system the threat model doesn't defend.

Consequences: the tailnet remains a semi-trusted surface (services bound to the tailnet IP assume Tailscale's authentication), and the deferred local-privilege items are listed in the spec's out-of-scope so they can be revisited if the threat model grows.
