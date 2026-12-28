import AppKit

/// Knows where the pointer is. A gaming mouse speaks up to a thousand times a second, and only listening to all of
/// that costs more than everything drawn for it. So the first move just wakes this up. From then on it looks for
/// itself, sixty times a second, and goes back to waiting once the pointer rests.
final class Follow {
    var onMove: ((CGPoint) -> Void)?, onPress: ((CGPoint, Bool) -> Void)?
    /// Tests swap this for a pointer of their own.
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    var listens = true
    /// What anyone wants to know. Nothing at all happens here while that's nothing.
    var wants = (moves: false, presses: false) { didSet { if wants != oldValue { settle() } } }
    private(set) var looking: Timer?, looks = 0

    private var waiting: [Any] = [], pressing: [Any] = []
    private var spot = CGPoint.zero, still = 0, silences = 0, held = 0
    /// macOS isn't passing the mouse on, so there's nothing to wait for.
    private var isDeaf = false

    private func settle() {
        if wants.presses, pressing.isEmpty { pressing = monitors([.leftMouseDown, .rightMouseDown]) { [weak self] e in guard let self else { return }; heard(); if !isDeaf { onPress?(pointer(), e.type == .rightMouseDown) } } }
        if !wants.presses { drop(&pressing) }
        if wants.moves || wants.presses && isDeaf { if looking == nil { isDeaf ? look() : rest() } } else { looking?.invalidate(); looking = nil; drop(&waiting) }
    }
    private func monitors(_ kinds: NSEvent.EventTypeMask, _ then: @escaping (NSEvent) -> Void) -> [Any] {
        guard listens else { return [] }
        return [NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: then), NSEvent.addLocalMonitorForEvents(matching: kinds) { then($0); return $0 }].compactMap { $0 }
    }
    private func drop(_ list: inout [Any]) { list.forEach(NSEvent.removeMonitor); list = [] }
    private func heard() { silences = 0; if isDeaf { isDeaf = false; settle() } }

    private func rest() {
        looking?.invalidate(); looking = nil; spot = pointer()
        if waiting.isEmpty { waiting = monitors([.mouseMoved, .leftMouseDragged, .rightMouseDragged]) { [weak self] _ in self?.heard(); self?.look() } }
    }
    private func look() {
        guard looking == nil, wants.moves || isDeaf else { return }
        still = 0; if !isDeaf { drop(&waiting) }
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.002; RunLoop.main.add(t, forMode: .common); looking = t
        tick()
    }
    private func tick() {
        looks += 1
        let p = pointer()
        if p != spot { spot = p; still = 0; onMove?(p) } else { still += 1 }
        if isDeaf { let down = NSEvent.pressedMouseButtons & 3, new = down & ~held; held = down; if new != 0, wants.presses { onPress?(p, new == 2) } }
        else if still > 20 { rest() }
    }
    /// Now and then: if the pointer has clearly moved and macOS never said so, stop waiting to be told.
    func check() {
        guard looking == nil, wants.moves else { return }
        let now = pointer(); defer { spot = now }
        guard now != spot else { return }
        silences += 1; if silences > 2 { isDeaf = true; log.notice("no mouse events, so asking for the position instead") }
        look()
    }
}
