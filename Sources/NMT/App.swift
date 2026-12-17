import SwiftUI
import NeoCore

@main struct Neo: App {
    @State private var app = Workspace()
    var body: some Scene {
        Window("Neo Meeting Translater", id: "main") {
            Root(app: app)
                .frame(minWidth: 660, minHeight: 550)
                .preferredColorScheme(app.theme.scheme)
                .task { await app.firstConnection() }
                .onDisappear { app.leave(.start) }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in app.save() }
        }.defaultSize(width: 1050, height: 732).windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button("本地设置…") { app.settings = true }.keyboardShortcut(",")
                }
            }
        Window("NMT · 字幕浮窗", id: "overlay") {
            Floating(app: app).preferredColorScheme(app.theme.scheme)
        }.windowStyle(.hiddenTitleBar).defaultSize(width: 730, height: 164)
    }
}

struct Root: View {
    @Bindable var app: Workspace
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismissWindow) private var dismissWindow
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if app.page != .start {
                    Tool("返回首页", "chevron.left") { app.leave(.start) }.disabled(app.phase.busy)
                }
                Mark()
                Text("NMT").font(.system(size: 18, weight: .bold, design: .rounded))
                ViewThatFits(in: .horizontal) {
                    Text("Neo Meeting Translater").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.muted).fixedSize()
                    EmptyView()
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield").foregroundStyle(Color.ready)
                    Text("本机处理").foregroundStyle(Color.muted)
                }.font(.caption)
                Divider().frame(height: 16).padding(.horizontal, 4)
                Tool("会话历史", "clock.arrow.circlepath", selected: app.page == .history) { app.leave(app.page == .history ? .start : .history) }.disabled(app.phase.busy)
                Tool("切换外观", scheme == .dark ? "sun.max" : "moon") { app.theme = scheme == .dark ? .light : .dark }
                Tool("本地设置", "slider.horizontal.3") { app.settings = true }
            }.padding(.horizontal, 22).frame(height: 58)
            if let message = app.message {
                HStack {
                    Image(systemName: "exclamationmark.circle")
                    Text(message).lineLimit(3).textSelection(.enabled)
                    Spacer()
                    Tool("关闭提示", "xmark") { app.message = nil }
                }.foregroundStyle(Color.caution).padding(.horizontal, 12).background(Color.panel, in: RoundedRectangle(cornerRadius: 9)).padding(.horizontal, 24).padding(.bottom, 8)
            }
            switch app.page {
            case .start: Start(app: app)
            case .session: Session(app: app)
            case .history: History(app: app)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.canvas.ignoresSafeArea())
            .foregroundStyle(Color.ink).tint(Color.lavender)
            .onChange(of: app.page) { _, page in if page != .session { dismissWindow(id: "overlay") } }
            .sheet(isPresented: $app.settings) { Preferences(app: app).preferredColorScheme(app.theme.scheme) }
    }
}

private struct Floating: View {
    @Bindable var app: Workspace
    @State private var hover = false
    var body: some View {
        VStack(spacing: 8) {
            if hover { TrackPicker(app: app) }
            if let cue = app.current {
                if app.track != .translated { Text(cue.text).foregroundStyle(Color.ink) }
                if app.track != .original { Text(cue.translation).foregroundStyle(Color.lavender).fontWeight(.medium) }
            } else { Text(app.page == .session ? "等待下一句…" : "请在主窗口开始会话").foregroundStyle(Color.muted) }
        }.font(.system(size: app.fontSize + 3)).minimumScaleFactor(0.65).multilineTextAlignment(.center)
            .padding(14).frame(minWidth: 370, maxWidth: .infinity, minHeight: 105, maxHeight: .infinity)
            .background(Color.canvas.opacity(0.93).ignoresSafeArea()).background(FloatingStyle())
            .onHover { hover = $0 }
    }
}

private struct FloatingStyle: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.level = .floating; window?.isOpaque = false; window?.backgroundColor = .clear
            window?.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window?.isMovableByWindowBackground = true
        }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ nsView: Anchor, context: Context) {}
}
