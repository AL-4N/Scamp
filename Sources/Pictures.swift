import AppKit
import ImageIO

/// Pictures people bring themselves: anything macOS can open, GIFs, and .cur and .ani pointers made for Windows.
/// A copy is kept, so the original can be moved or thrown away.
enum Pictures {
    static var folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Scamp/Pictures", isDirectory: true)
    struct Film { var frames: [CGImage], pace: Double, tip: CGPoint? }        // tip in pixels, y going down
    private static var known: [String: [CGImage]] = [:], lock = NSLock()

    /// Reads a file and keeps a tidied copy. Gives back the copy's name, and where it clicks if the file says.
    static func bring(_ url: URL) -> (file: String, tip: CGPoint?)? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 40_000_000, let data = try? Data(contentsOf: url) else { return nil }
        return keep(data)
    }
    /// macOS turns down pointers with more frames than this.
    static let most = 24
    static func keep(_ data: Data) -> (file: String, tip: CGPoint?)? {
        guard var film = read(data), !film.frames.isEmpty else { return nil }
        if film.frames.count > most {                                        // long GIFs keep their length but skip frames
            let n = film.frames.count, keep = most; film.frames = (0..<keep).map { film.frames[$0 * n / keep] }; film.pace *= Double(n) / Double(keep)
        }
        // Trimmed to what's drawn in any frame, and no bigger than a pointer could ever need
        let box = film.frames.reduce(CGRect.null) { let b = $1.inked; return b.width > 0 ? $0.union(b) : $0 }
        guard !box.isNull, box.width >= 1 else { return nil }
        let limit = film.frames.count > 1 ? 192.0 : 384.0, k = min(1, limit / max(box.width, box.height)), w = max(Int((box.width * k).rounded()), 1), h = max(Int((box.height * k).rounded()), 1), n = film.frames.count
        let strip = pixels(w, h * n) { g in
            g.interpolationQuality = .high
            for (i, f) in film.frames.enumerated() { if let part = f.cropping(to: box) { g.draw(part, in: CGRect(x: 0, y: h * (n - 1 - i), width: w, height: h)) } }
        }
        let name = "\(UUID().uuidString)_\(n)_\(Int((film.pace * 1000).rounded())).png"
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let out = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, strip, nil)
        guard CGImageDestinationFinalize(out) else { return nil }
        return (name, film.tip.map { CGPoint(x: min(max(($0.x - box.minX) / box.width, 0), 1), y: min(max(($0.y - box.minY) / box.height, 0), 1)) })
    }
    private static func facts(_ file: String) -> (Int, Double) { let p = file.dropLast(4).split(separator: "_"); return p.count == 3 ? (max(Int(p[1]) ?? 1, 1), (Double(p[2]) ?? 100) / 1000) : (1, 0.1) }
    static func pace(_ file: String) -> CGFloat { min(max(facts(file).1, 0.02), 1) }
    static func frames(_ file: String) -> [CGImage] {
        guard !file.isEmpty else { return [] }
        lock.lock(); defer { lock.unlock() }
        if let old = known[file] { return old }
        guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(file) as CFURL, nil), let strip = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [] }
        let n = facts(file).0, h = strip.height / n
        let all = (0..<n).compactMap { strip.cropping(to: CGRect(x: 0, y: h * $0, width: strip.width, height: h)) }.map { f in pixels(f.width, f.height) { $0.draw(f, in: f.whole) } }
        if known.count > 12 { known = [:] }
        known[file] = all
        return all
    }

    // MARK: Reading

    static func read(_ data: Data) -> Film? {
        if data.prefix(4) == Data("RIFF".utf8), data.count > 12, data.subdata(in: 8..<12) == Data("ACON".utf8) { return ani([UInt8](data)) }
        if data.count > 22, data[data.startIndex] == 0, data[data.startIndex + 1] == 0, data[data.startIndex + 2] == 2 { return cur([UInt8](data)) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let n = CGImageSourceGetCount(source), type = CGImageSourceGetType(source) as String? ?? ""
        let moves = n > 1 && ["gif", "png", "webp", "heics"].contains { type.contains($0) }
        guard moves else { return biggest(source).map { Film(frames: [$0], pace: 0.1, tip: nil) } }
        var frames: [CGImage] = [], whole = 0.0
        for i in 0..<min(n, 600) {
            if let f = CGImageSourceCreateThumbnailAtIndex(source, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512] as CFDictionary) { frames.append(f) }
            let all = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [String: Any] ?? [:]
            let d = [kCGImagePropertyGIFDictionary, kCGImagePropertyPNGDictionary, kCGImagePropertyWebPDictionary, kCGImagePropertyHEICSDictionary].compactMap { all[$0 as String] as? [String: Any] }.first ?? [:]
            let wait = (d["UnclampedDelayTime"] as? Double).flatMap { $0 > 0 ? $0 : nil } ?? d["DelayTime"] as? Double ?? 0.1
            whole += wait < 0.011 ? 0.1 : wait
        }
        return frames.isEmpty ? nil : Film(frames: frames, pace: whole / Double(frames.count), tip: nil)
    }
    private static func biggest(_ source: CGImageSource) -> CGImage? {
        let i = (0..<CGImageSourceGetCount(source)).max { size(source, $0) < size(source, $1) } ?? 0
        return CGImageSourceCreateThumbnailAtIndex(source, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 512] as CFDictionary)
    }
    private static func size(_ s: CGImageSource, _ i: Int) -> Int { (CGImageSourceCopyPropertiesAtIndex(s, i, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth] as? Int ?? 0 }
    private static func number(_ b: [UInt8], _ i: Int, _ n: Int) -> Int { i + n <= b.count ? (0..<n).reduce(0) { $0 | Int(b[i + $1]) << (8 * $1) } : 0 }

    /// A Windows pointer is an icon with a different number at the front, and says where it clicks.
    private static func cur(_ bytes: [UInt8]) -> Film? {
        let n = number(bytes, 4, 2)
        guard n > 0, n < 64, bytes.count >= 6 + 16 * n else { return nil }
        func wide(_ i: Int) -> Int { let w = Int(bytes[6 + 16 * i]); return w == 0 ? 256 : w }
        let best = (0..<n).max { wide($0) < wide($1) }!, tip = CGPoint(x: number(bytes, 6 + 16 * best + 4, 2), y: number(bytes, 6 + 16 * best + 6, 2))
        let from = number(bytes, 6 + 16 * best + 12, 4), long = number(bytes, 6 + 16 * best + 8, 4)
        guard from >= 0, long > 0, from + long <= bytes.count else { return nil }
        // Just the best one, as an icon: macOS reads those
        var icon: [UInt8] = [0, 0, 1, 0, 1, 0] + bytes[(6 + 16 * best)..<(6 + 16 * best + 16)]
        icon[10] = 1; icon[11] = 0; let deep = number(bytes, from, 4) == 40 ? number(bytes, from + 14, 2) : 32; icon[12] = UInt8(deep & 255); icon[13] = 0
        icon[18] = 22; icon[19] = 0; icon[20] = 0; icon[21] = 0
        icon += bytes[from..<(from + long)]
        guard let source = CGImageSourceCreateWithData(Data(icon) as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return Film(frames: [image], pace: 0.1, tip: tip)
    }
    /// A moving one: a list of still ones, how long each stays, and sometimes the order to show them in.
    private static func ani(_ b: [UInt8]) -> Film? {
        var stills: [Film] = [], rates: [Int] = [], order: [Int] = [], rate = 6
        func walk(_ from: Int, _ to: Int) {
            var i = from
            while i + 8 <= to {
                let name = String(decoding: b[i..<(i + 4)], as: UTF8.self), long = number(b, i + 4, 4), start = i + 8, end = min(start + long, to)
                guard long >= 0, end >= start else { return }
                switch name {
                case "LIST": if start + 4 <= end { walk(start + 4, end) }
                case "anih": rate = max(number(b, start + 28, 4), 1)
                case "rate": rates = stride(from: start, to: end - 3, by: 4).map { number(b, $0, 4) }
                case "seq ": order = stride(from: start, to: end - 3, by: 4).map { number(b, $0, 4) }
                case "icon": if let f = cur(Array(b[start..<end])) { stills.append(f) }
                default: break
                }
                i = start + long + long % 2
            }
        }
        walk(12, b.count)
        guard !stills.isEmpty else { return nil }
        let steps = (order.isEmpty ? Array(stills.indices) : order).filter { stills.indices.contains($0) }.prefix(600), times = rates.isEmpty ? [rate] : rates
        return Film(frames: steps.map { stills[$0].frames[0] }, pace: Double(times.reduce(0, +)) / Double(times.count) / 60, tip: stills[0].tip)
    }
}
