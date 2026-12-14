import Foundation

/// Something a pack can hold: a chime for the timer, colours for your rank emblem, or a theme.
struct PackItem: Identifiable, Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case chime, emblem, theme

        var title: String {
            switch self {
            case .chime: "Chimes"
            case .emblem: "Emblem colours"
            case .theme: "Themes"
            }
        }

        var single: String {
            switch self {
            case .chime: "Chime"
            case .emblem: "Emblem colours"
            case .theme: "Theme"
            }
        }
    }

    let id: String
    let name: String
    let kind: Kind
    let rarity: AwardRarity
    /// Emblem: cloth, shade and stripes. Theme: background, accent and rest. Empty for a chime.
    var hexes: [String] = []
    var isLight = false

    private static func chime(_ id: String, _ name: String, _ rarity: AwardRarity) -> PackItem {
        PackItem(id: "chime.\(id)", name: name, kind: .chime, rarity: rarity)
    }

    private static func emblem(_ id: String, _ name: String, _ rarity: AwardRarity, _ cloth: String, _ shade: String, _ stripes: String) -> PackItem {
        PackItem(id: "emblem.\(id)", name: name, kind: .emblem, rarity: rarity, hexes: [cloth, shade, stripes])
    }

    private static func theme(_ id: String, _ name: String, _ rarity: AwardRarity, background: String, accent: String, rest: String,
                              light: Bool = false) -> PackItem {
        PackItem(id: "theme.\(id)", name: name, kind: .theme, rarity: rarity, hexes: [background, accent, rest], isLight: light)
    }

    /// Everything there is to find. Add a line to add an item; never reuse or change an id.
    static let all: [PackItem] = [
        chime("woodblock", "Wood Block", .common),
        chime("marimba", "Marimba", .common),
        chime("glass", "Glass", .common),
        chime("droplet", "Droplet", .rare),
        chime("musicbox", "Music Box", .rare),
        chime("arcade", "Arcade", .rare),
        chime("bowl", "Singing Bowl", .epic),
        chime("tower", "Tower Bell", .legendary),

        emblem("slate", "Slate", .common, "64748B", "334155", "CBD5E1"),
        emblem("clay", "Clay", .common, "C7775A", "7F4130", "F3C9B5"),
        emblem("moss", "Moss", .common, "7C8F4B", "465428", "D6E0A6"),
        emblem("rose", "Rose", .rare, "E5738F", "96364F", "FFD3DD"),
        emblem("lagoon", "Lagoon", .rare, "1FA5A0", "0D5B62", "B5F3EA"),
        emblem("sunset", "Sunset", .epic, "F26B3A", "7A2468", "FFD166"),
        emblem("toxic", "Toxic", .epic, "A6E22E", "3C6E0B", "101409"),
        emblem("midnight", "Midnight", .legendary, "1B2440", "0A0F1F", "6EA8FF"),

        theme("espresso", "Espresso", .common, background: "120C08", accent: "D0925A", rest: "8D9B78"),
        theme("juniper", "Juniper", .common, background: "081110", accent: "7FB8A4", rest: "B9A06A"),
        theme("linen", "Linen", .rare, background: "F3EEE6", accent: "9C5B3F", rest: "5F7A6B", light: true),
        theme("plum", "Plum", .rare, background: "110A14", accent: "C08AD6", rest: "7E9CC0"),
        theme("darkdeco", "Dark Deco", .rare, background: "08090B", accent: "D8A648", rest: "3E9C8F"),
        theme("deepsea", "Deep Sea", .epic, background: "030D16", accent: "3FC7D8", rest: "E0A35E"),
        theme("firstsnow", "First Snow", .epic, background: "1B2B26", accent: "F0C463", rest: "E8806C"),
        theme("afterglow", "Afterglow", .legendary, background: "120709", accent: "FF7A59", rest: "F2B94B"),
    ]

    static func named(_ id: String) -> PackItem? { all.first { $0.id == id } }
    /// Emblem colours by id. Nil for anything else, so an id from a friend's newer version is safe.
    static func emblem(_ id: String) -> PackItem? { named(id).flatMap { $0.kind == .emblem ? $0 : nil } }
}

/// An unopened pack. What's inside is settled when it's earned.
struct Pack: Codable, Identifiable, Equatable, Sendable {
    enum Reason: String, Codable, Sendable {
        case welcome, focus, tier, challenge

        var title: String {
            switch self {
            case .welcome: "Your first pack"
            case .focus: "Earned by focusing"
            case .tier: "For reaching a new tier"
            case .challenge: "For the monthly challenge"
            }
        }
    }

    var id = UUID()
    var itemID: String
    var reason: Reason
}

/// Your packs, what you've found, and how close the next one is.
///
/// Chances come from minutes, never from how many sessions you run: every 25 minutes of
/// focus is one roll, and shorter sessions add up toward it. Starting and ending sessions
/// quickly gains nothing. Each miss raises the next chance.
struct PackState: Codable, Equatable, Sendable {
    /// One roll: where it landed from 0 to 1, and the chance it had to land under.
    struct Roll: Equatable, Sendable {
        var landed: Double
        var chance: Double
        var won: Bool { landed < chance }
    }

