import Foundation

/// The overlay is independent of the transcript's type size and the app's appearance.
package struct OverlaySettings: Codable, Equatable, Sendable {
    package static let widths = 360.0...1600.0
    package static let heights = 80.0...420.0
    package static let fontSizes = 14.0...72.0

    package var width = 730.0
    package var height = 164.0
    package var transparency = 0.16
    package var font = "system"
    package var fontSize = 28.0
    package var background = 0x000000
    package var foreground = 0xFFFFFF

    package init() {}

    package static func restore(_ data: Data?) -> Self {
        guard let data, var value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        value.resize(to: value.size)
        value.transparency = min(1, max(0, value.transparency))
        value.fontSize = min(fontSizes.upperBound, max(fontSizes.lowerBound, value.fontSize))
        if !(0...0xFFFFFF).contains(value.background) { value.background = Self().background }
        if !(0...0xFFFFFF).contains(value.foreground) { value.foreground = Self().foreground }
        return value
    }

    package var size: CGSize { CGSize(width: width, height: height) }

    package mutating func resize(to size: CGSize) {
        width = min(Self.widths.upperBound, max(Self.widths.lowerBound, size.width.rounded()))
        height = min(Self.heights.upperBound, max(Self.heights.lowerBound, size.height.rounded()))
    }

    /// Start near the bottom of the display. Anchor the bottom edge when changing size.
    package func frame(in screen: CGRect, previous: CGRect? = nil) -> CGRect {
        let w = min(width, screen.width), h = min(height, screen.height)
        let x = (previous?.midX ?? screen.midX) - w / 2
        let y = previous?.minY ?? (screen.minY + screen.height * 0.1)
        return CGRect(x: min(screen.maxX - w, max(screen.minX, x.rounded())),
                      y: min(screen.maxY - h, max(screen.minY, y.rounded())), width: w, height: h)
    }
}
