import AppKit

/// A slider with its name, which turns into the number while you're using it.
final class Dial: Flipped {
    let slider: Slider
    private let name: String, label = NSTextField(labelWithString: ""), say: (Double) -> String
    var ink = NSColor.white { didSet { slider.ink = ink; label.textColor = ink } }
    var paper = NSColor.black { didSet { slider.paper = paper } }
    init(_ name: String, middle: Bool = true, _ say: @escaping (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }, _ change: @escaping (Double) -> Void) {
        self.name = name; self.say = say; slider = Slider(label: name)
        super.init(frame: .zero)
        slider.marksMiddle = middle
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold); label.stringValue = name; addSubview(label); addSubview(slider)
        slider.onChange = { [weak self] in change($0); self?.speak() }
        slider.onAttention = { [weak self] on in self?.busy = on; self?.speak() }
    }
    required init?(coder: NSCoder) { fatalError() }
    private var busy = false
    private func speak() { label.stringValue = busy ? say(slider.value) : name }
    override func layout() { super.layout(); label.frame = NSRect(x: 0, y: bounds.midY - 8, width: 58, height: 16); slider.frame = NSRect(x: 58, y: 0, width: bounds.width - 58, height: bounds.height) }
}

/// Somewhere to type. The panel takes the keyboard only while this is being used.
final class Field: NSTextField, NSTextFieldDelegate {
    var onDone: ((String) -> Void)?, onTyped: ((String) -> Void)?
    private let hint: String
    /// Keeps the text in the middle, top to bottom.
    private final class Middle: NSTextFieldCell {
        private func middle(_ r: NSRect) -> NSRect { let h = cellSize(forBounds: r).height; return NSRect(x: r.minX, y: r.minY + max((r.height - h) / 2, 0).rounded(), width: r.width, height: min(h, r.height)) }
        override func drawingRect(forBounds r: NSRect) -> NSRect { super.drawingRect(forBounds: middle(r)) }
    }
    override class var cellClass: AnyClass? { get { Middle.self } set {} }
    init(_ hint: String, label: String, size: CGFloat = 12) {
        self.hint = hint
        super.init(frame: .zero)
        isEditable = true; isSelectable = true
        isBordered = false; isBezeled = false; drawsBackground = false; focusRingType = .none; font = .systemFont(ofSize: size, weight: .medium); alignment = .center; delegate = self; lineBreakMode = .byClipping; cell?.isScrollable = true
        setAccessibilityLabel(label); wantsLayer = true; layer?.cornerRadius = 8
    }
    required init?(coder: NSCoder) { fatalError() }
    func dress(_ ink: NSColor) { textColor = ink; layer?.backgroundColor = ink.withAlphaComponent(0.12).cgColor; placeholderAttributedString = NSAttributedString(string: hint, attributes: [.foregroundColor: ink.withAlphaComponent(0.55), .font: font!, .paragraphStyle: { let p = NSMutableParagraphStyle(); p.alignment = .center; return p }()]) }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { (window as? Options)?.takeKeys(true); super.mouseDown(with: event) }
    func controlTextDidChange(_ note: Notification) { onTyped?(stringValue) }
    func controlTextDidEndEditing(_ note: Notification) { onDone?(stringValue); (window as? Options)?.takeKeys(false) }
}

/// A few emoji to pick from, and room to type any other.
final class EmojiRow: Flipped {
    private var cells: [Cell] = []
    private let field = Field("any", label: "Type an emoji")
    var onPick: ((String) -> Void)?
    var ink = NSColor.white { didSet { cells.forEach { $0.ink = ink }; field.dress(ink) } }
    var paper = NSColor.black
    var selected = "" { didSet { cells.forEach { $0.isOn = $0.text == selected }; let known = cells.contains { $0.text == selected }; if field.currentEditor() == nil { field.stringValue = known ? "" : selected } } }

