import Foundation

enum Shape: Int, CaseIterable, Codable {
    case arrow, slim, puffy, dart, triangle, pixel, hand, beam, dot, ring, cross, spinner, star, heart, bolt, drop, diamond, leaf, sword, wand, pencil, paw, emoji, picture
    var name: String { ["Arrow", "Slim", "Puffy", "Dart", "Triangle", "Pixel", "Hand", "Text beam", "Dot", "Ring", "Crosshair", "Spinner", "Star", "Heart", "Bolt", "Drop", "Gem", "Leaf", "Sword", "Wand", "Pencil", "Paw", "Emoji", "Picture"][rawValue] }
    /// It clicks where its middle is, not at a tip.
    var isCentred: Bool { [.beam, .dot, .ring, .cross, .spinner].contains(self) }
    var isBlocky: Bool { self == .pixel || self == .sword }
    var isImage: Bool { self == .emoji || self == .picture }
}
enum Fill: Int, CaseIterable, Codable { case solid, fade, split, stripes, rainbow, glass
    var name: String { ["Solid", "Fade", "Split", "Stripes", "Rainbow", "Glass"][rawValue] } }
enum Motion: Int, CaseIterable, Codable { case still, flow, pulse, wobble, spin, bounce, twinkle, burn
    var name: String { ["Still", "Flow", "Pulse", "Wobble", "Spin", "Bounce", "Twinkle", "Burn"][rawValue] } }

/// Everything there is to know about one pointer.
struct Design: Codable, Equatable {
    var shape = Shape.arrow, fill = Fill.solid
    var a: UInt32 = 0x000000, b: UInt32 = 0xFF5C9A, line: UInt32 = 0xFFFFFF, glow: UInt32 = 0x4FC3FF
    /// `size` is 1 for the usual size, `outline` is in points, `tilt` in degrees, the rest go from 0 to 1.
    var size = 1.0, outline = 1.3, shine = 0.0, shadow = 0.5, tilt = 0.0
    var motion = Motion.still, speed = 0.5
    var emoji = "🍓", sticker = "", file = ""
    /// Where an emoji or picture clicks, from its top left corner to its bottom right.
    var tipX = 0.08, tipY = 0.08

    /// The same style on the shape that suits another job.
    func dressed(as role: Role) -> Design {
        var d = self; d.sticker = ""; d.tilt = 0; d.shape = role.shape
        if d.motion == .spin { d.motion = .still }
        return d
    }
}

/// The pointers macOS swaps between. The spinning ball is left alone: it has more frames than macOS will take
/// back, so it couldn't be put back the way it was.
enum Role: Int, CaseIterable, Codable { case arrow, link, text
    var name: String { ["Arrow", "Links", "Text"][rawValue] }
    var shape: Shape { [.arrow, .hand, .beam][rawValue] }
}

enum Trail: Int, CaseIterable, Codable { case off, sparkle, ribbon, fire, bubbles, hearts, pixels, paws, snow, smoke, notes, dots, rings, echo, zap, emoji
    var name: String { ["Off", "Sparkle", "Ribbon", "Fire", "Bubbles", "Hearts", "Pixels", "Paws", "Snow", "Smoke", "Notes", "Dots", "Rings", "Echo", "Zap", "Emoji"][rawValue] } }
enum Click: Int, CaseIterable, Codable { case off, ring, burst, confetti, hearts, stars, bubbles, pixels, ripple, fireworks, splash, notes, snow, paws, zap, emoji
    var name: String { ["Off", "Ring", "Burst", "Confetti", "Hearts", "Stars", "Bubbles", "Pixels", "Ripple", "Firework", "Splash", "Notes", "Snow", "Paws", "Zap", "Emoji"][rawValue] } }

/// What the effects are coloured with.
struct Ink: Codable, Equatable {
    enum Kind: Int, Codable { case rainbow, pointer, own }
    var kind = Kind.rainbow, a: UInt32 = 0xFF5C9A, b: UInt32 = 0xFFD23E
    static func own(_ a: UInt32, _ b: UInt32) -> Ink { Ink(kind: .own, a: a, b: b) }
    static let pointer = Ink(kind: .pointer)
}
/// Sliders sit in the middle for the usual amount. `drift` goes from sinking to rising.
struct TrailStyle: Codable, Equatable { var kind = Trail.sparkle, ink = Ink(), size = 0.5, amount = 0.5, lasts = 0.5, spread = 0.5, drift = 0.5, emoji = "🍓" }
struct ClickStyle: Codable, Equatable { var kind = Click.ring, ink = Ink(), size = 0.5, amount = 0.5, lasts = 0.5, reach = 0.5, right = true, emoji = "🎉" }

