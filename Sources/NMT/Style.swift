import SwiftUI
import NeoCore

extension OverlaySettings {
    static let fonts = [("system", "系统"), ("rounded", "圆体"), ("serif", "衬线"), ("monospaced", "等宽")]

    @MainActor var captionFont: Font {
        switch font {
        case "rounded": return .system(size: fontSize, design: .rounded)
        case "serif": return .system(size: fontSize, design: .serif)
        case "monospaced": return .system(size: fontSize, design: .monospaced)
        case "system": break
        default:
            if let face = NSFontManager.shared.font(withFamily: font, traits: [], weight: 5, size: fontSize) {
                return Font(face)
            }
        }
        return .system(size: fontSize)
    }
}

extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
    var rgb: Int? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        func component(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        return component(color.redComponent) << 16 | component(color.greenComponent) << 8 | component(color.blueComponent)
    }

    static func neo(_ dark: Int, _ light: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua,.aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
    static let canvas = neo(0x18191d, 0xf4f4f7)
    static let panel = neo(0x202126, 0xffffff)
    static let raised = neo(0x282930, 0xecebf1)
    static let ink = neo(0xe8e8ed, 0x24232b)
    static let muted = neo(0xa2a3b1, 0x64616f)
    static let border = neo(0x36373f, 0xdcdbe3)
    static let lavender = neo(0xb5a2fa, 0x7053c1)
    static let contrast = neo(0x201833, 0xffffff)
    static let ready = neo(0x86d8af, 0x23724f)
    static let caution = neo(0xe6c18b, 0x9c5307)
}

struct ActionStyle: ButtonStyle {
    var primary = false
    var height: CGFloat = 36
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: height >= 44 ? 16 : 13, weight: .medium))
            .foregroundStyle(primary ? Color.contrast : .ink)
            .padding(.horizontal, height >= 44 ? 26 : 15).frame(height: height)
            .background(primary ? Color.lavender : .raised, in: RoundedRectangle(cornerRadius: height >= 44 ? 13 : 9))
            .opacity(!enabled ? 0.38 : configuration.isPressed ? 0.72 : 1)
    }
}

struct Tool: View {
    let title: String
    let icon: String
    var selected = false
    var action: () -> Void
    @State private var hover = false
    init(_ title: String, _ icon: String, selected: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.selected = selected; self.action = action
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium))
                .foregroundStyle(selected ? Color.lavender : .ink).frame(width: 35, height: 34)
                .background(hover || selected ? Color.raised : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title).onHover { hover = $0 }
    }
}

struct Mark: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5) { i in
                Capsule().fill(Color.lavender).frame(width: 4, height: [13, 26, 18, 26, 13][i]).offset(y: [0,-2,0,2,0][i])
            }
        }.frame(width: 32, height: 32).accessibilityHidden(true)
    }
}

struct SignalArt: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { context, size in
            for i in 0..<46 {
                let t = Double(i) / 45
                var path = Path()
                for point in 0...360 {
                    let u = Double(point) / 360
                    let lift = sin(.pi * u)
                    let a = sin(2 * .pi * (u * 1.63 + t * 0.48))
                    let b = cos(2 * .pi * (u * 2.66 - t * 0.25))
                    let y = 0.5 + (0.29 * a + 0.14 * b) * lift + (t - 0.5) * 0.09
                    let p = CGPoint(x: u * size.width, y: y * size.height)
                    if point == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                let ink = Color.lavender.opacity((scheme == .dark ? 0.5 : 0.37) * (0.38 + t * 0.62))
                context.stroke(path, with: .linearGradient(Gradient(colors: [.clear, ink, ink, .clear]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 0.85)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct TrackPicker: View {
    @Bindable var app: Workspace
    var body: some View {
        Picker("字幕", selection: $app.track) {
            ForEach(Track.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().pickerStyle(.segmented).frame(width: 174)
    }
}
