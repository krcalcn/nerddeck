import AppKit

/// A red "Mic muted" label at the top of every display, above full-screen apps. Clicks pass through it.
@MainActor
final class MuteLabel: NSObject {
    private static let gapBelowMenuBar: CGFloat = 8

    private var panels: [NSPanel] = []
    private var isShown = false

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    func show(_ muted: Bool) {
        guard muted != isShown else { return }
        isShown = muted
        rebuild()
    }

    @objc private func rebuild() {
        panels.forEach { $0.close() }
        panels = isShown ? NSScreen.screens.map(Self.panel) : []
        panels.forEach { $0.orderFrontRegardless() }
    }

    private static func panel(on screen: NSScreen) -> NSPanel {
        let content = label()
        let size = content.fittingSize
        let origin = CGPoint(
            x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - gapBelowMenuBar - size.height
        )
        let panel = NSPanel(
            contentRect: CGRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        panel.contentView = content
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }

    private static func label() -> NSView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: nil)
        icon.contentTintColor = .white
        icon.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        let text = NSTextField(labelWithString: "Mic muted")
        text.font = .systemFont(ofSize: 16, weight: .semibold)
        text.textColor = .white
        let stack = NSStackView(views: [icon, text])
        stack.spacing = 7
        stack.edgeInsets = NSEdgeInsets(top: 7, left: 16, bottom: 7, right: 16)
        stack.wantsLayer = true
        stack.layer?.backgroundColor = NSColor(srgbRed: 0.73, green: 0.11, blue: 0.11, alpha: 1).cgColor
        stack.layer?.cornerRadius = stack.fittingSize.height / 2
        return stack
    }
}