    final class Cell: Control {
        let text: String
        var isOn = false { didSet { if isOn != oldValue { needsDisplay = true } } }
        var onPress: (() -> Void)?
        init(_ text: String) { self.text = text; super.init(label: text.isEmpty ? "None" : text, role: .radioButton) }
        required init?(coder: NSCoder) { fatalError() }
        override func draw(_ dirty: NSRect) {
            if isOn || isHot { ink.withAlphaComponent(isOn ? 0.2 : 0.1).setFill(); NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill() }
            if text.isEmpty { let r = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 7, y: bounds.midY - 7, width: 14, height: 14)); r.move(to: NSPoint(x: bounds.midX - 5, y: bounds.midY + 5)); r.line(to: NSPoint(x: bounds.midX + 5, y: bounds.midY - 5)); r.lineWidth = 1.8; ink.withAlphaComponent(0.7).setStroke(); r.stroke() }
            else { write(text, in: bounds, size: 16, color: ink) }
        }
        override func mouseDown(with event: NSEvent) { tick(); spring(from: 0.8); onPress?() }
        override func accessibilityValue() -> Any? { isOn ? 1 : 0 }
        override func accessibilityPerformPress() -> Bool { onPress?(); return true }
    }
    init(_ texts: [String]) {
        super.init(frame: .zero)
        for t in texts { let c = Cell(t); c.onPress = { [weak self] in self?.onPick?(t) }; cells.append(c); addSubview(c) }
        field.onTyped = { [weak self] s in if let last = s.last(where: { !$0.isWhitespace }) { self?.field.stringValue = String(last); self?.onPick?(String(last)) } }
        addSubview(field)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let wide: CGFloat = 46, w = (bounds.width - wide - 4) / CGFloat(cells.count)
        for (i, c) in cells.enumerated() { c.frame = NSRect(x: CGFloat(i) * w, y: 0, width: w - 2, height: bounds.height) }
        field.frame = NSRect(x: bounds.width - wide, y: (bounds.height - 20) / 2, width: wide, height: 20)
    }
}

/// Mixes any colour: a square for how strong and how bright, a bar for which one, a box to type it, and a dropper
/// that picks it off the screen.
final class Mixer: Control {
    static let size = NSSize(width: 232, height: 218)
    private var h: CGFloat = 0, s: CGFloat = 1, b: CGFloat = 1, drags = 0
    var onChange: ((UInt32) -> Void)?
    private let field = Field("", label: "Colour code"), dropper = PillButton("Pick from screen")
    private var dabs: [Dab] = []
    private static let usual: [UInt32] = [0x000000, 0xFFFFFF, 0xFF4D5E, 0xFF8A3D, 0xFFD23E, 0x5FE08A, 0x2EC4B6, 0x4FC3FF, 0x5B6CFF, 0xA67BFF, 0xFF5C9A, 0x8A5A3C]
    private let square = NSRect(x: 12, y: 12, width: 208, height: 92), bar = NSRect(x: 12, y: 114, width: 208, height: 14)
    var colour: UInt32 { hsb(h, s, b) }

