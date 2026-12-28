import AppKit

/// The live preview: one pointer up close, or the whole look moving about at its real size.
final class Pad: NSView {
    enum Mode: Equatable { case close(Role), play(trail: Bool, click: Bool) }
    private let host = CALayer(), arrow = CALayer(), mark = CAShapeLayer(), hint = CATextLayer(), emitter: Emitter
    private var look = Look(), mode = Mode.close(.arrow), drawn: (Design, Bool)?, wanted = 0, clock: Timer?
    private var shot: (size: CGSize, tip: CGPoint, zoom: CGFloat) = (.zero, .zero, 1)
    private let queue = DispatchQueue(label: "local.scamp.pad", qos: .userInitiated)
    var isDark = true { didSet { dress() } }
    /// Somebody moved the place that clicks: how far, in shares of the picture.
    var onTip: ((Double, Double) -> Void)?
    private(set) var isPlaying = false

    init() {
        emitter = Emitter(Spray(on: host, limit: 220))
        super.init(frame: .zero)
        let l = CALayer(); layer = l; wantsLayer = true; l.cornerRadius = 18; l.cornerCurve = .continuous; l.masksToBounds = true
        for s in [host, arrow, mark, hint] { l.addSublayer(s) }
        arrow.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull(), "transform": NSNull()]; arrow.anchorPoint = .zero
        mark.actions = ["position": NSNull(), "path": NSNull()]; mark.path = CGPath(ellipseIn: CGRect(x: -6, y: -6, width: 12, height: 12), transform: nil); mark.fillColor = rgb(0xFF2D55, 0.35); mark.strokeColor = rgb(0xFFFFFF); mark.lineWidth = 2; mark.isHidden = true
        hint.fontSize = 11; hint.alignmentMode = .center; hint.string = "Drag the dot to where it clicks"; hint.isHidden = true
        setAccessibilityElement(true); setAccessibilityRole(.image); setAccessibilityLabel("Preview")
        dress()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var backing: CGFloat { window?.backingScaleFactor ?? 2 }
    private func dress() { layer?.backgroundColor = rgb(isDark ? 0x1C1E26 : 0xF1F3F8); hint.foregroundColor = rgb(isDark ? 0xFFFFFF : 0, 0.6) }
    override func layout() { super.layout(); host.frame = bounds; hint.frame = CGRect(x: 0, y: 8, width: bounds.width, height: 15); hint.contentsScale = backing; place() }

    func show(_ new: Look, _ mode: Mode) {
        look = new; emitter.look = new
        let was = self.mode; self.mode = mode
        let role: Role = if case .close(let r) = mode { r } else { .arrow }, isClose = if case .close = mode { true } else { false }, d = new[role]
        if was != mode { emitter.spray.clear(); arrow.removeAnimation(forKey: "press") }
        if drawn == nil || drawn! != (d, isClose) { drawn = (d, isClose); redraw(d, isClose) }
        mark.isHidden = !(isClose && d.shape.isImage); hint.isHidden = mark.isHidden
        isClose ? stop() : play()
        place()
    }
    private func redraw(_ d: Design, _ isClose: Bool) {
        wanted += 1
        let mine = wanted, first = PointerArt.draw(d, scale: 1, only: 0), room = bounds.width - 44, zoom = isClose ? min(4, room / max(first.size.width, first.size.height)) : 1, sharp = min(backing * zoom, isClose ? 420 / max(first.size.width, first.size.height) : 9)
        shot = (first.size, first.tip, zoom)
        let now = PointerArt.draw(d, scale: sharp, only: 0).images[0]
        arrow.removeAnimation(forKey: "film"); arrow.contents = now; arrow.bounds = CGRect(x: 0, y: 0, width: first.size.width * zoom, height: first.size.height * zoom)
        emitter.ghost = (now, first.size, first.tip)
        guard PointerArt.frames(of: d).0 > 1 else { return }
        queue.asyncAfter(deadline: .now() + 0.05) { [weak self] in                // the rest of the frames, once things settle
            guard self?.wanted == mine else { return }
            let all = PointerArt.draw(d, scale: min(sharp, 5))
            DispatchQueue.main.async { guard let self, self.wanted == mine else { return }
                let a = CAKeyframeAnimation(keyPath: "contents"); a.values = all.images; a.calculationMode = .discrete; a.keyTimes = (0...all.images.count).map { NSNumber(value: Double($0) / Double(all.images.count)) }; a.duration = Double(all.pace) * Double(all.images.count); a.repeatCount = .infinity; a.isRemovedOnCompletion = false
                self.arrow.add(a, forKey: "film")
            }
        }
    }
    private func place() {
        let s = CGSize(width: shot.size.width * shot.zoom, height: shot.size.height * shot.zoom)
        guard case .close = mode else { return }
        let o = CGPoint(x: (bounds.midX - s.width / 2).rounded(), y: (bounds.midY - s.height / 2 + (hint.isHidden ? 0 : 7)).rounded())
        arrow.position = o; mark.position = CGPoint(x: o.x + shot.tip.x * shot.zoom, y: o.y + s.height - shot.tip.y * shot.zoom)
    }

    // MARK: Moving about

    private var t = 0.0, last: CGPoint?, clickIn = 0.6
    private func play() {
        guard clock == nil, window != nil else { return }
        isPlaying = true; last = nil
        let c = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.step() }; RunLoop.main.add(c, forMode: .common); clock = c
    }
    func stop() { clock?.invalidate(); clock = nil; isPlaying = false }
    override func viewWillMove(toWindow new: NSWindow?) { if new == nil { stop() } }
    private func step() {
        guard case .play(let trail, let click) = mode, window?.isVisible == true else { return stop() }
        t += 1 / 60; emitter.spray.scale = backing
        let speed = trail ? 1 : 0.35, w = bounds.width, p = CGPoint(x: bounds.midX + sin(t * 1.9 * speed) * w * 0.33, y: bounds.midY + sin(t * 2.9 * speed + 0.6) * w * 0.27)
        arrow.position = CGPoint(x: (p.x - shot.tip.x).rounded(), y: (p.y - (shot.size.height - shot.tip.y)).rounded())
        if trail, look.trail.kind != .off {
            let from = last ?? p, far = hypot(p.x - from.x, p.y - from.y), least: CGFloat = look.trail.kind == .ribbon ? 3 : look.trail.kind == .zap ? 14 : 0
            if last == nil { last = p } else if far > least { emitter.trail(from: from, to: p); last = p }
        }
        clickIn -= 1 / 60
        if click, clickIn < 0 {
            clickIn = trail ? 1.7 : 1.1; emitter.click(at: p)
            let a = CAKeyframeAnimation(keyPath: "transform.scale"); a.values = [1, 0.84, 1]; a.duration = 0.2; arrow.add(a, forKey: "press")
        }
    }

    // MARK: Where it clicks

    override func mouseDown(with e: NSEvent) { aim(e) }
    override func mouseDragged(with e: NSEvent) { aim(e) }
    private func aim(_ e: NSEvent) {
        guard case .close(let role) = mode, look[role].shape.isImage else { return }
        let p = convert(e.locationInWindow, from: nil), d = look[role], box = PointerArt.box(d), k = shot.zoom * CGFloat(d.size)
        let v = CGPoint(x: (p.x - mark.position.x) / k, y: -(p.y - mark.position.y) / k).applying(CGAffineTransform(rotationAngle: -CGFloat(d.tilt) * .pi / 180))
        onTip?(min(max(d.tipX + Double(v.x / box.width), 0), 1), min(max(d.tipY + Double(v.y / box.height), 0), 1))
    }
}
