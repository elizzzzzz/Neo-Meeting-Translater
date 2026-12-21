import SwiftUI
import NeoCore

/// A session owns a single panel. Never change the style mask of the main SwiftUI window.
@MainActor final class CaptionPanel: NSPanel, NSWindowDelegate {
    private let app: Workspace
    private var onClose: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(app: Workspace, onClose: @escaping () -> Void) {
        self.app = app
        self.onClose = onClose
        let screen = NSApp.mainWindow?.screen ?? NSScreen.main
        let frame = screen.map { app.overlay.frame(in: $0.visibleFrame) } ?? NSRect(origin: .zero, size: app.overlay.size)
        super.init(contentRect: frame, styleMask: [.borderless, .resizable, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "NMT · 字幕浮窗"
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true
        acceptsMouseMovedEvents = true
        minSize = NSSize(width: OverlaySettings.widths.lowerBound, height: OverlaySettings.heights.lowerBound)
        maxSize = NSSize(width: OverlaySettings.widths.upperBound, height: OverlaySettings.heights.upperBound)
        let host = NSHostingView(rootView: Floating(app: app, close: { [weak self] in self?.close() },
                                                   resize: { [weak self] in self?.applySize() }))
        host.sizingOptions = []
        contentView = host
        delegate = self
    }

    private func applySize() {
        guard !inLiveResize, let screen else { return }
        let next = app.overlay.frame(in: screen.visibleFrame, previous: frame)
        if next.size != frame.size { setFrame(next, display: true) }
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        app.overlay.resize(to: frame.size)
    }

    override func cancelOperation(_ sender: Any?) { close() }
    func windowWillClose(_ notification: Notification) {
        onClose?()
        onClose = nil
    }
}

struct OverlayText: View {
    let text: String
    let style: OverlaySettings

    var body: some View {
        Text(verbatim: text)
            .font(style.captionFont)
            .foregroundStyle(Color(rgb: style.foreground))
            .lineSpacing(3).multilineTextAlignment(.center).minimumScaleFactor(0.45)
            .shadow(color: .black.opacity(0.8 * style.transparency), radius: 1.5, y: 1)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(rgb: style.background).opacity(1 - style.transparency))
    }
}

private struct Floating: View {
    let app: Workspace
    let close: () -> Void
    let resize: () -> Void
    @State private var lastMotion: ContinuousClock.Instant?
    private var showingControls: Bool { lastMotion != nil }

    var body: some View {
        let text = app.visible
        OverlayText(text: text.isEmpty && showingControls ? "等待字幕…" : text, style: app.overlay)
            .opacity(text.isEmpty && !showingControls ? 0 : 1)
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if showingControls {
                    HStack(spacing: 3) {
                        TrackPicker(app: app).controlSize(.small)
                        Tool("浮窗设置", "slider.horizontal.3") {
                            app.settingsTab = .overlay
                            NSApp.activate()
                            NSApp.mainWindow?.makeKeyAndOrderFront(nil)
                            app.settings = true
                        }
                        Tool("关闭字幕浮窗", "xmark", action: close)
                    }
                    .padding(.leading, 8).padding(.trailing, 2)
                    .background(Color.panel, in: RoundedRectangle(cornerRadius: 10))
                    .tint(Color.lavender).padding(6)
                }
            }
            .onAppear { if text.isEmpty { lastMotion = .now } }
            .onContinuousHover { phase in
                switch phase {
                case .active: lastMotion = .now
                case .ended: lastMotion = nil
                }
            }
            .task(id: lastMotion) {
                guard showingControls else { return }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                lastMotion = nil
            }
            .onChange(of: app.overlay.size) { _, _ in resize() }
            .preferredColorScheme(app.theme.scheme)
    }
}
