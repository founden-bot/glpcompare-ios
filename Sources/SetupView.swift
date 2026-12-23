import SwiftUI

/// First open: the medicine, the dose, the state, and when the next refill is due. Four short screens, then the prices.
struct SetupView: View {
    @EnvironmentObject private var book: PriceBook
    @State private var path: [Step] = []

    /// Each screen carries what was picked before it.
    enum Step: Hashable {
        case dose(medicine: String)
        case state(medicine: String, dose: String)
        case refill(Need)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Image("Mark").resizable().scaledToFit().frame(width: 52, height: 52).accessibilityHidden(true)
                        Text("Know what your next refill costs").font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                        Text("Pick your medicine to see what each US seller charges for your own dose. No account, and what you enter stays on this iPhone.")
                            .foregroundStyle(Color.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 12))
                }
                MedicineList { picked in path = [.dose(medicine: picked.key)] }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .dose(let medicine):
                    List {
                        if let medicine = book.medicine(medicine) {
                            DoseList(medicine: medicine) { picked in path.append(.state(medicine: medicine.key, dose: picked.dose)) }
                        }
                    }
                    .navigationTitle("Your dose")
                case .state(let medicine, let dose):
                    StateList(selected: "") { picked in path.append(.refill(Need(medicine: medicine, dose: dose, state: picked.code))) }
                        .navigationTitle("Your state")
                case .refill(let need):
                    RefillForm(need: need)
                }
            }
        }
    }
}

struct MedicineList: View {
    @EnvironmentObject private var book: PriceBook
    var selected: String?
    let pick: (Medicine) -> Void

    private var groups: [(title: String, note: String, medicines: [Medicine])] {
        [("Compounded", "Mixed by a pharmacy for each prescription. FDA does not approve compounded medicine.", book.medicines.filter { !$0.approved }),
         ("Brand injections", "FDA-approved.", book.medicines.filter { $0.approved && !$0.isTablet }),
         ("Brand pills", "FDA-approved.", book.medicines.filter { $0.approved && $0.isTablet })].filter { !$0.2.isEmpty }
    }

    var body: some View {
        ForEach(groups, id: \.title) { group in
            Section {
                ForEach(group.medicines) { medicine in
                    Button { pick(medicine) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(medicine.name).font(.body.weight(.medium)).foregroundStyle(Color.primary)
                                if medicine.approved { Text(medicine.ingredient.prefix(1).uppercased() + medicine.ingredient.dropFirst()).font(.footnote).foregroundStyle(Color.secondary) }
                            }
                            Spacer()
                            if medicine.key == selected { Image(systemName: "checkmark").foregroundStyle(Color.brand) } else {
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color(.tertiaryLabel)).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                }
            } header: { Text(group.title) } footer: { Text(group.note) }
        }
    }
}

struct DoseList: View {
    let medicine: Medicine
    var selected: String?
    let pick: (Dose) -> Void

    var body: some View {
        Section {
            ForEach(medicine.doses) { dose in
                Button { pick(dose) } label: {
                    HStack {
                        Text("\(dose.label) \(medicine.rhythm)").foregroundStyle(Color.primary)
                        Spacer()
                        if dose.dose == selected { Image(systemName: "checkmark").foregroundStyle(Color.brand) }
                    }
                    .contentShape(Rectangle())
                }
            }
        } header: { Text(medicine.name) } footer: {
            Text("The dose on your prescription. If you have not started yet, look at the lowest one: treatment starts there. Your prescriber decides your dose and when it changes.")
        }
    }
}

struct StateList: View {
    @EnvironmentObject private var book: PriceBook
    let selected: String
    let pick: (USState) -> Void
    @State private var search = ""

    var body: some View {
        List {
            Section {
                ForEach(book.states.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.code == search.uppercased() }) { state in
                    Button { pick(state) } label: {
                        HStack {
                            Text(state.name).foregroundStyle(Color.primary)
                            Spacer()
                            if state.code == selected { Image(systemName: "checkmark").foregroundStyle(Color.brand) }
                        }
                        .contentShape(Rectangle())
                    }
                }
            } footer: { Text("Sellers may ship to some states and not to others. The lists leave out the ones that say they do not serve yours.") }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find your state")
    }
}

/// The next refill and what is paid now, the last screen of setup.
struct RefillForm: View {
    @EnvironmentObject private var book: PriceBook
    @EnvironmentObject private var plan: MyPlan
    let need: Need
    @State private var taking = true
    @State private var next = Calendar.current.date(byAdding: .day, value: 14, to: Date())!
    @State private var days = 28
    @State private var paying: Double?
    @State private var remind = true
    @State private var saving = false

    var body: some View {
        Form {
            Section {
                Picker("Treatment", selection: $taking) {
                    Text("I take it now").tag(true)
                    Text("Not started yet").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if taking {
                Section {
                    DatePicker("Next refill", selection: $next, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    DaysPicker(days: $days)
                    Toggle("Remind me 5 days before", isOn: $remind)
                }
                Section {
                    AmountField(title: "Price per refill", amount: $paying)
                } header: { Text("What you pay now") } footer: { Text("Optional. It shows how much less or more every other seller charges.") }
            }
        }
        .navigationTitle(taking ? "Your next refill" : "Almost there")
        .safeAreaInset(edge: .bottom) {
            WideButton(title: "See my prices", disabled: saving) {
                saving = true
                Task {
                    if taking && remind { _ = await plan.setReminders(true) }
                    if plan.reminders { Count.add(.reminderOn) }
                    Count.add(.setupDone)
                    plan.set(Profile(need: need, nextRefill: taking ? Calendar.current.startOfDay(for: next) : nil, days: days, paying: taking ? paying : nil, seller: nil))
                }
            }
            .padding()
            .background(.bar)
        }
        .onAppear { days = book.medicine(need.medicine)?.usualDays ?? 28 }
    }
}

struct DaysPicker: View {
    @Binding var days: Int
    private var choices: [Int] { Array(Set([28, 30, 56, 60, 84, 90, 180, 364, days])).sorted() }

    var body: some View {
        Picker("One refill lasts", selection: $days) {
            ForEach(choices, id: \.self) { Text("\($0) days").tag($0) }
        }
    }
}

struct AmountField: View {
    let title: String
    @Binding var amount: Double?

    var body: some View {
        LabeledContent(title) {
            TextField("$0", value: $amount, format: .currency(code: "USD").precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }
}
