import AppKit
import UniformTypeIdentifiers

/// The panel with everything in it. Its colours come from the pointer.
final class Options: QuietPanel {
    static let area = NSSize(width: 640, height: 502)
    struct Actions { var avoid: () -> Void, quit: () -> Void }
    let content: OptionsView
    private var takesKeys = false
    init(actions: Actions) {
        content = OptionsView(actions: actions)
        super.init("Scamp options", NSRect(origin: .zero, size: Self.area))
        contentView = content; level = .statusBar; hasShadow = true; isMovableByWindowBackground = true; allowsToolTipsWhenApplicationIsInactive = true
        content.onClose = { [weak self] in self?.close() }
    }
    override var canBecomeKey: Bool { takesKeys }
    /// Only while something is being typed here. After that the keyboard goes straight back to the app you were in.
    func takeKeys(_ on: Bool) {
        guard on != takesKeys else { return }
        takesKeys = on
        if on { makeKey() } else if isVisible { makeFirstResponder(nil); orderOut(nil); orderFrontRegardless(); content.refresh() }
    }
    override func resignKey() { super.resignKey(); takesKeys = false; makeFirstResponder(nil) }      // clicked away in the middle of typing
    func open(under button: NSRect?) {
        if !isVisible, let screen = NSScreen.main?.visibleFrame {
            let x = min((button?.midX ?? screen.maxX) - frame.width / 2, screen.maxX - frame.width - 10)
            setFrameOrigin(NSPoint(x: max(x, screen.minX + 10), y: screen.maxY - frame.height - 8))
            alphaValue = 0; orderFrontRegardless(); content.refresh(); content.spring(from: 0.95)
            NSAnimationContext.runAnimationGroup { $0.duration = 0.16; animator().alphaValue = 1 }
        } else { orderFrontRegardless() }
    }
    override func close() { takesKeys = false; content.leave(); NSAnimationContext.runAnimationGroup({ $0.duration = 0.14; animator().alphaValue = 0 }, completionHandler: { [weak self] in self?.orderOut(nil) }) }
}

final class OptionsView: Flipped {
    enum Tab: Int, CaseIterable { case looks, pointer, trail, click, more }
    var onClose: (() -> Void)?
    private let actions: Options.Actions
    private let tabs = Choice(["Looks", "Pointer", "Trail", "Click", "More"]), closer = PillButton("✕", label: "Close options")
    private let pages = Tab.allCases.map { _ in Flipped() }
    private var labels: [NSTextField] = [], controls: [NSView] = []
    private(set) var tab = Tab.looks, role = Role.arrow

    // Left side
    let pad = Pad()
    private let ground = Choice(["Dark", "Light"], labels: ["Dark background", "Light background"]), dice = PillButton("Surprise me"), back = PillButton("Undo"), save = PillButton("Save look")
    private let note = NSTextField(wrappingLabelWithString: ""), uncover = PillButton("Open Settings", label: "Open the pointer colors in Settings")
    /// The app that's keeping the effects away just now.
    var hidingFrom: String?
    /// The Mac's own pointer colours are painting over this pointer.
    var isCovered = false

    // Looks
    private let shelf = NSScrollView(), shelves = Flipped(), mine = NSTextField(labelWithString: "Yours"), made = NSTextField(labelWithString: "Ready made")
    private let ready = Look.ready.map { Tile($0.name, kind: "look") }
    private var own: [Tile] = [], ownIDs: [String] = []

    // Pointer
    private let roles = Choice(Role.allCases.map(\.name)), used = Switch(label: "Use this pointer"), shapes = Shape.allCases.map { Tile($0.name, kind: "shape") }
    private let fills = Choice(Fill.allCases.map(\.name)), emojis = EmojiRow(Look.emojis), bring = PillButton("Choose a picture, GIF, .cur or .ani file")
    private let paints = ["Main", "Second", "Outline", "Glow"].map { Dab("\($0) colour", [.gray]) }, motions = Choice(Motion.allCases.map(\.name)), stickers = EmojiRow([""] + Look.emojis.prefix(9))
    private var dials: [String: Dial] = [:], paintNames: [NSTextField] = []

    // Trail and click
    private let trails = Trail.allCases.map { Tile($0.name, kind: "trail") }, clicks = Click.allCases.map { Tile($0.name, kind: "click") }
    private let trailInk = Choice(["Rainbow", "Like pointer", "My own"]), clickInk = Choice(["Rainbow", "Like pointer", "My own"]), trailDabs = [Dab("First trail colour", [.gray]), Dab("Second trail colour", [.gray])], clickDabs = [Dab("First click colour", [.gray]), Dab("Second click colour", [.gray])]
    private let trailEmoji = EmojiRow(Look.emojis), clickEmoji = EmojiRow(Look.emojis), rights = Switch(label: "Right clicks too")

