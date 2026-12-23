import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PorticoCore

@MainActor
final class AppModel: ObservableObject {
    @Published var profiles: [AppProfile] = []
    @Published var selectedID: UUID? {
        didSet {
            if oldValue != selectedID {
                backups = []; executables = []; latestLog = nil
                networkReport = nil; networkChecking = false; detectedGatewayIssue = nil
                macDriverSettings = WineService.MacDriverWindowSettings()
                detailsLoading = selectedID != nil
            }
        }
    }
    @Published var detailsLoading = false
    private var detailsRequest = UUID()
    @Published var runtimes: [WineRuntime] = []
    @Published var preferredRuntime = ""
    @Published var operations: [UUID: String] = [:]
    @Published var stoppable: Set<UUID> = []
    private var stopRequested: Set<UUID> = []
    @Published var backups: [PrefixSnapshot] = []
    @Published var executables: [WindowsExecutable] = []
    @Published var error: String?
    @Published var notice: String?
    @Published var latestLog: URL?
    @Published var showAdd = false
    @Published var showRuntime = false
    @Published var runtimeProgress: String?
    @Published var runtimeCheck: String?
    @Published var showLog = false
    @Published var showSupport = false
    @Published var showCompatibility = false
    @Published var showCAWorkspace = false
    @Published var caSetup: CAWorkflow?
    @Published var hardware: MacHardware?
    @Published var supportReport = ""
    @Published var logText = ""
    @Published var storageFailed = false
    @Published var storageLoading = true
    @Published var networkReport: NetworkDiagnosticReport?
    @Published var networkChecking = false
    @Published var detectedGatewayIssue: TallyGatewayIssue?
    @Published var macDriverSettings = WineService.MacDriverWindowSettings()
    @Published var gstTools = GSTHostTools(nodePath: nil, innoextractPath: nil, unzipPath: nil)
    @Published var gstInstallInfo: GSTOfflineInstallInfo?
    @Published var gstSession: GSTOfflineRunningSession?
    @Published var gstBusy: String?
    private var pendingShortcutLaunchID: UUID?
    let store: LibraryStore
    let service: WineService
    let gstService: GSTOfflineService
    private var librarySession: LibrarySession?

