import AppKit

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UInt32 {
    func part(_ shift: UInt32) -> UInt32 { UInt32((CGFloat(a >> shift & 255) * (1 - t) + CGFloat(b >> shift & 255) * t).rounded()) << shift }
    return part(16) | part(8) | part(0)
}
func hsb(_ h: CGFloat, _ s: CGFloat, _ b: CGFloat) -> UInt32 {
    func part(_ n: CGFloat) -> UInt32 { let k = (n + (h - h.rounded(.down)) * 6).truncatingRemainder(dividingBy: 6); return UInt32((b * (1 - s * max(0, min(k, 4 - k, 1))) * 255).rounded()) }
    return part(5) << 16 | part(3) << 8 | part(1)
}
func parts(_ hex: UInt32) -> (h: CGFloat, s: CGFloat, b: CGFloat) {
    let r = CGFloat(hex >> 16 & 255) / 255, g = CGFloat(hex >> 8 & 255) / 255, b = CGFloat(hex & 255) / 255, top = max(r, g, b), d = top - min(r, g, b)
    guard d > 0 else { return (0, 0, top) }
    let h = top == r ? (g - b) / d : top == g ? 2 + (b - r) / d : 4 + (r - g) / d
    return ((h / 6 + 1).truncatingRemainder(dividingBy: 1), d / top, top)
}
extension NSColor {
    convenience init(hex: UInt32) { self.init(cgColor: rgb(hex))! }
    var hex: UInt32 { let c = usingColorSpace(.sRGB) ?? .black; func p(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }; return p(c.redComponent) << 16 | p(c.greenComponent) << 8 | p(c.blueComponent) }
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
/// A see-through picture in pixels, with y going up.
func pixels(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let g = CGContext(data: nil, width: max(w, 1), height: max(h, 1), bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    draw(g)
    return g.makeImage()!
}
func picture(_ size: CGSize, scale: CGFloat, _ draw: (CGContext) -> Void) -> CGImage {
    pixels(Int((size.width * scale).rounded()), Int((size.height * scale).rounded())) { $0.scaleBy(x: scale, y: scale); draw($0) }
}
extension CGImage {
    var whole: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }
    /// The part that isn't see-through, with y going down.
    var inked: CGRect {
        let w = width, h = height; var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!.draw(self, in: whole) }
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { for x in 0..<w where bytes[y * w + x] > 8 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        return x1 < 0 ? .zero : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }
}

/// Emoji as pictures, trimmed to what's drawn.
enum Emoji {
    private static var known: [String: CGImage] = [:], lock = NSLock()
    static func image(_ text: String) -> CGImage {
        lock.lock(); defer { lock.unlock() }
        if let old = known[text] { return old }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text.isEmpty ? "✨" : text, attributes: [.font: NSFont.systemFont(ofSize: 128, weight: .heavy), .foregroundColor: NSColor.black]))
        let raw = pixels(260, 220) { g in g.textPosition = CGPoint(x: 30, y: 50); CTLineDraw(line, g) }, box = raw.inked
        let new = box.width > 2 ? raw.cropping(to: box)! : raw
        if known.count > 80 { known = [:] }
        known[text] = new
        return new
    }
}