    // More
    private let avoids = Switch(label: "Stay out of games"), login = Switch(label: "Open at login"), avoid = PillButton("Keep out of the app in front"), avoidNote = NSTextField(wrappingLabelWithString: "")

    private let mixer = Mixer(), shade = Shade()
    private let w: CGFloat = 388, tall: CGFloat = 432

    init(actions: Options.Actions) {
        self.actions = actions
        super.init(frame: NSRect(origin: .zero, size: Options.area))
        wantsLayer = true; layer?.cornerRadius = 22; layer?.cornerCurve = .continuous; layer?.masksToBounds = true
        for page in pages { page.frame = NSRect(x: 236, y: 58, width: w, height: tall); page.isHidden = true; addSubview(page) }
        add(tabs, nil, NSRect(x: 236, y: 16, width: w - 38, height: 30)); add(closer, nil, NSRect(x: bounds.width - 46, y: 16, width: 30, height: 30))
        tabs.onChange = { [weak self] in self?.show(Tab(rawValue: $0)!) }; closer.onPress = { [weak self] in self?.onClose?() }
        buildLeft(); buildLooks(); buildPointer(); buildTrail(); buildClick(); buildMore()
        shade.frame = bounds; shade.isHidden = true; shade.onPress = { [weak self] in self?.closeMixer() }; addSubview(shade); shade.addSubview(mixer)
        registerForDraggedTypes([.fileURL, .png, .tiff])
        tabs.selected = 0; pages[0].isHidden = false
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Building

    private func add(_ v: NSView, _ page: Tab?, _ r: NSRect) { v.frame = r; (page.map { pages[$0.rawValue] } ?? self).addSubview(v); controls.append(v) }
    @discardableResult private func label(_ text: String, _ page: Tab, _ x: CGFloat, _ y: CGFloat, note: Bool = false, width: CGFloat? = nil, tall: CGFloat = 17) -> NSTextField {
        let l = note ? NSTextField(wrappingLabelWithString: text) : NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: note ? 11 : 12.5, weight: note ? .regular : .semibold); l.alphaValue = note ? 0.72 : 1
        l.frame = NSRect(x: x, y: y, width: width ?? w - x, height: tall); pages[page.rawValue].addSubview(l); labels.append(l); return l
    }
    private func grid(_ tiles: [Tile], _ page: Tab, _ y: CGFloat, side: CGFloat, across: Int, named: Bool) {
        let gap = (w - side * CGFloat(across)) / CGFloat(across - 1), drop = side + (named ? 18 : gap)
        for (i, t) in tiles.enumerated() { add(t, page, NSRect(x: CGFloat(i % across) * (side + gap), y: y + CGFloat(i / across) * drop, width: side, height: side + (named ? 14 : 0))); if !named { t.toolTip = t.name } }
    }
    private func dial(_ key: String, _ name: String, _ page: Tab, _ column: Int, _ y: CGFloat, middle: Bool = true, _ say: @escaping (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }, _ change: @escaping (Double) -> Void) {
        let d = Dial(name, middle: middle, say, change), half = (w - 20) / 2; dials[key] = d; add(d, page, NSRect(x: CGFloat(column) * (half + 20), y: y, width: half, height: 26))
    }

    private func buildLeft() {
        add(pad, nil, NSRect(x: 16, y: 16, width: 204, height: 204))
        add(ground, nil, NSRect(x: 16, y: 230, width: 204, height: 26)); ground.textSize = 11; ground.selected = 0; ground.onChange = { [weak self] in self?.pad.isDark = $0 == 0 }
        dice.isProminent = true; add(dice, nil, NSRect(x: 16, y: 270, width: 204, height: 38)); dice.onPress = { [weak self] in self?.surprise() }
        add(back, nil, NSRect(x: 16, y: 316, width: 98, height: 32)); back.onPress = { settings.undo() }
        add(save, nil, NSRect(x: 122, y: 316, width: 98, height: 32)); save.onPress = { [weak self] in self?.keepLook() }
        note.font = .systemFont(ofSize: 11); note.alphaValue = 0.72; note.alignment = .center; note.frame = NSRect(x: 16, y: 360, width: 204, height: 126); addSubview(note); labels.append(note)
        uncover.isProminent = true; uncover.isHidden = true; add(uncover, nil, NSRect(x: 16, y: 448, width: 204, height: 38)); uncover.onPress = { MacColours.openSettings() }
        pad.onTip = { [weak self] x, y in self?.edit { $0.tipX = x; $0.tipY = y } }
    }
    private func buildLooks() {
        shelf.frame = NSRect(x: 0, y: 0, width: w, height: tall); shelf.drawsBackground = false; shelf.verticalScrollElasticity = .allowed; shelf.documentView = shelves; pages[0].addSubview(shelf)
        for l in [mine, made] { l.font = .systemFont(ofSize: 12.5, weight: .semibold); shelves.addSubview(l); labels.append(l) }
        for (t, l) in zip(ready, Look.ready) { shelves.addSubview(t); controls.append(t); t.onPress = { Self.wear(l) } }
    }
    /// Ready-made looks keep the sizes you've set, and leave alone any pointer you've switched off.
    static func wear(_ l: Look) { settings.look = fitted(l) }
    private static func fitted(_ l: Look) -> Look { let old = settings.look; var l = l; if old.on.contains(true) { l.on = old.on }; for r in Role.allCases { l[r].size = old[r].size }; return l }

