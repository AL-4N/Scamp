import AppKit

/// Swaps the pictures macOS itself uses for its pointers, so there's no lag and every app gets them.
/// Apple has no public way to do this, so it asks the window server directly, and does nothing if a future macOS says no.
/// The originals are kept with the window server too: even after a crash the next launch can put them back,
/// and logging out always does.
final class RealPointer {
    typealias Shot = PointerArt.Shot
    private typealias Main = @convention(c) () -> Int32
    private typealias Copy = @convention(c) (Int32, UnsafePointer<CChar>, UnsafeMutablePointer<CGSize>, UnsafeMutablePointer<CGPoint>, UnsafeMutablePointer<Int>, UnsafeMutablePointer<CGFloat>, UnsafeMutablePointer<Unmanaged<CFArray>?>) -> Int32
    private typealias Register = @convention(c) (Int32, UnsafePointer<CChar>, Bool, Bool, CGSize, CGPoint, Int, CGFloat, CFArray, UnsafeMutablePointer<Int32>) -> Int32
    private typealias Remove = @convention(c) (Int32, UnsafePointer<CChar>, Bool) -> Int32

    private let connection: Int32, copy: Copy, register: Register, remove: Remove, prefix: String
    /// The system's names for each pointer.
    let names: [Role: [String]]
    static let system: [Role: [String]] = [.arrow: ["com.apple.coregraphics.Arrow", "com.apple.coregraphics.ArrowS"], .link: ["com.apple.cursor.13"], .text: ["com.apple.coregraphics.IBeam", "com.apple.coregraphics.IBeamS"]]

    init?(names: [Role: [String]] = RealPointer.system, prefix: String = "local.scamp.original.") {
        guard let lib = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY), let m = dlsym(lib, "CGSMainConnectionID"), let c = dlsym(lib, "CGSCopyRegisteredCursorImages"),
              let r = dlsym(lib, "CGSRegisterCursorWithImages"), let d = dlsym(lib, "CGSRemoveRegisteredCursor") else { log.error("no way to change the pointer on this macOS"); return nil }
        connection = unsafeBitCast(m, to: Main.self)(); copy = unsafeBitCast(c, to: Copy.self); register = unsafeBitCast(r, to: Register.self); remove = unsafeBitCast(d, to: Remove.self)
        self.names = names; self.prefix = prefix
    }
    /// What each name held right after this app put its own pointer there.
    private var mine: [String: Int] = [:]
    private func mark(_ s: Shot?) -> Int? { s.map { var h = Hasher(); h.combine($0.size.width); h.combine($0.size.height); h.combine($0.tip.x); h.combine($0.tip.y); h.combine($0.frames); h.combine($0.images.first?.dataProvider?.data as Data?); return h.finalize() } }
    /// macOS draws its own pointers afresh when their colours change. Wherever it has, that's the new original to go back to.
    func learn() {
        for (name, was) in mine { if let now = look(at: name), mark(now) != was, look(at: prefix + name) != nil { put(now, at: prefix + name); mine[name] = nil } }
    }
    func isChanged(_ role: Role) -> Bool { names[role]?.contains { look(at: prefix + $0) != nil } ?? false }

    func look(at name: String) -> Shot? {
        var size = CGSize.zero, tip = CGPoint.zero, n = 0, pace: CGFloat = 0, out: Unmanaged<CFArray>?
        guard copy(connection, name, &size, &tip, &n, &pace, &out) == 0, let images = out?.takeRetainedValue() as? [CGImage], !images.isEmpty else { return nil }
        return Shot(size: size, tip: tip, frames: n, pace: pace, images: images)
    }
    @discardableResult func put(_ look: Shot, at name: String) -> Bool {
        var seed: Int32 = 0
        let error = register(connection, name, true, true, look.size, look.tip, look.frames, look.pace, look.images as CFArray, &seed)
        if error != 0 { log.error("pointer \(name, privacy: .public): \(error)") }
        return error == 0
    }
    func forget(_ name: String) { _ = remove(connection, name, true) }
    /// macOS only loads the hand once some app has asked for it. Until then, this is what it would load.
    private func fresh(_ role: Role) -> Shot? {
        guard role == .link else { return nil }
        let c = NSCursor.pointingHand, images = c.image.representations.sorted { $0.pixelsWide < $1.pixelsWide }.compactMap { r -> CGImage? in var box = CGRect(origin: .zero, size: r.size); return r.cgImage(forProposedRect: &box, context: nil, hints: nil) }
        return images.isEmpty ? nil : Shot(size: c.image.size, tip: c.hotSpot, frames: 1, pace: 0, images: images)
    }

    /// Whether it took.
    @discardableResult func wear(_ look: Shot, as role: Role) -> Bool {
        var took = false
        for name in names[role] ?? [] {
            let safe = prefix + name
            if self.look(at: safe) == nil {                                  // keep the original before touching anything
                guard let original = self.look(at: name) ?? fresh(role), put(original, at: safe), self.look(at: safe) != nil else { log.error("couldn't keep the original \(name, privacy: .public), so it was left alone"); continue }
            }
            if put(look, at: name) { took = true; mine[name] = mark(self.look(at: name)) }
        }
        return took
    }
    func restore(_ role: Role) { for name in names[role] ?? [] { if let original = look(at: prefix + name), put(original, at: name) { forget(prefix + name); mine[name] = nil } } }
    func restoreAll() { Role.allCases.forEach(restore) }
}
