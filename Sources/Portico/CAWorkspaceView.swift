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
            Label("Choose the workflow first. No government utility is verified in Portico yet.", systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
            TextField("Search ITR, GST, TDS, MCA, Excel or DSC", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(CAWorkflow.matching(search)) { item in
                        Surface {
                            VStack(alignment: .leading, spacing: 12) {
                                Label(item.name, systemImage: item.symbol).font(.headline)
                                Text(item.route.rawValue).font(.subheadline.weight(.medium)).foregroundStyle(Color.accentColor)
                                Text(item.summary).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
            Text("New trials use their own Windows environment and the selected runtime. Existing apps stay unchanged. Wine environments are not security sandboxes. Portico does not file returns or collect portal credentials.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width: 780, height: 690)
    }
}
