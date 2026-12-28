import AppKit
import Carbon.HIToolbox
import ServiceManagement

/// A light tap you can feel, on trackpads that can.
func tick() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

extension NSView {
    /// Glides a value to where it's going, or just puts it there if nobody can see.
    func move<T: NSView>(_ path: ReferenceWritableKeyPath<T, CGFloat>, to end: CGFloat, _ name: String) {
        guard let me = self as? T else { return }
        guard window?.isVisible == true, !isHiddenOrHasHiddenAncestor, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { me[keyPath: path] = end; return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.25, 0.5, 1)
            animator().setValue(end, forKey: name)
        }
    }
    /// Springs to full size (or to `end`) from a scale, about the middle.
    func spring(from start: CGFloat, to end: CGFloat = 1) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        wantsLayer = true
        guard let layer else { return }
        let c = CGPoint(x: bounds.width * (0.5 - layer.anchorPoint.x), y: bounds.height * (0.5 - layer.anchorPoint.y))
        func scale(_ s: CGFloat) -> CATransform3D { CATransform3DScale(CATransform3DMakeTranslation(c.x * (1 - s), c.y * (1 - s), 0), s, s, 1) }
        let move = CASpringAnimation(keyPath: "transform")
        move.fromValue = scale(start)
        move.toValue = scale(end)
        move.mass = 0.5; move.stiffness = 420; move.damping = end == 1 ? 11 : 30
        move.duration = move.settlingDuration
        if end != 1 { move.fillMode = .forwards; move.isRemovedOnCompletion = false }
        layer.add(move, forKey: "spring")
    }
}

/// Shared by the hand-drawn controls: takes the panel's text colour, and
/// answers the first click even while another app is in front.
class Control: NSView {
    var ink = NSColor.white { didSet { needsDisplay = true } }
    var paper = NSColor.black { didSet { needsDisplay = true } }
    var isHot = false { didSet { needsDisplay = true } }

    init(label: String, role: NSAccessibility.Role) {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(role)
        setAccessibilityLabel(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { isHot = true }
    override func mouseExited(with event: NSEvent) { isHot = false }

    func pill(_ rect: NSRect, _ alpha: CGFloat) {
        ink.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
    }
    func write(_ text: String, in rect: NSRect, size: CGFloat = 12, weight: NSFont.Weight = .medium, color: NSColor) {
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
        let s = string.size()
        string.draw(at: NSPoint(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2))
    }
}

/// 0...1, with a mark at the middle where it started. Double-click goes back there.
final class Slider: Control {
    var value = 0.5 { didSet { needsDisplay = true } }
    var onChange: ((Double) -> Void)?
    var marksMiddle = true
    /// The pointer is over it, or dragging it: time to show the number.
    var onAttention: ((Bool) -> Void)?
    private(set) var isHeld = false { didSet { onAttention?(isHeld || isHot) } }
    override var isHot: Bool { didSet { onAttention?(isHeld || isHot) } }
    private let knob: CGFloat = 16

    init(label: String) { super.init(label: label, role: .slider) }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirty: NSRect) {
        let mid = bounds.midY, span = bounds.width - knob, x = knob / 2 + span * value
        pill(NSRect(x: 0, y: mid - 2, width: bounds.width, height: 4), 0.18)
        pill(NSRect(x: 0, y: mid - 2, width: x, height: 4), 0.9)
        if marksMiddle { pill(NSRect(x: bounds.midX - 1, y: mid + 8, width: 2, height: 4), 0.4) }
        let r = isHot ? knob / 2 + 1 : knob / 2
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: mid - r, width: 2 * r, height: 2 * r)).fill()
        paper.setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 3, y: mid - 3, width: 6, height: 6)).fill()
    }
    private func set(_ new: Double) {
        var v = min(max(new, 0), 1)
        if marksMiddle, abs(v - 0.5) < 0.025 { v = 0.5 }
        guard v != value else { return }
        if v == 0 || v == 1 || marksMiddle && v == 0.5 { tick() }
        value = v
        onChange?(v)
    }
    private func follow(_ event: NSEvent) {
        set((convert(event.locationInWindow, from: nil).x - knob / 2) / (bounds.width - knob))
    }
    override func mouseDown(with event: NSEvent) { isHeld = true; event.clickCount == 2 && marksMiddle ? set(0.5) : follow(event) }
    override func mouseUp(with event: NSEvent) { isHeld = false }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func scrollWheel(with event: NSEvent) { if event.hasPreciseScrollingDeltas { set(value - event.scrollingDeltaX * 0.004 + event.scrollingDeltaY * 0.004) } }
    override func accessibilityValue() -> Any? { "\(Int((value * 100).rounded())) percent" }
    override func accessibilityPerformIncrement() -> Bool { set(value + 0.1); return true }
    override func accessibilityPerformDecrement() -> Bool { set(value - 0.1); return true }
}

