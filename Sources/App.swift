import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private(set) var options: Options!
    let front = Front(), effects = Effects(), follow = Follow()
    private(set) var real: RealPointer?
    private var shortcut: Shortcut?, slow: Timer?, quitting: DispatchSourceSignal?
    private(set) var isOff = false
    /// The last app in front that isn't this one.
    private var other: NSRunningApplication?

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()
        options = Options(actions: .init(avoid: { [weak self] in self?.avoid() }, quit: { NSApp.terminate(nil) }))
        settings.onChange = { [weak self] in self?.apply() }
        front.onChange = { [weak self] in self?.apply() }
        other = NSWorkspace.shared.frontmostApplication
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app.processIdentifier != getpid() { self?.other = app }
            self?.front.look()
        }
        // macOS can go back to its own pointers by itself at these times
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] { center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.again() } }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.again() }
        // Mouse only: watching other apps' keys would need a permission, and isn't done
        follow.onMove = { [weak self] in self?.effects.moved(to: $0) }
        follow.onPress = { [weak self] in self?.effects.clicked(at: $0, right: $1) }
        slow = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.follow.check(); self?.front.look(); self?.checkColours() }
        slow?.tolerance = 0.5
        shortcut = Shortcut { [weak self] in self?.toggleAll() }
        signal(SIGTERM, SIG_IGN); quitting = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main); quitting?.setEventHandler { NSApp.terminate(nil) }; quitting?.resume()
        real = makePointer(); macColours = areMacColoursOn()
        front.look(); apply()
        if !settings.hasMet { settings.hasMet = true; openOptions() }
        if isCovered, !settings.hasToldColours { settings.hasToldColours = true; openOptions() }
    }
    /// Tests swap these for ones that touch nothing real.
    var areMacColoursOn: () -> Bool = { MacColours.areOn }
    var makePointer: () -> RealPointer? = { RealPointer() }
    var hasMenu = true

    /// Makes everything match the settings.
    func apply() {
        let look = settings.look
        effects.look = look
        effects.isOn = !isOff && !front.isBusy && (look.trail.kind != .off || look.click.kind != .off)
        follow.wants = (effects.isOn && look.trail.kind != .off, effects.isOn && look.click.kind != .off)
        dress(after: 0.12)
        options.content.hidingFrom = !isOff && front.isBusy ? NSWorkspace.shared.frontmostApplication?.localizedName ?? "this app" : nil
        options.content.isCovered = isCovered
        if options.isVisible { options.content.refresh() }
    }

    // MARK: The real pointers

    private var macColours = false
    /// The Mac's own pointer colours are painting over the pointer that should be showing.
    var isCovered: Bool { macColours && !isOff && settings.look.on.contains(true) }
    func checkColours() {
        let now = areMacColoursOn(); guard now != macColours else { return }
        macColours = now; if !now { settings.hasToldColours = false }
        log.notice("the Mac's pointer colours are \(now ? "on" : "off", privacy: .public)")
        apply()
        // macOS redraws its own pointers around now, over these ones
        for wait in [0.6, 3] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.real?.learn(); self?.again() } }
    }
    private func again() { for r in Role.allCases { worn[r] = nil }; dress(after: 0.8) }

    private var worn: [Role: Design] = [:], waiting: DispatchWorkItem?
    private let studio = DispatchQueue(label: "local.scamp.studio", qos: .userInitiated)
    /// Waits for things to settle, so dragging a slider doesn't redraw every pointer on every step.
    private func dress(after wait: Double) {
        waiting?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.dressNow() }; waiting = job
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: job)
    }
    private func dressNow() {
        let look = settings.look, d = look[.arrow], sharp = NSScreen.main?.backingScaleFactor ?? 2
        if look.trail.kind == .echo { let s = PointerArt.draw(d, scale: sharp, only: 0); effects.ghost = (s.images[0], s.size, s.tip) }
        guard let real else { return }
        for role in Role.allCases {
            guard !isOff, look.on[role.rawValue] else { worn[role] = nil; if real.isChanged(role) { real.restore(role) }; continue }
            let d = look[role]
            guard worn[role] != d else { continue }
            worn[role] = d
            studio.async { let shot = PointerArt.shot(d); DispatchQueue.main.async { [weak self] in guard let self, worn[role] == d else { return }; if !real.wear(shot, as: role) { log.error("\(role.name, privacy: .public) pointer wasn't taken") } } }
        }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { if isOff { toggleAll() }; openOptions(); return false }
    func applicationWillTerminate(_ note: Notification) { worn = [:]; waiting?.cancel(); real?.restoreAll() }

    // MARK: Menu

    private func buildMenu() {
        guard hasMenu else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); self.item = item
        var d = Design(); d.outline = 0; d.shadow = 0; d.size = 0.68
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            let s = PointerArt.draw(d, scale: 4); g.interpolationQuality = .high; g.draw(s.images[0], in: CGRect(x: 1.5, y: 16.5 - s.size.height + 0.5, width: s.size.width, height: s.size.height))
            g.setFillColor(rgb(0)); g.addPath(PointerArt.star(3.9, 0.3, 4, at: CGPoint(x: 13.4, y: 13.2))); g.fillPath(); return true
        }
        icon.isTemplate = true
        item.button?.image = icon; item.button?.setAccessibilityLabel("Scamp")
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false; item.menu = menu
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false, enabled: Bool = true, to m: NSMenu? = nil, _ what: Any? = nil) { let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self; i.state = on ? .on : .off; i.isEnabled = enabled; i.representedObject = what; (m ?? menu).addItem(i) }
        if isCovered { add("Your Mac's pointer colors are covering this one. Fix it", #selector(uncover)); menu.addItem(.separator()) }
        if !isOff, front.isBusy { add("Trails are hiding while \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "this app") is in front", nil, enabled: false) }
        add("Customize", #selector(openOptions)); add("Surprise me", #selector(surprise))
        let looks = NSMenu(); looks.autoenablesItems = false
        for l in settings.saved { add(l.name, #selector(wearSaved), on: l.matches(settings.look), to: looks, l.id) }
        if !settings.saved.isEmpty { looks.addItem(.separator()) }
        for l in Look.ready { add(l.name, #selector(wearReady), to: looks, l.id) }
        let i = NSMenuItem(title: "Looks", action: nil, keyEquivalent: ""); i.submenu = looks; menu.addItem(i); menu.addItem(.separator())
        if let app = other, let id = app.bundleIdentifier { add("Keep trails out of \(app.localizedName ?? id)", #selector(avoid), on: settings.avoided.contains(id)) }
        add(isOff ? "Turn everything back on" : "Turn everything off", #selector(toggleAll))
        menu.addItem(.separator()); add("Quit Scamp", #selector(quit))
    }
    @objc private func uncover() { MacColours.openSettings() }
    @objc func openOptions() { options.open(under: item?.button?.window?.frame) }
    @objc private func surprise() { settings.look = Look.surprise(from: settings.look) }
    @objc private func wearSaved(_ i: NSMenuItem) { if let l = settings.saved.first(where: { $0.id == i.representedObject as? String }) { settings.look = l } }
    @objc private func wearReady(_ i: NSMenuItem) { if let l = Look.ready.first(where: { $0.id == i.representedObject as? String }) { OptionsView.wear(l) } }
    @objc private func avoid() { guard let id = other?.bundleIdentifier else { return }; if let i = settings.avoided.firstIndex(of: id) { settings.avoided.remove(at: i) } else { settings.avoided.append(id) }; front.look() }
    @objc func toggleAll() { isOff.toggle(); if isOff { options.close() }; apply() }
    @objc private func quit() { NSApp.terminate(nil) }
}
