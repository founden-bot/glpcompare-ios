import Foundation

/// Every price the app shows. The copy inside the app opens with no connection; the current one is read from glpcompare.co when there is one.
@MainActor
final class PriceBook: ObservableObject {
    @Published private(set) var file: PriceFile
    @Published private(set) var refreshing = false
    private var refreshedAt: Date?

    init() {
        file = PriceBook.kept() ?? PriceBook.bundled()
    }

    var medicines: [Medicine] { file.medicines }
    var states: [USState] { file.states }
    func medicine(_ key: String) -> Medicine? { file.medicines.first { $0.key == key } }
    func stateName(_ code: String) -> String { file.states.first { $0.code == code }?.name ?? code }

    /// Every price for a dose at a seller that serves the state or does not say, lowest 30 days first.
    func prices(_ need: Need, monthly: Bool = false) -> [Offer] {
        guard let medicine = medicine(need.medicine), let dose = medicine.doses.first(where: { $0.dose == need.dose }) else { return [] }
        let place = file.states.firstIndex { $0.code == need.state }
        return dose.rows.compactMap { row in
            if monthly && row.open != true { return nil }
            let service = serves(row, place)
            if service == .no { return nil }
            return Offer(medicine: medicine, dose: dose.dose, doseLabel: dose.label, seller: file.sellers[row.seller], row: row,
                         terms: file.notes.indices.contains(row.terms) ? file.notes[row.terms] : "", service: service,
                         linked: row.link == true && !(row.linkNot ?? []).contains(need.state))
        }
    }

    /// One line per seller, its lowest price for the dose.
    func sellers(_ need: Need, monthly: Bool = false) -> [Offer] {
        var seen: Set<String> = []
        return prices(need, monthly: monthly).filter { seen.insert($0.seller.slug).inserted }
    }

    /// The lowest stated cost of 30 days, across every seller that serves the state.
    func lowest(_ need: Need) -> Double? { prices(need).compactMap(\.cost).min() }

    /// Sellers the app can open, in glpcompare.co's own order, for a person who picked one it cannot. Where the brand has none, the same
    /// ingredient made by a compounding pharmacy at the same dose, which every screen labels as not FDA-approved.
    func options(_ need: Need, besides: String? = nil, limit: Int = 3) -> [Offer] {
        func best(_ need: Need) -> [Offer] {
            var seen: Set<String> = besides.map { [$0] } ?? []
            return prices(need).filter { $0.linked && $0.row.best != nil }.sorted { $0.row.best! < $1.row.best! }
                .filter { seen.insert($0.seller.slug).inserted }
        }
        let own = Array(best(need).prefix(limit))
        if !own.isEmpty { return own }
        guard let medicine = medicine(need.medicine), medicine.approved, !medicine.isTablet,
              let same = file.medicines.first(where: { !$0.approved && $0.ingredient == medicine.ingredient && $0.form == medicine.form }),
              same.doses.contains(where: { $0.dose == need.dose }) else { return [] }
        return Array(best(Need(medicine: same.key, dose: need.dose, state: need.state)).prefix(limit))
    }

    /// The lowest cost of 30 days at each dose of a medicine.
    func ladder(_ need: Need) -> [(dose: Dose, cost: Double)] {
        guard let medicine = medicine(need.medicine) else { return [] }
        return medicine.doses.compactMap { dose in
            lowest(Need(medicine: need.medicine, dose: dose.dose, state: need.state)).map { (dose, $0) }
        }
    }

    private func serves(_ row: Row, _ place: Int?) -> Service {
        guard let place, file.coverage.indices.contains(row.serves) else { return .unknown }
        let line = file.coverage[row.serves]
        guard place < line.count else { return .unknown }
        switch line[line.index(line.startIndex, offsetBy: place)] {
        case "s": return .yes
        case "n": return .no
        default: return .unknown
        }
    }

    /// Reads the current file, at most once an hour unless the person asks.
    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        if refreshing { return false }
        if !force, let refreshedAt, Date().timeIntervalSince(refreshedAt) < 3600 { return true }
        refreshing = true
        defer { refreshing = false }
        var request = URLRequest(url: Site.prices, timeoutInterval: 30)
        request.setValue(Launch.agent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (raw, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let fresh = await PriceBook.read(raw), fresh.checked >= file.checked else { return false }
        file = fresh
        refreshedAt = Date()
        try? raw.write(to: PriceBook.keptAt, options: .atomic)
        return true
    }

    private nonisolated static func read(_ raw: Data) async -> PriceFile? { decode(raw) }
    private nonisolated static func decode(_ raw: Data) -> PriceFile? {
        guard let file = try? JSONDecoder().decode(PriceFile.self, from: raw), file.version == PriceFile.known, file.medicines.count > 3 else { return nil }
        return file
    }

    private static var keptAt: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("prices.json") }
    private static func kept() -> PriceFile? { (try? Data(contentsOf: keptAt)).flatMap(decode) }
    private static func bundled() -> PriceFile {
        guard let url = Bundle.main.url(forResource: "prices", withExtension: "json"), let raw = try? Data(contentsOf: url), let file = decode(raw) else {
            return PriceFile(version: PriceFile.known, checked: "", disclosure: "", states: [], coverage: [], notes: [], sellers: [], medicines: [])
        }
        return file
    }
}
