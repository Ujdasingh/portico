import SwiftUI
import PorticoCore

enum Palette {
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let ink = Color.primary
    static let muted = Color.secondary
    static let indigo = Color.accentColor
    static let teal = Color(nsColor: .systemTeal)
    static let line = Color(nsColor: .separatorColor)
}
struct StatusPill: View {
    let title: String
    var color: Color = Palette.teal
    var body: some View {
        HStack(spacing: 6) { Circle().fill(color).frame(width: 5, height: 5); Text(title).font(.system(size: 11, weight: .semibold)) }
            .foregroundStyle(color).padding(.horizontal, 10).padding(.vertical, 6).background(color.opacity(0.09), in: Capsule())
    }
}
struct AppTile: View {
    let name: String
    var size: CGFloat = 48
    var executable: URL? = nil
    var shortcutURLProvider: (() -> URL?)? = nil
    var onClick: (() -> Void)? = nil
    @State private var appIcon: NSImage?
    var body: some View {
        ZStack {
            if let appIcon {
                Image(nsImage: appIcon).resizable().interpolation(.high).scaledToFit().padding(size * 0.04)
            } else {
                RoundedRectangle(cornerRadius: size * 0.23).fill(Color(nsColor: .quaternaryLabelColor).opacity(0.3))
                Image(systemName: "app.dashed").font(.system(size: size * 0.48, weight: .regular)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .overlay {
            if let shortcutURLProvider {
                AppKitDockDragOverlay(
                    icon: appIcon,
                    size: size,
                    shortcutURLProvider: shortcutURLProvider,
                    onClick: onClick
                )
            }
        }
        .accessibilityHidden(true)
        .task(id: executable) {
            appIcon = nil
            guard let executable else { return }
            let data = await Task.detached(priority: .utility) { WindowsIcon.load(executable: executable) }.value
            guard !Task.isCancelled else { return }
            appIcon = data.flatMap(NSImage.init(data:))
        }
    }
}

/// Native AppKit NSDraggingSource overlay that writes a synchronous file URL (NSURL)
/// onto the dragging pasteboard — matching Finder so macOS Dock accepts drops cleanly.
private struct AppKitDockDragOverlay: NSViewRepresentable {
    let icon: NSImage?
    let size: CGFloat
    let shortcutURLProvider: () -> URL?
    let onClick: (() -> Void)?

    func makeNSView(context: Context) -> DockDragNSView {
        let view = DockDragNSView()
        view.icon = icon
        view.shortcutURLProvider = shortcutURLProvider
        view.onClick = onClick
        return view
    }

    func updateNSView(_ nsView: DockDragNSView, context: Context) {
        nsView.icon = icon
        nsView.shortcutURLProvider = shortcutURLProvider
        nsView.onClick = onClick
    }
}

private final class DockDragNSView: NSView, NSDraggingSource {
    var icon: NSImage?
    var shortcutURLProvider: (() -> URL?)?
    var onClick: (() -> Void)?

    private var mouseDownEvent: NSEvent?
    private var didStartDrag = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let start = mouseDownEvent else { return }
        let dx = event.locationInWindow.x - start.locationInWindow.x
        let dy = event.locationInWindow.y - start.locationInWindow.y
        guard hypot(dx, dy) >= 4 else { return }

        guard let bundleURL = shortcutURLProvider?() else { return }
        didStartDrag = true

        let nsURL = bundleURL as NSURL
        let item = NSDraggingItem(pasteboardWriter: nsURL)
        let dragImage = icon ?? NSWorkspace.shared.icon(forFile: bundleURL.path)
        let side = max(bounds.width, 48)
        let frame = NSRect(
            x: (bounds.width - side) / 2,
            y: (bounds.height - side) / 2,
            width: side,
            height: side
        )
        item.setDraggingFrame(frame, contents: dragImage)

        let session = beginDraggingSession(with: [item], event: start, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownEvent = nil; didStartDrag = false }
        if !didStartDrag {
            onClick?()
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link, .generic] : .copy
    }
}
struct Surface<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line.opacity(0.35)))
    }
}
struct WrappingHStack: Layout {
    var spacing: CGFloat = 10
    var lineSpacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            usedWidth = max(usedWidth, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: proposal.width ?? usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
