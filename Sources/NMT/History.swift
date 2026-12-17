import SwiftUI
import NeoCore

struct History: View {
    @Bindable var app: Workspace
    @State private var search = ""
    @State private var deleting: Record?
    var body: some View {
        let entries = app.history.filter { $0.matches(search) }
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("会话历史").font(.system(size: 24, weight: .semibold))
                Spacer()
                TextField("搜索文件名、原文或译文", text: $search).textFieldStyle(.roundedBorder).frame(width: 240)
            }
            if entries.isEmpty {
                ContentUnavailableView(search.isEmpty ? "还没有会话记录" : "未找到匹配的会话", systemImage: "clock.arrow.circlepath",
                                       description: Text(search.isEmpty ? "开启保存历史后，字幕会保存在这台 Mac 上。" : "请换一个关键词。"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(entries) { item in
                            HStack(spacing: 16) {
                                Button { app.review(item) } label: {
                                    HStack(spacing: 16) {
                                        Image(systemName: item.pair.mode.icon).font(.title2).foregroundStyle(Color.lavender).frame(width: 36)
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(item.title).font(.headline).lineLimit(1)
                                            Text(item.rows.first?.text ?? "").lineLimit(1).foregroundStyle(Color.muted)
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 6) {
                                            Text(item.started, format: .dateTime.month().day().hour().minute())
                                            Text(item.pair.label + "  ·  \(item.rows.count) 句")
                                        }.foregroundStyle(Color.muted).font(.caption)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Tool("删除会话", "trash") { deleting = item }
                            }.padding(16).background(Color.panel, in: RoundedRectangle(cornerRadius: 11))
                        }
                    }
                }
            }
        }.padding(24).frame(maxWidth: 1000, maxHeight: .infinity, alignment: .top)
            .alert("删除这次会话？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { item in
                Button("取消", role: .cancel) { }
                Button("删除", role: .destructive) { app.remove(item) }
            } message: { _ in Text("将移除本机字幕和本次录音。原视频不受影响。") }
    }
}
