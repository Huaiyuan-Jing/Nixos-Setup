# Security Hardening

Status: ready-for-agent

## Problem Statement

The user's two-machine NixOS setup is exposed in exactly the two ways the agreed threat model covers — network attackers and secret leakage. Live credentials (mail passwords, PGP private keys, an app password) sit in the git history of a public Codeberg repository, recoverable by anyone who has browsed it. On the network side, several services listen on all interfaces while the firewall is effectively bypassed for the entire tailnet: Ollama is unauthenticated on 0.0.0.0 with wildcard CORS, Open-WebUI binds all interfaces on both hosts, the Syncthing GUI is LAN-reachable over plaintext HTTP with weak credentials, Steam opens listener ports on both hosts including the traveling laptop, and there is no sshd, no security sysctls, and no secret-management tooling anywhere in the configuration.

## Solution

Rotate every credential exposed in public history, recreate the public repository without the dirty history, and adopt sops-nix for managed secrets plus pass for interactive ones. Tighten network exposure: remove the tailnet firewall bypass and replace it with an explicit allowlist, bind Ollama to the desktop's tailnet IP only (the ThinkPad's Open-WebUI still reaches it over the tailnet), bind Open-WebUI and the Syncthing GUI to localhost, enable pubkey-only tailnet-only sshd, close the Steam ports on both hosts, and add a sysctl hardening baseline. Re-add an aerc module whose Posteo credentials are a managed secret, and replace the exposed PGP keys with one shared identity keypair.

## User Stories