    static let secondsPerRoll = 25 * 60
    static let firstChance = 0.03
    static let chanceStep = 0.01
    /// Focus past this much in a day doesn't add.
    static let dailyLimit = 8 * 3600
    static let weights: [AwardRarity: Double] = [.common: 60, .rare: 26, .epic: 10, .legendary: 4]

    /// Fixed on this Mac, so quitting and reopening can't change how a roll comes out.
    var seed: UInt64
    var waiting: [Pack] = []
    var owned: [String] = []
    private(set) var banked = 0
    private(set) var misses = 0
    private(set) var draws: UInt64 = 0
    private(set) var day: Date?
    private(set) var today = 0
    /// The highest tier a pack has been given for, and in which season.
    private(set) var tierSeason: Date?
    private(set) var tier: Int?
    /// The month a pack was last given for its challenge.
    private(set) var challengeMonth: Date?

    init(seed: UInt64 = .random(in: .min ... .max)) { self.seed = seed }

    /// The chance at the next roll.
    var chance: Double { min(1, Self.firstChance + Self.chanceStep * Double(misses)) }
    /// Focus until the next roll.
    var secondsToRoll: Int { Self.secondsPerRoll - banked }
    /// Items not found yet and not already inside a waiting pack.
    var left: [PackItem] {
        let taken = Set(owned + waiting.map(\.itemID))
        return PackItem.all.filter { !taken.contains($0.id) }
    }

    func owns(_ item: PackItem) -> Bool { owned.contains(item.id) }

    /// Adds a block's focus and makes the rolls it has earned. Time past the planned end
    /// doesn't count, so a timer left running earns nothing. Returns the rolls.
    mutating func add(focused: Int, planned: Int, on date: Date, calendar: Calendar = .current) -> [Roll] {
        let start = calendar.startOfDay(for: date)
        if day != start { day = start; today = 0 }
        let counted = min(max(0, min(focused, planned)), max(0, Self.dailyLimit - today))
        today += counted
        banked += counted
        var rolls: [Roll] = []
        while banked >= Self.secondsPerRoll {
            banked -= Self.secondsPerRoll
            guard !left.isEmpty else { continue }
            let roll = Roll(landed: draw(), chance: chance)
            rolls.append(roll)
            if roll.won {
                misses = 0
                give(.focus)
            } else {
                misses += 1
            }
        }
        return rolls
    }

    /// One pack for being placed, and one for each tier reached after that. A tier only
    /// counts once a season.
    @discardableResult
    mutating func reached(tier: Int, season: Date) -> Int {
        if tierSeason != season { tierSeason = season; self.tier = nil }
        let steps = self.tier.map { max(0, tier - $0) } ?? 1
        self.tier = max(self.tier ?? 0, tier)
        return (0..<steps).reduce(0) { total, _ in total + (give(.tier) ? 1 : 0) }
    }

    /// One pack a month for meeting the challenge.
    @discardableResult
    mutating func metChallenge(month: Date) -> Bool {
        guard challengeMonth != month else { return false }
        challengeMonth = month
        return give(.challenge)
    }

    /// Adds a pack holding something you don't have. False once there's nothing left.
    @discardableResult
    mutating func give(_ reason: Pack.Reason) -> Bool {
        let pool = left
        guard !pool.isEmpty else { return false }
        let total = pool.reduce(0) { $0 + Self.weight($1, in: pool) }
        var mark = draw() * total
        let item = pool.first { mark -= Self.weight($0, in: pool); return mark < 0 } ?? pool[pool.count - 1]
        waiting.append(Pack(itemID: item.id, reason: reason))
        return true
    }

    /// Opens a pack and keeps what's inside.
    mutating func open(_ id: UUID) -> PackItem? {
        guard let index = waiting.firstIndex(where: { $0.id == id }) else { return nil }
        let pack = waiting.remove(at: index)
        if !owned.contains(pack.itemID) { owned.append(pack.itemID) }
        return PackItem.named(pack.itemID)
    }

    /// A rarity's share is split between its items, so the odds hold however many there are.
    private static func weight(_ item: PackItem, in pool: [PackItem]) -> Double {
        (weights[item.rarity] ?? 0) / Double(max(1, pool.filter { $0.rarity == item.rarity }.count))
    }

    /// The odds of each rarity in the next pack, from what's left.
    var odds: [(rarity: AwardRarity, share: Double)] {
        let there = Set(left.map(\.rarity))
        let total = there.reduce(0) { $0 + (Self.weights[$1] ?? 0) }
        return there.sorted().map { ($0, (Self.weights[$0] ?? 0) / max(1, total)) }
    }

    /// The next number from 0 to 1, from the seed and how many have been used (SplitMix64).
    private mutating func draw() -> Double {
        draws += 1
        var z = seed &+ draws &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }
}
