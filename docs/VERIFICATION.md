# Verification — 14 October 2026

Host: Apple M1 Pro, macOS 15.8.1; native SwiftUI app built using Swift 6.2.4 in Swift 5 language mode. Selected engine: Wine 11.0_1, with Rosetta already available.

## Passed

- Debug and release builds; ad hoc local app signing.
- 10 automated backend tests, zero failures: checksum/diagnostics; executable discovery; path traversal and symlink rejection; foreign snapshot rejection; argument preservation and working directory; JSON round-trip/corruption preservation; incomplete runtime rejection; overlapping operation rejection; snapshot/restore preservation; subprocess timeout.
- Runtime archive SHA-256 matched its published pinned value.
- Portico's actual download flow completed and discovered the downloaded engine.
- Real Wine `cmd /c echo PORTICO_REAL_WINDOWS_OK` returned exit code 0 and the expected output.
- Portico created a real Wine environment and started Wine's Windows Notepad process. Its `.portico-ready` marker was written after initialization completed.
- Portico's Stop app action stopped that test environment. A misleading error after an intentional stop was found and corrected in the final source.
- Portico's native add-app and file-picker flow started the official TallyPrime 7.2 installer process in a second environment.
- The user confirmed that the Tally installation window is visible on the Mac.

The automated tests use controlled fake engine scripts for filesystem and subprocess contracts. They do not establish compatibility with TallyPrime or any other third-party Windows application.

## Not yet verified

The desktop automation tool could inspect Portico's native controls but did not expose Wine's windows. Notepad process creation is verified; its rendered contents and interaction are not. The user confirmed Tally's installer is visible, but installation completion, Tally launch, activation, accounting data operations, printing, exports, peripherals, performance, and sustained offline use have not been verified.

No production company data or licence credentials were used. No EULA was accepted by the agent. No Gatekeeper setting or quarantine attribute was changed.

## First Tally acceptance run

1. Finish the official installer in its Windows window, using the prefix's C: drive. Close installer/helper windows; select `tally.exe` if discovery does not select it.
2. Launch Tally and inspect rendering and keyboard navigation.
3. Create a disposable company or use an explicitly copied backup. Enter a sample voucher, close, relaunch, and verify it persisted.
4. Test PDF/printing, exports, required integrations, and licence behavior.
5. Close Tally and its background services. Create a Portico backup, make a harmless test change, restore, and check both restored data and preserved previous environment.
6. Repeat the required workflow offline within the app's licence conditions. Record exact Tally/engine/macOS versions and failures.

Do not infer that a startup success validates the rest of these steps.

## 0.2.0 hardening — 15 October 2026

- 15 automated tests pass, including library lifetime locking and malformed PE resource offsets.
- Native Portico UI reports TallyPrime 5.1 and 7.2 installed, with their installed tally.exe paths selected. The earlier installer-only observations above describe the first test session. Licence activation and accounting acceptance tests remain unverified.
- Real installed icons for both Tally versions and Wine Notepad were extracted and decoded locally.
- Windows sessions are checked on startup and monitored until they close; duplicate library writers are refused.
- The public build contains no personal library pointer; the configured local Applications copy is separate.
- Developer ID signing and notarization remain unverified because release credentials have not been supplied.

Startup file I/O runs off the main thread, and the environment idle probe rejects a nonzero wineserver result before snapshotting.

## 0.2.1 hardening — 18 October 2026

- The user reports that Tally is working in their existing setup. This is a user-reported result; the exact accounting, printing, licence, and offline workflows exercised have not been recorded.
- Backups now hash regular file contents, record directories and symbolic-link destinations without following external targets, and verify the copied tree before publishing snapshot metadata.
- Restore verifies the manifest digest, original backup, and staged copy before moving the current environment. Older snapshots remain preserved for manual recovery but cannot be restored automatically without integrity records.
- Failed backup and restore staging copies are cleaned up. Wine initialization no longer marks a prefix ready if the final wineserver wait fails.
- All 19 automated tests pass; the native release build and ad hoc signature verification pass. Regression tests cover damaged data, damaged manifests, legacy metadata, missing/extra entries, changed links, external-link isolation, and failed initialization.

