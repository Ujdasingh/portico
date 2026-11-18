# Portico project rules for every chat

Read `docs/HANDOFF.md`, `docs/RELEASING.md` and `docs/VERIFICATION.md` before work.

- Preserve the working TallyPrime 5.1 environment, licence, files and pinned Wine runtime. Never test installers, runtime changes, migration or signing against it.
- Use `.qa/government` or a new separate test library for experiments. No real client tax data, credentials or token PINs in tests.
- Do not infer utility compatibility from installation, process exit zero, a homepage or core unit tests. Record save/export/reopen results and remaining limitations.
- Keep copyright reserved. No company data, licences, downloaded vendor apps, Wine runtime, logs or personal paths in public Git history. Public documentation uses relative paths.
- Use native macOS UI conventions. Never bypass Gatekeeper or re-sign third-party downloads to hide signature failures.
- Use the approved computer-use tool for UI. Do not use AppleScript; the user previously declined it.
- Do not spawn agents unless the user explicitly requests delegation.
- After every coherent change, update `docs/HANDOFF.md` with current state, verification and next steps. Run `python3 scripts/sync-handoff.py` to refresh `~/Downloads/Portico Project`. This includes uncommitted source changes. Also run it after commits, tests and installation changes.
- A post-commit hook performs the same export when enabled with `git config core.hooksPath .githooks`. If Downloads is outside the sandbox, request tool escalation and report a failed sync; never claim it is current without checking `SYNC.json`.
- The Downloads folder is a handoff snapshot, not the production app library. Work in the canonical repository identified by its `LOCAL-CONTEXT.json`, or clone `history.bundle` into a new location and copy the current `project/` snapshot over it to retain uncommitted work. Never overwrite production data from a snapshot.
