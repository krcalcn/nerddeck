import NerdDeckCore
import Foundation
import Testing
@testable import NerdDeckSystem

private let transparent: [UInt8] = [0xF8, 0x1F]

private func style(isOn: Bool = false, fill: String = "334155", ink: String = "FFFFFF", size: Int = 40) -> IconStyle {
    IconStyle(isOn: isOn, fill: fill, ink: ink, size: size)
}

private func pixel(_ data: Data, _ x: Int, _ y: Int) -> [UInt8] {
    let start = (y * 40 + x) * 2
    return [data[start], data[start + 1]]
}

@MainActor
@Test(arguments: [
    Action.app(name: "Calculator"), .app(name: "No Such App"), .script(path: "/x"), .toggleMic, .shortcut(KeyCombo("cmd+a")!),
    .spotify, .focus, .link(URL(string: "raycast://confetti")!), .link(URL(string: "https://example.com")!),
])
func everyActionHasAnIconWithTransparentCorners(action: Action) {
    let data = iconPixels(for: action, style())
    #expect(data.count == 3200)
    #expect(pixel(data, 0, 0) == transparent)
    let drawn = stride(from: 0, to: data.count, by: 2).count { [data[$0], data[$0 + 1]] != transparent }
    #expect(drawn > 200)
}

@Test func pixelsAreBigEndianAndBlendIntoTheTile() {
    // Premultiplied RGBA: opaque red, nothing, half-covered white, opaque magenta.
    let rgba: [UInt8] = [255, 0, 0, 255, 0, 0, 0, 0, 128, 128, 128, 128, 255, 0, 255, 255]
    let onBlack = boardPixels(rgba: rgba, on: "000000")
    #expect(Array(onBlack[0..<2]) == [0xF8, 0x00])
    #expect(Array(onBlack[2..<4]) == transparent)
    #expect(Array(onBlack[4..<6]) == [0x84, 0x10])
    #expect(Array(onBlack[6..<8]) != transparent, "real magenta must not turn into a hole")
    #expect(Array(boardPixels(rgba: rgba, on: "FFFFFF")[4..<6]) == [0xFF, 0xFF])
}

@MainActor
@Test func theMicIconChangesWhileMuted() {
    #expect(iconPixels(for: .toggleMic, style(isOn: true)) != iconPixels(for: .toggleMic, style()))
}

@MainActor
@Test func iconsTakeTheirSizeAndColor() {
    #expect(iconPixels(for: .spotify, style(size: 28)).count == 28 * 28 * 2)
    let red = iconPixels(for: .spotify, style(fill: "FFFFFF", ink: "FF0000"))
    #expect(pixel(red, 16, 20) == [0xF8, 0x00])
}
