# Start here: Portico handoff

Updated 18 November 2026. This document records incomplete work as well as results.

## User's active objectives

Make Portico commercially viable and improve actual execution of Indian CA government utilities, especially ITR and GST, not just guidance. Preserve the working TallyPrime 5.1 setup. Keep GitHub updated. Maintain a complete resumable project folder in Downloads after every change.

## Project

Native SwiftUI macOS app, SwiftPM, macOS 14+. Public repository: https://github.com/Ujdasingh/portico, main branch. Copyright reserved. Installed app: `/Applications/Portico.app`, version 0.6.0 build 11. Release packaging is ad hoc; Developer ID/notarization and runtime supply chain remain unresolved. See RELEASING.md.

Canonical source is the repository containing this file. The private handoff's LOCAL-CONTEXT.json records absolute workspace and library paths. `.portico-data` is production state and must not be overwritten. Working Tally profile UUID: DE44C799-8D97-4A98-A414-FF9B077D0019. Other remaining profile is Windows test. Older hidden Tally was permanently deleted at the user's request. No live Tally files belong in the public repository or handoff copy.

## Completed product changes

0.5.0 replaced hide/recovery with permanently confirmed Delete App and kept Uninstall Program. 0.5.1 bound confirmation targets, prevented stale details, improved search and sheets. 0.6.0 added six CA workflow cards and separate ITR/GST trial setup. Those cards are guidance; government applications are NOT verified. Last source commit before this handoff: 1153b12. 32 tests passed for 0.6.0; release build and signature verification passed. Installed UI checked. Tests do not certify tax utilities.

## Actual government utility experiments (incomplete)

All artifacts live under `.qa/government`, excluded from Git. Runtime used read-only: `.portico-data/Runtimes/Wine-11.0_1/Wine Stable.app/Contents/Resources/wine/bin/wine`. Separate itr-prefix and gst-prefix; no production profile was changed.

- ITR AY 2026–27 Windows 1.2.5: official ZIP downloaded. MSI installed unattended successfully. App uses Wails/WebView2; launch log reports `MicrosoftEdgeWebview2Setup.exe: Sharing violation`. Installation started a child app; later process exit zero did NOT establish usability. No import/save/export test succeeded. No Wine processes were running at the start of 18 November work.
- ITR Mac 1.2.5: official DMG ZIP downloaded. Read-only mount succeeded, but `codesign --verify --deep --strict` reported “code has no resources but signature indicates they must be present”; spctl reported an internal Code Signing error. No security bypass or signature removal performed. Disk image unmounted after inspection. Need compare a fresh official release and vendor guidance before launching. Prior CA card's Windows-only emphasis is incomplete: official download page also offers Mac utilities.
- GST ZIP SHA256 matched official page: f0a7d6f66bf71b30e9ecd045a664dda428c8fac239f51127d656e6faac60e312. README/release notes identify 3.2.4. Inno Setup 5.5.3 installer crashed under Wine with `virtual_setup_exception stack overflow ... addr 0x20002`, exit 1.
- Installed Homebrew innoextract 1.9_14 for inspection (brew also installed boost and cleaned old package versions). Original GST app extracted to gst-extracted/app. It is an Express/Angular local web app; installer bundles Node 6.10.1 x86 MSI and NSSM service wrappers. No vendor files were changed.
- Ran extracted app using host Node 25.9.0 plus `loopback.cjs` preload restricting listener to 127.0.0.1:3010. Official home screen V3.2.4 and New return form rendered. Required-field validation worked. Dummy GSTIN 27AAAAA0000A1Z2, FY2026-27 November, all three flags No opened the section workspace. Nil Rated section EDIT then 100.00 SAVE appeared accepted, but View Summary showed **No records**, Generate File disabled. Therefore persistence/export NOT working/verified. Investigate server/API responses, case-sensitive paths and platform-specific directory handling next; do not present native execution as ready.
- Test server PID 72544 was stopped explicitly after identification with lsof. No server should be assumed running. Browser tab localhost may be stale. No portal submission, client data, signature or payment occurred.

## Reproduce and continue

`run-test.py` and `launch-test.py` are local diagnostic scripts, not production APIs. Inspect before running: run-test can reinstall into its named test prefix. Logs are in `.qa/government`. To reproduce native GST experiment from gst-extracted/app: `PORT=3010 node --require ../../loopback.cjs app.js`. This uses only test data and no production Wine prefix. Do not expose the server to LAN. Avoid changing original vendor code or weakening browser security as a shortcut.

Next: inspect GST save request/response and data-path assumptions; create a repeatable dummy save/export/reopen test. Only then implement a Portico-managed lifecycle for the proven execution path. For ITR, diagnose WebView2 in the isolated Windows prefix or verify a valid official Mac package. Record exact versions and hashes. Do not claim “runs smoothly” until all tested operations succeed.

## Build, test, install, publish

- `./scripts/build.sh` produces dist/Portico.app, ad hoc signed.
- `CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache" swift test --disable-sandbox`.
- `.qa/install-portico-update.py` preserves installed library pointer, hashes metadata, requires Portico not running, and saves previous bundle. Review expected version before using. Quit only idle Portico through approved UI; never force-quit Tally.
- Publish source only. Git identity: Ujdasingh, 97371417+Ujdasingh@users.noreply.github.com. User authorized main pushes. Keep tracked diffs free of private data.
- After work: update this file and run scripts/sync-handoff.py, then confirm timestamp/manifest in Downloads.