    private func buildPointer() {
        add(roles, .pointer, NSRect(x: 0, y: 0, width: w - 52, height: 28)); roles.selected = 0; roles.onChange = { [weak self] in self?.role = Role(rawValue: $0)!; self?.refresh() }
        add(used, .pointer, NSRect(x: w - 40, y: 2, width: 40, height: 23)); used.onChange = { [weak self] on in guard let self else { return }; settings.look.on[role.rawValue] = on }
        grid(shapes, .pointer, 38, side: 44, across: 8, named: false)
        for (i, t) in shapes.enumerated() { let s = Shape(rawValue: i)!; t.onPress = { [weak self] in guard let self else { return }; if s == .picture, settings.look[role].file.isEmpty { choose() } else { edit { $0.shape = s; if s.isBlocky { $0.outline = max($0.outline.rounded(), 1) } } } } }
        add(fills, .pointer, NSRect(x: 0, y: 188, width: w, height: 28)); fills.onChange = { [weak self] i in self?.edit { $0.fill = Fill(rawValue: i)! } }
        add(emojis, .pointer, NSRect(x: 0, y: 186, width: w, height: 32)); emojis.onPick = { [weak self] e in self?.edit { $0.emoji = e } }
        add(bring, .pointer, NSRect(x: 0, y: 186, width: w, height: 32)); bring.onPress = { [weak self] in self?.choose() }
        for (i, d) in paints.enumerated() {
            let x = CGFloat(i) * w / 4; add(d, .pointer, NSRect(x: x, y: 226, width: 28, height: 28)); paintNames.append(label(["Main", "Second", "Outline", "Glow"][i], .pointer, x + 34, 232, width: 60))
            d.onPress = { [weak self, weak d] in guard let self, let d else { return }
                let now = settings.look[role]; openMixer([now.a, now.b, now.line, now.glow][i], from: d) { [weak self] c in self?.edit { p in switch i { case 0: p.a = c; case 1: p.b = c; case 2: p.line = c; if p.outline < 0.1 { p.outline = 1.3 }; default: p.glow = c; if p.shine == 0 { p.shine = 0.5 } } } } }
        }
        func deg(_ v: Double) -> Double { ((v - 0.5) * 360).rounded() }
        dial("size", "Size", .pointer, 0, 264, { "\(String(format: "%.1f", Self.size($0)))×" }) { [weak self] v in self?.edit { $0.size = Self.size(v) } }
        dial("tilt", "Tilt", .pointer, 1, 264, { "\(Int(deg($0)))°" }) { [weak self] v in self?.edit { $0.tilt = deg(v) } }
        dial("outline", "Outline", .pointer, 0, 294, middle: false, { String(format: "%.1f", $0 * 4) }) { [weak self] v in self?.edit { $0.outline = v * 4 } }
        dial("glow", "Glow", .pointer, 1, 294, middle: false) { [weak self] v in self?.edit { $0.shine = v } }
        dial("shadow", "Shadow", .pointer, 0, 324, middle: false) { [weak self] v in self?.edit { $0.shadow = v } }
        dial("speed", "Speed", .pointer, 1, 324) { [weak self] v in self?.edit { $0.speed = v } }
        add(motions, .pointer, NSRect(x: 0, y: 360, width: w, height: 28)); motions.textSize = 11; motions.onChange = { [weak self] i in self?.edit { $0.motion = Motion(rawValue: i)! } }
        label("Sticker", .pointer, 0, 406, width: 54); add(stickers, .pointer, NSRect(x: 56, y: 398, width: w - 56, height: 32)); stickers.onPick = { [weak self] e in self?.edit { $0.sticker = e } }
    }
    private static func size(_ v: Double) -> Double { ((v < 0.5 ? 0.6 + 0.8 * v : 1 + (v - 0.5) * 4) * 20).rounded() / 20 }
    private static func place(_ s: Double) -> Double { s < 1 ? (s - 0.6) / 0.8 : 0.5 + (s - 1) / 4 }
    /// Changes the pointer on show, and puts it to use if it wasn't.
    private func edit(_ change: (inout Design) -> Void) { var l = settings.look; change(&l[role]); l.on[role.rawValue] = true; settings.look = l }

