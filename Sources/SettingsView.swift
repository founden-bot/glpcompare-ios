import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    let profile: Profile
    @State private var editing = false
    @State private var forgetting = false
    @State private var refused = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { editing = true } label: {
                        LabeledContent {
                            Text(medicineWords).multilineTextAlignment(.trailing)
                        } label: { Text("My medicine").foregroundStyle(Color.primary) }
                    }
                }
                Section {
                    Toggle("Remind me before a refill", isOn: Binding(get: { plan.reminders }, set: { on in
                        Task { if await plan.setReminders(on) { if on { Count.add(.reminderOn) } } else { refused = true } }
                    }))
                    if plan.reminders {
                        Picker("How long before", selection: Binding(get: { plan.remindDays }, set: { plan.setRemindDays($0) })) {
                            ForEach([2, 3, 5, 7, 10, 14], id: \.self) { Text("\($0) days").tag($0) }
                        }
                    }
                    Toggle("Tell me when a lower price appears", isOn: Binding(get: { plan.priceAlerts }, set: { on in
                        Task { if !(await plan.setPriceAlerts(on, lowest: book.lowest(profile.need))) { refused = true } }
                    }))
                } header: { Text("Reminders") } footer: { Text("They never name your medicine, so nobody reads it on your lock screen.") }
                Section {
                    LabeledContent("Newest price read", value: dayWords(book.file.checked))
                    Link("How we read prices", destination: Site.method)
                    Text("GLPcompare compares prices. It sells and prescribes nothing and gives no medical advice. Ask your doctor or pharmacist before you start, stop or change a medicine.").font(.subheadline)
                } header: { Text("About the prices") }
                Section {
                    Link("Help", destination: Site.help)
                    Link("Write to us", destination: Site.mail)
                    Link("Privacy policy", destination: Site.privacy)
                }
                Section {
                    Button("Delete my data", role: .destructive) { forgetting = true }
                } footer: { Text("Your medicine, dates and spending are on this iPhone only. Version \(Launch.version)") }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $editing) { NavigationStack { PlanForm(profile: profile) } }
            .confirmationDialog("Delete everything you entered?", isPresented: $forgetting, titleVisibility: .visible) {
                Button("Delete my data", role: .destructive) { plan.forgetEverything() }
            } message: { Text("Your medicine, refill dates and spending are removed from this iPhone. This cannot be undone.") }
            .alert("Notifications are off", isPresented: $refused) {
                Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
                Button("Not now", role: .cancel) {}
            } message: { Text("Turn on notifications for GLPcompare to get reminders.") }
        }
    }

    private var medicineWords: String {
        guard let medicine = book.medicine(profile.need.medicine) else { return "Choose" }
        return "\(medicine.name) \(medicine.doses.first { $0.dose == profile.need.dose }?.label ?? "")"
    }
}

/// Changes the medicine, dose, state, refill date and price.
struct PlanForm: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Profile
    @State private var dated: Bool
    @State private var next: Date

    init(profile: Profile) {
        _draft = State(initialValue: profile)
        _dated = State(initialValue: profile.nextRefill != nil)
        _next = State(initialValue: profile.nextRefill ?? Calendar.current.date(byAdding: .day, value: 14, to: Date())!)
    }

    var body: some View {
        Form {
            Section {
                Picker("Medicine", selection: medicine) { ForEach(book.medicines) { Text($0.name).tag($0.key) } }
                if let picked = book.medicine(draft.need.medicine) {
                    Picker("Dose", selection: $draft.need.dose) { ForEach(picked.doses) { Text("\($0.label) \(picked.rhythm)").tag($0.dose) } }
                }
                Picker("State", selection: $draft.need.state) { ForEach(book.states) { Text($0.name).tag($0.code) } }
            } footer: { Text("Your prescriber decides your dose and when it changes.") }
            Section {
                Toggle("I have a refill date", isOn: $dated)
                if dated {
                    DatePicker("Next refill", selection: $next, displayedComponents: .date)
                    DaysPicker(days: $draft.days)
                }
            }
            Section {
                AmountField(title: "Price per refill", amount: $draft.paying)
            } header: { Text("What you pay now") }
        }
        .navigationTitle("My medicine")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    draft.nextRefill = dated ? Calendar.current.startOfDay(for: next) : nil
                    plan.set(draft)
                    dismiss()
                }
            }
        }
    }

    private var medicine: Binding<String> {
        Binding(get: { draft.need.medicine }, set: { key in
            guard let picked = book.medicine(key) else { return }
            draft.need = Need(medicine: key, dose: picked.doses.contains { $0.dose == draft.need.dose } ? draft.need.dose : picked.doses.first?.dose ?? "", state: draft.need.state)
        })
    }
}
