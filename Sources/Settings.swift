import Foundation
import os
import QuartzCore

let log = Logger(subsystem: "local.scamp", category: "app")
let settings = Settings()

/// Everything that's remembered between launches.
final class Settings {
    private let store = UserDefaults.standard
    var onChange: (() -> Void)?

    private static func load<T: Decodable>(_ key: String) -> T? { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
    private func keep<T: Encodable>(_ value: T, _ key: String) { if let d = try? JSONEncoder().encode(value) { store.set(d, forKey: key) } }

    /// What's worn now. Changes close together, like dragging a slider, are undone as one.
    var look: Look = { let l: Look? = load("look"); return l.flatMap { $0.isSound ? $0 : nil } ?? old() }() {
        didSet {
            guard look != oldValue else { return }
            let now = CACurrentMediaTime()
            if !isUndoing, now - changedAt > 0.7 || look.id != oldValue.id { past.append(oldValue); if past.count > 60 { past.removeFirst() } }
            changedAt = now; keep(look, "look"); onChange?()
        }
    }
    private(set) var past: [Look] = []
    private var changedAt = -9.0, isUndoing = false
    func undo() { guard let last = past.popLast() else { return }; isUndoing = true; look = last; isUndoing = false; changedAt = -9 }

    var saved: [Look] = (load("saved") ?? [Look]()).filter(\.isSound) { didSet { keep(saved, "saved"); onChange?() } }
    var avoidsGames = UserDefaults.standard.object(forKey: "avoidsGames") as? Bool ?? true { didSet { store.set(avoidsGames, forKey: "avoidsGames"); onChange?() } }
    /// Apps it always keeps out of the way of, by bundle ID.
    var avoided: [String] = UserDefaults.standard.stringArray(forKey: "avoided") ?? [] { didSet { store.set(avoided, forKey: "avoided"); onChange?() } }
    /// Colours mixed lately.
    var recent: [UInt32] = (UserDefaults.standard.array(forKey: "recent") as? [Int] ?? []).map { UInt32($0 & 0xFFFFFF) } { didSet { store.set(recent.map(Int.init), forKey: "recent") } }
    var hasToldColours = UserDefaults.standard.bool(forKey: "hasToldColours") { didSet { store.set(hasToldColours, forKey: "hasToldColours") } }
    var hasMet = UserDefaults.standard.bool(forKey: "hasMet2") { didSet { store.set(hasMet, forKey: "hasMet2") } }

    /// What was picked in version 1, when there were only a few choices.
    private static func old() -> Look {
        let d = UserDefaults.standard, tints: [UInt32] = [0, 0xFF5C9A, 0xFF8A3D, 0xFFD23E, 0x5FE08A, 0x4FC3FF, 0xA67BFF, 0xFFFFFF]
        func number(_ key: String) -> Int? { d.object(forKey: key) as? Int }
        let names = ["", "", "Paws", "Candy", "Neon", "Gold", "Rainbow", "Fire", "Pixel", "Knight", "Magic", "Artist"], skin = number("skin") ?? 0
        var l = Look()
        if names.indices.contains(skin), let r = Look.ready.first(where: { $0.name == names[skin] }) { l = r; l.name = ""; l.on = [true, false, false]; l.id = UUID().uuidString }
        if let t = number("trail").flatMap(Trail.init) { l.trail = TrailStyle(kind: t) }
        if let c = number("click").flatMap(Click.init) { l.click = ClickStyle(kind: c) }
        if let t = number("tint"), t > 0, t < tints.count { l.trail.ink = .own(tints[t], tints[t]); l.click.ink = l.trail.ink }
        if let a = d.object(forKey: "amount") as? Double { l.trail.amount = min(max(a, 0), 1); l.click.amount = l.trail.amount }
        return l
    }
}
