import SwiftUI
import AppKit
import PorticoCore

@main
struct PorticoApp: App {
    @StateObject private var model = AppModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene {
        WindowGroup("Portico") {
            ContentView().environmentObject(model).frame(minWidth: 480, minHeight: 420)
                .onAppear {
                    appDelegate.attach(model: model)
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    for window in NSApp.windows where window.isVisible || window.title == "Portico" {
                        window.styleMask.insert(.resizable)
                        window.minSize = NSSize(width: 480, height: 420)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1120, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) { Button("Add Windows App…") { model.showAdd = true }.keyboardShortcut("n") }
            CommandGroup(replacing: .help) { Button("Support Report…") { model.openSupportReport() } }
            CommandGroup(after: .appSettings) { Button("Runtime Setup…") { model.showRuntime = true }.keyboardShortcut(",") }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    private var pendingLaunchID: UUID?

    @MainActor
    func attach(model: AppModel) {
        self.model = model
        if let id = pendingLaunchID {
            pendingLaunchID = nil
            model.openFromShortcut(profileID: id)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls {
                guard let profileID = PorticoLaunchURL.parse(url) else { continue }
                if let model {
                    model.openFromShortcut(profileID: profileID)
                } else {
                    pendingLaunchID = profileID
                }
                break
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows {
                window.makeKeyAndOrderFront(self)
            }
        }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            guard let model else { return .terminateNow }
            if !model.operations.isEmpty || model.runtimeProgress != nil || model.gstBusy != nil {
                let alert = NSAlert(); alert.messageText = "An operation is still running"
                alert.informativeText = "Close your Windows apps and let installations, GST imports or backups finish before quitting Portico."
                alert.addButton(withTitle: "Keep Portico Open")
                alert.runModal(); return .terminateCancel
            }
            model.stopGSTOfflineSync()
            return .terminateNow
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            model?.stopGSTOfflineSync()
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
