import Foundation
import Testing
@testable import NerdDeckCore

private func overlap(_ a: Box, _ b: Box) -> Bool {
    a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
}

private func contrast(_ a: String, _ b: String) -> Double {
    func light(_ color: String) -> Double {
        let value = Int(color, radix: 16)!
        let parts = [value >> 16, value >> 8 & 0xFF, value & 0xFF].map { part -> Double in
            let part = Double(part) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }
    let (high, low) = (max(light(a), light(b)), min(light(a), light(b)))
    return (high + 0.05) / (low + 0.05)
}

@Test func thereAreSixLayoutsAndFiveThemes() {
    #expect(Layout.all.map(\.name) == ["Today", "Side rail", "Big clock", "Meeting first", "Big buttons", "Split"])
    #expect(Theme.all.map(\.name) == ["Midnight", "Paper", "Amber", "Mono", "Ocean"])
}

@Test(arguments: Layout.all)
func aLayoutFillsTheScreenWithoutOverlaps(layout: Layout) {
    let boxes = layout.buttons + [layout.meeting, layout.claude, layout.clock] + (layout.song.map { [$0] } ?? [])
    #expect(layout.buttons.count == mostButtons)
    for (index, box) in boxes.enumerated() {
        #expect(box.x >= 0 && box.y >= 0 && box.x + box.width <= 320 && box.y + box.height <= 240)
        for other in boxes[(index + 1)...] { #expect(!overlap(box, other), "\(box) \(other)") }
    }
    #expect(boxes.reduce(0) { $0 + $1.width * $1.height } == 320 * 240)
}

@Test(arguments: Layout.all)
func everythingTappableIsBigEnough(layout: Layout) {
    for box in layout.buttons + [layout.meeting, layout.claude] {
        #expect(box.width >= 80 && box.height >= 50)
    }
}

@Test(arguments: Theme.all)
func everyTextIsReadable(theme: Theme) {
    for color in [theme.text, theme.dim, theme.link, theme.soon, theme.now, theme.playing, theme.paused] {
        #expect(contrast(color, theme.background) >= 4.5, "\(color)")
    }
    for color in [theme.text, theme.soft] { #expect(contrast(color, theme.top) >= 4.5, "\(color)") }
    #expect(theme.buttons.count == mostButtons)
    for button in theme.buttons {
        #expect(contrast(button.ink, button.fill) >= 4.5, "\(button)")
        #expect(contrast(button.icon, button.fill) >= 4.5, "\(button)")
    }
}

@Test(arguments: [ButtonStatus.done, .failed, .on, .confirm])
func everyResultIsReadableAndTheSameInEveryTheme(status: ButtonStatus) {
    let colors = Theme.all.map { $0.colors(ofButton: 0, custom: nil, status: status) }
    #expect(Set(colors.map(\.fill)).count == 1)
    #expect(contrast(colors[0].ink, colors[0].fill) >= 4.5)
}

@Test func aButtonsOwnColorWins() {
    #expect(Theme.paper.colors(ofButton: 0, custom: "4A154B", status: .none)
        == ButtonColors(fill: "4A154B", ink: "FFFFFF", icon: "FFFFFF", border: nil))
    #expect(Theme.midnight.colors(ofButton: 0, custom: "FFE066", status: .running).ink == "111111")
    #expect(Theme.ocean.colors(ofButton: 2, custom: nil, status: .none) == Theme.ocean.buttons[2])
}

@Test func lowButtonsGetSmallIcons() {
    #expect(Layout.today.iconSize(ofButton: 0) == 40)
    #expect(Layout.bigClock.iconSize(ofButton: 3) == 28)
}
