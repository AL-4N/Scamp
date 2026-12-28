import AppKit

/// Throws little pictures about. Each one is given its whole life when it's born and macOS plays that by
/// itself, so nothing has to run here for every frame.
final class Spray {
    private let host: CALayer, limit: Int
    private var layers: [CALayer] = [], next = 0
    private struct Key: Hashable { let bit: Bit, colour: UInt32, size: Int }
    private var pictures: [Key: CGImage] = [:]
    var scale: CGFloat = 2 { didSet { if scale != oldValue { pictures = [:] } } }
    private(set) var born = 0
    /// When the last one will be gone.
    private(set) var until = 0.0

    init(on host: CALayer, limit: Int) { self.host = host; self.limit = limit }

    private func picture(_ bit: Bit, _ colour: UInt32, _ size: CGFloat) -> CGImage {
        let key = Key(bit: bit, colour: colour, size: Int(size.rounded(.up)))
        if let old = pictures[key] { return old }
        if pictures.count > 200 { pictures = [:] }
        let new = bit.image(colour, size: CGFloat(key.size), scale: scale)
        pictures[key] = new
        return new
    }
    private func layer(_ life: Double) -> CALayer {
        born += 1; until = max(until, CACurrentMediaTime() + life)
        if layers.count < limit { let l = CALayer(); l.opacity = 0; l.contentsGravity = .resizeAspect; l.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull(), "transform": NSNull(), "opacity": NSNull(), "backgroundColor": NSNull(), "cornerRadius": NSNull()]; host.addSublayer(l); layers.append(l); return l }
        next = (next + 1) % limit
        return layers[next]
    }

    private static let slowStart = CAMediaTimingFunction(name: .easeIn), slowEnd = CAMediaTimingFunction(name: .easeOut), even = CAMediaTimingFunction(name: .linear)
    /// Left in place once it's over, when the layer is see-through anyway: tidying each one up would wake this app every time one fades.
    private func begin(_ group: CAAnimationGroup, _ life: Double, on l: CALayer) { group.duration = life; group.isRemovedOnCompletion = false; l.add(group, forKey: "life") }

    struct Flight { var by = CGVector.zero, fall: CGFloat = 0, turn: CGFloat = 0, spin: CGFloat = 0, grow: (CGFloat, CGFloat) = (1, 0.2), life = 0.6, solid: Float = 1 }

    func throwBit(_ bit: Bit, _ colour: UInt32, at p: CGPoint, size: CGFloat, _ f: Flight) { throwImage(picture(bit, colour, size), at: p, size: CGSize(width: size, height: size), f) }
    /// `by` is how far it ends up from where it started; `fall` pulls it down more the longer it lives.
    func throwImage(_ image: CGImage, at p: CGPoint, size: CGSize, _ f: Flight) {
        let l = layer(f.life)
        l.contents = image; l.contentsScale = scale; l.backgroundColor = nil; l.cornerRadius = 0
        l.bounds = CGRect(origin: .zero, size: size); l.position = p
        func anim(_ path: String, _ from: Any, _ to: Any, _ curve: CAMediaTimingFunction) -> CABasicAnimation { let a = CABasicAnimation(keyPath: path); a.fromValue = from; a.toValue = to; a.timingFunction = curve; a.duration = f.life; return a }
        // Only what really changes: with hundreds in the air, each part left out is one less for macOS to work out every frame
        var all: [CAAnimation] = [anim("transform.scale", f.grow.0, f.grow.1, Self.slowStart)]
        if f.by != .zero { all.append(anim("position", p, CGPoint(x: p.x + f.by.dx, y: p.y + f.by.dy), Self.slowEnd)) }
        if f.spin != 0 || f.turn != 0 { all.append(anim("transform.rotation.z", f.turn, f.turn + f.spin, Self.even)) }
        if f.fall != 0 { let a = anim("position.y", 0, -f.fall, Self.slowStart); a.isAdditive = true; all.append(a) }
        let fade = CAKeyframeAnimation(keyPath: "opacity"); fade.values = [f.solid, f.solid, 0]; fade.keyTimes = [0, 0.55, 1]; fade.duration = f.life; all.append(fade)
        let group = CAAnimationGroup(); group.animations = all; begin(group, f.life, on: l)
    }
    /// A stretch of ribbon from one point to another.
    func stroke(_ a: CGPoint, _ b: CGPoint, _ colour: UInt32, width: CGFloat, life: Double, solid: Float = 0.9) {
        let l = layer(life), d = CGPoint(x: b.x - a.x, y: b.y - a.y), long = hypot(d.x, d.y)
        l.contents = nil; l.backgroundColor = rgb(colour); l.cornerRadius = width / 2
        l.bounds = CGRect(x: 0, y: 0, width: long + width, height: width); l.position = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let angle = atan2(d.y, d.x)
        let thin = CABasicAnimation(keyPath: "transform"); thin.fromValue = CATransform3DMakeRotation(angle, 0, 0, 1); thin.toValue = CATransform3DScale(CATransform3DMakeRotation(angle, 0, 0, 1), 1, 0.05, 1)
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = solid; fade.toValue = solid * 0.35
        let group = CAAnimationGroup(); group.animations = [thin, fade]; begin(group, life, on: l)
    }
    /// A crooked line, like a spark jumping.
    func zap(_ a: CGPoint, _ b: CGPoint, _ colour: UInt32, width: CGFloat, wild: CGFloat, life: Double) {
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y), long = max(hypot(d.x, d.y), 0.1), n = min(max(Int(long / 11), 2), 7); var from = a
        for i in 1...n {
            let t = CGFloat(i) / CGFloat(n), off = i == n ? 0 : CGFloat.random(in: -wild...wild), to = CGPoint(x: a.x + d.x * t - d.y / long * off, y: a.y + d.y * t + d.x / long * off)
            stroke(from, to, colour, width: width, life: life, solid: 1); stroke(from, to, 0xFFFFFF, width: width * 0.4, life: life * 0.8, solid: 1); from = to
        }
    }
    func clear() { layers.forEach { $0.removeAllAnimations() }; until = 0 }
}

