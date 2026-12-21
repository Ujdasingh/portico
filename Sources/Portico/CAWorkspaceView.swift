import SwiftUI
import PorticoCore

struct CAWorkspaceView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var search = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("CA & Government Tools").font(.title2.bold())
                    Text("Indian compliance workflows · reviewed \(CAWorkflow.reviewed)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Label("Choose the workflow first. GST Offline Tool includes a managed local macOS runner; other government utilities remain unverified.", systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
            TextField("Search ITR, GST, TDS, MCA, Excel or DSC", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(CAWorkflow.matching(search)) { item in
                        Surface {
                            VStack(alignment: .leading, spacing: 12) {
                                Label(item.name, systemImage: item.symbol).font(.headline)
                                Text(item.route.rawValue).font(.subheadline.weight(.medium)).foregroundStyle(Color.accentColor)
                                Text(item.summary).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                                if item.allowsManagedGST {
                                    gstControls
                                }
                                DisclosureGroup("Before using client data") {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(item.checks, id: \.self) { Text("• " + $0).font(.callout).fixedSize(horizontal: false, vertical: true) }
                                    }.padding(.top, 8)
                                }
                                HStack {
                                    Link(destination: item.source) { Label("Official website", systemImage: "arrow.up.right.square") }
                                    Spacer()
                                    if item.allowsWindowsTrial {
                                        Button("Set Up Separate Trial…") { model.caSetup = item; dismiss() }
                                    }
                                }
                            }
                        }
                    }
                    if CAWorkflow.matching(search).isEmpty { ContentUnavailableView.search(text: search) }
                }.padding(2)
            }
            Text("Managed GST runs strictly on 127.0.0.1 using host Node.js and keeps original vendor files unmodified. Windows trials use their own isolated Wine environment. Portico does not file returns or collect portal credentials.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(minWidth: 480, idealWidth: 760, maxWidth: 860, minHeight: 460, idealHeight: 690)
            .task { model.refreshGSTStatus() }
    }

    @ViewBuilder
    private var gstControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            HStack(spacing: 10) {
                if let session = model.gstSession {
                    StatusPill(title: "Running on 127.0.0.1:\(session.port)", color: Palette.teal)
                } else if let info = model.gstInstallInfo {
                    StatusPill(title: "Installed\(info.detectedVersion.map { " (\($0))" } ?? "")", color: Palette.indigo)
                } else {
                    StatusPill(title: "Not imported", color: Palette.muted)
                }
                Spacer()
                if let sha = model.gstInstallInfo?.sourceSHA256 {
                    Text("SHA-256 \(sha.prefix(12))…").font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }
            if !model.gstTools.canRun || !model.gstTools.canExtractInstaller {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    Text(missingGSTToolMessage).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let busy = model.gstBusy {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(busy).font(.callout) }
            }
            WrappingHStack(spacing: 8, lineSpacing: 8) {
                if let _ = model.gstSession {
                    Button { model.openGSTInBrowser() } label: { Label("Open in Browser", systemImage: "safari") }
                        .buttonStyle(.borderedProminent).disabled(model.gstBusy != nil)
                    Button(role: .destructive) { model.stopGSTOffline() } label: { Label("Stop", systemImage: "stop.fill") }
                        .buttonStyle(.bordered).disabled(model.gstBusy != nil)
                } else if model.gstInstallInfo != nil {
                    Button { model.startGSTOffline(openInBrowser: true) } label: { Label("Start & Open", systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent).disabled(model.gstBusy != nil || !model.gstTools.canRun)
                    Button { model.importGSTOffline() } label: { Label("Update ZIP / EXE…", systemImage: "arrow.triangle.2.circlepath") }
                        .buttonStyle(.bordered).disabled(model.gstBusy != nil)
                } else {
                    Button { model.importGSTOffline() } label: { Label("Import Official ZIP / EXE…", systemImage: "square.and.arrow.down") }
                        .buttonStyle(.borderedProminent).disabled(model.gstBusy != nil || !model.gstTools.canExtractInstaller)
                }
                if model.gstInstallInfo != nil {
                    Button { model.revealGSTFolder(model.gstService.generatedFileURL) } label: { Label("Exports", systemImage: "doc.badge.arrow.up") }
                        .buttonStyle(.bordered)
                    Button { model.revealGSTFolder(model.gstService.userDataURL) } label: { Label("Saved Data", systemImage: "folder") }
                        .buttonStyle(.bordered)
                    Button { model.openGSTLog() } label: { Label("Log", systemImage: "doc.text.magnifyingglass") }
                        .buttonStyle(.bordered)
                }
            }
            Divider()
        }
    }

    private var missingGSTToolMessage: String {
        var missing: [String] = []
        if model.gstTools.nodePath == nil { missing.append("Node.js (brew install node)") }
        if model.gstTools.innoextractPath == nil { missing.append("innoextract (brew install innoextract)") }
        return "Required host tools missing: \(missing.joined(separator: ", "))."
    }
}