The working installed application and its Tally environments have not been modified by this source update. Developer ID notarization and the broader release gates remain outstanding.

## 0.2.2 support and metadata hardening — 18 October 2026

- All 22 automated tests pass; native release build and ad hoc signature verification pass.
- Library load/save rejects duplicate profile identifiers and malformed executable/runtime paths. Failed validation preserves the existing metadata file.
- Help → Support Report previews an allowlist of versions, architecture, library state and counts. It never includes profile names, identifiers, filesystem paths, notes, licence details, raw errors, or logs. Export is a user-selected local text file; there is no upload. Tests check that private profile fields cannot enter the report.
- Installed 0.2.2 in Applications, preserving its configured library pointer and a rollback copy of the previous app. No Portico or Tally process was running before replacement.
- Native UI verification: report displays version 0.2.2/build 4, library ready, three profiles and zero active operations. TallyPrime 5.1 retains its original executable selection and pinned runtime. The library metadata checksum is unchanged after app startup. Tally was not launched, reinstalled, reactivated, or migrated during this update.
- Developer ID signing/notarization, supported runtime distribution and the remaining accounting/peripheral acceptance gates are still outstanding.

## 0.3.0 app management and compatibility — 18 October 2026

- All 27 tests pass. New tests check backup-before-uninstaller behavior, refusal without backup or idle confirmation, removed-profile metadata recovery and hardware-based guidance rules. The uninstaller process tests use a fake Wine fixture; an actual Windows uninstall was not executed against the user's apps.
- Release build and ad hoc signature verification pass. Installed in Applications with the existing library pointer and prior app retained for rollback. Library metadata checksum remains unchanged after startup/UI checks.
- Native UI shows Uninstall program and Remove from library, Removed apps navigation, and the new compatibility screen. The uninstall confirmation was inspected and cancelled. No app was uninstalled or hidden during verification.
- Hardware UI correctly detected the test Mac as Apple M1 Pro, 16 GB RAM, macOS 15.8.1, M1 Pro Metal GPU, approximately 58 GB free library-volume storage. Business and Games tabs and their references were inspected; screenshot layout verified.
- No Tally environment, runtime or licence configuration was changed. Native Mac recommendations and experimental Windows/game guidance are not compatibility guarantees.

## 0.3.1 uninstall launcher correction — 18 October 2026

Wine 11's no-argument uninstaller calls the Programs control panel and then unconditionally returns 1. Portico incorrectly interpreted this as failure. The launcher now uses `control.exe appwiz.cpl`, which opens the same applet with normal completion status. Real nonzero launcher/server failures remain errors. Panel completion is not proof that a program was removed.