/// Turns movement and clicks into things to throw, following a look's settings.
final class Emitter {
    let spray: Spray
    var look = Look()
    /// The pointer itself, for the trail that leaves copies of it behind.
    var ghost: (image: CGImage, size: CGSize, tip: CGPoint)?
    private var owed: CGFloat = 0, travelled: CGFloat = 0, foot: CGFloat = 1
    init(_ spray: Spray) { self.spray = spray }

    private func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { .random(in: a...b) }
    /// A slider's middle means the usual amount, and its ends a third or three times that.
    static func times(_ v: Double, _ most: Double = 3) -> CGFloat { CGFloat(pow(most, v * 2 - 1)) }

    private func colour(_ ink: Ink, _ offset: CGFloat = 0) -> UInt32 {
        let d = look[.arrow]
        if ink.kind == .rainbow || ink.kind == .pointer && d.fill == .rainbow { return hsb(((travelled / 900 + offset).truncatingRemainder(dividingBy: 1) * 18).rounded(.down) / 18, 0.62, 1) }
        let two = ink.kind == .own ? (ink.a, ink.b) : [.fade, .split, .stripes].contains(d.fill) ? (d.a, d.b) : (d.a, d.a)
        let u = travelled / 420 + offset, w = abs((u - u.rounded(.down)) * 2 - 1)        // back and forth between the two
        return mix(two.0, two.1, (w * 6).rounded() / 6)
    }