final class Switch: Control {
    var isOn = false { didSet { if isOn != oldValue { move(\Switch.slide, to: isOn ? 1 : 0, "slide") } } }
    @objc dynamic var slide: CGFloat = 0 { didSet { needsDisplay = true } }
    override class func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? { key == "slide" ? CABasicAnimation() : super.defaultAnimation(forKey: key) }
    var onChange: ((Bool) -> Void)?

    init(label: String) { super.init(label: label, role: .checkBox) }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirty: NSRect) {
        let off: CGFloat = isHot ? 0.28 : 0.2, d = bounds.height - 6, stretch = 5 * (1 - abs(slide * 2 - 1))     // the knob stretches as it goes across
        pill(bounds, off + (0.92 - off) * slide)
        (ink.blended(withFraction: slide, of: paper) ?? ink).setFill()
        NSBezierPath(roundedRect: NSRect(x: 3 + (bounds.width - d - 6 - stretch) * slide, y: 3, width: d + stretch, height: d), xRadius: d / 2, yRadius: d / 2).fill()
    }
    private func flip() { isOn.toggle(); tick(); onChange?(isOn) }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { flip() }
    }
    override func mouseDown(with event: NSEvent) {}
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    override func accessibilityPerformPress() -> Bool { flip(); return true }
}

/// One choice out of a few.
final class Choice: NSView {
    private var parts: [Part] = []
    var selected: Int? {
        didSet {
            guard selected != oldValue else { return }
            parts.enumerated().forEach { $1.isOn = $0 == selected }
            if let selected, oldValue != nil { move(\Choice.spot, to: CGFloat(selected), "spot") } else { spot = CGFloat(selected ?? 0) }
        }
    }
    /// Where the highlight is, on its way from one choice to the next.
    @objc dynamic var spot: CGFloat = 0 { didSet { needsDisplay = true } }
    override class func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? { key == "spot" ? CABasicAnimation() : super.defaultAnimation(forKey: key) }
    var onChange: ((Int) -> Void)?
    var ink = NSColor.white { didSet { parts.forEach { $0.ink = ink }; needsDisplay = true } }
    var paper = NSColor.black { didSet { parts.forEach { $0.paper = paper } } }
    var textSize: CGFloat = 12 { didSet { parts.forEach { $0.textSize = textSize } } }

    final class Part: Control {
        let title: String
        var isOn = false { didSet { needsDisplay = true } }
        var onPress: (() -> Void)?, textSize: CGFloat = 12
        init(_ title: String, label: String) { self.title = title; super.init(label: label, role: .radioButton) }
        required init?(coder: NSCoder) { fatalError() }
        override func draw(_ dirty: NSRect) {
            if isHot, !isOn { pill(bounds, 0.1) }
            write(title, in: bounds, size: textSize, weight: isOn ? .semibold : .medium, color: isOn ? paper : ink)
        }
        override func mouseDown(with event: NSEvent) { onPress?() }
        override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
        override func accessibilityPerformPress() -> Bool { onPress?(); return true }
    }

    init(_ titles: [String], labels: [String]? = nil) {
        super.init(frame: .zero)
        for (i, title) in titles.enumerated() {
            let part = Part(title, label: labels?[i] ?? title)
            part.onPress = { [weak self] in self?.selected = i; tick(); self?.onChange?(i) }
            parts.append(part)
            addSubview(part)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func draw(_ dirty: NSRect) {
        ink.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        guard selected != nil else { return }
        let w = (bounds.width - 6) / CGFloat(parts.count), h = bounds.height - 6
        ink.withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: NSRect(x: 3 + spot * w, y: 3, width: w, height: h), xRadius: h / 2, yRadius: h / 2).fill()
    }
    override func layout() {
        super.layout()
        let w = (bounds.width - 6) / CGFloat(parts.count)
        for (i, part) in parts.enumerated() { part.frame = NSRect(x: 3 + CGFloat(i) * w, y: 3, width: w, height: bounds.height - 6) }
    }
}

final class PillButton: Control {
    var title: String { didSet { if title != oldValue { setAccessibilityLabel(title); needsDisplay = true } } }
    /// The one thing to do here.
    var isProminent = false { didSet { needsDisplay = true } }
    var onPress: (() -> Void)?
    init(_ title: String, label: String? = nil) { self.title = title; super.init(label: label ?? title, role: .button) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirty: NSRect) {
        pill(bounds, isProminent ? isHot ? 1 : 0.92 : isHot ? 0.24 : 0.12)
        write(title, in: bounds, weight: isProminent ? .semibold : .medium, color: isProminent ? paper : ink)
    }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { spring(from: 0.88); onPress?() }
    }
    override func accessibilityPerformPress() -> Bool { onPress?(); return true }
}


