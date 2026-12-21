import SwiftUI
import NeoCore

struct Start: View {
    @Bindable var app: Workspace
    private var mode: Mode { app.pair.mode }
    private var description: String {
        switch mode {
        case .listen: app.systemAudio ? "把会议、网页和播放器中的讲话翻译成实时字幕。" : "通过麦克风收听演讲，实时查看原文和译文。"
        case .talk: "两人轮流说话，自动识别所选语言并翻译给对方。"
        case .movie: app.movieSource == .currentPlayer ? "直接接入已经播放中的浏览器、播放器或会议软件，实时显示双语字幕。" : "打开本机视频或音频，跟随播放进度查看双语字幕。"
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(Mode.allCases, id: \.self) { item in
                    Button { app.selectMode(item) } label: {
                        Label(item.rawValue, systemImage: item.icon).font(.system(size: 14, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: 36)
                            .foregroundStyle(mode == item ? Color.lavender : .muted)
                            .background(mode == item ? Color.lavender.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(mode == item ? .isSelected : [])
                }
            }.padding(4).background(Color.panel, in: RoundedRectangle(cornerRadius: 12)).frame(width: 490).padding(.top, 12)
            Spacer(minLength: 18)
            SignalArt().frame(minHeight: 76, idealHeight: 132, maxHeight: 184).frame(maxWidth: 910).layoutPriority(-1)
            Text(mode == .movie ? "视频字幕翻译" : mode == .talk ? "面对面对话" : "实时同声传译")
                .font(.system(size: 33, weight: .semibold)).tracking(1.2).padding(.top, 10)
            Text(description).font(.system(size: 14)).foregroundStyle(Color.muted).padding(.top, 12)
            HStack(spacing: 10) {
                language(.from)
                Tool("交换语言", mode == .talk ? "arrow.left.arrow.right" : "arrow.right") {
                    let p = app.pair; app.pair = Pair(p.to, p.from, p.mode)
                }.disabled(!Language.spoken.contains(app.pair.to))
                language(.to)
            }.padding(.vertical, 22)
            HStack(spacing: 12) {
                if mode == .listen {
                    Menu {
                        Button("麦克风") { app.systemAudio = false }
                        Button("系统音频 / 播放器") { app.systemAudio = true }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: app.systemAudio ? "speaker.wave.2" : "mic")
                            Text(app.systemAudio ? "系统音频" : "麦克风")
                            Image(systemName: "chevron.down").font(.caption)
                        }.padding(.horizontal, 16).frame(height: 48).background(Color.raised, in: RoundedRectangle(cornerRadius: 12))
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("选择声音来源")
                }
                if mode == .movie {
                    Menu {
                        ForEach(MovieSource.allCases, id: \.self) { source in
                            Button {
                                app.movieSource = source
                            } label: {
                                if source == app.movieSource {
                                    Label(source.rawValue, systemImage: "checkmark")
                                } else {
                                    Label(source.rawValue, systemImage: source.icon)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: app.movieSource.icon)
                            Text(app.movieSource.rawValue)
                            Image(systemName: "chevron.down").font(.caption)
                        }.padding(.horizontal, 16).frame(height: 48).background(Color.raised, in: RoundedRectangle(cornerRadius: 12))
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("选择字幕输入")
                }
                Button { app.start() } label: {
                    let title = mode == .movie ? (app.movieSource == .currentPlayer ? "连接当前播放器" : "打开视频或音频") : mode == .talk ? "开始对话" : "开始同传"
                    let icon = mode == .movie ? app.movieSource.icon : "waveform"
                    Label(title, systemImage: icon)
                        .frame(minWidth: 118)
                }.buttonStyle(ActionStyle(primary: true, height: 48)).keyboardShortcut(.return, modifiers: [])
            }
            Spacer(minLength: 26)
            Button { app.settings = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "cpu")
                    Text(app.asrReady ? "SenseVoice" : "配置语音识别")
                    Image(systemName: "arrow.right").font(.caption2)
                    Text(app.client.engine == .none ? "仅转写" : "\(app.client.engine.rawValue)  ·  \(app.modelName)").lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.caption2)
                }.font(.system(size: 12)).foregroundStyle(Color.muted).padding(.vertical, 10)
            }.buttonStyle(.plain).padding(.bottom, 16).padding(.horizontal, 18)
        }.frame(maxWidth: .infinity)
    }
    enum Side { case from, to }
    private func language(_ side: Side) -> some View {
        let value = side == .from ? app.pair.from : app.pair.to
        let list = side == .from || mode == .talk ? Language.spoken : Language.allCases
        return Menu {
            ForEach(list, id: \.self) { language in
                Button {
                    if side == .from { app.pair.from = language } else { app.pair.to = language }
                } label: {
                    if language == value { Label(language.title, systemImage: "checkmark") } else { Text(language.title) }
                }.disabled(language == (side == .from ? app.pair.to : app.pair.from))
            }
        } label: {
            HStack(spacing: 8) {
                Text(value.title).font(.system(size: 17, weight: .medium))
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(Color.muted)
            }.frame(width: 148, height: 44).background(Color.panel, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.border))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(side == .from ? "原文语言" : "译文语言")
    }
}