1. As a user, I want every credential exposed in the public git history rotated, so that anyone who cloned the repo before the fix no longer holds working access.
2. As a user, I want fresh PGP keys generated as one shared identity keypair for my Posteo address, so that my mail identity is singular across both hosts and the exposed keys are gone.
3. As a user, I want a revocation certificate for the new identity keypair stored somewhere safe, so that a future compromise can be remediated without a full identity rebuild.
4. As a user, I want the old PGP keys revoked and removed, so that they can no longer be used to impersonate me.
5. As a user, I want the public Codeberg repository deleted and recreated with a clean single history, so that no commit reachable publicly ever contains a secret again.
6. As a user, I want the machine-specific layout file untracked and gitignored, so that Syncthing-synced per-device files stop churning git and match the documented intent.
7. As a user, I want sops-nix set up with a per-host key, so that future secrets can live encrypted in the repository.
8. As a user, I want the aerc configuration re-added as a module with the Posteo credentials stored as a managed secret, so that my mail setup is declarative again without a plaintext credential file.
9. As a user, I want a pass store on each machine, so that interactive secrets are GPG-encrypted at rest instead of plaintext.
10. As a user, I want the Syncthing GUI password replaced with a strong one and stored in pass, so that the weak hyjing:hyjing credential stops existing.
11. As a user, I want the tailnet trusted-interface firewall bypass removed, so that being on the tailnet no longer automatically exposes every local service.
12. As a user, I want an explicit firewall allowlist (tailscale's UDP port, Syncthing ports globally, sshd and Ollama only on the tailnet interface), so that each open path is deliberate and minimal.
13. As a user, I want Ollama bound to the desktop's tailnet IP with OLLAMA_ORIGINS restricted to the two local Open-WebUI origins, so that my ThinkPad's Open-WebUI still chats with the desktop GPU while nothing else can reach Ollama.
14. As a user, I want Open-WebUI bound to 127.0.0.1 on both hosts, so that nobody can browse it from another device.
15. As a user, I want sshd enabled with pubkey-only authentication, root login disabled, and reachable only over the tailnet, so that I can remotely administer the machines and port-forward the now-localhost-only GUI without exposing sshd on public Wi-Fi.
16. As a user, I want the Steam ports closed on both hosts, so that the traveling laptop stops advertising game listeners on untrusted networks.
17. As a user, I want a sysctl hardening baseline applied (kptr_restrict, strict reverse-path filtering, SYN cookies, and similar), so that basic kernel-level network hardening is present at near-zero cost.
18. As a user, I want Syncthing syncing to keep working unchanged after the firewall changes, so that my Documents, Code, Config, and CalibreLib folders still roam between the machines.
19. As a user, I want the self-built NATIVE kernel policy untouched by this work, so that kernel builds on each host continue to work exactly as before.
20. As a user, I want flake checks asserting the security-relevant options for both hosts, so that `nix flake check --no-build` proves the declared posture on both machines.
21. As a user, I want a wizard that walks me through the human-only steps in the right order, so that password changes, key generation, and the Codeberg repo recreation are done safely.
22. As a user, I want runtime probes to run after switching, so that the real system demonstrably matches the declared configuration.
23. As a user, I want AGENTS.md updated to describe the new security posture and to fix the existing documentation drift, so that future agents work from accurate facts.
24. As a user, I want the deliberately deferred items (trusted-users removal, kernel lockdown) recorded as such, so that the boundary of this work is explicit and revisitable.

## Implementation Decisions

- Adopt sops-nix as the secret layer; each host gets its own decryption key, and the Posteo aerc credentials are the first managed secret.
- The sops key bootstrap is two-phase: deploy the scaffolding first, harvest each host's public key, then encrypt and redeploy the secrets.
- Use pass for interactive secrets, one store per machine, encrypted to the identity keypair; the Syncthing GUI password lives there, not in the repository.
- One shared PGP identity keypair for the Posteo address; the old exposed keys are revoked, not merely deleted.
- The aerc module covers the Posteo account only; Gmail's exposed app password is revoked and Gmail is not re-managed.
- Firewall: remove the tailnet trusted-interface entry and replace it with an allowlist — tailscale's UDP port open, Syncthing's transfer ports open globally (its own device authentication makes the residual risk acceptable), and sshd plus Ollama open only on the tailnet interface.
- Ollama binds to the desktop's tailnet IP; the ThinkPad's Open-WebUI keeps pointing at that address while the desktop's points at loopback; OLLAMA_ORIGINS is restricted to the two local Open-WebUI origins.
- Open-WebUI binds to 127.0.0.1 on both hosts.
- The Syncthing GUI binds to 127.0.0.1 and its firewall port is removed from the global allowlist.
- sshd is enabled with pubkey-only authentication, root login disabled, and its port open only on the tailnet interface.
- Steam's open-port options are removed on both hosts.
- A sysctl hardening baseline is added; removal of the user from nix trusted-users and kernel lockdown are explicitly deferred (lockdown would fight the self-built kernel workflow and the ADR's untouched-mitigations policy).
- The public Codeberg remote is deleted and the repository pushed anew from a single clean commit; the local clone keeps its existing history.
- Flake checks are added that assert the security-relevant options for both host configurations.
- The machine-specific layout file is untracked and added to the ignore file.
- AGENTS.md is rewritten to reflect the new posture and to fix the drift (tracked layout file, KV cache type, GPG description).

## Testing Decisions

- A good test here asserts the declared configuration at evaluation time — the external behavior is "the security-relevant options are set on both hosts" — not the implementation files that set them.
- The single code seam is flake evaluation: checks added to the flake that assert firewall ports and interface scoping, service bind addresses, sshd settings, sysctl values, and sops secret presence for both hosts.
- Verification command: `nix flake check --no-build`, the same evaluation seam the kernel policy already documents for checking both hosts without building.
- Prior art: the existing kernel verification pattern (`nix eval .#nixosConfigurations.<host>.config...`) in AGENTS.md.
- Runtime verification is a human checklist in the wizard, not code: `ss -tlnp` shows 11434 only on the tailnet IP and 22/8384 only where intended, the nft ruleset matches the allowlist, spot-checked sysctls have the expected values, the Syncthing GUI answers only on loopback, the ThinkPad's Open-WebUI reaches the desktop's Ollama over the tailnet, `sops -d` succeeds on each host, and the rendered mail accounts file contains the decrypted Posteo password while the repository holds only the encrypted blob.

## Out of Scope

- Physical-theft hardening beyond what exists: LUKS and SecureBoot already cover the boot chain; no TPM work.
- Malicious-local-code defenses: removing the user from nix trusted-users, kernel lockdown, userns restrictions, and the full OS-hardening pass are deferred.
- Kernel changes of any kind: the self-built NATIVE kernel policy and its untouched-mitigations decision stay as-is.
- Syncthing folder encryption, versioning, or changing its device/folder topology.
- Re-managing Gmail or the institutional mail accounts; only their exposed credentials get revoked.
- Scrubbing the local clone's history — only the public remote is recreated.
- Any change to the two offered ADRs beyond what the user approves.

## Further Notes

- Order matters: rotate credentials and revoke old PGP keys before pushing the fresh public history, so the public surface is clean from the first new commit.
- The wizard covers the human-only steps: Posteo password changes, Gmail app-password revocation, PGP key generation and revocation, setting the Syncthing GUI password, and deleting the Codeberg remote.
- Two ADRs were offered during design and await the user's decision: the public-repo history recreation, and the threat-model scope that explains why hardening stops at network attackers plus secret leakage.
- The project glossary was updated during design with the terms threat model, secret leakage, tailnet-only service, managed secret, and identity keypair.

### Amendment (post-implementation)

The user no longer uses aerc. Stories 8, 19, 22, 23 and the sops-nix decisions were reversed: the aerc module, its managed secret, the sops-nix scaffolding, and the wizard's sops stages were removed; `pass` remains the only secret store (ticket 08 is `wontfix`).
