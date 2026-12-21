import Foundation
import Testing
@testable import NeoCore

@Test func transparentOverlayRoundTrip() throws {
    var style = OverlaySettings()
    style.resize(to: CGSize(width: 818, height: 126))
    style.transparency = 1
    style.font = "PingFang SC"
    style.fontSize = 35
    style.foreground = 0xA3DEF1
    style.background = 0x183456
    let data = try JSONEncoder().encode(style)
    #expect(OverlaySettings.restore(data) == style)
    #expect(OverlaySettings.restore(nil) == OverlaySettings())
    #expect(OverlaySettings.restore(Data("invalid".utf8)) == OverlaySettings())
}

@Test func overlayBounds() throws {
    var style = OverlaySettings()
    style.width = 3000
    style.height = -32
    style.fontSize = 180
    style.transparency = -1
    style.background = -1
    style.foreground = 0x1000000
    let restored = OverlaySettings.restore(try JSONEncoder().encode(style))
    #expect(restored.size == CGSize(width: 1600, height: 80))
    #expect(restored.transparency == 0)
    #expect(restored.fontSize == 72)
    #expect(restored.background == 0 && restored.foreground == 0xFFFFFF)
    style.resize(to: CGSize(width: 0, height: 450))
    #expect(style.size == CGSize(width: 360, height: 420))
}

@Test func overlayFitsSecondaryDisplay() {
    let screen = CGRect(x: -1280, y: 51, width: 1280, height: 740)
    var style = OverlaySettings()
    let initial = style.frame(in: screen)
    #expect(initial.midX == screen.midX)
    #expect(screen.contains(initial))
    let moved = initial.offsetBy(dx: -100, dy: 22)
    style.resize(to: CGSize(width: 912, height: 202))
    let resized = style.frame(in: screen, previous: moved)
    #expect(resized.midX == moved.midX && resized.minY == moved.minY)
    style.width = 1600
    #expect(screen.contains(style.frame(in: screen, previous: moved.offsetBy(dx: 900, dy: 600))))
    #expect(style.width == 1600)
}
