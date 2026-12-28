import AppKit

/// Draws a `Design`. Everything is worked out with y going down and the place that clicks at (0, 0).
enum PointerArt {
    /// What macOS needs for one pointer. `images` holds one tall picture with every frame, for each scale.
    struct Shot { var size: CGSize, tip: CGPoint, frames: Int, pace: CGFloat, images: [CGImage] }

    private enum Dye { case main, second, plain(UInt32), line, shade(CGFloat) }
    private struct Form { var parts: [(CGPath, Dye)], image: CGImage?, box: CGRect, middle: CGPoint }

    // MARK: Shapes

    private static func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    /// Corners joined up, each one rounded off.
    private static func poly(_ c: [CGPoint], _ radius: CGFloat) -> CGPath {
        let p = CGMutablePath(), n = c.count
        p.move(to: at((c[0].x + c[n - 1].x) / 2, (c[0].y + c[n - 1].y) / 2))
        for i in 0..<n { p.addArc(tangent1End: c[i], tangent2End: c[(i + 1) % n], radius: radius) }
        p.closeSubpath(); return p
    }
    private static func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath { let r = min(r, w / 2, h / 2); return CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil) }
    private static func oval(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tall: CGFloat? = nil) -> CGPath { CGPath(ellipseIn: CGRect(x: x - r, y: y - (tall ?? r), width: 2 * r, height: 2 * (tall ?? r)), transform: nil) }
    private static func turned(_ p: CGPath, _ angle: CGFloat, _ x: CGFloat = 0, _ y: CGFloat = 0) -> CGPath { var t = CGAffineTransform(translationX: x, y: y).rotated(by: angle); return p.copy(using: &t)! }
    private static func joined(_ all: [CGPath]) -> CGPath { all.dropFirst().reduce(all[0]) { $0.union($1) } }
    static func starPoints(_ r: CGFloat, _ inner: CGFloat, _ points: Int, at c: CGPoint = .zero, turn: CGFloat = 0) -> [CGPoint] {
        (0..<points * 2).map { i in let a = turn + CGFloat(i) * .pi / CGFloat(points) - .pi / 2, d = i % 2 == 0 ? r : r * inner; return at(c.x + cos(a) * d, c.y + sin(a) * d) }
    }
    static func star(_ r: CGFloat, _ inner: CGFloat, _ points: Int, at c: CGPoint = .zero, turn: CGFloat = 0) -> CGPath { let p = CGMutablePath(); p.addLines(between: starPoints(r, inner, points, at: c, turn: turn)); p.closeSubpath(); return p }
    private static func cells(_ all: [(Int, Int)]) -> CGPath { let p = CGMutablePath(); for (x, y) in all { p.addRect(CGRect(x: x * 2, y: y * 2, width: 2, height: 2)) }; return p }

    private static var forms: [Shape: Form] = [:], lock = NSLock()
    private static func form(_ d: Design) -> Form {
        if d.shape.isImage {
            let image = d.shape == .emoji ? Emoji.image(d.emoji) : Pictures.frames(d.file).first ?? Emoji.image("🖼️")
            let k = (d.shape == .emoji ? 27 : 32) / CGFloat(max(image.width, image.height)), w = CGFloat(image.width) * k, h = CGFloat(image.height) * k
            let box = CGRect(x: -w * d.tipX, y: -h * d.tipY, width: w, height: h)
            return Form(parts: [], image: image, box: box, middle: at(box.midX, box.midY))
        }
        lock.lock(); defer { lock.unlock() }
        if let old = forms[d.shape] { return old }
        let parts = drawing(d.shape), box = parts.reduce(CGRect.null) { $0.union($1.0.boundingBoxOfPath) }
        let new = Form(parts: parts, image: nil, box: box, middle: d.shape.isCentred ? .zero : at(box.midX, box.midY))
        forms[d.shape] = new
        return new
    }
    private static func drawing(_ shape: Shape) -> [(CGPath, Dye)] {
        let lean = -CGFloat.pi / 4                          // from pointing up to pointing up and left
        switch shape {
        case .arrow: return [(poly([at(0, 0), at(0, 19.5), at(4.9, 15.1), at(8, 22.3), at(11.6, 20.7), at(8.4, 13.8), at(14.4, 13.6)], 1), .main)]
        case .slim: return [(poly([at(0, 0), at(0, 21.5), at(5.6, 16), at(13.6, 15.4)], 0.8), .main)]
        case .puffy: return [(poly([at(0, 0), at(0, 21.4), at(6.2, 16.8), at(9.4, 23.8), at(15, 21.2), at(11.6, 14.8), at(18.6, 13.8)], 2), .main)]
        case .dart: return [(poly([at(0, 0), at(6.4, 21), at(10.4, 10.4), at(21, 6.4)], 1.5), .main)]
        case .triangle: return [(poly([at(0, 0), at(4.6, 20), at(20, 4.6)], 2.2), .main)]
        case .pixel:
            let rows = ["o", "oo", "ooo", "oooo", "ooooo", "oooooo", "ooooooo", "oooooooo", "ooooo", "oo oo", "o  oo", "    oo", "    oo"]
            return [(cells(rows.enumerated().flatMap { y, r in r.enumerated().filter { $0.1 == "o" }.map { ($0.0, y) } }), .main)]
        case .hand:
            let glove = joined([round(-2.7, 0, 5.4, 17, 2.7), round(2.2, 7.4, 4.8, 10, 2.4), round(6.5, 8.4, 4.7, 10, 2.35), round(10.6, 10, 4.2, 9, 2.1), round(-2.7, 11.4, 17.5, 12.4, 5), turned(round(-2.3, -5.6, 4.6, 12, 2.3), -0.62, -3.6, 15.4)])
            let gaps = CGMutablePath(); for x in [2.45, 6.8, 10.9] as [CGFloat] { gaps.addPath(round(x - 0.45, 11, 0.9, 5, 0.45)) }
            return [(glove, .main), (gaps, .line), (round(-0.6, 22.6, 13.4, 4.8, 1.6), .second)]
        case .beam: return [(joined([round(-1.2, -9.5, 2.4, 19, 0.6), round(-4.8, -11, 5.2, 2.6, 1.3), round(-0.4, -11, 5.2, 2.6, 1.3), round(-4.8, 8.4, 5.2, 2.6, 1.3), round(-0.4, 8.4, 5.2, 2.6, 1.3)]), .main)]
        case .dot: return [(oval(0, 0, 7.5), .main)]
        case .ring: return [(oval(0, 0, 9).copy(strokingWithWidth: 3.6, lineCap: .round, lineJoin: .round, miterLimit: 1), .main), (oval(0, 0, 1.6), .second)]
        case .cross: return [(joined([round(-1.2, -13, 2.4, 8.5, 1.2), round(-1.2, 4.5, 2.4, 8.5, 1.2)]), .main), (joined([round(-13, -1.2, 8.5, 2.4, 1.2), round(4.5, -1.2, 8.5, 2.4, 1.2)]), .main), (oval(0, 0, 1.5), .second)]
        case .spinner: return (0..<8).map { i in let a = CGFloat(i) / 8 * 2 * .pi; return (oval(cos(a) * 9, sin(a) * 9, 1.2 + CGFloat(i) * 0.24), .main) }
        case .star: return [(poly(starPoints(13, 0.52, 5, at: at(9, 9), turn: lean), 1.3), .main)]
        case .heart:
            let r: CGFloat = 11, p = CGMutablePath(); p.move(to: .zero)
            p.addCurve(to: at(0, r * 1.3), control1: at(-r * 1.7, r * 1.1), control2: at(-r * 0.55, r * 2.1)); p.addCurve(to: .zero, control1: at(r * 0.55, r * 2.1), control2: at(r * 1.7, r * 1.1)); p.closeSubpath()
            return [(turned(p, lean), .main), (turned(turned(oval(0, 0, 1.6, 2.6), 0.5, -5, 14), lean), .shade(0.6))]
        case .bolt: return [(turned(poly([at(-6, 25), at(3.4, 11), at(-2.6, 11), at(0, 0), at(-11.4, 15), at(-5.2, 15), at(-10.6, 25)], 0.7), -1.12), .main)]
        case .drop:
            let p = CGMutablePath(); p.move(to: .zero); p.addCurve(to: at(8, 15.5), control1: at(1.6, 5.4), control2: at(8, 10)); p.addArc(center: at(0, 15.5), radius: 8, startAngle: 0, endAngle: .pi, clockwise: false); p.addCurve(to: .zero, control1: at(-8, 10), control2: at(-1.6, 5.4)); p.closeSubpath()
            return [(turned(p, lean), .main), (turned(turned(oval(0, 0, 1.5, 3), 0.35, -4, 16), lean), .shade(0.55))]
        case .diamond:
            let c = [at(0, 0), at(7.6, 9), at(0, 25), at(-7.6, 9)]
            return [(turned(poly(c, 0.9), lean), .main), (turned(poly([at(0, 1.4), at(6.6, 9), at(0, 23)], 0.3), lean), .second), (turned(poly([at(0, 1.4), at(-3, 9), at(3, 9)], 0.2), lean), .shade(0.45))]
        case .leaf:
            let p = CGMutablePath(); p.move(to: .zero); p.addCurve(to: at(0, 24), control1: at(11, 6), control2: at(11, 18)); p.addCurve(to: .zero, control1: at(-11, 18), control2: at(-11, 6)); p.closeSubpath()
            return [(turned(round(-0.9, 21, 1.8, 6.5, 0.9), lean), .second), (turned(p, lean), .main), (turned(joined([round(-0.6, 5, 1.2, 19, 0.6), turned(round(-0.5, 0, 1, 6, 0.5), -0.8, 0, 9.5).union(turned(round(-0.5, 0, 1, 6, 0.5), 0.8, 0, 9.5))]), lean), .second)]
        case .sword:
            var blade: [(Int, Int)] = [], light: [(Int, Int)] = []
            for i in 0..<9 { light.append((i, i)); if i > 0 { blade.append((i, i - 1)); blade.append((i - 1, i)) } }
            return [(cells(blade), .main), (cells(light), .main), (cells(light), .shade(0.6)), (cells((-2...2).map { (10 + $0 - 1, 10 - $0 - 1) }), .second), (cells([(10, 10), (11, 11), (12, 12)]), .plain(0x9A5B34)), (cells([(12, 13), (13, 12), (13, 13)]), .second)]
        case .wand:
            let stick = CGMutablePath(); stick.move(to: at(9, 10)); stick.addLine(to: at(23, 29.5)); let cap = CGMutablePath(); cap.move(to: at(20.8, 26.4)); cap.addLine(to: at(23, 29.5))
            return [(stick.copy(strokingWithWidth: 4.2, lineCap: .round, lineJoin: .round, miterLimit: 1), .second), (cap.copy(strokingWithWidth: 4.2, lineCap: .round, lineJoin: .round, miterLimit: 1), .main), (poly(starPoints(9.6, 0.52, 5, at: at(6.4, 6.4), turn: lean), 0.9), .main)]
        case .pencil:
            let body = poly([at(0, 0), at(3.8, 8.4), at(3.8, 33), at(-3.8, 33), at(-3.8, 8.4)], 0.7)
            func band(_ y0: CGFloat, _ y1: CGFloat, _ x0: CGFloat = -4, _ x1: CGFloat = 4) -> CGPath { turned(body.intersection(CGPath(rect: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), transform: nil)), lean) }
            return [(band(0, 9), .plain(0xF6D3A4)), (band(0, 3.4), .plain(0x2B2433)), (band(8.6, 27), .main), (band(8.6, 27, 1.4), .shade(-0.16)), (band(26.4, 29.4), .plain(0xC3CAD6)), (band(29.2, 34), .second)]
        case .paw:
            func put(_ p: CGPath) -> CGPath { turned(p, -0.55, 3.4, 5.4) }
            let toes = joined([oval(0, 0.8, 3.7, 2.9), oval(-4.9, -1.4, 1.55, 1.75), oval(0, -3.6, 1.6, 1.8), oval(4.9, -1.4, 1.55, 1.75)].enumerated().map { $0.0 == 0 ? turned($0.1, 0, 0, 2) : $0.1 })
            return [(put(joined([round(-5.6, 0, 11.2, 27, 5.6), oval(0, 0.7, 8.6, 7.9)])), .main), (put(toes), .second)]
        case .emoji, .picture: return []
        }
    }

    // MARK: Painting

    private static func dye(_ d: Design, _ u: CGFloat, _ t: CGFloat) -> (UInt32, CGFloat) {
        let flows = d.motion == .flow, v = u + (flows ? 1 - t : 0), w = v - v.rounded(.down)
        switch d.fill {
        case .solid, .glass:
            let gleam = flows ? max(0, 1 - abs(u - (t * 1.6 - 0.3)) * 6) * 0.75 : 0       // light running across it
            return (mix(d.a, d.a == 0xFFFFFF ? d.b : 0xFFFFFF, gleam), d.fill == .glass ? 0.3 + 0.5 * gleam : 1)
        case .fade: return (mix(d.a, d.b, flows ? 1 - abs(w * 2 - 1) : u), 1)
        case .split: return ((flows ? w : u) < 0.5 ? d.a : d.b, 1)
        case .stripes: let s = (flows ? u * 2.5 + 1 - t : u * 2.5); return (s - s.rounded(.down) < 0.5 ? d.a : d.b, 1)
        case .rainbow: return (hsb(flows ? v : u * 0.84, 0.72, 1), 1)
        }
    }
    private static func paint(_ d: Design, _ form: Form, _ t: CGFloat, _ frame: Int, _ g: CGContext, solid: Bool) {
        if var image = form.image {
            if d.shape == .picture { let all = Pictures.frames(d.file); if !all.isEmpty { image = all[frame % all.count] } }
            g.saveGState(); g.interpolationQuality = d.shape == .picture && max(image.width, image.height) <= 48 ? .none : .high
            g.translateBy(x: form.box.minX, y: form.box.maxY); g.scaleBy(x: 1, y: -1); g.draw(image, in: CGRect(origin: .zero, size: form.box.size)); g.restoreGState(); return
        }
        g.setShouldAntialias(!d.shape.isBlocky)
        let mains = form.parts.filter { if case .main = $0.1 { true } else { false } }.reduce(CGRect.null) { $0.union($1.0.boundingBoxOfPath) }, steps = 64
        // Stripes and halves run across the pointer, everything else along it
        let across = d.fill == .split && !d.shape.isCentred, from = across ? at(mains.minX, mains.maxY) : at(mains.minX, mains.minY), to = across ? at(mains.maxX, mains.minY) : at(mains.maxX, mains.maxY)
        var colours: [CGColor] = [], places: [CGFloat] = []
        for i in 0..<steps { let c = solid ? (0, 1) : dye(d, (CGFloat(i) + 0.5) / CGFloat(steps), t); for e in [0, 1] { colours.append(rgb(c.0, c.1)); places.append(CGFloat(i + e) / CGFloat(steps)) } }
        let blend = CGGradient(colorsSpace: sRGB, colors: colours as CFArray, locations: places)!
        for (path, dye) in form.parts {
            g.addPath(path)
            let thin: CGFloat = d.fill == .glass && !solid ? 0.45 : 1
            switch dye {
            case .main: g.saveGState(); g.clip(); g.drawLinearGradient(blend, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); g.restoreGState()
            case .second: g.setFillColor(rgb(d.b, thin)); g.fillPath()
            case .plain(let c): g.setFillColor(rgb(c, thin)); g.fillPath()
            case .line: g.setFillColor(rgb(d.line, d.outline > 0.2 ? 0.9 : 0)); g.fillPath()
            case .shade(let s): g.setFillColor(s > 0 ? rgb(0xFFFFFF, s) : rgb(0, -s)); g.fillPath()
            }
        }
        g.setShouldAntialias(true)
    }

    // MARK: Moving

    private static func moved(_ d: Design, _ form: Form, _ t: CGFloat) -> CGAffineTransform {
        let wave = sin(2 * .pi * t), tilt = CGAffineTransform(rotationAngle: CGFloat(d.tilt) * .pi / 180)
        let far = hypot(form.middle.x, form.middle.y), isCentred = far < 5, u = isCentred ? at(0, 1) : at(form.middle.x / far, form.middle.y / far)
        switch d.motion {
        case .still, .flow, .twinkle, .burn: return tilt
        case .pulse: let k = 1 + 0.09 * wave; return CGAffineTransform(scaleX: k, y: k).concatenating(tilt)
        case .wobble: return CGAffineTransform(rotationAngle: 0.17 * wave).concatenating(tilt)
        case .bounce: let h = 4.2 * (1 - abs(cos(.pi * t))); return CGAffineTransform(translationX: u.x * h, y: (isCentred ? -1 : 1) * u.y * h).concatenating(tilt)
        case .spin:
            if isCentred { return CGAffineTransform(rotationAngle: 2 * .pi * t).concatenating(tilt) }
            // Turns over like a coin on a stick, so the tip stays put
            let c = cos(2 * .pi * t), flat = abs(c) < 0.1 ? (c < 0 ? -0.1 : 0.1) : c, a = atan2(u.y, u.x)
            return CGAffineTransform(rotationAngle: -a).concatenating(CGAffineTransform(scaleX: 1, y: flat)).concatenating(CGAffineTransform(rotationAngle: a)).concatenating(tilt)
        }
    }
    private static let twinkles: [(CGFloat, CGFloat, CGFloat)] = [(1, 0.12, 0), (0.1, 0.86, 0.33), (1.06, 0.62, 0.66), (0.55, -0.06, 0.5)]
    /// Evenly scattered spots inside the shape for flames to start from.
    private static func sparks(_ form: Form) -> [CGPoint] {
        var out: [CGPoint] = [], i = 1
        func part(_ i: Int, _ base: Int) -> CGFloat { var f: CGFloat = 1, r: CGFloat = 0, i = i; while i > 0 { f /= CGFloat(base); r += f * CGFloat(i % base); i /= base }; return r }
        while out.count < 22, i < 400 {
            let p = at(form.box.minX + form.box.width * part(i, 2), form.box.minY + form.box.height * part(i, 3)); i += 1
            let inside = form.image == nil ? form.parts.contains { $0.0.contains(p) } : hypot((p.x - form.box.midX) / form.box.width, (p.y - form.box.midY) / form.box.height) < 0.45
            if inside { out.append(p) }
        }
        return out
    }

    static func frames(of d: Design) -> (Int, CGFloat) {
        let film = d.shape == .picture ? Pictures.frames(d.file).count : 1
        if film > 1 { return (film, Pictures.pace(d.file) * CGFloat(pow(4, 0.5 - d.speed))) }
        return d.motion == .still ? (1, 0) : (Pictures.most, 1.5 * CGFloat(pow(6, 0.5 - d.speed)) / CGFloat(Pictures.most))
    }
    /// How far the drawing reaches in every frame, at size 1, always taking in the place that clicks.
    private static func reach(_ d: Design, _ form: Form, _ n: Int) -> CGRect {
        var r = CGRect(x: -1, y: -1, width: 2, height: 2)
        for i in 0..<n { r = r.union(form.box.applying(moved(d, form, CGFloat(i) / CGFloat(n)))) }
        let edge = CGFloat(d.outline) + 1, glow = d.shine > 0 ? 3 + 9 * CGFloat(d.shine) : 0, shade: CGFloat = d.shadow > 0 ? 5.5 : 0
        r = r.insetBy(dx: -(edge + max(glow, shade)), dy: -(edge + max(glow, shade)))
        if d.motion == .burn { r = r.insetBy(dx: -4, dy: 0); r.origin.y -= 14; r.size.height += 14 }
        if d.motion == .twinkle { r = r.insetBy(dx: -4, dy: -4) }
        if !d.sticker.isEmpty { r = r.union(spot(d, form).insetBy(dx: -2, dy: -2)) }
        return r
    }
    /// Where the sticker goes: just past the far end.
    private static func spot(_ d: Design, _ form: Form) -> CGRect {
        let b = form.box.applying(CGAffineTransform(rotationAngle: CGFloat(d.tilt) * .pi / 180)), s: CGFloat = 13
        return CGRect(x: b.maxX - s * 0.35, y: b.maxY - s * 0.6, width: s, height: s)
    }

    /// The shape itself at size 1, with the clicking place at zero.
    static func box(_ d: Design) -> CGRect { form(d).box }

    /// Every frame (or `only` one), `scale` pixels to the point.
    static func draw(_ d: Design, scale: CGFloat, only: Int? = nil) -> (images: [CGImage], size: CGSize, tip: CGPoint, pace: CGFloat) {
        let form = form(d), (n, pace) = frames(of: d), area = reach(d, form, n), k = CGFloat(d.size)
        let size = CGSize(width: (area.width * k).rounded(.up), height: (area.height * k).rounded(.up)), tip = at(-area.minX * k, -area.minY * k)
        let w = Int((size.width * scale).rounded()), h = Int((size.height * scale).rounded()), px = scale * k, sparks = d.motion == .burn ? sparks(form) : []
        func ours(_ g: CGContext) { g.translateBy(x: 0, y: CGFloat(h)); g.scaleBy(x: px, y: -px); g.translateBy(x: -area.minX, y: -area.minY) }
        let images = (only.map { $0..<$0 + 1 } ?? 0..<n).map { i -> CGImage in
            let t = CGFloat(i) / CGFloat(n), move = moved(d, form, t), all = CGRect(x: 0, y: 0, width: w, height: h)
            func body(solid: Bool) -> CGImage { pixels(w, h) { g in ours(g); g.concatenate(move); paint(d, form, t, i, g, solid: solid) } }
            let isClear = d.fill == .glass && form.image == nil, art = body(solid: false), mask = isClear ? body(solid: true) : art
            // The outline is the shape itself, stamped all the way round in one colour
            let dressed = d.outline < 0.1 ? art : pixels(w, h) { g in
                let tinted = pixels(w, h) { g in g.draw(mask, in: all); g.setBlendMode(.sourceIn); g.setFillColor(rgb(d.line)); g.fill(all) }
                let r = d.shape.isBlocky ? max((CGFloat(d.outline) * px).rounded(), 1) : CGFloat(d.outline) * px, turns = d.shape.isBlocky ? 4 : r < 1.6 ? 8 : r < 4 ? 16 : 28
                for ring in r < 1.6 ? [1] : [1, 0.66, 0.33] as [CGFloat] { for j in 0..<turns { let a = 2 * .pi * CGFloat(j) / CGFloat(turns); g.draw(tinted, in: all.offsetBy(dx: (cos(a) * r * ring), dy: (sin(a) * r * ring))) } }
                if isClear { g.setBlendMode(.destinationOut); g.draw(mask, in: all); g.setBlendMode(.normal) }
                g.draw(art, in: all)
            }
            return pixels(w, h) { g in
                if !sparks.isEmpty {
                    g.saveGState(); ours(g)
                    let hot = mix(d.glow, 0xFFF3B0, 0.65), cool = mix(d.glow, 0xE0200A, 0.45)
                    for layer in 0..<3 { for (j, p) in sparks.enumerated() {
                        let life = (t + CGFloat(j) * 0.381966).truncatingRemainder(dividingBy: 1), q = p.applying(move), r = (4.6 - CGFloat(layer) * 1.3) * (1 - life * 0.86)
                        let sway = sin(2 * .pi * (life + CGFloat(j) * 0.27)) * 1.6
                        g.setFillColor(rgb([cool, d.glow, hot][layer], 0.95 * min(1, (1 - life) * 2.2)))
                        g.fillEllipse(in: CGRect(x: q.x + sway - r, y: q.y - life * (17 - CGFloat(layer) * 4) - r * 1.25, width: 2 * r, height: 2.5 * r))
                    } }
                    g.restoreGState()
                }
                // Only the glow and the shadow are wanted here, so what throws them stands outside the picture
                func cast(_ colour: CGColor, _ blur: CGFloat, _ down: CGFloat) { g.saveGState(); g.setShadow(offset: CGSize(width: CGFloat(w) * 2, height: -down), blur: blur, color: colour); g.draw(dressed, in: all.offsetBy(dx: -CGFloat(w) * 2, dy: 0)); g.restoreGState() }
                if d.shadow > 0 { cast(rgb(0, 0.75 * CGFloat(d.shadow)), 3 * px, px) }
                if d.shine > 0 { for _ in 0..<(d.shine > 0.6 ? 3 : 2) { cast(rgb(d.glow, 0.5 + 0.5 * CGFloat(d.shine)), (3 + 9 * CGFloat(d.shine)) * px, 0) } }
                if isClear { g.setBlendMode(.destinationOut); g.draw(mask, in: all); g.setBlendMode(.normal) }
                g.draw(dressed, in: all)
                ours(g)
                if !d.sticker.isEmpty {
                    let e = Emoji.image(d.sticker), box = spot(d, form), k = box.width / CGFloat(max(e.width, e.height)), s = CGSize(width: CGFloat(e.width) * k, height: CGFloat(e.height) * k)
                    g.saveGState(); g.interpolationQuality = .high; g.translateBy(x: box.midX, y: box.midY); g.scaleBy(x: 1, y: -1); g.setShadow(offset: CGSize(width: 0, height: -px * 0.6), blur: 1.6 * px, color: rgb(0, 0.5)); g.draw(e, in: CGRect(x: -s.width / 2, y: -s.height / 2, width: s.width, height: s.height)); g.restoreGState()
                }
                if d.motion == .twinkle {
                    let b = form.box.applying(move)
                    for (x, y, late) in twinkles {
                        let s = max(0, sin(2 * .pi * (t + late))); guard s > 0.08 else { continue }
                        let c = at(b.minX + b.width * x, b.minY + b.height * y)
                        g.addPath(star(5 * s, 0.24, 4, at: c)); g.setFillColor(rgb(mix(d.glow, 0xFFFFFF, 0.35))); g.fillPath(); g.addPath(star(3.2 * s, 0.26, 4, at: c)); g.setFillColor(rgb(0xFFFFFF)); g.fillPath()
                    }
                }
            }
        }
        return (images, size, tip, pace)
    }

    /// The way macOS wants it: frames stacked in one tall picture, at a few scales.
    static func shot(_ d: Design) -> Shot {
        let scales: [CGFloat] = frames(of: d).0 > 1 ? [1, 2] : [1, 2, 4]
        var out = Shot(size: .zero, tip: .zero, frames: 1, pace: 0, images: [])
        for s in scales {
            let r = draw(d, scale: s), n = r.images.count, w = r.images[0].width, h = r.images[0].height
            out.size = r.size; out.tip = r.tip; out.frames = n; out.pace = r.pace
            out.images.append(n == 1 ? r.images[0] : pixels(w, h * n) { g in for (i, f) in r.images.enumerated() { g.draw(f, in: CGRect(x: 0, y: h * (n - 1 - i), width: w, height: h)) } })
        }
        return out
    }
}
