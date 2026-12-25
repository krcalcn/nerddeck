import AppKit
import NerdDeckCore

/// A square picture in the board's pixel format, blended into the button's color.
@MainActor
public func iconPixels(for action: Action, _ style: IconStyle) -> Data {
    boardPixels(rgba: draw(image(for: action, style), size: style.size), on: style.fill)
}

@MainActor
private func image(for action: Action, _ style: IconStyle) -> NSImage {
    let symbol: String
    switch action {
    case .app(let name):
        if let url = appURL(named: name) { return NSWorkspace.shared.icon(forFile: url.path) }
        symbol = "questionmark.app"
    case .script: symbol = "terminal.fill"
    case .shortcut: symbol = "keyboard.fill"
    case .toggleMic: symbol = style.isOn ? "mic.slash.fill" : "mic.fill"
    case .spotify: symbol = "play.fill"
    case .focus: symbol = "timer"
    case .link(let url): symbol = url.absoluteString.contains("confetti") ? "party.popper.fill" : "link"
    }
    let look = NSImage.SymbolConfiguration(pointSize: 28, weight: .medium)
        .applying(.init(paletteColors: [color(style.ink)]))
    return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) ?? NSImage()
}

private func color(_ hex: String) -> NSColor {
    let value = Int(hex, radix: 16) ?? 0xFFFFFF
    func part(_ shift: Int) -> CGFloat { CGFloat(value >> shift & 0xFF) / 255 }
    return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
}

/// Premultiplied RGBA, four bytes per pixel, top row first.
@MainActor
private func draw(_ image: NSImage, size iconSize: Int) -> [UInt8] {
    var pixels = [UInt8](repeating: 0, count: iconSize * iconSize * 4)
    let side = CGFloat(iconSize)
    let scale = min(side / max(image.size.width, 1), side / max(image.size.height, 1))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let frame = CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height)
    pixels.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress, width: iconSize, height: iconSize, bitsPerComponent: 8, bytesPerRow: iconSize * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        context.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: frame)
        NSGraphicsContext.restoreGraphicsState()
    }
    return pixels
}

private let transparentPixel: UInt16 = 0xF81F
private let nearlyTransparentPixel: UInt16 = 0xF81E

func boardPixels(rgba: [UInt8], on color: String) -> Data {
    let button = Int(color, radix: 16) ?? 0
    let background = [(button >> 16) & 0xFF, (button >> 8) & 0xFF, button & 0xFF]
    var out = Data(capacity: rgba.count / 2)
    for start in stride(from: 0, to: rgba.count, by: 4) {
        let alpha = Int(rgba[start + 3])
        var pixel = transparentPixel
        if alpha >= 16 {
            let mixed = (0..<3).map { min(255, Int(rgba[start + $0]) + background[$0] * (255 - alpha) / 255) }
            pixel = UInt16((mixed[0] >> 3) << 11 | (mixed[1] >> 2) << 5 | mixed[2] >> 3)
            if pixel == transparentPixel { pixel = nearlyTransparentPixel }
        }
        out.append(UInt8(pixel >> 8))
        out.append(UInt8(pixel & 0xFF))
    }
    return out
}
