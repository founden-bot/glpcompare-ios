import Foundation
import UserNotifications

/// What the person told the app about their own treatment.
struct Profile: Codable, Equatable {
    var need: Need
    var nextRefill: Date?
    /// How many days one refill lasts.
    var days: Int
    /// What they pay for one refill now, and where.
    var paying: Double?
    var seller: String?

    /// What they pay now, per 30 days, so it stands beside every other price.
    var payingPer30: Double? { paying.flatMap { days > 0 ? $0 / Double(days) * 30 : nil } }
}

struct Refill: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var medicine: String
    var dose: String
    var seller: String
    var days: Int
    var amount: Double
}

/// The person's treatment, refills and settings. One file on this iPhone, never sent anywhere.
@MainActor
final class MyPlan: ObservableObject {
    static let shared = MyPlan()

    private struct Saved: Codable {
        var profile: Profile?
        var refills: [Refill] = []
        var reminders = false
        var remindDays = 5
        var priceAlerts = false
        var lastLowest: Double?
        var opened = false
    }
    @Published private var saved: Saved

    private init() {
        if Launch.isDemo {
            saved = MyPlan.demo()
        } else if Launch.arguments.contains("-fresh") {
            saved = Saved()
        } else {
            saved = (try? Data(contentsOf: MyPlan.place)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        }
    }

    var profile: Profile? { saved.profile }
    var refills: [Refill] { saved.refills }
    var reminders: Bool { saved.reminders }
    var remindDays: Int { saved.remindDays }
    var priceAlerts: Bool { saved.priceAlerts }

    /// True once, on the very first open.
    func firstOpen() -> Bool {
        if saved.opened { return false }
        saved.opened = true
        write()
        return true
    }

    func set(_ profile: Profile) {
        if saved.profile?.need != profile.need { saved.lastLowest = nil }
        saved.profile = profile
        write()
        schedule()
    }

    /// Writes a refill down and moves the next one on by what it lasts.
    func log(_ refill: Refill, next: Bool) {
        saved.refills.append(refill)
        saved.refills.sort { $0.date > $1.date }
        if next, var profile = saved.profile {
            profile.nextRefill = Calendar.current.date(byAdding: .day, value: refill.days, to: refill.date)
            profile.days = refill.days
            profile.paying = refill.amount
            if !refill.seller.isEmpty { profile.seller = refill.seller }
            saved.profile = profile
        }
        write()
        schedule()
    }

    func removeRefill(_ id: UUID) {
        saved.refills.removeAll { $0.id == id }
        write()
    }

    /// False when notifications are off for this app, so the screen can say so.
    func setReminders(_ on: Bool) async -> Bool {
        if on, !(await Reminders.allowed()) { return false }
        saved.reminders = on
        write()
        schedule()
        return true
    }

    func setRemindDays(_ days: Int) {
        saved.remindDays = days
        write()
        schedule()
    }

    func setPriceAlerts(_ on: Bool, lowest: Double?) async -> Bool {
        if on, !(await Reminders.allowed()) { return false }
        saved.priceAlerts = on
        saved.lastLowest = lowest
        write()
        return true
    }

    /// Tells the person when the lowest price for their dose fell by five dollars or more since they last looked.
    func compare(lowest: Double?, inBackground: Bool) async {
        guard let lowest else { return }
        let before = saved.lastLowest
        if inBackground, saved.priceAlerts, let before, before - lowest >= 5 { await Reminders.lower(by: before - lowest) }
        if !inBackground || before == nil || lowest < before! {
            saved.lastLowest = lowest
            write()
        }
    }

    func forgetEverything() {
        saved = Saved(opened: true)
        write()
        Reminders.clear()
    }

    private func schedule() {
        Reminders.set(refill: saved.reminders ? saved.profile?.nextRefill : nil, every: saved.profile?.days ?? 28, daysBefore: saved.remindDays)
    }

    private static var place: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("plan.json")
    }

    private func write() {
        if Launch.isDemo { return }
        if let raw = try? JSONEncoder().encode(saved) { try? raw.write(to: MyPlan.place, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }

    /// The example the App Store pictures and our own test runs use ("-demo"). Never written to the phone.
    private static func demo() -> Saved {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }
        let need = Need(medicine: Launch.value("-medicine") ?? "compounded-tirzepatide", dose: Launch.value("-dose") ?? "10", state: Launch.value("-state") ?? "TX")
        let amounts: [Double] = [299, 299, 249, 249, 199, 199]
        let doses = ["7.5 mg", "7.5 mg", "5 mg", "5 mg", "2.5 mg", "2.5 mg"]
        return Saved(profile: Profile(need: need, nextRefill: day(6), days: 28, paying: 299, seller: "My clinic"),
                     refills: amounts.indices.map { i in
                         Refill(date: day(-22 - 28 * i), medicine: "Compounded tirzepatide", dose: doses[i], seller: "My clinic", days: 28, amount: amounts[i])
                     },
                     reminders: true, opened: true)
    }
}

/// Refill reminders and price notices. Their words name no medicine and no seller, since a lock screen is read by others.
enum Reminders {
    static func allowed() async -> Bool {
        if Launch.isDemo { return true }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true
    }

    /// For the next refill and for those after it in the coming three months, so a refill nobody wrote down does not end the reminders.
    static func set(refill: Date?, every: Int, daysBefore: Int) {
        clear()
        guard let refill, !Launch.isDemo else { return }
        for later in stride(from: 0, through: 90, by: max(every, 1)) {
            for days in Set([daysBefore, 0]) {
                guard let day = Calendar.current.date(byAdding: .day, value: later - days, to: refill) else { continue }
                var parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
                parts.hour = 10
                guard let fire = Calendar.current.date(from: parts), fire > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = days == 0 ? "Your refill is due today" : "Your refill is due in \(days) \(days == 1 ? "day" : "days")"
                content.body = days == 0 ? "Write it down in the app to keep your next reminder on time." : "See what it costs today before you order."
                content.sound = .default
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "refill-\(later)-\(days)", content: content,
                                                                             trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    static func lower(by amount: Double) async {
        let content = UNMutableNotificationContent()
        content.title = "A lower price for your refill"
        content.body = "The lowest price we list for your dose is now \(usd(amount)) less than when you last looked."
        content.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "price", content: content, trigger: nil))
    }

    /// Every waiting one: price notices are shown at once and never wait.
    static func clear() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
}
