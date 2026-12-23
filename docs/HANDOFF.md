# Start here: Portico handoff

Updated 23 December 2026. This document records incomplete work as well as results.

## User's active objectives

Make Portico commercially viable and improve actual execution of Indian CA government utilities, especially ITR and GST, not just guidance. Preserve the working TallyPrime 5.1 setup. Keep GitHub updated. Maintain a complete resumable project folder in Downloads after every change.

## Project

Native SwiftUI macOS app, SwiftPM, macOS 14+. Public repository: https://github.com/Ujdasingh/portico, main branch. Copyright reserved. Installed app: `/Applications/Portico.app`, version 0.7.0 build 12 (0.7.1 build 13 built & signed at `dist/Portico.app`, ready to install once TallyPrime and Portico are closed cleanly). Release packaging is ad hoc; Developer ID/notarization and runtime supply chain remain unresolved. See RELEASING.md.

Canonical source is the repository containing this file. The private handoff's LOCAL-CONTEXT.json records absolute workspace and library paths. `.portico-data` is production state and must not be overwritten. Working Tally profile UUID: DE44C799-8D97-4A98-A414-FF9B077D0019. Other remaining profile is Windows test. Older hidden Tally was permanently deleted at the user's request. No live Tally files belong in the public repository or handoff copy.

## Completed product changes

0.5.0 replaced hide/recovery with permanently confirmed Delete App and kept Uninstall Program. 0.5.1 bound confirmation targets, prevented stale details, improved search and sheets. 0.6.0 added six CA workflow cards and separate ITR/GST trial setup. 0.7.0 (installed at `/Applications/Portico.app`, build 12, 21 Dec 2026) added Rectangle-friendly window sizing, Wine Mac Driver toggles, `portico://launch/<UUID>` shortcuts, read-only Tally Gateway network diagnostics, Managed Local GST Runner, redesigned `AppIcon.icns`, and fixed `scripts/sync-handoff.py`. 0.7.1 (built & signed at `dist/Portico.app`, build 13, 23 Dec 2026; awaiting clean quit of running TallyPrime + Portico before installing to `/Applications/Portico.app`): replaced SwiftUI `.onDrag` (`NSItemProvider(contentsOf:)`, which macOS Dock rejects for `.app` bundles and which was blocked by outer `Button` cards) with a native AppKit `NSDraggingSource` overlay writing synchronous `NSURL` pasteboard items (`public.file-url`) and pre-warming `~/Applications/Portico Apps/*.app` shortcuts on load; automatically runs read-only `tally.ini` Gateway inspection when opening an app page and surfaces an inline banner with one-click backup-first `Switch Gateway to localhost:9999`. 44 tests passed; release build and signature verification passed. Tests do not certify portal filing, DSC signing, ITR, or live Tally licensing.

## Actual government utility experiments (incomplete)

All artifacts live under `.qa/government`, excluded from Git. Runtime used read-only: `.portico-data/Runtimes/Wine-11.0_1/Wine Stable.app/Contents/Resources/wine/bin/wine`. Separate itr-prefix and gst-prefix; no production profile was changed.