    private func buildInk(_ page: Tab, _ choice: Choice, _ dabs: [Dab], _ y: CGFloat, _ path: WritableKeyPath<Look, Ink>) {
        add(choice, page, NSRect(x: 0, y: y, width: w - 76, height: 28)); choice.onChange = { settings.look[keyPath: path].kind = Ink.Kind(rawValue: $0)! }
        for (i, d) in dabs.enumerated() {
            add(d, page, NSRect(x: w - 62 + CGFloat(i) * 34, y: y, width: 28, height: 28))
            d.onPress = { [weak self, weak d] in guard let self, let d else { return }; let now = settings.look[keyPath: path]
                openMixer(i == 0 ? now.a : now.b, from: d) { c in var l = settings.look; if i == 0 { l[keyPath: path].a = c } else { l[keyPath: path].b = c }; l[keyPath: path].kind = .own; settings.look = l } }
        }
    }
    private func buildTrail() {
        grid(trails, .trail, 0, side: 45, across: 8, named: true); for (i, t) in trails.enumerated() { t.onPress = { settings.look.trail.kind = Trail(rawValue: i)! } }
        label("Color", .trail, 0, 138); buildInk(.trail, trailInk, trailDabs, 160, \.trail.ink)
        dial("t.size", "Size", .trail, 0, 206) { settings.look.trail.size = $0 }; dial("t.amount", "Amount", .trail, 1, 206) { settings.look.trail.amount = $0 }
        dial("t.lasts", "Lasts", .trail, 0, 242) { settings.look.trail.lasts = $0 }; dial("t.spread", "Spread", .trail, 1, 242) { settings.look.trail.spread = $0 }
        dial("t.drift", "Drift", .trail, 0, 278, { $0 == 0.5 ? "None" : $0 > 0.5 ? "Up \(Int(($0 * 200 - 100).rounded()))" : "Down \(Int((100 - $0 * 200).rounded()))" }) { settings.look.trail.drift = $0 }
        add(trailEmoji, .trail, NSRect(x: 0, y: 322, width: w, height: 32)); trailEmoji.onPick = { settings.look.trail.emoji = $0 }
    }
    private func buildClick() {
        grid(clicks, .click, 0, side: 45, across: 8, named: true); for (i, t) in clicks.enumerated() { t.onPress = { settings.look.click.kind = Click(rawValue: i)! } }
        label("Color", .click, 0, 138); buildInk(.click, clickInk, clickDabs, 160, \.click.ink)
        dial("c.size", "Size", .click, 0, 206) { settings.look.click.size = $0 }; dial("c.amount", "Amount", .click, 1, 206) { settings.look.click.amount = $0 }
        dial("c.reach", "Reach", .click, 0, 242) { settings.look.click.reach = $0 }; dial("c.lasts", "Lasts", .click, 1, 242) { settings.look.click.lasts = $0 }
        label("Right clicks too", .click, 0, 283); add(rights, .click, NSRect(x: w - 40, y: 280, width: 40, height: 23)); rights.onChange = { settings.look.click.right = $0 }
        add(clickEmoji, .click, NSRect(x: 0, y: 322, width: w, height: 32)); clickEmoji.onPick = { settings.look.click.emoji = $0 }
    }
    private func buildMore() {
        label("Stay out of games", .more, 0, 9); add(avoids, .more, NSRect(x: w - 40, y: 6, width: 40, height: 23)); avoids.onChange = { settings.avoidsGames = $0 }
        label("Hides trails and clicks while a game or a full-screen app is in front. Your pointer stays as you set it.", .more, 0, 32, note: true, width: w - 70, tall: 32)
        label("Open at login", .more, 0, 83); add(login, .more, NSRect(x: w - 40, y: 80, width: 40, height: 23)); login.onChange = { [weak self] in LoginItem.set($0); self?.refresh() }
        add(avoid, .more, NSRect(x: 0, y: 122, width: w, height: 34)); avoid.onPress = { [weak self] in self?.actions.avoid(); self?.refresh() }
        avoidNote.font = .systemFont(ofSize: 11); avoidNote.alphaValue = 0.72; avoidNote.frame = NSRect(x: 0, y: 162, width: w, height: 32); pages[Tab.more.rawValue].addSubview(avoidNote); labels.append(avoidNote)
        label("\(Shortcut.name) turns everything off or back on, from any app.", .more, 0, 212, note: true, tall: 16)
        label("These are your Mac's real pointers, so there's no lag. The normal ones come back when you quit Scamp. Games and drawing apps that bring their own pointer keep it.", .more, 0, 236, note: true, tall: 46)
        let quit = PillButton("Quit Scamp"); quit.onPress = actions.quit; add(quit, .more, NSRect(x: 0, y: tall - 38, width: w, height: 34))
    }

