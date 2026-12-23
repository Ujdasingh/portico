import SwiftUI
import AppKit
import PorticoCore

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    private enum SidebarItem: Hashable { case allApps, app(UUID) }
    @State private var search = ""
    @State private var confirmRestore: (profile: AppProfile, snapshot: PrefixSnapshot)?
    @State private var confirmStop: AppProfile?
    @State private var confirmUninstall: AppProfile?
    @State private var confirmDelete: AppProfile?
    @State private var confirmGatewayFix: AppProfile?

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 180, ideal: 225, max: 280)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let message = model.notice {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "info.circle").foregroundStyle(Color.accentColor)
                            Text(message).font(.callout).textSelection(.enabled)
                            Spacer()
                            Button { model.notice = nil } label: { Image(systemName: "xmark") }
                                .buttonStyle(.plain).help("Dismiss notification").accessibilityLabel("Dismiss notification")
                        }.padding(14).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                    }
                    if let profile = model.selected { detail(profile).id(profile.id) } else { welcome }
                }.padding(24).frame(maxWidth: 900, alignment: .leading).frame(maxWidth: .infinity)
            }
            .background(Palette.canvas)
            .navigationTitle(model.selected?.name ?? "Library")
            .toolbar {
                ToolbarItemGroup {
                    Button { model.showAdd = true } label: { Label("Add Windows app", systemImage: "plus") }.help("Add Windows app (⌘N)")
                    Button { model.showRuntime = true } label: { Label("Runtime settings", systemImage: "gearshape") }.help("Runtime settings (⌘,)")
                    if model.selected != nil {
                        Button { model.openLog() } label: { Label("Session log", systemImage: "doc.text.magnifyingglass") }.help("View session log")
                    }
                }
            }
        }
        .sheet(isPresented: $model.showCompatibility) { CompatibilityView().environmentObject(model) }
        .sheet(isPresented: $model.showCAWorkspace, onDismiss: { if model.caSetup != nil { model.showAdd = true } }) { CAWorkspaceView().environmentObject(model) }
        .sheet(isPresented: $model.showAdd, onDismiss: { model.caSetup = nil }) { AddAppView(workflow: model.caSetup).environmentObject(model) }
        .sheet(isPresented: $model.showRuntime) { RuntimeView().environmentObject(model) }
        .sheet(isPresented: $model.showSupport) { SupportReportView().environmentObject(model) }
        .sheet(isPresented: $model.showLog) { LogView().environmentObject(model) }
        .alert("Something needs attention", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            if model.latestLog != nil { Button("View log") { model.openLog() } }
            Button("OK", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .alert("Stop \(confirmStop?.name ?? "app")?", isPresented: Binding(get: { confirmStop != nil }, set: { if !$0 { confirmStop = nil } }), presenting: confirmStop) { target in
            Button("Stop app", role: .destructive) { model.stop(target); confirmStop = nil }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Unsaved work may be lost. This stops only the selected app's Windows environment.") }
        .alert("Uninstall programs in \(confirmUninstall?.name ?? "app")?", isPresented: Binding(get: { confirmUninstall != nil }, set: { if !$0 { confirmUninstall = nil } }), presenting: confirmUninstall) { target in
            Button("Back up and continue") { model.uninstall(target); confirmUninstall = nil }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Portico first creates a verified backup, then opens this environment's Windows uninstaller. Choose the program there. Uninstallers may delete app data; external folders are not backed up. For portable apps, use Delete App instead.") }
        .alert("Delete \(confirmDelete?.name ?? "app") permanently?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), presenting: confirmDelete) { target in
            Button("Delete App", role: .destructive) { model.deleteApp(target); confirmDelete = nil }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("This permanently deletes the selected app's Windows environment, all data inside it, session logs and backups. This cannot be undone. Other apps, shared runtimes and external folders are kept. This does not surrender a licence.") }
        .alert("Restore this backup?", isPresented: Binding(get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } }), presenting: confirmRestore) { target in
            Button("Restore") { model.restore(target.profile, snapshot: target.snapshot); confirmRestore = nil }
            Button("Cancel", role: .cancel) { confirmRestore = nil }
        } message: { _ in Text("Portico will preserve the current environment in a separate folder before replacing it. External data files are not included.") }
        .alert("Switch Tally Gateway Server to localhost?", isPresented: Binding(get: { confirmGatewayFix != nil }, set: { if !$0 { confirmGatewayFix = nil } }), presenting: confirmGatewayFix) { target in
            Button("Back up tally.ini and update") { model.fixTallyGatewayHost(target); confirmGatewayFix = nil }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            if let issue = model.networkReport?.tallyGatewayIssue ?? model.detectedGatewayIssue {
                Text("Portico will save a backup copy of tally.ini and change only `Tally Gateway Server=\(issue.configuredHost):\(issue.configuredPort)` to `\(issue.recommendedValue)`. No licence or company files are modified.")
            } else {
                Text("Portico will back up tally.ini and update only the Gateway Server host to localhost.")
            }
        }
        .task(id: model.selectedID) { await model.refreshDetails() }
        .disabled(model.storageFailed || model.storageLoading)
        .overlay {
            if model.storageFailed {
                VStack(spacing: 18) {
                    Image(systemName: "externaldrive.badge.exclamationmark").font(.system(size: 36)).foregroundStyle(Palette.indigo)
                    Text("Library unavailable").font(.title2.bold())
                    Text(model.error ?? "Close the other Portico copy and reopen this app.").multilineTextAlignment(.center).frame(maxWidth: 470)
                    HStack {
                        Button("Show library folder") { model.reveal(model.store.rootURL) }
                        Button("Quit Portico") { NSApp.terminate(nil) }
                    }
                }.padding(40).frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.canvas)
            } else if model.storageLoading {
                VStack(spacing: 18) {
                    ProgressView()
                    Text("Opening your library…").font(.title3.bold())
                    Text("If macOS asks for access to the library folder, allow it to continue.").foregroundStyle(Palette.muted)
                    Button("Quit Portico") { NSApp.terminate(nil) }
                }.padding(40).frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.canvas)
            }
        }
    }
    private var filteredProfiles: [AppProfile] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.activeProfiles.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }
    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: Binding<SidebarItem?>(
                get: { model.selectedID.map(SidebarItem.app) ?? .allApps },
                set: { selection in
                    switch selection {
                    case .allApps: model.selectedID = nil
                    case .app(let id): model.selectedID = id
                    case nil: break
                    }
                }
            )) {
                Section("Library") {
                    Label("All Apps", systemImage: "square.grid.2x2").tag(SidebarItem.allApps)
                    Button { model.showCAWorkspace = true } label: { Label("CA & Government Tools", systemImage: "building.columns") }.buttonStyle(.plain)
                    Button { model.openCompatibility() } label: { Label("This Mac & Compatibility", systemImage: "laptopcomputer") }.buttonStyle(.plain)

                }
                Section("Windows Apps") {
                    ForEach(filteredProfiles) { profile in
                        HStack(spacing: 10) {
                            AppTile(
                                name: profile.name,
                                size: 28,
                                executable: try? model.store.executableURL(for: profile),
                                shortcutURLProvider: profile.executablePath == nil ? nil : { model.dragShortcutURL(for: profile) },
                                onClick: { model.selectedID = profile.id }
                            )
                                .help(profile.executablePath == nil ? profile.name : "Drag to the Dock for a one-click shortcut")
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.name).lineLimit(1)
                                Text(model.operations[profile.id] != nil ? "In use" : profile.executablePath == nil ? "Setup needed" : "Installed")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(SidebarItem.app(profile.id))
                        .contextMenu {
                            if profile.executablePath != nil {
                                Button("Open") { model.launch(profile) }.disabled(model.operations[profile.id] != nil)
                                Divider()
                                Button("Add to Dock") { model.addToDock(profile) }
                                Button("Show Shortcut in Finder") { model.revealShortcut(profile) }
                            }
                        }
                    }
                    if model.activeProfiles.isEmpty { Text("Add an app to get started.").font(.callout).foregroundStyle(.secondary) }
                    else if filteredProfiles.isEmpty {
                        Text("No matching apps").foregroundStyle(.secondary)
                    }
                }
            }.listStyle(.sidebar)
            .searchable(text: $search, placement: .sidebar, prompt: "Search apps")
            Divider()
            HStack {
                Label(model.activeProfiles.count == 1 ? "1 app" : "\(model.activeProfiles.count) apps", systemImage: "square.stack").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { model.showAdd = true } label: { Image(systemName: "plus") }.buttonStyle(.borderless)
                    .help("Add Windows app").accessibilityLabel("Add Windows app")
            }.padding(14)
        }.navigationTitle("Portico")
    }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Apps").font(.largeTitle.weight(.bold))
                Text("Open a Windows app, add one to your library, or drag an app icon to your Dock.").foregroundStyle(.secondary)
            }
            if model.activeProfiles.isEmpty {
                ContentUnavailableView {
                    Label("No Windows Apps", systemImage: "square.stack.3d.up")
                } description: { Text("Add an official Windows installer or a portable app to get started.") }
                actions: { Button("Add Windows App…") { model.showAdd = true }.buttonStyle(.borderedProminent) }
            } else if filteredProfiles.isEmpty {
                ContentUnavailableView.search(text: search)
                Button("Clear Search") { search = "" }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 16)], spacing: 16) {
                    ForEach(filteredProfiles) { profile in
                        VStack(alignment: .leading, spacing: 14) {
                            AppTile(
                                name: profile.name,
                                size: 48,
                                executable: try? model.store.executableURL(for: profile),
                                shortcutURLProvider: profile.executablePath == nil ? nil : { model.dragShortcutURL(for: profile) },
                                onClick: { model.selectedID = profile.id }
                            )
                                .help(profile.executablePath == nil ? profile.name : "Drag to the Dock for a one-click shortcut")
                            Text(profile.name).font(.headline).foregroundStyle(.primary).lineLimit(1)
                            Text(model.operations[profile.id] != nil ? "In use" : "View app").font(.callout).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture { model.selectedID = profile.id }
                        .contextMenu {
                            if profile.executablePath != nil {
                                Button("Open") { model.launch(profile) }.disabled(model.operations[profile.id] != nil)
                                Divider()
                                Button("Add to Dock") { model.addToDock(profile) }
                                Button("Show Shortcut in Finder") { model.revealShortcut(profile) }
                            }
                        }
                    }
                }
            }
            GroupBox {
                HStack(spacing: 12) {
                    Image(systemName: "laptopcomputer").font(.title2).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Find the right fit for your Mac").font(.headline)
                        Text("View hardware details and app compatibility guidance.").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Explore…") { model.openCompatibility() }
                }.padding(8)
            }
            HStack { Label("Library stored on this Mac", systemImage: "internaldrive").foregroundStyle(.secondary); Spacer(); Button("Show in Finder") { model.reveal(model.store.rootURL) } }.font(.callout)
        }
    }
    private func detail(_ profile: AppProfile) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                AppTile(
                    name: profile.name,
                    size: 64,
                    executable: try? model.store.executableURL(for: profile),
                    shortcutURLProvider: profile.executablePath == nil ? nil : { model.dragShortcutURL(for: profile) }
                )
                    .help(profile.executablePath == nil ? profile.name : "Drag to the Dock for a one-click shortcut")
                VStack(alignment: .leading, spacing: 6) {
                    Text(profile.name).font(.largeTitle.weight(.bold)).lineLimit(2)
                    Label(model.selectedBusy ? "In use" : profile.executablePath == nil ? "Setup needed" : "Installed",
                          systemImage: model.selectedBusy ? "circle.dotted" : profile.executablePath == nil ? "exclamationmark.circle" : "checkmark.circle")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if model.selectedBusy {
                    if model.stoppable.contains(profile.id) { Button("Stop…", role: .destructive) { confirmStop = profile }.buttonStyle(.bordered) }
                } else {
                    Button { model.launch(profile) } label: { Label("Open", systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(profile.executablePath == nil)
                }
            }.padding(.vertical, 8)
            if let operation = model.operations[profile.id] {
                HStack(spacing: 12) { ProgressView().controlSize(.small); Text(operation).font(.callout); Spacer() }
                    .padding(14).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
            }
            if let issue = model.detectedGatewayIssue ?? model.networkReport?.tallyGatewayIssue {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "network.badge.shield.half.filled").foregroundStyle(.orange).font(.title3)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tally Gateway Server hostname mismatch").font(.headline)
                        Text("tally.ini points to \(issue.configuredHost):\(issue.configuredPort), which cannot be resolved on this Mac. Close \(profile.name) cleanly, then switch it to \(issue.recommendedValue) (Portico saves a backup of tally.ini first).").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Button("Switch Gateway to \(issue.recommendedValue)…") {
                            confirmGatewayFix = profile
                        }.buttonStyle(.borderedProminent).controlSize(.small).disabled(model.selectedBusy)
                    }
                    Spacer()
                }.padding(14).background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.orange.opacity(0.28)))
            }
            Surface {
                VStack(alignment: .leading, spacing: 16) {
                    Label("App Tools", systemImage: "wrench.and.screwdriver").font(.headline)
                    WrappingHStack(spacing: 10, lineSpacing: 10) {
                        Button { model.install(profile) } label: { Label("Run Installer…", systemImage: "square.and.arrow.down") }.disabled(model.selectedBusy)
                        Button { model.reveal(model.store.prefixURL(for: profile).appendingPathComponent("drive_c")) } label: { Label("Open C: Drive", systemImage: "folder") }
                        Button { model.runTool(profile, tool: "winecfg") } label: { Label("Windows Settings", systemImage: "gearshape") }.disabled(model.selectedBusy)
                        Button { model.addToDock(profile) } label: { Label("Add to Dock", systemImage: "dock.rectangle") }.disabled(profile.executablePath == nil)
                        Button { model.revealShortcut(profile) } label: { Label("Show Shortcut", systemImage: "arrow.up.forward.app") }.disabled(profile.executablePath == nil)
                    }.buttonStyle(.bordered)
                    if profile.executablePath != nil {
                        Text("Tip: Drag this app’s icon onto your macOS Dock, or click Add to Dock, for a one-click launcher.").font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                    DisclosureGroup("Launch Settings") {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Picker("Program", selection: Binding(get: { profile.executablePath ?? "" }, set: { model.chooseExecutable($0) })) {
                                    Text("Choose an executable…").tag("")
                                    if let existing = profile.executablePath, !model.executables.contains(where: { $0.relativePath == existing }) { Text(existing).tag(existing) }
                                    ForEach(model.executables) { Text($0.relativePath).tag($0.relativePath) }
                                }.disabled(model.selectedBusy)
                                Button("Browse…") { model.browseExecutable(profile) }.disabled(model.selectedBusy)
                            }
                            LabeledContent("Runtime", value: URL(fileURLWithPath: profile.runtimePath).pathComponents.first(where: { $0.hasSuffix(".app") }) ?? "Wine")
                            Text("This app keeps its original runtime when you add another engine.").font(.caption).foregroundStyle(.secondary)
                            Divider()
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Window & Display (Wine Mac Driver)").font(.subheadline.weight(.medium))
                                Toggle("Use native macOS window frame (Decorated)", isOn: Binding(
                                    get: { model.macDriverSettings.decorated },
                                    set: { next in
                                        var updated = model.macDriverSettings
                                        updated.decorated = next
                                        model.applyMacDriverSettings(profile, settings: updated)
                                    }
                                )).disabled(model.selectedBusy)
                                Toggle("Retina HiDPI mode (RetinaMode)", isOn: Binding(
                                    get: { model.macDriverSettings.retinaMode },
                                    set: { next in
                                        var updated = model.macDriverSettings
                                        updated.retinaMode = next
                                        model.applyMacDriverSettings(profile, settings: updated)
                                    }
                                )).disabled(model.selectedBusy)
                                Text("Changes apply on next launch. Windows apps that draw their own custom borderless window frame may still limit macOS window managers like Rectangle.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Divider()
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Network & Gateway Check").font(.subheadline.weight(.medium))
                                    Spacer()
                                    Button { model.checkNetwork(profile) } label: {
                                        Label(model.networkChecking ? "Checking…" : "Check Network", systemImage: "network")
                                    }.buttonStyle(.bordered).disabled(model.networkChecking)
                                }
                                if let report = model.networkReport {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(report.summaryLines, id: \.self) { line in
                                            Text("• " + line).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                        }
                                        if let issue = report.tallyGatewayIssue {
                                            Button("Switch Gateway to \(issue.recommendedValue)…") {
                                                confirmGatewayFix = profile
                                            }.buttonStyle(.borderedProminent).controlSize(.small).disabled(model.selectedBusy)
                                        }
                                    }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }.padding(.top, 12)
                    }.font(.callout)
                }
            }
            Surface {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("Backups", systemImage: "clock.arrow.circlepath").font(.headline)
                        Spacer()
                        Button { model.backup(profile) } label: { Label("Create Backup", systemImage: "plus") }.disabled(model.selectedBusy)
                    }
                    Text("Close the Windows app first. Files outside its environment need a separate backup.").font(.callout).foregroundStyle(.secondary)
                    if model.detailsLoading {
                        HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Loading backups…").foregroundStyle(.secondary) }
                    } else if model.backups.isEmpty {
                        HStack(spacing: 12) {
                            Image(systemName: "archivebox").font(.title2).foregroundStyle(.tertiary)
                            Text("No backups yet").foregroundStyle(.secondary)
                        }.padding(.vertical, 14)
                    } else {
                        ForEach(model.backups.prefix(5)) { backup in
                            HStack {
                                Image(systemName: "archivebox").foregroundStyle(.secondary)
                                Text(backup.createdAt.formatted(date: .abbreviated, time: .shortened))
                                Spacer()
                                Button(backup.integritySHA256 == nil ? "Legacy Backup" : "Restore…") { confirmRestore = (profile, backup) }
                                    .disabled(model.selectedBusy || model.detailsLoading || backup.integritySHA256 == nil)
                                    .help(backup.integritySHA256 == nil ? "Preserved for manual recovery; no integrity record is available." : "Verify and restore this backup")
                            }.font(.callout)
                        }
                        Button("Show All Backups in Finder") { model.reveal(model.store.backupDirectory(for: profile)) }.font(.callout)
                    }
                }
            }
            Surface {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Uninstall a Windows program, or permanently delete this app and all files in its environment.").font(.callout).foregroundStyle(.secondary)
                        WrappingHStack(spacing: 10, lineSpacing: 10) {
                            Button("Uninstall Program…", role: .destructive) { confirmUninstall = profile }.disabled(model.selectedBusy)
                            Button("Delete App…", role: .destructive) { confirmDelete = profile }.disabled(model.selectedBusy)
                        }.buttonStyle(.bordered)
                    }.padding(.top, 12)
                } label: { Label("Manage App", systemImage: "ellipsis.circle").font(.headline) }
            }
            if !profile.notes.isEmpty {
                Label(profile.notes, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