- ITR AY 2026–27 Windows 1.2.5: official ZIP downloaded. MSI installed unattended successfully. App uses Wails/WebView2; launch log reports `MicrosoftEdgeWebview2Setup.exe: Sharing violation`. Installation started a child app; later process exit zero did NOT establish usability. No import/save/export test succeeded. No Wine processes were running at the start of 18 November work.
- ITR Mac 1.2.5: official DMG ZIP downloaded. Read-only mount succeeded; `codesign -dv --verbose=4` confirmed `ITDe-Filing-2026.app` is a native Apple Silicon (`arm64`) binary shipped by ITD with only an ad-hoc linker signature (`Identifier=a.out`, `flags=0x20002(adhoc,linker-signed)`, `TeamIdentifier=not set`, `Sealed Resources=none`). `codesign --verify --deep --strict` reported “code has no resources but signature indicates they must be present”; spctl failed. No security bypass or signature removal performed. Disk image unmounted after inspection. Need a properly Developer ID signed official release from ITD before launching.
- GST ZIP SHA256 matched official page: f0a7d6f66bf71b30e9ecd045a664dda428c8fac239f51127d656e6faac60e312. README/release notes identify 3.2.4. Inno Setup 5.5.3 installer crashed under Wine with `virtual_setup_exception stack overflow ... addr 0x20002`, exit 1.
- Installed Homebrew innoextract 1.9_14 for inspection. Original GST app extracted cleanly via `innoextract` without modifying vendor files.
- **21 Dec 2026 GST root-cause resolution & verification (isolated scratch copy of unmodified official `gst.zip`):**
  - Confirmed the Nov 18 Nil Rated entry *did* persist to `public/userData/.../GSTR1_...json`; GSTN's own `public/pages/returns/preview.html` intentionally omits Nil Rated Invoices and Documents Issued from View Summary counts.
  - Found a real GSTN async bug in `service/offline.js` (lines 5206, 5482, 16396): `mkdirp(single_dir, cb)` runs asynchronously while `fs.writeFile(single_dir + "returns_...json", ...)` executes immediately outside the callback, hitting `ENOENT` and `ReferenceError: callback is not defined` on macOS APFS + Node 25 and hanging `/generateFile`.
  - Fixed without touching vendor files via Portico's `portico-gst-preload.cjs` (forces `127.0.0.1` binding + creates missing parent directories inside `public/` synchronously before `fs.writeFile`).
  - End-to-end verification passed on unmodified v3.2.4 with dummy data: `POST /addtbldata` (B2B + Nil Rated) → 200 OK; `POST /fetchMeta` → 200 OK (`count: 1`, CGST 90, SGST 90); `POST /generateFile` → 200 OK and downloaded valid `returns_21122026_R1_27AAAAA0000A1Z2_offline.json` containing `INV001`; server restart + reopen `POST /fetchMeta` → 200 OK. Portal upload, DSC signing, and Excel template workflows remain unverified separately.
- No test GST server left running. No portal submission, client data, signature or payment occurred.

## Reproduce and continue

`run-test.py` and `launch-test.py` are local diagnostic scripts, not production APIs. Inspect before running: run-test can reinstall into its named test prefix. Logs are in `.qa/government`. To reproduce native GST experiment from gst-extracted/app: `PORT=3010 node --require ../../loopback.cjs app.js`. This uses only test data and no production Wine prefix. Do not expose the server to LAN. Avoid changing original vendor code or weakening browser security as a shortcut.

Next: close TallyPrime cleanly and quit Portico cleanly, then run `python3 .qa/install-portico-update.py` to install 0.7.1 (build 13) into `/Applications/Portico.app`; open Portico, click **Switch Gateway to localhost:9999…** on the TallyPrime banner (fixing `Tally Gateway Server=MACBOOKPRO:9999` while keeping a backup of `tally.ini`), relaunch TallyPrime to verify live license connection on port 9999, and test Finder-grade drag-to-Dock on the app icon. For ITR, monitor ITD for a properly signed Mac DMG or diagnose WebView2 in the isolated Windows prefix. Decide on a permanent brand name (if renaming from Portico) and complete commercial release gates in `docs/RELEASING.md`. Record exact versions and hashes. Do not claim “runs smoothly” until all tested operations succeed.

## Build, test, install, publish

- `./scripts/build.sh` produces dist/Portico.app, ad hoc signed.
- `CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache" swift test --disable-sandbox`.
- `.qa/install-portico-update.py` preserves installed library pointer, hashes metadata, requires Portico not running, and saves previous bundle. Review expected version before using. Quit only idle Portico through approved UI; never force-quit Tally.
- Publish source only. Git identity: Ujdasingh, 97371417+Ujdasingh@users.noreply.github.com. User authorized main pushes. Keep tracked diffs free of private data.
- After work: update this file and run scripts/sync-handoff.py, then confirm timestamp/manifest in Downloads.