    // MARK: Doing things

    func show(_ new: Tab, role: Role? = nil) {
        closeMixer(); tab = new; if let role { self.role = role; roles.selected = role.rawValue }
        tabs.selected = new.rawValue; for (i, p) in pages.enumerated() { p.isHidden = i != new.rawValue }; refresh()
    }
    func leave() { closeMixer(); pad.stop() }
    private func surprise() {
        let old = settings.look; var new = Look.surprise(from: old)
        switch tab {
        case .looks, .more: break
        case .pointer: var d = new[.arrow]; if role != .arrow { d = d.dressed(as: role) }; d.size = old[role].size; new = old; new[role] = d; new.on[role.rawValue] = true
        case .trail: let t = new.trail; new = old; new.trail = t
        case .click: let c = new.click; new = old; new.click = c
        }
        new.id = UUID().uuidString; settings.look = new
    }
    private func keepLook() {
        var l = settings.look; l.id = UUID().uuidString
        let taken = Set(settings.saved.map(\.name)); l.name = "Look \((1...).first { !taken.contains("Look \($0)") }!)"
        settings.saved.insert(l, at: 0); if tab != .looks { show(.looks) }; shelf.contentView.scroll(to: .zero)
    }
    private func choose() {
        let open = NSOpenPanel(); open.allowedContentTypes = [.image] + ["cur", "ani"].compactMap { UTType(filenameExtension: $0) }; open.message = "Pick a picture, a GIF, or a .cur or .ani pointer"
        open.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1); NSApp.activate(ignoringOtherApps: true)
        open.begin { [weak self] r in if r == .OK, let url = open.url { self?.take(Pictures.bring(url)) } }
    }
    @discardableResult func take(_ new: (file: String, tip: CGPoint?)?) -> Bool {
        guard let new else { NSSound.beep(); note.stringValue = "That file isn't a picture Scamp can read."; return false }
        if tab != .pointer { show(.pointer) }
        edit { $0.shape = .picture; $0.file = new.file; $0.tipX = Double(new.tip?.x ?? 0); $0.tipY = Double(new.tip?.y ?? 0); $0.outline = 0 }
        return true
    }
    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        let board = s.draggingPasteboard
        if let url = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first { return take(Pictures.bring(url)) }
        return take((board.data(forType: .png) ?? board.data(forType: .tiff)).flatMap(Pictures.keep))
    }
    private func openMixer(_ colour: UInt32, from dab: NSView, _ change: @escaping (UInt32) -> Void) {
        let r = dab.convert(dab.bounds, to: self), s = Mixer.size, below = r.maxY + 8
        mixer.frame.origin = NSPoint(x: min(max(r.midX - s.width / 2, 232), bounds.width - s.width - 12), y: below + s.height < bounds.height - 8 ? below : r.minY - s.height - 8)
        mixer.onChange = change; mixer.open(on: colour); shade.isHidden = false; mixer.spring(from: 0.9)
    }
    private func closeMixer() { guard !shade.isHidden else { return }; mixer.done(); shade.isHidden = true; (window as? Options)?.takeKeys(false) }
    var isMixing: Bool { !shade.isHidden }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); refresh() }

    // MARK: Keeping up

    private var ink = NSColor.white, paper = NSColor.black, painted: [String: String] = [:]
    /// Runs `work` only when what it depends on has changed.
    private func when(_ key: String, _ value: String, _ work: () -> Void) { if painted[key] != value { painted[key] = value; work() } }

    func refresh() {
        let look = settings.look, d = look[role], a = look[.arrow], isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let tone = [a.a, a.b, a.glow].max { parts($0).s * parts($0).b < parts($1).s * parts($1).b }!
        when("colours", "\(isDark) \(tone)") {
            paper = NSColor(hex: isDark ? mix(tone, 0x16151C, 0.9) : mix(tone, 0xFFFFFF, 0.88)); ink = NSColor(hex: isDark ? 0xF5F2F8 : 0x2A2330)
            layer?.backgroundColor = paper.cgColor; layer?.borderWidth = 1; layer?.borderColor = ink.withAlphaComponent(0.12).cgColor
            (controls + own + [mixer]).forEach(dress); labels.forEach { $0.textColor = ink }
        }
        dice.title = switch tab { case .looks, .more: "Surprise me"; case .pointer: "Random pointer"; case .trail: "Random trail"; case .click: "Random click" }
        back.alphaValue = settings.past.isEmpty ? 0.4 : 1
        uncover.isHidden = !isCovered; dice.isProminent = !isCovered
        note.stringValue = isCovered ? "Your Mac's own pointer colors are on, so it shows its arrow instead of this one. Press Reset Colors in Settings and yours will show up." : hidingFrom.map { "Trails and clicks are hiding while \($0) is in front." } ?? (!look.on.contains(true) ? "Your pointer is still the normal one. Pick or change anything to start using it." : "")
        if isHiddenOrHasHiddenAncestor || window?.isVisible != true { pad.stop() } else { pad.show(look, tab == .pointer ? .close(role) : .play(trail: tab != .click, click: tab != .trail)) }
        switch tab {
        case .looks: refreshLooks(look)
        case .pointer: refreshPointer(look, d)
        case .trail:
            let t = look.trail; trails.enumerated().forEach { $1.isOn = $0 == t.kind.rawValue }; refreshInk(t.ink, trailInk, trailDabs)
            for (k, v) in ["size": t.size, "amount": t.amount, "lasts": t.lasts, "spread": t.spread, "drift": t.drift] { dials["t." + k]?.slider.value = v }
            trailEmoji.isHidden = t.kind != .emoji; trailEmoji.selected = t.emoji
            when("trails", "\(t.ink) \(t.emoji) \(a)") { let c = samples(t.ink, a); for k in Trail.allCases { trails[k.rawValue].picture = Samples.trail(k, c, t, a) } }
        case .click:
            let c = look.click; clicks.enumerated().forEach { $1.isOn = $0 == c.kind.rawValue }; refreshInk(c.ink, clickInk, clickDabs)
            for (k, v) in ["size": c.size, "amount": c.amount, "lasts": c.lasts, "reach": c.reach] { dials["c." + k]?.slider.value = v }
            clickEmoji.isHidden = c.kind != .emoji; clickEmoji.selected = c.emoji; rights.isOn = c.right
            when("clicks", "\(c.ink) \(c.emoji) \(c.ink.kind == .pointer ? "\(a)" : "")") { let all = samples(c.ink, a); for k in Click.allCases { clicks[k.rawValue].picture = Samples.click(k, all, c.emoji) } }
        case .more:
            avoids.isOn = settings.avoidsGames; login.isOn = LoginItem.isOn
            let names = settings.avoided.map { id in NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id }
            avoidNote.stringValue = names.isEmpty ? "For apps where you never want trails and clicks. Click the app first, then this." : "Keeping out of \(names.formatted()). Do it again to undo."
        }
    }
    private func dress(_ v: NSView) {
        switch v { case let c as Choice: c.ink = ink; c.paper = paper; case let c as Control: c.ink = ink; c.paper = paper; case let c as Dial: c.ink = ink; c.paper = paper; case let c as EmojiRow: c.ink = ink; c.paper = paper; default: break }
    }
    private func refreshInk(_ i: Ink, _ choice: Choice, _ dabs: [Dab]) { choice.selected = i.kind.rawValue; dabs[0].colours = [NSColor(hex: i.a)]; dabs[1].colours = [NSColor(hex: i.b)]; dabs.forEach { $0.alphaValue = i.kind == .own ? 1 : 0.45 } }
    private func samples(_ i: Ink, _ d: Design) -> [UInt32] {
        if i.kind == .rainbow || i.kind == .pointer && d.fill == .rainbow { return [0xFF5C9A, 0xFF8A3D, 0xFFD23E, 0x5FE08A, 0x4FC3FF, 0xA67BFF] }
        let two = i.kind == .own ? (i.a, i.b) : [.fade, .split, .stripes].contains(d.fill) ? (d.a, d.b) : (d.a, d.a); return (0..<6).map { mix(two.0, two.1, CGFloat($0) / 5) }
    }
    private func refreshPointer(_ look: Look, _ d: Design) {
        used.isOn = look.on[role.rawValue]; shapes.enumerated().forEach { $1.isOn = $0 == d.shape.rawValue }
        fills.isHidden = d.shape.isImage; fills.selected = d.fill.rawValue; emojis.isHidden = d.shape != .emoji; emojis.selected = d.emoji; bring.isHidden = d.shape != .picture
        for (i, c) in [d.a, d.b, d.line, d.glow].enumerated() { paints[i].colours = [NSColor(hex: c)]; let dim = i < 2 && d.shape.isImage || i == 0 && d.fill == .rainbow; paints[i].alphaValue = dim ? 0.35 : 1; paintNames[i].alphaValue = dim ? 0.35 : 1 }
        for (k, v) in ["size": Self.place(d.size), "tilt": d.tilt / 360 + 0.5, "outline": d.outline / 4, "glow": d.shine, "shadow": d.shadow, "speed": d.speed] { dials[k]?.slider.value = v }
        motions.selected = d.motion.rawValue; stickers.selected = d.sticker; dials["speed"]?.alphaValue = PointerArt.frames(of: d).0 > 1 ? 1 : 0.45
        var plain = d; plain.shape = .arrow; plain.size = 1; plain.tilt = 0; plain.motion = .still; plain.sticker = ""; plain.speed = 0; plain.tipX = 0; plain.tipY = 0; plain.shine = min(d.shine, 0.5)
        when("shapes", "\(plain)") { DispatchQueue.main.async { [self] in for s in Shape.allCases { var p = plain; p.shape = s; shapes[s.rawValue].picture = PointerArt.draw(p, scale: 2, only: 0).images[0] } } }
    }
    private func refreshLooks(_ look: Look) {
        when("ready", "") { for (t, l) in zip(ready, Look.ready) { t.picture = PointerArt.draw(l[.arrow], scale: 2.6, only: 4 % PointerArt.frames(of: l[.arrow]).0).images[0] } }
        let ids = settings.saved.map(\.id)
        if ids != ownIDs || shelves.frame.height < 2 {
            ownIDs = ids; own.forEach { $0.removeFromSuperview() }
            own = settings.saved.map { l in
                let t = Tile(l.name, kind: "look"); dress(t); t.picture = PointerArt.draw(l[.arrow], scale: 2, only: 0).images[0]
                t.onPress = { settings.look = l }; t.onDelete = { settings.saved.removeAll { $0.id == l.id } }; shelves.addSubview(t); return t
            }
            let side: CGFloat = 70, gap = (w - 5 * side) / 4; var y: CGFloat = 0
            func lay(_ tiles: [Tile], _ title: NSTextField) { title.isHidden = tiles.isEmpty; guard !tiles.isEmpty else { return }; title.frame = NSRect(x: 0, y: y, width: w, height: 17); y += 22
                for (i, t) in tiles.enumerated() { t.frame = NSRect(x: CGFloat(i % 5) * (side + gap), y: y + CGFloat(i / 5) * (side + 20), width: side, height: side + 14) }; y += CGFloat((tiles.count + 4) / 5) * (side + 20) + 6 }
            lay(own, mine); lay(ready, made); shelves.frame = NSRect(x: 0, y: 0, width: w, height: max(y, tall))
        }
        for (t, l) in zip(own, settings.saved) { t.isOn = l.matches(look) }
        for (t, l) in zip(ready, Look.ready) { t.isOn = look.on.contains(true) && Self.fitted(l).matches(look) }
    }
}