    func trail(from a: CGPoint, to b: CGPoint) {
        let s = look.trail, d = CGPoint(x: b.x - a.x, y: b.y - a.y), far = hypot(d.x, d.y)
        guard s.kind != .off, far > 0 else { return }
        travelled += far
        let k = Self.times(s.size), life = Double(Self.times(s.lasts)), wide = s.spread < 0.02 ? 0 : Self.times(s.spread, 4), lift = CGFloat(s.drift * 2 - 1) * 80
        if s.kind == .ribbon {
            spray.stroke(a, b, colour(s.ink), width: 9 * k, life: 0.42 * life); spray.stroke(a, b, 0xFFFFFF, width: 2.6 * k, life: 0.3 * life, solid: 0.8); return
        }
        if s.kind == .zap {
            owed += far; guard owed > 12 else { return }; owed = 0
            spray.zap(a, b, colour(s.ink), width: 3.2 * k, wild: 7 * wide, life: 0.3 * life); return
        }
        let base: CGFloat = switch s.kind { case .off, .ribbon, .zap: 1; case .fire: 7; case .dots: 6; case .sparkle, .pixels: 13; case .smoke: 11; case .bubbles: 24; case .hearts, .snow: 26; case .notes, .rings, .emoji, .echo: 30; case .paws: 34 }
        // A very quick swipe is spread more thinly instead of stopping short
        let gap = max(base / Self.times(s.amount) * ([.paws, .echo, .rings].contains(s.kind) ? max(k, 0.6) : 1), 2.5, far / 22)
        owed = min(owed, gap) + far
        while owed >= gap {
            owed -= gap
            let t = 1 - min(owed / far, 1), p = CGPoint(x: a.x + d.x * t, y: a.y + d.y * t)
            func near(_ n: CGFloat) -> CGPoint { CGPoint(x: p.x + r(-n, n) * wide, y: p.y + r(-n, n) * wide) }
            func by(_ x: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGVector { CGVector(dx: r(-x, x) * wide, dy: r(low, high) + lift) }
            func c(_ o: CGFloat = 0) -> UInt32 { colour(s.ink, o > 0 ? r(0, o) : 0) }
            func lives(_ a: CGFloat, _ b: CGFloat) -> Double { Double(r(a, b)) * life }
            switch s.kind {
            case .sparkle: spray.throwBit(.star, c(0.12), at: near(7), size: r(7, 17) * k, .init(by: by(14, -10, 8), fall: r(10, 34), turn: r(0, 1.5), spin: r(-1.5, 1.5), life: lives(0.45, 0.95)))
            case .fire:
                let hot = s.ink.kind == .rainbow ? [0xFFD23E, 0xFF8A2A, 0xFF4A1C, 0xFF6A1A][Int(r(0, 3.99))] as UInt32 : c(1)
                spray.throwBit(.glow, hot, at: near(4), size: r(16, 30) * k, .init(by: by(10, 26, 66), grow: (1, 0.1), life: lives(0.35, 0.7), solid: 0.85))
            case .bubbles: spray.throwBit(.bubble, c(0.2), at: near(6), size: r(8, 20) * k, .init(by: by(16, 36, 90), grow: (0.5, 1.15), life: lives(0.8, 1.5)))
            case .hearts: spray.throwBit(.heart, c(0.12), at: near(2), size: r(10, 18) * k, .init(by: by(14, 24, 60), turn: r(-0.4, 0.4), grow: (0.7, 1), life: lives(0.7, 1.2)))
            case .pixels: let g = 6 * max(k, 0.5); spray.throwBit(.square, c(0.15), at: CGPoint(x: (p.x / g).rounded() * g, y: (p.y / g).rounded() * g), size: [6, 8, 10][Int(r(0, 2.99))] * k, .init(by: by(20, 0, 16), fall: r(40, 110), grow: (1, 0.6), life: lives(0.5, 0.95)))
            case .paws:
                let angle = atan2(d.y, d.x); foot = -foot
                spray.throwBit(.paw, c(), at: CGPoint(x: p.x - sin(angle) * 8 * foot * k * min(wide, 2), y: p.y + cos(angle) * 8 * foot * k * min(wide, 2)), size: 15 * k, .init(by: CGVector(dx: 0, dy: lift), turn: angle - .pi / 2, grow: (1, 0.95), life: 1.7 * life))
            case .snow: spray.throwBit(.snow, c(1), at: near(9), size: r(9, 19) * k, .init(by: by(22, -34, -8), fall: r(10, 40), turn: r(0, 1), spin: r(-1.6, 1.6), grow: (0.8, 0.7), life: lives(1, 1.9)))
            case .smoke: spray.throwBit(.puff, c(1), at: near(4), size: r(22, 38) * k, .init(by: by(18, 20, 60), spin: r(-0.5, 0.5), grow: (0.45, 1.5), life: lives(0.8, 1.5), solid: 0.8))
            case .notes: spray.throwBit(.note, c(0.3), at: near(6), size: r(13, 21) * k, .init(by: by(18, 26, 66), turn: r(-0.3, 0.3), spin: r(-0.6, 0.6), grow: (0.6, 1), life: lives(0.8, 1.3)))
            case .dots: spray.throwBit(.dot, c(), at: near(s.spread > 0.5 ? CGFloat(s.spread - 0.5) * 10 : 0), size: 11 * k, .init(by: CGVector(dx: 0, dy: lift), grow: (1, 0.05), life: 0.55 * life))
            case .rings: spray.throwBit(.ring, c(), at: near(s.spread > 0.5 ? CGFloat(s.spread - 0.5) * 12 : 0), size: 34 * k, .init(by: CGVector(dx: 0, dy: lift), grow: (0.15, 1), life: 0.7 * life))
            case .echo: if let ghost { spray.throwImage(ghost.image, at: CGPoint(x: p.x - (ghost.tip.x - ghost.size.width / 2) * k, y: p.y + (ghost.tip.y - ghost.size.height / 2) * k), size: CGSize(width: ghost.size.width * k, height: ghost.size.height * k), .init(by: CGVector(dx: 0, dy: lift), grow: (1, 0.85), life: 0.55 * life, solid: 0.5)) }
            case .emoji: spray.throwImage(Emoji.image(s.emoji), at: near(5), size: CGSize(width: 18 * k, height: 18 * k), .init(by: by(18, 8, 44), fall: r(0, 30), turn: r(-0.4, 0.4), spin: r(-0.9, 0.9), grow: (0.7, 0.9), life: lives(0.7, 1.2)))
            case .off, .ribbon, .zap: break
            }
        }
    }

    func click(at p: CGPoint) {
        let s = look.click, k = Self.times(s.size), life = Double(Self.times(s.lasts)), reach = Self.times(s.reach), n = max(Int(12 * Self.times(s.amount)), 3)
        guard s.kind != .off else { return }
        travelled += 90
        func round(_ i: Int, _ of: Int, _ far: ClosedRange<CGFloat>) -> CGVector { let a = 2 * .pi * (CGFloat(i) + r(-0.3, 0.3)) / CGFloat(max(of, 1)), d = r(far.lowerBound, far.upperBound) * reach; return CGVector(dx: cos(a) * d, dy: sin(a) * d) }
        func c(_ o: CGFloat = 0) -> UInt32 { colour(s.ink, o > 0 ? r(0, o) : 0) }
        func lives(_ a: CGFloat, _ b: CGFloat) -> Double { Double(r(a, b)) * life }
        let few = max(n * 2 / 3, 2)
        switch s.kind {
        case .off: break
        case .ring: spray.throwBit(.ring, c(), at: p, size: 64 * reach, .init(grow: (0.12, 1), life: 0.45 * life)); spray.throwBit(.ring, colour(s.ink, 0.3), at: p, size: 40 * reach, .init(grow: (0.1, 1), life: 0.36 * life))
        case .ripple: for i in 0..<max(min(n / 3, 9), 2) { spray.throwBit(.ring, colour(s.ink, CGFloat(i) * 0.14), at: p, size: (34 + 26 * CGFloat(i)) * reach, .init(grow: (0.04, 1), life: (0.5 + 0.16 * Double(i)) * life, solid: 0.9)) }
        case .burst: for i in 0..<n { let v = round(i, n, 30...44), u = CGPoint(x: p.x + v.dx * 0.35, y: p.y + v.dy * 0.35); spray.stroke(u, CGPoint(x: p.x + v.dx, y: p.y + v.dy), colour(s.ink, CGFloat(i) / CGFloat(n)), width: 3.4 * k, life: 0.34 * life) }
        case .zap: for i in 0..<max(n / 2, 3) { let v = round(i, max(n / 2, 3), 34...62); spray.zap(CGPoint(x: p.x + v.dx * 0.12, y: p.y + v.dy * 0.12), CGPoint(x: p.x + v.dx, y: p.y + v.dy), c(1), width: 3 * k, wild: 8 * k, life: 0.3 * life) }
        case .confetti: for i in 0..<n * 2 { let v = round(i, n * 2, 26...80); spray.throwBit(i % 3 == 0 ? .dot : .square, c(1), at: p, size: r(4, 8) * k, .init(by: CGVector(dx: v.dx, dy: abs(v.dy) * 0.9 + 12), fall: r(70, 170), spin: r(-9, 9), grow: (1, 0.7), life: lives(0.7, 1.25))) }
        case .hearts: for i in 0..<few { let v = round(i, few, 20...50); spray.throwBit(.heart, c(0.15), at: p, size: r(10, 18) * k, .init(by: CGVector(dx: v.dx, dy: v.dy * 0.7 + 34), turn: r(-0.4, 0.4), grow: (0.4, 1), life: lives(0.6, 1.1))) }
        case .stars: for i in 0..<n { spray.throwBit(.star, c(0.4), at: p, size: r(9, 20) * k, .init(by: round(i, n, 26...70), fall: r(6, 30), spin: r(-3, 3), life: lives(0.45, 0.85))) }
        case .bubbles: for i in 0..<few { let v = round(i, few, 14...44); spray.throwBit(.bubble, c(0.4), at: p, size: r(8, 22) * k, .init(by: CGVector(dx: v.dx, dy: v.dy * 0.5 + r(40, 90)), grow: (0.3, 1.1), life: lives(0.8, 1.4))) }
        case .pixels: for i in 0..<n { spray.throwBit(.square, c(0.4), at: p, size: [6, 8, 10][i % 3] * k, .init(by: round(i, n, 24...60), fall: r(16, 60), grow: (1, 0.5), life: lives(0.4, 0.75))) }
        case .fireworks:
            for ring in 0..<2 { let m = ring == 0 ? n : few; for i in 0..<m { spray.throwBit(.glow, colour(s.ink, CGFloat(ring) * 0.4 + r(0, 0.1)), at: p, size: r(9, 15) * k, .init(by: round(i, m, ring == 0 ? 62...82 : 26...44), fall: r(18, 44), grow: (1.2, 0.3), life: lives(0.7, 1.15))) } }
            spray.throwBit(.glow, 0xFFFFFF, at: p, size: 46 * k, .init(grow: (0.4, 1.2), life: 0.22 * life))
        case .splash: for i in 0..<n { let v = round(i, n, 16...52), up = abs(v.dy) + 14; spray.throwBit(.drop, c(0.6), at: p, size: r(7, 14) * k, .init(by: CGVector(dx: v.dx, dy: up), fall: r(50, 100), turn: atan2(up, v.dx) - .pi / 2, grow: (1, 0.55), life: lives(0.5, 0.85))) }
        case .notes: for i in 0..<few { let v = round(i, few, 20...56); spray.throwBit(.note, c(1), at: p, size: r(13, 21) * k, .init(by: CGVector(dx: v.dx, dy: v.dy * 0.6 + 32), spin: r(-0.7, 0.7), grow: (0.4, 1), life: lives(0.7, 1.2))) }
        case .snow: for i in 0..<n { spray.throwBit(.snow, c(1), at: p, size: r(9, 18) * k, .init(by: round(i, n, 24...66), fall: r(14, 50), spin: r(-2, 2), grow: (0.6, 0.8), life: lives(0.8, 1.4))) }
        case .paws: let m = max(n / 3, 3); for i in 0..<m { let a = 2 * .pi * CGFloat(i) / CGFloat(m) + .pi / 2; spray.throwBit(.paw, colour(s.ink, CGFloat(i) / CGFloat(m)), at: CGPoint(x: p.x + cos(a) * 10, y: p.y + sin(a) * 10), size: 17 * k, .init(by: CGVector(dx: cos(a) * 34 * reach, dy: sin(a) * 34 * reach), turn: a - .pi / 2, grow: (0.5, 1), life: 0.8 * life)) }
        case .emoji: for i in 0..<few { let v = round(i, few, 24...62); spray.throwImage(Emoji.image(s.emoji), at: p, size: CGSize(width: 20 * k, height: 20 * k), .init(by: CGVector(dx: v.dx, dy: v.dy * 0.8 + 20), fall: r(20, 70), spin: r(-2, 2), grow: (0.4, 1), life: lives(0.7, 1.1))) }
        }
    }
}

/// Trails behind the real pointer, and what happens where you click, over every app.
final class Effects {
    private var window: QuietPanel?, emitter: Emitter?, rest: Timer?
    private var last: CGPoint?, before: CGPoint?, lastAt = 0.0, clickedAt = 0.0
    /// Tests use a small corner instead of the screen.
    var area: () -> NSRect = { (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.frame ?? .zero }
    var isOn = true { didSet { if !isOn { hide() } } }
    var look = Look() { didSet { emitter?.look = look; emitter?.ghost = ghost } }
    var ghost: (image: CGImage, size: CGSize, tip: CGPoint)? { didSet { emitter?.ghost = ghost } }
    var isShowing: Bool { window?.isVisible == true }
    var born: Int { emitter?.spray.born ?? 0 }
    var panel: NSWindow? { window }

    private func ready() -> Emitter? {
        let place = area()
        guard place.width > 1 else { return nil }
        if window == nil {
            let w = QuietPanel("Scamp effects", place), v = NSView(frame: NSRect(origin: .zero, size: place.size))
            v.layer = CALayer(); v.wantsLayer = true
            w.contentView = v; w.ignoresMouseEvents = true; w.level = .screenSaver
            emitter = Emitter(Spray(on: v.layer!, limit: 420)); emitter!.look = look; emitter!.ghost = ghost; window = w
        }
        if window!.frame != place { window!.setFrame(place, display: false); last = nil }
        emitter!.spray.scale = window!.screen?.backingScaleFactor ?? 2
        if !window!.isVisible { window!.orderFrontRegardless() }
        if rest == nil {                                                    // gone again soon after the last one fades
            rest = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] t in
                guard let self else { return t.invalidate() }
                if CACurrentMediaTime() > (emitter?.spray.until ?? 0) + 1 { t.invalidate(); rest = nil; window?.orderOut(nil); emitter?.spray.clear() }
            }
            rest?.tolerance = 0.3
        }
        return emitter
    }
    private func hide() { rest?.invalidate(); rest = nil; emitter?.spray.clear(); window?.orderOut(nil); last = nil; before = nil }

