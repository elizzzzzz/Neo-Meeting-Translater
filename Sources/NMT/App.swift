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
    }
}

struct Root: View {
    @Bindable var app: Workspace
    @Environment(\.colorScheme) private var scheme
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
            .sheet(isPresented: $app.settings, onDismiss: { app.settingsTab = .general }) {
                Preferences(app: app).preferredColorScheme(app.theme.scheme)
            }
    }
}