/// Trails and clicks in miniature.
private enum Samples {
    private static let s: CGFloat = 50
    private static func put(_ i: CGImage, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ turn: CGFloat, _ g: CGContext) { let k = size / CGFloat(max(i.width, i.height)), w = CGFloat(i.width) * k, h = CGFloat(i.height) * k; g.saveGState(); g.interpolationQuality = .high; g.translateBy(x: x, y: y); g.rotate(by: turn); g.draw(i, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)); g.restoreGState() }
    private static let nothing = picture(CGSize(width: s, height: s), scale: 2) { g in g.setStrokeColor(rgb(0x8A8A94)); g.setLineWidth(2.6); g.setLineCap(.round); g.strokeEllipse(in: CGRect(x: 15, y: 15, width: 20, height: 20)); g.move(to: CGPoint(x: 18, y: 32)); g.addLine(to: CGPoint(x: 32, y: 18)); g.strokePath() }
    private static func crooked(_ a: CGPoint, _ b: CGPoint, _ c: UInt32, _ g: CGContext) { let d = CGPoint(x: b.x - a.x, y: b.y - a.y), n = CGPoint(x: -d.y, y: d.x); g.setStrokeColor(rgb(c)); g.setLineWidth(2.6); g.setLineCap(.round); g.setLineJoin(.round); g.addLines(between: [a, CGPoint(x: a.x + d.x * 0.36 + n.x * 0.16, y: a.y + d.y * 0.36 + n.y * 0.16), CGPoint(x: a.x + d.x * 0.6 - n.x * 0.14, y: a.y + d.y * 0.6 - n.y * 0.14), b]); g.strokePath() }

    static func trail(_ k: Trail, _ c: [UInt32], _ t: TrailStyle, _ d: Design) -> CGImage {
        guard k != .off else { return nothing }
        let bits: [Trail: Bit] = [.sparkle: .star, .fire: .glow, .bubbles: .bubble, .hearts: .heart, .pixels: .square, .paws: .paw, .snow: .snow, .smoke: .puff, .notes: .note, .dots: .dot, .rings: .ring], c = k == .fire && t.ink.kind == .rainbow ? [0xFF4A1C, 0xFF6A1A, 0xFF8A2A, 0xFFB52E, 0xFFD23E, 0xFFE27A] : c
        var plain = d; plain.size = 1; plain.sticker = ""; plain.shine = 0
        let copy = k == .echo ? PointerArt.draw(plain, scale: 2, only: 0).images[0] : nil
        return picture(CGSize(width: s, height: s), scale: 2) { g in
            func at(_ t: CGFloat) -> CGPoint { CGPoint(x: 8 + 32 * t, y: 13 + 24 * t + 5 * sin(t * 6)) }
            if k == .ribbon { g.setLineCap(.round); for i in 0..<30 { let u = CGFloat(i) / 30; g.setStrokeColor(rgb(c[min(Int(u * 6), 5)])); g.setLineWidth(2 + 6 * u); g.move(to: at(u)); g.addLine(to: at(u + 1 / 30)); g.strokePath() }; return }
            if k == .zap { for i in 0..<3 { crooked(at(CGFloat(i) / 3), at(CGFloat(i + 1) / 3), c[i * 2], g) }; return }
            if let copy { for i in 0..<3 { g.setAlpha([0.25, 0.55, 1][i]); put(copy, 14 + 11 * CGFloat(i), 17 + 8 * CGFloat(i), 27, 0, g) }; return }
            let n = k == .emoji ? 3 : 6
            for i in 0..<n { let u = CGFloat(i) / CGFloat(n - 1), p = at(u), size = (k == .smoke || k == .fire ? 10 : k == .emoji ? 9 : 6) + 9 * u; put(k == .emoji ? Emoji.image(t.emoji) : bits[k]!.image(c[i], size: size, scale: 2), p.x, p.y, size, k == .paws ? -0.9 : 0, g) }
        }
    }
    static func click(_ k: Click, _ c: [UInt32], _ emoji: String) -> CGImage {
        guard k != .off else { return nothing }
        let bits: [Click: Bit] = [.confetti: .square, .hearts: .heart, .stars: .star, .bubbles: .bubble, .pixels: .square, .fireworks: .glow, .splash: .drop, .notes: .note, .snow: .snow, .paws: .paw]
        return picture(CGSize(width: s, height: s), scale: 2) { g in
            let rings: [CGFloat] = k == .ring ? [34, 18] : [40, 28, 16, 6]
            if k == .ring || k == .ripple { for (i, r) in rings.enumerated() { put(Bit.ring.image(c[i % 6], size: r, scale: 2), 25, 25, r, 0, g) }; return }
            for i in 0..<6 {
                let a = CGFloat(i) / 6 * 2 * .pi + (k == .paws || k == .splash ? .pi / 6 : 0), loose: CGFloat = k == .confetti ? [17, 9, 15, 11, 18, 8][i] : 14, u = CGPoint(x: cos(a), y: sin(a)), size: CGFloat = k == .confetti ? 7 : k == .fireworks ? 13 : 11
                func p(_ r: CGFloat) -> CGPoint { CGPoint(x: 25 + u.x * r, y: 25 + u.y * r) }
                if k == .burst { g.setStrokeColor(rgb(c[i])); g.setLineCap(.round); g.setLineWidth(3); g.move(to: p(8)); g.addLine(to: p(17)); g.strokePath(); continue }
                if k == .zap { crooked(p(5), p(19), c[i], g); continue }
                if k == .emoji { put(Emoji.image(emoji), p(14).x, p(14).y, 12, 0, g); continue }
                put(bits[k]!.image(c[i], size: size, scale: 2), p(loose).x, p(loose).y, size, k == .confetti ? CGFloat(i) * 0.9 : k == .paws || k == .splash ? a - .pi / 2 : 0, g)
            }
        }
    }
}