    func moved(to screen: CGPoint) {
        guard isOn, look.trail.kind != .off else { last = nil; return }
        let now = CACurrentMediaTime()
        guard let from = last else { last = screen; lastAt = now; return }
        let far = hypot(screen.x - from.x, screen.y - from.y)
        if far > 700 { last = screen; before = nil; return }                // jumped there, didn't travel
        if far < (look.trail.kind == .ribbon ? 3 : look.trail.kind == .zap ? 14 : 0.01) { return }
        let old = now - lastAt < 0.05 ? before : nil
        last = screen; before = from; lastAt = now
        guard let emitter = ready() else { return }
        let o = window!.frame.origin, path = Self.curve(from: from, to: screen, after: old).map { CGPoint(x: $0.x - o.x, y: $0.y - o.y) }
        for (a, b) in zip(path, path.dropFirst()) { emitter.trail(from: a, to: b) }
    }
    /// The way there, carrying on in the direction it was already going, so a quick curve doesn't come out with corners.
    static func curve(from a: CGPoint, to b: CGPoint, after c: CGPoint?) -> [CGPoint] {
        let d = CGVector(dx: b.x - a.x, dy: b.y - a.y), far = hypot(d.dx, d.dy), n = min(Int(far / 16), 6)
        guard let c, n > 1 else { return [a, b] }
        var m = CGVector(dx: (b.x - c.x) / 2, dy: (b.y - c.y) / 2); let long = hypot(m.dx, m.dy)
        if long > far { m.dx *= far / long; m.dy *= far / long }
        return (0...n).map { i in
            let t = CGFloat(i) / CGFloat(n), t2 = t * t, t3 = t2 * t, u = t3 - 2 * t2 + t, v = 3 * t2 - 2 * t3, w = t3 - t2
            return CGPoint(x: a.x + u * m.dx + (v + w) * d.dx, y: a.y + u * m.dy + (v + w) * d.dy)
        }
    }
    func clicked(at screen: CGPoint, right: Bool = false, now: Double = CACurrentMediaTime()) {
        guard isOn, look.click.kind != .off, !right || look.click.right, now - clickedAt > 0.09 else { return }      // a clicking macro would fill the screen
        clickedAt = now
        guard let emitter = ready() else { return }
        let o = window!.frame.origin
        emitter.click(at: CGPoint(x: screen.x - o.x, y: screen.y - o.y))
    }
}
