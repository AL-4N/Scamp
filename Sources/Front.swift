import AppKit

/// Whether a game, a full-screen app or an app to keep out of is in front. Window positions need no permission.
final class Front {
    private(set) var isBusy = false { didSet { if isBusy != oldValue { onChange?() } } }
    var onChange: (() -> Void)?
    private let queue = DispatchQueue(label: "local.scamp.front", qos: .utility)
    private var isLooking = false, kinds: [String: Bool] = [:]

    func look() {
        guard !isLooking else { return }
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return }
        if settings.avoided.contains(app.bundleIdentifier ?? "") || settings.avoidsGames && isGame(app) { isBusy = true; return }
        guard settings.avoidsGames else { isBusy = false; return }
        isLooking = true
        let pid = app.processIdentifier, screens = NSScreen.screens.map(\.frame.size)
        queue.async { [self] in
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            let first = list.first { $0[kCGWindowLayer as String] as? Int == 0 && $0[kCGWindowOwnerPID as String] as? Int32 == pid }
            let size = (first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }?.size ?? .zero
            let full = screens.contains { size.width >= $0.width && size.height >= $0.height }
            DispatchQueue.main.async { [self] in isLooking = false; isBusy = full }
        }
    }

    /// Games that don't say so themselves.
    private static let games = ["com.roblox.", "com.mojang.", "net.minecraft", "com.moonsworth.lunar", "net.badlion", "com.blizzard.", "com.valvesoftware.", "com.riotgames.", "com.epicgames.", "sh.osu", "io.osk.tetrio"]
    func isGame(_ app: NSRunningApplication) -> Bool {
        let id = app.bundleIdentifier ?? app.localizedName ?? ""
        if let known = kinds[id] { return known }
        let category = app.bundleURL.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String } ?? ""
        let place = app.executableURL?.path ?? ""
        let game = Self.games.contains { id.lowercased().hasPrefix($0) } || category.contains("games") || place.contains("/steamapps/common/") || id.isEmpty && place.hasSuffix("/java")
        kinds[id] = game
        return game
    }
}