    init() {
        let portableRoot = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Portico Data")
        let root = ProcessInfo.processInfo.environment["PORTICO_HOME"].map { URL(fileURLWithPath: $0) }
            ?? (FileManager.default.fileExists(atPath: portableRoot.appendingPathComponent(".portable-library").path) ? portableRoot.resolvingSymlinksInPath() : nil)
            ?? (Bundle.main.object(forInfoDictionaryKey: "PorticoLibraryPath") as? String).map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Portico")
        store = LibraryStore(location: root)
        service = WineService(store: store)
        gstService = GSTOfflineService(libraryRoot: root)
        let library = store
        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try library.prepare()
                    let session = try LibrarySession(root: library.rootURL)
                    let profiles = try library.load()
                    return (session, profiles)
                }.value
                librarySession = loaded.0
                profiles = loaded.1
                selectedID = activeProfiles.first?.id
                for profile in activeProfiles { prewarmShortcut(for: profile) }
                refreshRuntimes()
                if let configured = ProcessInfo.processInfo.environment["PORTICO_WINE"], let runtime = try? WineService.validateRuntime(at: URL(fileURLWithPath: configured)) {
                    addRuntime(runtime); preferredRuntime = runtime.url.path
                }
                storageLoading = false
                let requestedLaunch = pendingShortcutLaunchID
                pendingShortcutLaunchID = nil
                for profile in activeProfiles {
                    if profile.id == requestedLaunch { continue }
                    perform(profile, status: "Checking previous session…", canStop: true) {
                        try await self.service.waitForExistingSession(profile: profile)
                    }
                }
                if let requestedLaunch {
                    openFromShortcut(profileID: requestedLaunch)
                }
            } catch {
                storageLoading = false; storageFailed = true
                self.error = "The library could not be opened. Your files are untouched. \(error.localizedDescription)"
            }
        }
    }
    var activeProfiles: [AppProfile] { profiles }
    var selected: AppProfile? { profiles.first { $0.id == selectedID } }
    var selectedBusy: Bool { selectedID.map { operations[$0] != nil } ?? false }
    var runningCount: Int { operations.count }
    @discardableResult
    func save() -> Bool {
        guard !storageFailed, !storageLoading else { return false }
        do { try store.save(profiles); return true }
        catch { self.error = "Could not save the library: \(error.localizedDescription)"; return false }
    }
    func openFromShortcut(profileID: UUID) {
        if storageLoading {
            pendingShortcutLaunchID = profileID
            return
        }
        guard !storageFailed else { return }
        guard let profile = profiles.first(where: { $0.id == profileID }) else {
            self.error = "That Dock shortcut points to an app that is no longer in your Portico library."
            return
        }
        selectedID = profile.id
        if operations[profile.id] != nil {
            activateRunningWineApp()
            notice = "\(profile.name) is already running."
            return
        }
        guard profile.executablePath != nil else {
            notice = "\(profile.name) needs an executable selected before it can launch."
            return
        }
        launch(profile)
    }
    private func activateRunningWineApp() {
        for app in NSWorkspace.shared.runningApplications {
            let name = (app.localizedName ?? "").lowercased()
            if name.contains("wine") || (app.executableURL?.path.lowercased().contains("wine") ?? false) {
                app.activate(options: [.activateAllWindows])
                return
            }
        }
    }
    func ensureShortcut(for profile: AppProfile) throws -> URL {
        let executable = try? store.executableURL(for: profile)
        let fallbackIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        let porticoBundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app" ? Bundle.main.bundleURL : nil
        return try AppShortcut.createOrUpdate(
            profile: profile,
            executable: executable,
            porticoAppURL: porticoBundle,
            fallbackIconURL: fallbackIcon
        )
    }
    func dragShortcutURL(for profile: AppProfile) -> URL? {
        guard profile.executablePath != nil else { return nil }
        do {
            if let existing = AppShortcut.existingShortcutURL(for: profile.id),
               FileManager.default.fileExists(atPath: existing.path) {
                return existing
            }
            return try ensureShortcut(for: profile)
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }
    func prewarmShortcut(for profile: AppProfile) {
        guard profile.executablePath != nil else { return }
        if let existing = AppShortcut.existingShortcutURL(for: profile.id),
           FileManager.default.fileExists(atPath: existing.path) { return }
        let executable = try? store.executableURL(for: profile)
        let fallbackIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        let porticoBundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app" ? Bundle.main.bundleURL : nil
        Task.detached(priority: .utility) {
            _ = try? AppShortcut.createOrUpdate(
                profile: profile,
                executable: executable,
                porticoAppURL: porticoBundle,
                fallbackIconURL: fallbackIcon
            )
        }
    }
    func addToDock(_ profile: AppProfile) {
        guard profile.executablePath != nil else {
            self.error = "Choose the app's executable before creating a Dock shortcut."
            return
        }
        let executable = try? store.executableURL(for: profile)
        let fallbackIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        let porticoBundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app" ? Bundle.main.bundleURL : nil
        Task {
            do {
                let (url, added) = try await Task.detached(priority: .userInitiated) {
                    let shortcutURL = try AppShortcut.createOrUpdate(
                        profile: profile,
                        executable: executable,
                        porticoAppURL: porticoBundle,
                        fallbackIconURL: fallbackIcon
                    )
                    let added = try AppShortcut.addToDock(bundleURL: shortcutURL)
                    return (shortcutURL, added)
                }.value
                notice = added
                    ? "Added \(profile.name) to your Dock (\(url.lastPathComponent)). Clicking it opens \(profile.name) through Portico."
                    : "\(profile.name) is already in your Dock (shortcut refreshed at ~/Applications/Portico Apps)."
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
    func revealShortcut(_ profile: AppProfile) {
        guard profile.executablePath != nil else {
            self.error = "Choose the app's executable before creating a shortcut."
            return
        }
        let executable = try? store.executableURL(for: profile)
        let fallbackIcon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        let porticoBundle = Bundle.main.bundleURL.pathExtension.lowercased() == "app" ? Bundle.main.bundleURL : nil
        Task {
            do {
                let shortcutURL = try await Task.detached(priority: .userInitiated) {
                    try AppShortcut.createOrUpdate(
                        profile: profile,
                        executable: executable,
                        porticoAppURL: porticoBundle,
                        fallbackIconURL: fallbackIcon
                    )
                }.value
                NSWorkspace.shared.activateFileViewerSelecting([shortcutURL])
                notice = "Shortcut ready at ~/Applications/Portico Apps/\(shortcutURL.lastPathComponent). Drag it to your Dock or launch it from Spotlight."
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
    func checkNetwork(_ profile: AppProfile) {
        guard !networkChecking else { return }
        networkChecking = true
        let store = self.store
        Task {
            let report = await Task.detached(priority: .userInitiated) {
                NetworkDiagnostics.run(profile: profile, store: store)
            }.value
            guard selectedID == profile.id else { return }
            networkReport = report
            networkChecking = false
        }
    }
    func fixTallyGatewayHost(_ profile: AppProfile) {
        guard let issue = networkReport?.tallyGatewayIssue ?? detectedGatewayIssue, operations[profile.id] == nil else { return }
        Task {
            do {
                let backup = try await Task.detached(priority: .userInitiated) {
                    try NetworkDiagnostics.fixTallyGatewayToLocalhost(issue: issue)
                }.value
                detectedGatewayIssue = nil
                notice = "Updated Tally Gateway Server to \(issue.recommendedValue). Backup saved at \(backup.lastPathComponent). Relaunch \(profile.name) to connect."
                checkNetwork(profile)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
    func applyMacDriverSettings(_ profile: AppProfile, settings: WineService.MacDriverWindowSettings) {
        perform(profile, status: "Updating Wine window settings…") {
            let result = try await self.service.applyMacDriverSettings(profile: profile, settings: settings)
            self.handle(result, profile: profile)
            if result.exitCode == 0 {
                self.macDriverSettings = settings
                self.notice = "Saved macOS window settings for \(profile.name). Relaunch the app for changes to take effect."
            }
        }
    }
    func refreshRuntimes() {
        let found = WineService.detectRuntimes(extraRoot: store.rootURL.appendingPathComponent("Runtimes"))
        for runtime in found { addRuntime(runtime) }
        for profile in profiles {
            if let runtime = try? WineService.validateRuntime(at: URL(fileURLWithPath: profile.runtimePath)) { addRuntime(runtime) }
        }
        if preferredRuntime.isEmpty { preferredRuntime = runtimes.first?.url.path ?? "" }
    }
    func addRuntime(_ runtime: WineRuntime) {
        if !runtimes.contains(where: { $0.id == runtime.id }) { runtimes.append(runtime) }
    }
    func selectRuntime() {
        let panel = NSOpenPanel(); panel.title = "Choose a Wine runtime"
        panel.message = "Select Wine Stable.app or its wine executable. Keep its complete app bundle together."
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { let runtime = try WineService.validateRuntime(at: url); addRuntime(runtime); preferredRuntime = runtime.url.path; runtimeCheck = nil }
        catch { self.error = error.localizedDescription }
    }
    func downloadRuntime() {
        guard runtimeProgress == nil else { return }
        runtimeProgress = "Preparing download…"
        Task {
            do {
                let runtime = try await EngineInstaller.install(into: store.rootURL.appendingPathComponent("Runtimes")) { [weak self] message in
                    Task { @MainActor [weak self] in self?.runtimeProgress = message }
                }
                addRuntime(runtime); preferredRuntime = runtime.url.path
                runtimeProgress = nil; runtimeCheck = "Download verified. Run the engine check before installing an app."
            } catch { runtimeProgress = nil; self.error = error.localizedDescription }
        }
    }
    func checkRuntime() {
        guard !preferredRuntime.isEmpty, runtimeProgress == nil else { return }
        let path = preferredRuntime
        runtimeProgress = "Checking Wine and processor compatibility…"
        Task {
            let log = store.rootURL.appendingPathComponent("Logs/runtime-check.log")
            do {
                let code = try await ProcessRunner.run(URL(fileURLWithPath: path), arguments: ["--version"], log: log, timeout: 15)
                let output = WineService.tail(log)
                if code == 0 { runtimeCheck = "Wine starts successfully. A Windows app test will check the rest of the environment." }
                else { runtimeCheck = Diagnostics.explain(output, exitCode: code) }
                latestLog = log
            } catch { runtimeCheck = "Wine could not start: \(error.localizedDescription). Check Privacy & Security if macOS blocked the runtime." }
            runtimeProgress = nil
        }
    }
    func chooseWindowsFile(portable: Bool) -> URL? {
        let panel = NSOpenPanel(); panel.title = portable ? "Choose a portable Windows app" : "Choose a Windows installer"
        panel.message = portable ? "Portico copies the ENTIRE containing folder, including DLLs and data. Choose an app in its own dedicated folder, not your Downloads folder." : "Choose an official .exe or .msi installer. It runs locally in this app's own Wine environment."
        panel.allowedContentTypes = portable ? [UTType(filenameExtension: "exe")!] : [UTType(filenameExtension: "exe")!, UTType(filenameExtension: "msi")!]
        return panel.runModal() == .OK ? panel.url : nil
    }
    func addApp(name: String, portable: Bool, workflow: CAWorkflow? = nil) {
        guard workflow == nil || workflow?.allowsWindowsTrial == true else { return }
        guard !storageFailed, !storageLoading, !preferredRuntime.isEmpty else { showRuntime = true; return }
        guard let source = chooseWindowsFile(portable: portable) else { return }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var profile = AppProfile(name: cleanName.isEmpty ? source.deletingPathExtension().lastPathComponent : cleanName, runtimePath: preferredRuntime)
        profile.notes = profile.name.lowercased().contains("tally") ? "Test with copied company data before moving your daily work. Check printing, exports, add-ons and any signature token." : "Compatibility depends on the Windows app and its dependencies."
        if let workflow { profile.notes = workflow.trialNotes }
        profiles.append(profile); selectedID = profile.id
        guard save() else { profiles.removeAll { $0.id == profile.id }; selectedID = activeProfiles.first?.id; return }
        showAdd = false
        if portable {
            perform(profile, status: "Copying portable app…") {
                let executable = try await self.service.importPortable(profile: profile, sourceURL: source)
                if let index = self.profiles.firstIndex(where: { $0.id == profile.id }) { self.profiles[index].executablePath = executable.relativePath; self.save() }
                self.notice = "Portable app copied. You can launch it from your library."
            }
        } else { install(profile, source: source) }
    }
    func install(_ profile: AppProfile, source: URL? = nil) {
        guard let file = source ?? chooseWindowsFile(portable: false) else { return }
        perform(profile, status: "Installer running · finish its Windows steps", canStop: true) {
            let result = try await self.service.install(profile: profile, installerURL: file)
            self.handle(result, profile: profile)
            let found = try await self.service.discoverExecutables(profile: profile)
            if let best = found.first(where: { $0.name.lowercased() == "tally" }) ?? (found.count == 1 ? found.first : nil),
               let index = self.profiles.firstIndex(where: { $0.id == profile.id }), self.profiles[index].executablePath == nil {
                self.profiles[index].executablePath = best.relativePath; self.save()
            }
            if result.exitCode == 0, !self.stopRequested.contains(profile.id) { self.notice = found.isEmpty ? "Installer closed. If the app was installed outside C:, reinstall it in this environment's C: drive." : "Installer closed. Review the launch executable below." }
        }
    }
    func launch(_ profile: AppProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) { profiles[index].lastLaunchedAt = Date(); save() }
        perform(profile, status: "Running · close the Windows app to finish", canStop: true) { self.handle(try await self.service.launch(profile: profile), profile: profile) }
    }
    func runTool(_ profile: AppProfile, tool: String) {
        perform(profile, status: "\(tool == "notepad" ? "Windows test" : "Windows settings") open", canStop: true) { self.handle(try await self.service.runTool(profile: profile, tool: tool), profile: profile) }
    }
    func createTestApp() {
        guard !preferredRuntime.isEmpty else { showRuntime = true; return }
        let profile = AppProfile(name: "Windows test", runtimePath: preferredRuntime, executablePath: "windows/system32/notepad.exe", notes: "Wine's included Windows Notepad. Use it to verify that Windows windows open on your Mac.")
        profiles.append(profile); selectedID = profile.id
        guard save() else { profiles.removeAll { $0.id == profile.id }; selectedID = activeProfiles.first?.id; return }
        showRuntime = false
        runTool(profile, tool: "notepad")
    }
    func uninstall(_ profile: AppProfile) {
        perform(profile, status: "Backing up, then opening Windows uninstaller…") {
            let result = try await self.service.uninstall(profile: profile)
            self.handle(result, profile: profile)
            if let executable = try? self.store.executableURL(for: profile),
               !FileManager.default.fileExists(atPath: executable.path),
               let index = self.profiles.firstIndex(where: { $0.id == profile.id }) {
                let previous = self.profiles[index].executablePath
                self.profiles[index].executablePath = nil
                if !self.save() { self.profiles[index].executablePath = previous }
            }
            if result.exitCode == 0 {
                self.notice = "Windows uninstaller closed. A verified backup was kept. Use Delete App to permanently remove its environment and library entry."
            }
        }
    }
    func deleteApp(_ profile: AppProfile) {
        perform(profile, status: "Deleting app and local files…") {
            try await self.service.deleteApp(profile: profile)
            AppShortcut.remove(for: profile.id)
            let previous = self.profiles
            self.profiles.removeAll { $0.id == profile.id }
            guard self.save() else {
                self.profiles = previous
                self.error = "App files were deleted, but the library entry could not be saved. Retry Delete App to remove the remaining entry."
                return
            }
            self.selectedID = self.activeProfiles.first?.id
            self.notice = "App, environment, logs and backups permanently deleted. Shared runtimes and external folders were kept."
        }
    }
    func openCompatibility() {
        showCompatibility = true
        let root = store.rootURL
        Task {
            hardware = await Task.detached(priority: .userInitiated) { MacHardware.detect(storageURL: root) }.value
        }
    }
    func stop(_ profile: AppProfile) {
        guard stoppable.contains(profile.id) else { return }
        stopRequested.insert(profile.id)
        Task { do { try await service.stop(profile: profile) } catch { stopRequested.remove(profile.id); self.error = error.localizedDescription } }
    }
    func backup(_ profile: AppProfile) {
        perform(profile, status: "Creating backup…") {
            _ = try await self.service.snapshot(profile: profile)
            self.notice = "Windows environment backed up and integrity verified. Files stored outside it need their own backup."
        }
    }
    func restore(_ profile: AppProfile, snapshot: PrefixSnapshot) {
        perform(profile, status: "Restoring backup…") {
            let rollback = try await self.service.restore(profile: profile, snapshot: snapshot)
            self.notice = "Backup restored. The previous environment was preserved at \(rollback.lastPathComponent)."
        }
    }
    func perform(_ profile: AppProfile, status: String, canStop: Bool = false, operation: @escaping @MainActor () async throws -> Void) {
        guard operations[profile.id] == nil, !storageFailed, !storageLoading else { return }
        operations[profile.id] = status; notice = nil
        if canStop { stoppable.insert(profile.id) }
        Task {
            do { try await operation() }
            catch { if !stopRequested.contains(profile.id) { self.error = error.localizedDescription } }
            operations[profile.id] = nil
            stoppable.remove(profile.id); stopRequested.remove(profile.id)
            findLatestLog(profile)
            await refreshDetails()
        }
    }
    func handle(_ result: RunResult, profile: AppProfile) {
        latestLog = result.logURL
        if stopRequested.contains(profile.id) { notice = "Windows environment stopped."; return }
        if result.exitCode != 0 { error = result.diagnostic ?? "The app exited unexpectedly." }
        else if let diagnostic = result.diagnostic { notice = diagnostic }
    }
    func refreshDetails() async {
        let request = UUID()
        detailsRequest = request
        guard let profile = selected else { backups = []; executables = []; detailsLoading = false; return }
        detailsLoading = true
        defer { if detailsRequest == request { detailsLoading = false } }
        do {
            let nextBackups = try await service.snapshots(profile: profile)
            let nextExecutables = try await service.discoverExecutables(profile: profile)
            let nextMacDriver = await service.readMacDriverSettings(profile: profile)
            let prefixURL = store.prefixURL(for: profile)
            let gatewayIssue = await Task.detached(priority: .utility) {
                NetworkDiagnostics.inspectTallyGateway(prefixURL: prefixURL)
            }.value
            guard !Task.isCancelled, detailsRequest == request, selectedID == profile.id else { return }
            backups = nextBackups; executables = nextExecutables; macDriverSettings = nextMacDriver; detectedGatewayIssue = gatewayIssue; findLatestLog(profile)
            prewarmShortcut(for: profile)
        } catch {
            guard !Task.isCancelled, detailsRequest == request, selectedID == profile.id else { return }
            backups = []; executables = []
            self.error = error.localizedDescription
        }
    }
    func chooseExecutable(_ relative: String) {
        guard let index = profiles.firstIndex(where: { $0.id == selectedID }), !selectedBusy else { return }
        let previous = profiles[index].executablePath
        profiles[index].executablePath = relative.isEmpty ? nil : relative
        if !save() { profiles[index].executablePath = previous }
    }
    func browseExecutable(_ profile: AppProfile) {
        let panel = NSOpenPanel(); panel.title = "Choose the installed program"
        let root = store.prefixURL(for: profile).appendingPathComponent("drive_c")
        panel.directoryURL = root; panel.allowedContentTypes = [UTType(filenameExtension: "exe")!]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.path.hasPrefix(root.path + "/") else { error = "Choose an executable inside this app's C: drive. Use Add app to import a separate portable app."; return }
        let relative = String(url.path.dropFirst(root.path.count + 1))
        do { _ = try LibraryStore.containedURL(relativePath: relative, root: root); chooseExecutable(relative) }
        catch { self.error = error.localizedDescription }
    }
    func findLatestLog(_ profile: AppProfile) {
        let logs = (try? FileManager.default.contentsOfDirectory(at: store.logDirectory(for: profile), includingPropertiesForKeys: nil)) ?? []
        latestLog = logs.filter { $0.pathExtension == "log" }.sorted { $0.lastPathComponent > $1.lastPathComponent }.first
    }
    func openSupportReport() {
        supportReport = SupportReport.render(
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
            profiles: profiles,
            libraryState: storageLoading ? .loading : (storageFailed ? .unavailable : .ready),
            activeOperations: operations.count)
        showSupport = true
    }
    func saveSupportReport() {
        let panel = NSSavePanel()
        panel.title = "Save support report"
        panel.nameFieldStringValue = "Portico-support.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try supportReport.write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = "Could not save the support report: \(error.localizedDescription)" }
    }
    func openLog() { if let profile = selected { findLatestLog(profile) }; logText = latestLog.map { WineService.tail($0) } ?? ""; showLog = true }
    func reveal(_ url: URL) { NSWorkspace.shared.open(url) }

    // MARK: - Managed GST Returns Offline Tool
    func refreshGSTStatus() {
        let gst = gstService
        Task {
            let (tools, info, session) = await Task.detached(priority: .userInitiated) {
                (GSTOfflineService.detectHostTools(), gst.installInfo(), gst.runningSession)
            }.value
            gstTools = tools
            gstInstallInfo = info
            gstSession = session
        }
    }

    func importGSTOffline() {
        guard gstBusy == nil, gstSession == nil else { return }
        let panel = NSOpenPanel()
        panel.title = "Import GST Returns Offline Tool"
        panel.message = "Choose the official GST Returns Offline Tool .zip archive or .exe installer from gst.gov.in. Portico unpacks it locally without changing vendor files or existing apps."
        panel.allowedContentTypes = [UTType.zip, UTType(filenameExtension: "exe")!]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        gstBusy = "Unpacking official GST Offline Tool…"
        let gst = gstService
        Task {
            do {
                let info = try await Task.detached(priority: .userInitiated) {
                    try gst.install(from: url)
                }.value
                gstInstallInfo = info
                gstTools = GSTOfflineService.detectHostTools()
                gstBusy = nil
                let ver = info.detectedVersion.map { " (\($0))" } ?? ""
                let digest = info.sourceSHA256.map { " · SHA-256 \($0.prefix(12))…" } ?? ""
                notice = "GST Returns Offline Tool\(ver) imported\(digest). Existing saved GST data was preserved."
            } catch {
                gstBusy = nil
                self.error = error.localizedDescription
            }
        }
    }

    func startGSTOffline(openInBrowser: Bool = true) {
        guard gstBusy == nil else { return }
        if let existing = gstService.runningSession {
            gstSession = existing
            if openInBrowser { NSWorkspace.shared.open(existing.url) }
            return
        }
        gstBusy = "Starting local GST server on 127.0.0.1…"
        let gst = gstService
        Task {
            do {
                let session = try await gst.start()
                gstSession = session
                latestLog = session.logURL
                gstBusy = nil
                notice = "GST Offline Tool running locally on 127.0.0.1:\(session.port) (not exposed to LAN)."
                if openInBrowser { NSWorkspace.shared.open(session.url) }
            } catch {
                gstSession = gst.runningSession
                latestLog = gst.logURL
                gstBusy = nil
                self.error = error.localizedDescription
            }
        }
    }

    func stopGSTOffline() {
        guard gstBusy == nil else { return }
        gstBusy = "Stopping local GST server…"
        let gst = gstService
        Task {
            await gst.stop()
            gstSession = nil
            gstBusy = nil
            notice = "Local GST Offline Tool server stopped."
        }
    }

    func stopGSTOfflineSync() {
        gstService.stopSync()
        gstSession = nil
    }

    func openGSTInBrowser() {
        guard let url = gstSession?.url else { return }
        NSWorkspace.shared.open(url)
    }

    func openGSTLog() {
        latestLog = gstService.logURL
        logText = WineService.tail(gstService.logURL)
        showLog = true
    }

    func revealGSTFolder(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