    init() {
        super.init(label: "Colour mixer", role: .group)
        frame.size = Self.size; wantsLayer = true; shadow = { let s = NSShadow(); s.shadowBlurRadius = 16; s.shadowColor = .black.withAlphaComponent(0.35); s.shadowOffset = NSSize(width: 0, height: -4); return s }()
        field.font = .monospacedSystemFont(ofSize: 11.5, weight: .medium); field.frame = NSRect(x: 12, y: 139, width: 78, height: 20); addSubview(field)
        dropper.frame = NSRect(x: 98, y: 136, width: 122, height: 26); addSubview(dropper)
        field.onTyped = { [weak self] t in if let c = Self.read(t) { self?.take(c, write: false) } }
        field.onDone = { [weak self] _ in self?.spell() }
        dropper.onPress = { [weak self] in NSColorSampler().show { c in if let c { self?.take(c.hex) } } }
        for i in 0..<14 { let d = Dab("Colour", [.black]); d.frame = NSRect(x: 12 + CGFloat(i % 7) * 30.6, y: 168 + CGFloat(i / 7) * 23, width: 22, height: 22); d.onPress = { [weak self, weak d] in if let c = d?.colours.first { self?.take(c.hex) } }; dabs.append(d); addSubview(d) }
    }
    required init?(coder: NSCoder) { fatalError() }
    static func read(_ text: String) -> UInt32? {
        let t = text.filter(\.isHexDigit); guard t.count == text.filter({ $0 != "#" && !$0.isWhitespace }).count else { return nil }
        return t.count == 6 ? UInt32(t, radix: 16) : t.count == 3 ? UInt32(t.map { "\($0)\($0)" }.joined(), radix: 16) : nil
    }
    func open(on colour: UInt32) {
        set(colour); spell(); drags = 0
        for (i, c) in (settings.recent.prefix(2) + Self.usual).prefix(14).enumerated() { dabs[i].colours = [NSColor(hex: c)]; dabs[i].setAccessibilityLabel(String(format: "Colour %06X", c)); dabs[i].isHidden = false }
        for d in dabs.dropFirst(min(settings.recent.count, 2) + 12) { d.isHidden = true }
    }
    /// Remembers what was mixed, for next time.
    func done() { if drags > 0, !Self.usual.contains(colour) { settings.recent = Array(([colour] + settings.recent.filter { $0 != colour }).prefix(2)) } }
    private func set(_ c: UInt32) { let p = parts(c); if p.s > 0.01, p.b > 0.01 { h = p.h }; if p.b > 0.01 { s = p.s }; b = p.b; needsDisplay = true }
    private func spell() { field.stringValue = String(format: "#%06X", colour) }
    private func take(_ c: UInt32, write: Bool = true) { set(c); drags += 1; if write { spell() }; onChange?(c) }
    override var ink: NSColor { didSet { field.dress(ink); dropper.ink = ink; dabs.forEach { $0.ink = ink } } }
    override var paper: NSColor { didSet { dropper.paper = paper; dabs.forEach { $0.paper = paper } } }

    override func draw(_ dirty: NSRect) {
        let card = NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16)
        (paper.blended(withFraction: 0.07, of: ink) ?? paper).setFill(); card.fill()
        NSGraphicsContext.saveGraphicsState(); NSBezierPath(roundedRect: square, xRadius: 9, yRadius: 9).addClip()
        NSGradient(starting: .white, ending: NSColor(hex: hsb(h, 1, 1)))!.draw(in: square, angle: 0); NSGradient(starting: .black.withAlphaComponent(0), ending: .black)!.draw(in: square, angle: 90)
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState(); NSBezierPath(roundedRect: bar, xRadius: 7, yRadius: 7).addClip(); NSGradient(colors: (0...12).map { NSColor(hex: hsb(CGFloat($0) / 12.001, 1, 1)) })!.draw(in: bar, angle: 0); NSGraphicsContext.restoreGraphicsState()
        for (p, c) in [(NSPoint(x: square.minX + s * square.width, y: square.minY + (1 - b) * square.height), colour), (NSPoint(x: bar.minX + 7 + h * (bar.width - 14), y: bar.midY), hsb(h, 1, 1))] {
            let k = NSBezierPath(ovalIn: NSRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)); NSColor(hex: c).setFill(); k.fill(); NSColor.white.setStroke(); k.lineWidth = 2.5; k.stroke(); NSColor.black.withAlphaComponent(0.3).setStroke(); let o = NSBezierPath(ovalIn: NSRect(x: p.x - 8.5, y: p.y - 8.5, width: 17, height: 17)); o.lineWidth = 1; o.stroke()
        }
    }
    private var inBar = false, inSquare = false
    private func follow(_ e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if inBar { h = min(max((p.x - bar.minX - 7) / (bar.width - 14), 0), 0.9999) } else if inSquare { s = min(max((p.x - square.minX) / square.width, 0), 1); b = 1 - min(max((p.y - square.minY) / square.height, 0), 1) } else { return }
        drags += 1; needsDisplay = true; spell(); onChange?(colour)
    }
    override func mouseDown(with e: NSEvent) { let p = convert(e.locationInWindow, from: nil); inBar = bar.insetBy(dx: -4, dy: -5).contains(p); inSquare = !inBar && square.insetBy(dx: -4, dy: -4).contains(p); follow(e) }
    override func mouseDragged(with e: NSEvent) { follow(e) }
    override func mouseUp(with e: NSEvent) { inBar = false; inSquare = false }
}

/// Catches a click anywhere outside the mixer.
final class Shade: Flipped {
    var onPress: (() -> Void)?
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onPress?() }
}
