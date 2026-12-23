import Foundation

/// The price file glpcompare.co publishes for the app (GET /api/app/prices): the same for everyone. A person's medicine, dose and state are
/// picked out of it here, on the phone, and never sent.
struct PriceFile: Decodable, Sendable {
    static let known = 1
    let version: Int
    let checked: String
    let disclosure: String
    let states: [USState]
    let coverage: [String]
    let notes: [String]
    let sellers: [Seller]
    let medicines: [Medicine]
}

struct USState: Decodable, Hashable, Identifiable, Sendable {
    let code: String
    let name: String
    var id: String { code }
}

struct Seller: Decodable, Hashable, Sendable {
    let slug: String
    let name: String
    let logo: Bool
}

struct Medicine: Decodable, Hashable, Identifiable, Sendable {
    let key: String
    let name: String
    let ingredient: String
    let form: String
    let approved: Bool
    let doses: [Dose]
    var id: String { key }
    var isTablet: Bool { form == "tablet" }
    /// How often it is taken, as its label says: the tablets every day, the injections once a week.
    var rhythm: String { isTablet ? "a day" : "a week" }
    var usualDays: Int { isTablet ? 30 : 28 }

    static func == (a: Medicine, b: Medicine) -> Bool { a.key == b.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

struct Dose: Decodable, Identifiable, Sendable {
    let dose: String
    let label: String
    let rows: [Row]
    var id: String { dose }
}

/// One seller's price for one dose, as the file holds it.
struct Row: Decodable, Sendable {
    let seller: Int
    let product: String?
    let price: String
    let cost: Double?
    let plan: String?
    let months: Double?
    let open: Bool?
    let terms: Int
    let read: String
    let source: String
    let n: Int?
    let link: Bool?
    let linkNot: [String]?
    let best: Int?
    let serves: Int
}

enum Service { case yes, no, unknown }

/// What a person needs priced.
struct Need: Codable, Hashable, Sendable {
    var medicine: String
    var dose: String
    var state: String
}

/// One seller's price for one dose, with everything a screen says about it.
struct Offer: Hashable, Identifiable {
    let medicine: Medicine
    let dose: String
    let doseLabel: String
    let seller: Seller
    let row: Row
    let terms: String
    let service: Service
    /// Whether the app opens a page for this seller: glpcompare.co links to it, and does so in the person's state.
    let linked: Bool

    var id: String { "\(medicine.key)|\(dose)|\(seller.slug)|\(row.n ?? 0)" }
    var cost: Double? { row.cost }
    var monthly: Bool { row.open == true }
    /// The seller's own price without the sum behind it: "$423/mo" of "$423/mo ($349 medication + $74 monthly membership)".
    var shortPrice: String { row.price.components(separatedBy: " (").first ?? row.price }
    var membership: Bool { row.price.localizedCaseInsensitiveContains("membership") }
    /// What the price ties the person to, in a few words, where the seller says.
    var plan: String? {
        if let plan = row.plan { return plan.prefix(1).uppercased() + plan.dropFirst() }
        if monthly { return "Month to month, no membership" }
        if membership { return "With a membership" }
        return row.product
    }

    static func == (a: Offer, b: Offer) -> Bool { a.id == b.id && a.row.price == b.row.price }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// The difference between two amounts as the screen shows them, each in whole dollars, so the three add up.
func gap(_ a: Double, _ b: Double) -> Double { abs(a.rounded() - b.rounded()) }

func usd(_ amount: Double) -> String {
    amount.formatted(.currency(code: "USD").precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))
}

/// "Dec 16, 2026" for the file's "2026-12-16".
func dayWords(_ iso: String) -> String {
    let parts = iso.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3, let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return iso }
    return date.formatted(.dateTime.month(.abbreviated).day().year().locale(Locale(identifier: "en_US")))
}

/// The app's addresses on glpcompare.co.
enum Site {
    static let prices = URL(string: "https://glpcompare.co/api/app/prices")!
    static let count = URL(string: "https://glpcompare.co/api/app/count")!
    static let privacy = URL(string: "https://glpcompare.co/legal/privacy")!
    static let help = URL(string: "https://glpcompare.co/iphone-app")!
    static let method = URL(string: "https://glpcompare.co/methodology?utm_source=ios-app")!
    static let mail = URL(string: "mailto:hello@glpcompare.co?subject=GLPcompare%20for%20iPhone")!

    /// The page of glpcompare.co that shows this price and leads on to the seller.
    static func offer(_ offer: Offer) -> URL {
        var parts = URLComponents(string: "https://glpcompare.co/iphone-app/offer")!
        parts.queryItems = [
            URLQueryItem(name: "m", value: offer.medicine.key), URLQueryItem(name: "d", value: offer.dose),
            URLQueryItem(name: "s", value: offer.seller.slug), URLQueryItem(name: "n", value: String(offer.row.n ?? 0)),
            URLQueryItem(name: "utm_source", value: "ios-app"),
        ]
        return parts.url!
    }

    static func logo(_ slug: String) -> URL { URL(string: "https://glpcompare.co/brand/providers/\(slug).png")! }
}

/// Nameless counts of how the app is used: one of these names, and nothing a person entered.
enum Count: String {
    case firstOpen = "first_open", setupDone = "setup_done", refillLogged = "refill_logged", reminderOn = "reminder_on"
    case reminderOpened = "reminder_opened", offerOpened = "offer_opened", optionsShown = "options_shown"

    static func add(_ event: Count) {
        if Launch.isRehearsal { return }
        var request = URLRequest(url: Site.count, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Launch.agent, forHTTPHeaderField: "User-Agent")
        request.httpBody = try? JSONEncoder().encode(["event": event.rawValue])
        Task.detached { _ = try? await URLSession.shared.data(for: request) }
    }
}

/// How this run of the app was started. "-rehearsal" is our own test run and "-demo" fills in an example: neither is counted.
enum Launch {
    static let arguments = ProcessInfo.processInfo.arguments
    static let isDemo = arguments.contains("-demo")
    static let isRehearsal = isDemo || arguments.contains("-rehearsal")
    static func value(_ name: String) -> String? {
        guard let at = arguments.firstIndex(of: name), at + 1 < arguments.count else { return nil }
        return arguments[at + 1]
    }
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    static let agent = "GLPcompare-iOS/\(version) (co.glpcompare.app)"
}
