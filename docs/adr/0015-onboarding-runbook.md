---
status: accepted
---

# Onboarding is a runbook: interactive wizards deleted

The three interactive wizards (`scripts/onboard-bootstrap.sh`, `scripts/onboard-host.sh`, `scripts/security-wizard.sh`) are deleted in favour of runbooks. The wizard library they each embedded was the same ~170 lines copied three times, with helpers that were never called and stage narration no test can reach; Onboarding and credential rotation are rare, human-paced operations, so prose carries the guidance at a fraction of the maintenance cost. The mesh declaration and its validation are untouched by this decision.

Considered options: extracting the wizard library into one shared script library (keeps the untestable UX and its maintenance cost, and still leaves the scripts without tests); keeping the wizards and adding shell tests (the narration is untestable by nature, and the facts worth testing belong to the mesh declaration anyway); documenting the procedure (chosen).

Consequences: README and AGENTS.md link to the runbooks instead of the `curl | bash` bootstrap, and the security-rotation stages become prose as well. Any remaining helper for the hardware invariants (NixOS, UEFI, LUKS, user) is non-interactive. Checks that referenced the deleted script files are updated. The historical ADRs stay as written.