/// A whole set: the pointers, a trail and a click.
struct Look: Codable, Equatable {
    var name = "", id = UUID().uuidString
    var designs = Role.allCases.map { Design().dressed(as: $0) }
    /// Which of them are used. macOS's own stay for the rest.
    var on = Role.allCases.map { _ in false }
    var trail = TrailStyle(), click = ClickStyle()
    subscript(role: Role) -> Design { get { designs[role.rawValue] } set { designs[role.rawValue] = newValue } }
    /// The same apart from what it's called.
    func matches(_ o: Look) -> Bool { designs == o.designs && on == o.on && trail == o.trail && click == o.click }
    var isSound: Bool { designs.count == Role.allCases.count && on.count == designs.count }

    init() {}
    init(_ name: String, _ arrow: Design, _ trail: Trail, _ t: Ink, _ click: Click, _ c: Ink) {
        self.name = name; id = name; designs = Role.allCases.map { $0 == .arrow ? arrow : arrow.dressed(as: $0) }; on = Role.allCases.map { _ in true }
        self.trail.kind = trail; self.trail.ink = t; self.click.kind = click; self.click.ink = c
    }

    static let ready: [Look] = [
        Look("Candy", Design(fill: .fade, a: 0xFF8AC4, b: 0xA66BFF, outline: 1.5), .sparkle, .own(0xFF8AC4, 0xA66BFF), .hearts, .own(0xFF5C9A, 0xFF8AC4)),
        Look("Neon", Design(a: 0x0A1024, b: 0x22E6FF, line: 0x7DF3FF, glow: 0x22E6FF, outline: 1.1, shine: 0.7, shadow: 0), .ribbon, .own(0x22E6FF, 0x5B8CFF), .ring, .own(0x22E6FF, 0x5B8CFF)),
        Look("Gold", Design(fill: .fade, a: 0xFFF0A0, b: 0xE0911A, line: 0x6E4205, glow: 0xFFD75E, outline: 1.2, motion: .twinkle, speed: 0.35), .sparkle, .own(0xFFE07A, 0xFFB52E), .stars, .own(0xFFE07A, 0xFFB52E)),
        Look("Rainbow", Design(fill: .rainbow, outline: 1.5, motion: .flow), .ribbon, Ink(), .confetti, Ink()),
        Look("Fire", Design(fill: .fade, a: 0xFFF6C8, b: 0xF0531C, line: 0x3A0D05, glow: 0xFF8A1F, outline: 1, shadow: 0.2, motion: .burn, speed: 0.6), .fire, .own(0xFFD23E, 0xFF4A1C), .burst, .own(0xFFD23E, 0xFF4A1C)),
        Look("Ice", Design(shape: .dart, fill: .fade, a: 0xF4FCFF, b: 0x6FC8FF, line: 0x2A6FB0, glow: 0x9FE4FF, outline: 1.1, shine: 0.4, shadow: 0.2), .snow, .own(0xC9F0FF, 0x7CCBFF), .snow, .own(0xC9F0FF, 0x7CCBFF)),
        Look("Pixel", Design(shape: .pixel, a: 0xFFFFFF, b: 0xB9C0D0, line: 0x1A1A24, outline: 2, shadow: 0.2), .pixels, Ink(), .pixels, Ink()),
        Look("Vapor", Design(shape: .puffy, fill: .fade, a: 0xFF71CE, b: 0x01CDFE, line: 0xFFFBC8, glow: 0xB967FF, outline: 1.2, shine: 0.5, shadow: 0), .dots, .own(0xFF71CE, 0x01CDFE), .ripple, .own(0xFF71CE, 0x01CDFE)),
        Look("Ghost", Design(shape: .puffy, fill: .glass, a: 0xBFC8FF, b: 0xFFFFFF, line: 0xFFFFFF, glow: 0xBFC8FF, outline: 1.2, shine: 0.25, shadow: 0.7), .echo, .own(0xDDE2FF, 0xBFC8FF), .ripple, .own(0xDDE2FF, 0xBFC8FF)),
        Look("Storm", Design(shape: .bolt, fill: .fade, a: 0xFFF7A8, b: 0xFFC400, line: 0x27235C, glow: 0x7C8CFF, outline: 1.4, shine: 0.5, shadow: 0), .zap, .own(0xFFD84A, 0x6C7DFF), .zap, .own(0xFFD84A, 0x6C7DFF)),
        Look("Toxic", Design(shape: .arrow, fill: .stripes, a: 0xB6FF3B, b: 0x16200A, line: 0x16200A, glow: 0x8BFF1F, outline: 1.4, shine: 0.45, shadow: 0, motion: .flow, speed: 0.3), .bubbles, .own(0xB6FF3B, 0x5BE02A), .splash, .own(0xB6FF3B, 0x5BE02A)),
        Look("Love", Design(shape: .heart, fill: .fade, a: 0xFF8FB1, b: 0xF0285E, outline: 1.6, motion: .pulse, speed: 0.6), .hearts, .own(0xFF8FB1, 0xF0285E), .hearts, .own(0xFF8FB1, 0xF0285E)),
        Look("Knight", Design(shape: .sword, fill: .fade, a: 0xFFFFFF, b: 0xF5B83D, line: 0x1A1A2E, outline: 2, shadow: 0.2), .sparkle, .own(0xFFFFFF, 0xBFE6FF), .burst, .own(0xFFFFFF, 0xF5B83D)),
        Look("Magic", Design(shape: .wand, a: 0xFFD23E, b: 0x4A3480, glow: 0xFFD75E, outline: 1.3, motion: .twinkle), .sparkle, .own(0xFFD23E, 0xC79BFF), .stars, .own(0xFFD23E, 0xC79BFF)),
        Look("Artist", Design(shape: .pencil, a: 0xFFC02E, b: 0xFF8AA3, line: 0x3A2A1E, outline: 1, shadow: 0.4), .ribbon, Ink(), .splash, Ink()),
        Look("Paws", Design(shape: .paw, a: 0xF2A65A, b: 0xFFC9D2, line: 0x6B3E1C, outline: 1.3), .paws, .own(0xF2A65A, 0xE08A3C), .paws, .own(0xF2A65A, 0xE08A3C)),
        Look("Target", Design(shape: .cross, a: 0xFF3B4E, b: 0xFFFFFF, line: 0x1C0508, outline: 0.9, shadow: 0.2), .off, Ink(), .ring, .own(0xFF3B4E, 0xFF8A95)),
        Look("Mint", Design(shape: .dart, fill: .split, a: 0x8CF5CF, b: 0x3CCB9E, line: 0x0F4A3A, outline: 1.2), .rings, .own(0x8CF5CF, 0x3CCB9E), .bubbles, .own(0x8CF5CF, 0x3CCB9E)),
        Look("Berry", Design(shape: .emoji, line: 0xFFFFFF, outline: 1.4, motion: .wobble, speed: 0.4, emoji: "🍓"), .emoji, .own(0xFF5C6C, 0x5FE08A), .emoji, .own(0xFF5C6C, 0x5FE08A)),
        Look("Ink", Design(shape: .slim, a: 0x15151C, b: 0x55556A, line: 0xFFFFFF, outline: 1.1), .smoke, .own(0x6B6B80, 0x2B2B38), .splash, .own(0x2B2B38, 0x6B6B80)),
    ].map { l in
        var l = l
        if l.name == "Berry" { l.trail.emoji = "🍓"; l.click.emoji = "🍓"; l[.link].a = 0xFF5C6C; l[.text].a = 0xFF5C6C }
        if l.name == "Neon" || l.name == "Knight" { l[.text].a = l[.arrow].line == 0x7DF3FF ? 0x0A1024 : 0xFFFFFF }
        return l
    }