References: [Wine uninstaller source](https://raw.githubusercontent.com/wine-mirror/wine/wine-11.0/programs/uninstaller/main.c), [Wine control source](https://raw.githubusercontent.com/wine-mirror/wine/wine-11.0/programs/control/control.c).

All 28 tests pass, including exact control-panel arguments and preservation of actual error exit codes. Release build and signature verification pass. Tests use controlled processes; the agent did not execute a Windows uninstall against the user's environments.

## 0.4.0 native macOS interface — 18 October 2026

- Replaced custom fixed sidebar and page header with NavigationSplitView, a native selectable sidebar, sidebar search and unified title-bar toolbar.
- Standard macOS button styles replace custom button rendering. Semantic system text/background/accent colors replace fixed light-only colors; the app now follows system appearance. Full dark-mode visual QA remains pending.
- Real extracted app icons are retained; missing icons use a neutral SF Symbol. Navigation and actions use consistent symbols with text or accessible labels/tooltips. Decorative app artwork is hidden from accessibility to avoid repeating nearby app names.
- Library overview shows installed apps instead of marketing artwork. App pages prioritize Open, group common tools and backups, and place launch details and removal actions in disclosure groups.
- All 28 existing automated tests pass. Native release build and ad hoc signature verification pass. Installed in Applications with library metadata unchanged and previous application retained. UI screenshot and interaction validation could not yet run because the Mac became locked; the user was asked to unlock it.

Design references: [Apple sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars), [buttons](https://developer.apple.com/design/human-interface-guidelines/buttons), [SF Symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols), [toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars). The implementation uses macOS 14-compatible native controls, not newer-OS-only visual APIs.

## 0.4.1 UI verification and overview navigation fix — 19 October 2026

- Resumed native UI checks after the Mac was unlocked. All Apps did not clear the existing selection because a nil model selection conflicted with native List selection. Added a distinct, typed overview selection alongside app selections.
- Built and installed the fix, then verified All Apps opens the library overview and highlights its row. Selecting an overview card opens the matching app detail without launching it. Native sidebar hide/show works.
- Inspected dark-mode screenshots of app detail, overview and Add App dialog. Original installed icons, readable system colors and standard controls render correctly. Checked search/no-results, settings/management disclosures, compatibility sheet and Escape dismissal. No system appearance preference was changed; light-mode visual verification remains separate.
- Installed version 0.4.1 retains the library pointer, metadata checksum and a rollback copy of the previous app. Tally was not launched, stopped, uninstalled or reconfigured. Left the application on TallyPrime 5.1's detail page.
- Native release build and signature verification pass. This change is limited to view selection state and version metadata; manual interaction checks exercise the actual regression.

## 0.5.0 permanent app deletion — 19 October 2026

- Replaced library hiding/recovery with permanent Delete App. Previously hidden entries are visible again until explicitly deleted. Uninstall Program remains available.
- Deletion requires an idle environment and operation lock, validates all destinations before mutation, and removes only that profile’s environment, logs and backups. Shared runtimes and external symlink targets are preserved.
- All 30 tests pass, including scoped deletion, external-target preservation, redirected-path rejection and failed-idle-probe refusal. Release build and ad hoc signature verification pass.
- Installed 0.5.0 with the existing library pointer and unchanged metadata during bundle replacement. Verified the two remaining app entries, management buttons and permanent-deletion warning; cancelled the test dialog.
- The user-requested hidden older TallyPrime environment was deleted separately through the tested backend. TallyPrime 5.1 and the shared runtime remain. No Tally launch, licence change or reconfiguration was performed.

## 0.5.1 selection safety and interface polish — 19 October 2026

- Stop, uninstall, delete and restore confirmations capture the intended profile rather than acting on a later selection. Stop, uninstall and delete prompts identify the app by name.
- Selection changes clear backup/executable/log details immediately. Request identities and cancellation checks prevent superseded asynchronous detail loads from publishing stale results or errors. Launch-setting changes roll back in memory if saving fails.
- Search filters both sidebar and overview; no-result states offer Clear Search. Detail disclosures reset between apps, new-app names start blank, sheets support Escape, and missing logs show an explicit empty state.
- Release build and ad hoc signature verification passed. All 30 existing core tests passed; these do not automatically cover SwiftUI selection races. Manual checks covered overview search/clear, sheet Escape, target-named deletion confirmation (cancelled), app selection and disclosure reset in dark appearance.
- Installed 0.5.1 in Applications with a rollback bundle. Library metadata checksum remained identical through installation and UI verification. No Tally launch, stop, configuration, licence or data operation was performed.
- Developer ID/notarization, runtime distribution clearance and the broader acceptance matrix remain release gates.

## 0.6.0 CA workspace — 13 November 2026

- Added six researched CA workflow guides with official links, prerequisite checks and honest unverified status. Only ITR and GST expose separate Wine trial setup; Java, Office and signing workflows do not. No runtime settings or library schema changes.
- All 32 tests passed, including routing boundaries, search and official-link checks. Release build and ad hoc signature verification passed. These tests do not establish compatibility with government software.
- Installed in Applications. Manually checked light-mode layout, ITR handoff, acknowledgement gating, cancellation and FVU search/icon. No utility installer or portal signing operation was run.
- Library metadata checksum unchanged after installation and UI verification. Tally was not launched, stopped, reconfigured or used for testing.

## 0.7.0 resizable window, Dock shortcuts, and network diagnostics — 21 December 2026

- **Network & Tally Gateway Server diagnosis (read-only + isolated `/tmp` prefix):**
  - Verified outbound internet passes through Portico/Wine (`wine ping www.tallysolutions.com` and `wine ping licensing.tallysolutions.com` both succeeded, 34 ms, 0% loss; macOS Application Firewall disabled; no system HTTP/HTTPS proxy).
  - Found the cause of TallyPrime dropping to EDU mode and reporting `Activation/reactivation failed due to Gateway Server installation`: `tally.ini` pointed to `Tally Gateway Server=MACBOOKPRO:9999`, while the Mac's current hostname had changed. Neither the stale hostname nor the bare computer name without `.local` resolves via macOS `getaddrinfo()`, and Wine on macOS does not use `drive_c/windows/system32/drivers/etc/hosts` for resolution. `localhost` (`127.0.0.1`) resolves normally.
  - Added read-only `NetworkDiagnostics` and a confirmed, backup-first `Switch Gateway to localhost` action in Launch Settings (did NOT auto-modify live TallyPrime 5.1 `tally.ini`).
- **Window resizing & Rectangle compatibility:**
  - Lowered Portico's minimum window frame from `900×650` to `480×420` (allowing Rectangle.app to snap Portico to Left/Right Half `756 pt`, Thirds, Quarters, and custom sizes on a 14" MacBook Pro) and wrapped App Tools buttons with a native SwiftUI `WrappingHStack` plus flexible sheet widths.
  - Added per-app Wine Mac Driver (`HKCU\Software\Wine\Mac Driver`) `Decorated` and `RetinaMode` controls in Launch Settings. Note: Windows apps that draw custom borderless frames (such as TallyPrime) may still restrict macOS window managers; live Rectangle snapping on TallyPrime's Wine window is not yet verified.
- **CrossOver-style Dock shortcuts & drag-to-Dock:**
  - Registered the `portico://launch/<UUID>` URL scheme in `Info.plist` and handled cold-start, warm-start, and already-running cases in `AppDelegate` / `AppModel`.
  - Added `AppShortcut` (`Sources/PorticoCore/AppShortcut.swift`) to build signed native macOS `.app` launchers in `~/Applications/Portico Apps/<Name>.app` with each app's real extracted icon encoded into `.icns`.
  - Added `.onDrag` on app icons (sidebar, All Apps cards, detail header) plus **Add to Dock** and **Show Shortcut** buttons and context menu items; deleting an app cleans up its shortcut bundle.
- **Managed Local GST Returns Offline Tool runner & CA workflow updates:**
  - Verified on a fresh isolated extraction of official `gst.zip` (SHA-256 `f0a7d6f66bf71b30e9ecd045a664dda428c8fac239f51127d656e6faac60e312`, v3.2.4) that Nil Rated entries persist to disk while GSTN's own `public/pages/returns/preview.html` intentionally omits Nil Rated and Documents Issued from View Summary counts.
  - Diagnosed an upstream async race in GSTN's `service/offline.js` (`mkdirp(single_dir, cb)` followed immediately by `fs.writeFile(...)` outside the callback), which caused `ENOENT` and `ReferenceError: callback is not defined` on `/generateFile` under Node 25 + APFS.
  - Implemented `GSTOfflineService` (`Sources/PorticoCore/GSTOfflineService.swift`) with a Portico-generated preload (`portico-gst-preload.cjs`) that enforces `127.0.0.1` loopback binding and creates missing parent directories under `public/` synchronously before `fs.writeFile`, leaving all vendor files unmodified and preserving saved `userData`/`generatedFile` across updates.
  - Verified full dummy cycle end-to-end on unmodified GST v3.2.4: B2B + Nil Rated save (`200 OK`), View Summary (`200 OK`, `count: 1`, CGST `90`, SGST `90`), JSON generation (`200 OK`, valid `returns_21122026_R1_27AAAAA0000A1Z2_offline.json` containing `INV001`), and server restart + reopen (`200 OK`). Portal upload, DSC signing, and Excel template workflows remain unverified separately.
  - Inspected official ITR Mac 1.2.5 DMG (`ITDe-Filing-2026.app`, read-only): confirmed native `arm64` binary shipped with an upstream ad-hoc linker signature (`Identifier=a.out`, `TeamIdentifier=not set`, `Sealed Resources=none`); no signature stripping or Gatekeeper bypass performed.
- **Redesigned macOS app icon (`scripts/make-icon.swift` → `Resources/AppIcon.icns`):**
  - Replaced the placeholder icon with a macOS-proportioned architectural gateway squircle rendered at all sizes (16×16 through 512×512@2x) and visually verified at 512px.
- **Verification:**
  - All 44 unit tests pass (32 prior + 6 in `ShortcutAndNetworkTests` + 6 new in `GSTOfflineServiceTests`: app validation/version detection, loopback & scoped-directory preload assertions, folder import preserving saved data & rejecting invalid sources, loopback port allocation, live start/health-check/preload export-dir creation/stop, and refusal without install or Node).
  - Release build (`./scripts/build.sh`) and `codesign --verify --deep --strict dist/Portico.app` passed.
  - Fixed `scripts/sync-handoff.py` ignore patterns (`itr-prefix`, `gst-prefix`) so `node_modules/global-prefix` is no longer stripped from handoff snapshots.
  - Installed 0.7.0 (build 12) into `/Applications/Portico.app` via `.qa/install-portico-update.py` after Portico was cleanly quit; existing `PorticoLibraryPath` preserved, `.portico-data/library.json` SHA-256 unchanged, `codesign --verify --deep --strict /Applications/Portico.app` passed, and prior 0.6.0 bundle retained in `dist/` for rollback.
  - **Not yet verified:** live Rectangle snap check, live Dock drag/click launch, in-app GST UI click-through, and live TallyPrime activation after switching `tally.ini` to `localhost:9999` remain to be tested by the user. No live Tally files, licences, or `.portico-data` metadata were modified.

## 0.7.1 AppKit Dock drag-and-drop & proactive Gateway banner — 23 December 2026

- **Root cause of failed drag-to-Dock in 0.7.0:** SwiftUI `.onDrag { NSItemProvider(contentsOf: url) }` failed for macOS Dock drops because (a) `.app` bundles are directories so `NSItemProvider(contentsOf:)` does not provide synchronous `public.file-url` pasteboard data accepted by `com.apple.dock`, and (b) All Apps grid cards wrapped `AppTile` inside a SwiftUI `Button` that swallowed drag gestures before `.onDrag` fired.
- **Fix:** Added a native AppKit `NSDraggingSource` overlay (`AppKitDockDragOverlay` / `DockDragNSView` in `Sources/Portico/Components.swift`) that starts an `NSDraggingSession` with `NSDraggingItem(pasteboardWriter: bundleURL as NSURL)` and returns `[.copy, .link, .generic]` for `.outsideApplication`; replaced outer `Button` cards in All Apps with `.onTapGesture` cards; pre-warmed `~/Applications/Portico Apps/*.app` shortcuts in the background on library load and detail refresh.
- **Live Tally Gateway observation (read-only):** Confirmed `tallygatewayserver.exe` runs inside the TallyPrime 5.1 Wine prefix listening on `*:9999` and holding the active license, while `tally.ini` still pointed to stale `Tally Gateway Server=MACBOOKPRO:9999`. Added automatic read-only `tally.ini` inspection on app detail load to surface an inline banner with a confirmed, backup-first **Switch Gateway to localhost:9999…** button directly on the app page.
- **Verification:** All 44 automated tests pass; release build (`./scripts/build.sh`) and `codesign --verify --deep --strict dist/Portico.app` passed. Installed 0.7.1 (build 13) into `/Applications/Portico.app` via `.qa/install-portico-update.py` once TallyPrime and Portico were completely idle; existing `PorticoLibraryPath` preserved, `.portico-data/library.json` SHA-256 unchanged, `codesign --verify --deep --strict /Applications/Portico.app` passed, and prior 0.7.0 bundle retained in `dist/`. No live Tally files, licences, or `.portico-data` metadata were modified. Live macOS Dock drop and post-fix TallyPrime license startup remain to be verified by the user.