/// A small picture to pick, with its name underneath.
final class Tile: Control {
    let name: String
    var picture: CGImage? { didSet { needsDisplay = true } }
    var isOn = false { didSet { if isOn != oldValue { needsDisplay = true } } }
    var onPress: (() -> Void)?
    /// Shows a cross in the corner while the pointer's over it.
    var onDelete: (() -> Void)?
    init(_ name: String, kind: String) { self.name = name; super.init(label: "\(name) \(kind)", role: .radioButton) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirty: NSRect) {
        let side = bounds.width, box = NSRect(x: 2, y: 2, width: side - 4, height: side - 4)
        ink.withAlphaComponent(isOn ? 0.16 : isHot ? 0.13 : 0.07).setFill()
        NSBezierPath(roundedRect: box, xRadius: side * 0.2, yRadius: side * 0.2).fill()
        if isOn { let ring = NSBezierPath(roundedRect: box, xRadius: side * 0.2, yRadius: side * 0.2); ring.lineWidth = 2.5; ink.setStroke(); ring.stroke() }
        if let picture, let g = NSGraphicsContext.current?.cgContext {
            let k = min((side - 8) / CGFloat(picture.width), (side - 8) / CGFloat(picture.height)), w = CGFloat(picture.width) * k, h = CGFloat(picture.height) * k
            g.saveGState(); g.translateBy(x: side / 2, y: side / 2); g.scaleBy(x: 1, y: -1); g.interpolationQuality = .high; g.draw(picture, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)); g.restoreGState()
        }
        if bounds.height > side + 8 { write(name, in: NSRect(x: 0, y: side, width: side, height: bounds.height - side), size: 10, weight: isOn ? .bold : .medium, color: ink.withAlphaComponent(isOn ? 1 : 0.75)) }
        if onDelete != nil, isHot { ink.setFill(); NSBezierPath(ovalIn: cross).fill(); write("✕", in: cross, size: 9, weight: .bold, color: paper) }
    }
    private var cross: NSRect { NSRect(x: bounds.width - 19, y: 1, width: 18, height: 18) }
    override func mouseDown(with event: NSEvent) { if let onDelete, cross.insetBy(dx: -2, dy: -2).contains(convert(event.locationInWindow, from: nil)) { tick(); onDelete(); return }; tick(); spring(from: 0.86); onPress?() }
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    override func accessibilityPerformPress() -> Bool { onPress?(); return true }
}

/// A round dab of colour. No colours at all means the rainbow.
final class Dab: Control {
    var colours: [NSColor] { didSet { needsDisplay = true } }
    var isOn = false { didSet { needsDisplay = true } }
    var onPress: (() -> Void)?
    init(_ name: String, _ colours: [NSColor]) { self.colours = colours; super.init(label: name, role: .radioButton) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirty: NSRect) {
        let r = min(bounds.width, bounds.height) / 2, c = NSPoint(x: bounds.midX, y: bounds.midY), d = isOn ? r - 4 : isHot ? r - 2 : r - 3
        let dot = NSBezierPath(ovalIn: NSRect(x: c.x - d, y: c.y - d, width: 2 * d, height: 2 * d))
        if colours.isEmpty { NSGradient(colors: (0...6).map { NSColor(hue: CGFloat($0) / 6.5, saturation: 0.72, brightness: 1, alpha: 1) })!.draw(in: dot, angle: 45) }
        else if colours.count > 1 { NSGradient(colors: colours)!.draw(in: dot, angle: -50) } else { colours[0].setFill(); dot.fill() }
        ink.withAlphaComponent(0.25).setStroke(); dot.lineWidth = 1; dot.stroke()
        if isOn { let ring = NSBezierPath(ovalIn: NSRect(x: c.x - r + 1.25, y: c.y - r + 1.25, width: 2 * r - 2.5, height: 2 * r - 2.5)); ring.lineWidth = 2.5; ink.setStroke(); ring.stroke() }
    }
    override func mouseDown(with event: NSEvent) { tick(); spring(from: 0.8); onPress?() }
    override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
    override func accessibilityPerformPress() -> Bool { onPress?(); return true }
}

class Flipped: NSView { override var isFlipped: Bool { true } }

/// Never takes the keyboard, which would swallow keys meant for a game.
class QuietPanel: NSPanel {
    init(_ name: String, _ frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = name
        hidesOnDeactivate = false; isReleasedWhenClosed = false
        backgroundColor = .clear; isOpaque = false; hasShadow = false
        isExcludedFromWindowsMenu = true; animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// ⌃⌥⌘P from anywhere. macOS delivers only this one combination, so no other typing is seen.
final class Shortcut {
    static let name = "⌃⌥⌘P"
    private var key: EventHotKeyRef?, handler: EventHandlerRef?
    private let action: () -> Void
    init(_ action: @escaping () -> Void) {
        self.action = action
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in Unmanaged<Shortcut>.fromOpaque(me!).takeUnretainedValue().action(); return noErr }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x53434D50, id: 1), GetApplicationEventTarget(), 0, &key)
    }
}
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) { do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() } catch { log.error("login item: \(error.localizedDescription, privacy: .public)") } }
}