    /// Something new that goes together: colours from around one point on the wheel, or straight across from it.
    static func surprise(from old: Look) -> Look {
        func pick<T>(_ all: [T]) -> T { all.randomElement()! }
        func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { .random(in: a...b) }
        let hue = r(0, 1), other = hue + pick([0.08, 0.14, -0.1, 0.33, 0.5, 0.5]), dark = Bool.random()
        let a = hsb(hue, r(0.35, 0.8), r(0.92, 1)), b = hsb(other, r(0.5, 0.85), r(0.85, 1)), deep = hsb(hue, 0.7, 0.24)
        var d = Design()
        d.shape = pick([.arrow, .arrow, .slim, .puffy, .puffy, .dart, .dart, .triangle, .pixel, .star, .heart, .bolt, .drop, .diamond, .leaf, .sword, .wand, .pencil, .paw, .ring, .cross, .emoji])
        d.fill = d.shape.isBlocky ? pick([.solid, .fade, .rainbow]) : pick([.solid, .fade, .fade, .fade, .split, .stripes, .rainbow, .glass]); d.a = a; d.b = b
        d.line = dark ? deep : 0xFFFFFF; d.outline = d.shape.isBlocky ? 2 : Double(r(0.9, 2)); d.glow = pick([a, b]); d.shine = pick([0, 0, 0.3, 0.6]); d.shadow = d.shine > 0 ? 0 : 0.5
        d.motion = pick([.still, .still, .flow, .flow, .pulse, .wobble, .bounce, .twinkle, .burn]); d.speed = Double(r(0.25, 0.65)); d.emoji = pick(Self.emojis); d.size = old[.arrow].size
        if Int.random(in: 0..<5) == 0, !d.shape.isImage { d.sticker = pick(Self.emojis) }
        var l = Look("", d, pick(Trail.allCases.filter { $0 != .off }), pick([.pointer, .own(a, b), Ink()]), pick(Click.allCases.filter { $0 != .off }), pick([.pointer, .own(a, b), Ink()]))
        if d.shape == .emoji { l.trail.ink = .own(a, b); l.click.ink = .own(a, b) }
        l.trail.emoji = d.emoji; l.click.emoji = d.emoji; l.id = UUID().uuidString
        l.on = old.on; l.on[0] = true
        return l
    }
    static let emojis = ["🍓", "🌸", "⭐️", "👑", "🔥", "🍒", "🦋", "🐸", "👾", "🍕", "💎"]
}
